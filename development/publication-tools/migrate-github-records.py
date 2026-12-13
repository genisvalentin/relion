import collections,hashlib,json,pathlib,re,subprocess,time,urllib.parse
BASE=pathlib.Path('/workspace/projects/RELION-opt'); V=BASE/'RELION-CUDA-Development'; REPO='genisvalentin/relion'; PREFIX='repos/'+REPO; URL='https://github.com/'+REPO
inventory=json.loads((BASE/'github-record-inventory.json').read_text()); manifest=json.loads((BASE/'github-publication-manifest.json').read_text())
OUT=BASE/'github-migration.json'; JOURNAL=BASE/'github-migration-journal.jsonl'
# Post/create requests are deliberately not blindly retried; rerun discovers source markers.
def api(endpoint,method='GET',payload=None,raw=False):
    cmd=['gh','api',endpoint,'--method',method]
    if payload is not None:cmd+=['--input','-']
    p=subprocess.run(cmd,input=json.dumps(payload).encode() if payload is not None else None,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=90)
    if p.returncode:raise RuntimeError(endpoint+' '+p.stderr.decode())
    return p.stdout if raw else json.loads(p.stdout or b'{}')
def pages(endpoint):
    all=[];page=1
    while True:
        xs=api(endpoint+('&' if '?' in endpoint else '?')+'per_page=100&page='+str(page));all+=xs
        if len(xs)<100:return all
        page+=1
def journal(entry):
    with JOURNAL.open('a') as f:f.write(json.dumps(entry)+'\n')
def save():OUT.write_text(json.dumps(result,indent=2))
notes=collections.defaultdict(list)
for p in V.rglob('*.md'):
    if '.git' not in p.parts:notes[p.stem].append(p.relative_to(V))
def wiki(m):
    value=m.group(1);target,sep,label=value.partition('|');note,anchor_sep,anchor=target.partition('#')
    note=note.strip();key=pathlib.Path(note).name
    candidates=notes.get(key,[])
    if len(candidates)==1:
        link=URL+'/blob/relion-opt/docs/development/'+urllib.parse.quote(str(candidates[0]),safe='/')
        if anchor_sep:
            slug=re.sub(r'[^\w\- ]','',anchor.lower()).replace(' ','-');link+='#'+urllib.parse.quote(slug)
        return '['+(label if sep else target)+']('+link+')'
    return '`[['+value+']]`'
def links(s):return re.sub(r'\[\[([^\]]+)\]\]',wiki,s)
result=dict(repository=REPO,issues=[],releases=[],notes=['GitHub timestamps are migration timestamps; original metadata retained in bodies.','E1 invalid live state preserved in documentation; GitHub uses committed backlog.','Closed parked/rejected/superseded issues use state_reason=not_planned; closed accepted issues use completed.'])
existing=pages(PREFIX+'/issues?state=all'); by_marker={}
for issue in existing:
    m=re.search(r'<!-- relion-opt-source: (.*?) -->',issue.get('body') or '')
    if m:
        if m.group(1) in by_marker:raise RuntimeError('Duplicate source marker '+m.group(1))
        by_marker[m.group(1)]=issue
# Explicit state, decision and area labels preserve local semantics independently of GitHub open/closed.
labels={x['name'] for x in pages(PREFIX+'/labels')}
needed={}
for rec in inventory['issues']:
    state='backlog' if rec['id']=='E1' and rec['state']=='[[Issues.base]]' else rec['state']
    needed['state:'+state]=('6f42c1','Original local issue state')
    needed['decision:'+rec['decision']]=('0e8a16' if rec['decision']=='accept' else 'd4c5f9','Original local decision')
for name,(color,desc) in sorted(needed.items()):
    if name not in labels:
        api(PREFIX+'/labels','POST',dict(name=name,color=color,description=desc));read=api(PREFIX+'/labels/'+urllib.parse.quote(name,safe=''));assert read['name']==name;time.sleep(1.1)
print('Labels ready; importing',len(inventory['issues']),'issues',flush=True)
for i,rec in enumerate(inventory['issues'],1):
    path=V/rec['path'];text=path.read_text();parts=text.split('---',2);metadata=parts[1].strip() if text.startswith('---') else '';body=parts[2].strip() if metadata else text
    localstate='backlog' if rec['id']=='E1' and rec['state']=='[[Issues.base]]' else rec['state']
    state='closed' if localstate=='closed' else 'open';reason='completed' if rec['decision']=='accept' else 'not_planned'
    title='['+rec['id']+'] '+rec['title'];assert len(title)<=256
    source=URL+'/blob/relion-opt/docs/development/'+urllib.parse.quote(rec['path'],safe='/')
    header='<!-- relion-opt-source: '+rec['path']+' -->\n\nImported development record **'+rec['id']+'**. [Original note and evidence links]('+source+'). Original metadata and development dates are retained below; GitHub timestamps reflect the import.\n\n'
    if rec['id']=='E1':header+='**Migration note:** live frontmatter has invalid state `[[Issues.base]]`; GitHub open/backlog uses committed state `backlog`. The source is preserved verbatim.\n\n'
    body=header+links(body)+'\n\n<details><summary>Original local metadata</summary>\n\n```yaml\n'+metadata+'\n```\n\n</details>\n'
    full_body_sha256=hashlib.sha256(body.encode()).hexdigest()
    chunks=[]
    remaining=body
    while len(remaining)>55000:
        cut=remaining.rfind('\n\n',0,55000)
        if cut<1000:cut=remaining.rfind('\n',0,55000)
        if cut<1:cut=55000
        chunks.append(remaining[:cut]);remaining=remaining[cut:]
    chunks.append(remaining)
    assert ''.join(chunks)==body
    body=chunks[0]
    if len(chunks)>1:body+='\n\n---\nThis historical record exceeds GitHub’s issue-body limit. It continues, without omitted content, in the numbered import comments below. The original note is also linked above.\n'
    payload=dict(title=title,body=body,labels=['state:'+localstate,'decision:'+rec['decision']],assignees=[])
    issue=by_marker.get(rec['path'])
    if issue is None:
        issue=api(PREFIX+'/issues','POST',payload);journal(dict(kind='issue-created',source=rec['path'],number=issue['number'],url=issue['html_url']));time.sleep(1.25)
    else:
        now=api(PREFIX+'/issues/'+str(issue['number']))
        if now['title']!=title or now['body']!=body:
            issue=api(PREFIX+'/issues/'+str(issue['number']),'PATCH',payload);time.sleep(1.25)
        else:issue=now
    endpoint=PREFIX+'/issues/'+str(issue['number'])
    continuation=[]
    if len(chunks)>1:
        existing_comments=pages(endpoint+'/comments')
        for j,chunk in enumerate(chunks[1:],1):
            marker='<!-- relion-opt-continuation: '+rec['path']+':'+str(j)+' -->'
            comment_body=marker+'\n\n## Imported record continuation '+str(j)+' / '+str(len(chunks)-1)+'\n\n'+chunk
            found=[c for c in existing_comments if marker in c['body']]
            assert len(found)<=1
            if found:
                c=found[0]
                if c['body']!=comment_body:c=api(PREFIX+'/issues/comments/'+str(c['id']),'PATCH',{'body':comment_body});time.sleep(1.25)
            else:
                c=api(endpoint+'/comments','POST',{'body':comment_body});journal(dict(kind='continuation-created',source=rec['path'],id=c['id']));time.sleep(1.25)
            verified_comment=api(PREFIX+'/issues/comments/'+str(c['id']));assert verified_comment['body']==comment_body
            continuation.append(dict(id=c['id'],url=c['html_url'],body_sha256=hashlib.sha256(comment_body.encode()).hexdigest(),verified=True))
    if issue['state']!=state or (state=='closed' and issue.get('state_reason')!=reason):
        statepayload={'state':state}
        if state=='closed':statepayload['state_reason']=reason
        api(endpoint,'PATCH',statepayload);time.sleep(1.25)
    checked=api(endpoint)
    assert checked['title']==title and checked['body']==body and checked['state']==state
    assert sorted(x['name'] for x in checked['labels'])==sorted(payload['labels'])
    if state=='closed':assert checked['state_reason']==reason
    result['issues'].append(dict(source=rec['path'],id=rec['id'],number=checked['number'],url=checked['html_url'],state=state,local_state=localstate,decision=rec['decision'],body_sha256=hashlib.sha256(body.encode()).hexdigest(),full_body_sha256=full_body_sha256,continuation_comments=continuation,verified=True))
    save();print('ISSUE',i,rec['id'],checked['number'],state,flush=True)
# Releases are made in chronological version order; existing annotated tags are mandatory.
existing_releases={r['tag_name']:r for r in pages(PREFIX+'/releases')}
assets_dir=BASE/'github-assets';assets_dir.mkdir(exist_ok=True)
records={r['tag']:r for r in inventory['releases']}
for asset in manifest['assets']:
    tag=asset['tag'];rec=records[tag];source=URL+'/blob/relion-opt/docs/development/06-Releases.md'
    header='<!-- relion-opt-release-source: '+tag+' -->\n\nHistorical local project release, now published in this fork (not an upstream RELION release). Original development/release dates and qualification limits are preserved in the [release ledger]('+source+'). References below to being unpublished describe its original local status.\n\n**Exact tagged commit:** `'+asset['commit']+'`.\n\n'
    if asset['archive']:
        header+='**Original tested source archive:** `'+pathlib.Path(asset['archive']).name+'`\n\n**SHA-256:** `'+asset['sha256']+'`. Every archived regular file was verified against the tagged Git blob before upload.\n\n'
    else:header+='The original local delivery archive is not retained; use GitHub’s source downloads for this exact tag. No replacement archive is represented as the original tested artifact.\n\n'
    body=header+links(rec['body'])
    payload=dict(tag_name=tag,target_commitish=asset['commit'],name='RELION optimization '+rec['version'],body=body,draft=False,prerelease=False,make_latest='true' if tag=='relion-opt-v16' else 'false',generate_release_notes=False)
    release=existing_releases.get(tag)
    if release is None:
        # Verify tag exists on GitHub; never let the release endpoint silently invent one.
        ref=api(PREFIX+'/git/ref/tags/'+tag);assert ref['ref']=='refs/tags/'+tag
        release=api(PREFIX+'/releases','POST',payload);journal(dict(kind='release-created',tag=tag,id=release['id'],url=release['html_url']));time.sleep(1.25)
    elif release['body']!=body or release['draft'] or release['prerelease']:
        release=api(PREFIX+'/releases/'+str(release['id']),'PATCH',payload);time.sleep(1.25)
    checked=api(PREFIX+'/releases/'+str(release['id']));assert checked['tag_name']==tag and checked['body']==body and not checked['draft'] and not checked['prerelease']
    verified_assets=[]
    if asset['archive']:
        original=pathlib.Path(asset['archive']);checksum=assets_dir/(original.name+'.sha256');checksum.write_text(asset['sha256']+'  '+original.name+'\n')
        for p in [original,checksum]:
            current={a['name']:a for a in api(PREFIX+'/releases/'+str(release['id']))['assets']}
            if p.name not in current:
                subprocess.run(['gh','release','upload',tag,str(p),'--repo',REPO],check=True,timeout=180);time.sleep(1.25)
            checked=api(PREFIX+'/releases/'+str(release['id']));remote=next(a for a in checked['assets'] if a['name']==p.name)
            assert remote['size']==p.stat().st_size
            # Read the exact uploaded asset back and independently verify its bytes.
            downloaded=subprocess.check_output(['gh','api',PREFIX+'/releases/assets/'+str(remote['id']),'-H','Accept: application/octet-stream'],timeout=120)
            expected=hashlib.sha256(p.read_bytes()).hexdigest();assert hashlib.sha256(downloaded).hexdigest()==expected
            verified_assets.append(dict(name=p.name,id=remote['id'],url=remote['browser_download_url'],bytes=remote['size'],sha256=expected,download_verified=True))
    result['releases'].append(dict(tag=tag,commit=asset['commit'],id=release['id'],url=release['html_url'],assets=verified_assets,body_sha256=hashlib.sha256(body.encode()).hexdigest(),verified=True));save();print('RELEASE',tag,len(verified_assets),'assets verified',flush=True)
# Fresh paginated totals and exact target state verification.
issues=pages(PREFIX+'/issues?state=all');imported=[i for i in issues if '<!-- relion-opt-source:' in (i.get('body') or '')]
releases=pages(PREFIX+'/releases');assert len(imported)==len(inventory['issues']);assert set(r['tag_name'] for r in releases)==set(records)
result['verified_totals']=dict(issues=len(imported),issue_states=dict(collections.Counter(x['state'] for x in imported)),releases=len(releases),release_assets=sum(len(r['assets']) for r in result['releases']))
result['latest_release']=api(PREFIX+'/releases/latest')['tag_name'];assert result['latest_release']=='relion-opt-v16';save()
print('COMPLETE',json.dumps(result['verified_totals']),flush=True)
