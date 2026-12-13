import subprocess
W = '/opt/relion-opt-tools/testbed/src/wt/BB/'
def rd(p): return open(W + p).read()
def rep(p, a, b, cnt=1):
    s = rd(p); assert s.count(a) == cnt, (p, a[:100], s.count(a)); open(W + p, 'w').write(s.replace(a, b))
def commit(msg):
    r = subprocess.run(['bash', '-c', f"cd {W} && git -c user.name=architect -c user.email=architect@localhost commit -qam \"$M\" && git rev-parse --short HEAD"],
                       capture_output=True, text=True, env={'M': msg, 'PATH': '/usr/bin:/bin'})
    return r.stdout + r.stderr
