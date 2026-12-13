"""Poor-man's thread-state sampler (no gdb/perf available): samples /proc/<pid>/task/*/{stat,wchan} at ~100 Hz."""
import os, sys, time, collections
pid=int(sys.argv[1]); dur=float(sys.argv[2])
names={0:'read',1:'write',7:'poll',16:'ioctl',23:'select',35:'nanosleep',202:'futex',230:'clock_nanosleep',232:'epoll_wait',270:'pselect6',271:'ppoll',24:'sched_yield',228:'clock_gettime'}
per=collections.defaultdict(collections.Counter); n=0; t_end=time.time()+dur
while time.time()<t_end:
    try: tids=os.listdir(f'/proc/{pid}/task')
    except FileNotFoundError: break
    for t in tids:
        try:
            st=open(f'/proc/{pid}/task/{t}/stat').read().split(') ')[1].split()[0]
            wc=open(f'/proc/{pid}/task/{t}/wchan').read().strip() or '-'
            comm=open(f'/proc/{pid}/task/{t}/comm').read().strip()
        except Exception: continue
        key='RUNNING' if st=='R' else wc
        per[(t,comm)][(st,key)]+=1
    n+=1; time.sleep(0.01)
print('samples',n)
for (t,comm),c in sorted(per.items(), key=lambda x:-sum(x[1].values())):
    tot=sum(c.values()); top=', '.join(f'{k[0]}:{k[1]} {100*v/tot:.0f}%' for k,v in c.most_common(4))
    print(f'{t:>8} {comm:16s} {top}')
