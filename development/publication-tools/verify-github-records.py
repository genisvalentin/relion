import collections,hashlib,json,pathlib,subprocess
BASE=pathlib.Path('/workspace/projects/RELION-opt');P='repos/genisvalentin/relion'
def api(endpoint):return json.loads(subprocess.check_output(['gh','api',endpoint],timeout=90))
def pages(endpoint):
    output=[];n=1
    while True:
        page=api(endpoint+('&' if '?' in endpoint else '?')+'per_page=100&page='+str(n));output+=page
        if len(page)<100:return output
        n+=1
m=json.loads((BASE/'github-migration.json').read_text());assert m['verified_totals']['issues']==142 and m['verified_totals']['releases']==16
issues={i['number']:i for i in pages(P+'/issues?state=all') if 'pull_request' not in i};assert len(issues)==142
continuations=0
footer='\n\n---\nThis historical record exceeds GitHub’s issue-body limit. It continues, without omitted content, in the numbered import comments below. The original note is also linked above.\n'
for x in m['issues']:
    i=issues[x['number']];assert i['state']==x['state']
    assert hashlib.sha256(i['body'].encode()).hexdigest()==x['body_sha256']
    body=i['body']
    if x['continuation_comments']:
        assert body.endswith(footer);body=body[:-len(footer)]
        comments={c['id']:c for c in pages(P+'/issues/'+str(x['number'])+'/comments')}
        for part in x['continuation_comments']:
            c=comments[part['id']];assert hashlib.sha256(c['body'].encode()).hexdigest()==part['body_sha256']
            body+=c['body'].split('\n\n',2)[2];continuations+=1
    assert hashlib.sha256(body.encode()).hexdigest()==x['full_body_sha256'],x['id']
releases={r['tag_name']:r for r in pages(P+'/releases')};assert len(releases)==16
for x in m['releases']:
    r=releases[x['tag']];assert r['id']==x['id'] and not r['draft'] and not r['prerelease']
    assert hashlib.sha256(r['body'].encode()).hexdigest()==x['body_sha256']
    assets={a['id']:a for a in r['assets']}
    for a in x['assets']:
        remote=assets[a['id']];assert remote['name']==a['name'] and remote['size']==a['bytes']
        if remote.get('digest'):assert remote['digest']=='sha256:'+a['sha256']
report=dict(issues=len(issues),issue_states=dict(collections.Counter(i['state'] for i in issues.values())),continuation_comments=continuations,full_issue_content_reassembled_and_hash_verified=True,releases=len(releases),assets=sum(len(r['assets']) for r in releases.values()),latest_release=api(P+'/releases/latest')['tag_name'])
assert report['issue_states']=={'closed':131,'open':11};assert report['assets']==12;assert report['latest_release']=='relion-opt-v16'
(BASE/'github-record-verification.json').write_text(json.dumps(report,indent=2));print(json.dumps(report,indent=2))
