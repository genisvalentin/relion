import sqlite3,sys,statistics
c=sqlite3.connect(sys.argv[1])
for name in sys.argv[2:] or ['backproject3D','wavg']:
    rows=c.execute("select k.gridX,k.gridY,k.blockX,(k.end-k.start),s.value from CUPTI_ACTIVITY_KIND_KERNEL k join StringIds s on k.shortName=s.id where s.value like ?",('%'+name+'%',)).fetchall()
    if not rows: print(name,'none'); continue
    for nm in sorted(set(r[4] for r in rows)):
        rr=[r for r in rows if r[4]==nm]
        g=[r[0]*r[1] for r in rr]; t=[r[3]/1e3 for r in rr]
        print('%-40s n=%d grid med %s min %d max %d block %d | t med %.1fus mean %.1fus sum %.1fms'%(nm[:40],len(rr),statistics.median(g),min(g),max(g),rr[0][2],statistics.median(t),statistics.mean(t),sum(t)/1e3))
