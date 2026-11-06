"""Bounded serial host qualification runner; sampled process-tree RSS in Linux.
Node's spawnSync cannot run ps in this executor. This independent Python
adapter is explicitly not an execution of Origo's original mem-guard.mjs.
"""
import argparse,fcntl,json,os,pathlib,signal,subprocess,sys,time
p=argparse.ArgumentParser();p.add_argument('--limit-mb',type=float,required=True);p.add_argument('--seconds',type=float,required=True);p.add_argument('--report',required=True);p.add_argument('--lock',required=True);p.add_argument('command',nargs=argparse.REMAINDER);a=p.parse_args();cmd=a.command[1:]if a.command[:1]==['--']else a.command
if not cmd or a.limit_mb<=0 or a.seconds<=0:p.error('positive limits and command required')
lock=pathlib.Path(a.lock);lock.parent.mkdir(parents=True,exist_ok=True)
with lock.open('a+')as lease:
    try:fcntl.flock(lease,fcntl.LOCK_EX|fcntl.LOCK_NB)
    except BlockingIOError:sys.exit('another bounded job owns this lock')
    start=time.monotonic();peak=0;max_processes=0;reason='completed';child=subprocess.Popen(cmd,start_new_session=True)
    try:
        while child.poll()is None:
            census=subprocess.run(['ps','-eo','pid=,ppid=,rss='],capture_output=True,text=True,check=True)
            processes={int(v[0]):(int(v[1]),int(v[2]))for line in census.stdout.splitlines()if len(v:=line.split())==3};tree={child.pid}
            while True:
                expanded=tree|{pid for pid,(parent,rss)in processes.items()if parent in tree}
                if expanded==tree:break
                tree=expanded
            rss=sum(processes.get(pid,(0,0))[1]for pid in tree)/1024;peak=max(peak,rss);max_processes=max(max_processes,len(tree))
            if rss>a.limit_mb:reason='memory-limit'
            elif time.monotonic()-start>a.seconds:reason='deadline'
            if reason!='completed':os.killpg(child.pid,signal.SIGKILL);break
            time.sleep(.1)
        code=child.wait();code=137 if reason=='memory-limit'else 124 if reason=='deadline'else code
    except BaseException:
        if child.poll()is None:os.killpg(child.pid,signal.SIGKILL);child.wait()
        raise
    result={'command':cmd,'exit':code,'reason':reason,'seconds':round(time.monotonic()-start,3),'sampledPeakMB':round(peak,3),'maxProcesses':max_processes,'limitMB':a.limit_mb,'deadlineSeconds':a.seconds,'scope':'sampled Linux process-tree RSS lower bound; advisory host lock;not target TPA or original Origo mem-guard execution'};pathlib.Path(a.report).write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result));sys.exit(code)
