#!/usr/bin/env python3
"""Aggregate exact I95 receipts; no synthetic data or timing interpolation."""
import csv,json,pathlib,re,statistics,sys
T=pathlib.Path('/opt/relion-opt-tools/testbed');D=T/'runs/I95/projector-full'
rows=json.loads((D/'summary.json').read_text()); final='--final' in sys.argv
if final:assert len(rows)==6 and {r['arm'] for r in rows}=={'A1','B1','B2','A2','B12','B16'}
md=['# I95 projector classification campaign','', '| arm | admission | j | wall s | update wall s | throttled s | median SM MHz | native agreement % | main-map rel-RMS |','|---|---|---:|---:|---:|---:|---:|---:|---:|']
reports={}
for row in rows:
    n=row['arm'];arm=D/n;env=json.loads((arm/'env.json').read_text())
    assert int(env['NTHREADS'])==row['j'] and int(env['RELION_I95_PROJECTOR_ADMISSION'])==row['admission']
    rr=json.loads((arm/'iterations.json').read_text());reports[n]=rr
    assert len(rr)==26 and [x['iter'] for x in rr]==list(range(26))
    mon=list(csv.DictReader((arm/'runmon.csv').open()))
    assert mon and all(x['ac_online']=='1' for x in mon)
    assert all(float(x['sm_mhz'])>0 for x in mon)
    row['throttled_s']=(float(mon[-1]['cg_throttled_us'])-float(mon[0]['cg_throttled_us']))/1e6
    row['median_sm_mhz']=statistics.median(float(x['sm_mhz']) for x in mon)
    row['update_wall_s']=sum(x['wall_s'] or 0 for x in rr)
    text=(D/(n+'-native.txt')).read_text()
    row['native_agreement_percent']=float(re.search(r'= ([\d.]+)%',text)[1])
    main=next(s for s in text.splitlines() if 'class 2<->' in s)
    row['native_main_map_rel_rms']=float(re.search(r'rel-RMS ([\deE.+-]+)',main)[1])
    if n!='A1':
        text=(D/(n+'-A1.txt')).read_text();row['control_agreement_percent']=float(re.search(r'= ([\d.]+)%',text)[1])
        row['control_main_map_rel_rms']=float(re.search(r'rel-RMS ([\deE.+-]+)',text.splitlines()[1])[1])
    md.append(f"| {n} | {'on' if row['admission'] else 'off'} | {row['j']} | {row['wall_s']:.1f} | {row['update_wall_s']:.1f} | {row['throttled_s']:.1f} | {row['median_sm_mhz']:.0f} | {row['native_agreement_percent']:.2f} | {row['native_main_map_rel_rms']:.3e} |")
stats={}
if all(n in reports for n in ['A1','A2','B1','B2']):
    a=statistics.mean(r['wall_s'] for r in rows if r['arm'] in ['A1','A2'])
    b=statistics.mean(r['wall_s'] for r in rows if r['arm'] in ['B1','B2'])
    stats={'off_mean_s':a,'on_j8_mean_s':b,'savings_s':a-b,'wall_reduction_percent':100*(a-b)/a,'paired_speedup':a/b}
    md+=['',f"j8 bracket means: off {a:.2f} s; on {b:.2f} s; savings {a-b:.2f} s ({100*(a-b)/a:.2f}%), speedup {a/b:.3f}x.", '', 'Historical controls (not same-session native/CPU comparisons): native 749.1/744.8 s; CPU opt/int24 502.3/502.6 s.']
    stats['historical_native_speedup']=statistics.mean([749.1,744.8])/b
    stats['historical_cpu_speedup']=statistics.mean([502.3,502.6])/b
md+=['','## Per-update receipts','','Resolution is the model current resolution, not a gold-standard half-map FSC. Sampling remains fixed with --skip_align. Full individual tables/JSON are in each arm directory.','']
names=[r['arm'] for r in rows]
md+=['| iter | '+ ' | '.join(f'{n} res A | {n} wall s' for n in names)+' |','|---|'+ '|'.join('---:|---:' for n in names)+'|']
for it in range(1,26):
    md.append('| '+str(it)+' | '+' | '.join(f"{reports[n][it]['res_A']:.3f} | {reports[n][it]['wall_s']:.2f}" for n in names)+' |')
(D/'comparison.md').write_text('\n'.join(md)+'\n')
(D/'analysis.json').write_text(json.dumps({'rows':rows,'stats':stats,'complete':final},indent=2)+'\n')
print('\n'.join(md[:15]));print(json.dumps(stats,indent=2))
