# Build TED; turn each out-of-range jr into jp, re-pinning the format
# manifests after each change, until it assembles or fails otherwise.
import subprocess,re,json,hashlib,sys
import os
S=os.path.dirname(os.path.abspath(__file__))
NEW=("ted/src/edits.asm","ted/src/sel.asm","ted/src/rowmove.asm")
def dedupe(m):
    cache={}
    def line(p,n):
        if p not in cache: cache[p]=open(p,encoding="latin1").read().split("\n")
        L=cache[p]; return L[n-1] if n-1<len(L) else None
    by={}
    for r in m["protectedRows"]: by.setdefault((r['path'],r['line']),[]).append(r)
    out=[]
    for r in m["protectedRows"]:
        g=by[(r['path'],r['line'])]
        if len(g)>1:
            good=[x for x in g if x['text']==line(x['path'],x['line'])]
            if r is not (good[0] if good else g[-1]): continue
        out.append(r)
    m["protectedRows"]=out
def pin(files):
    for d in ("ted","source"):
        p="tools/fmtdata/%s.dat"%d; m=json.load(open(p))
        for f in m['files']:
            if f['path'] in NEW: f['sha256']=hashlib.sha256(open(f['path'],"rb").read()).hexdigest()
        json.dump(m,open(p,'w'),indent=2); open(p,'a').write("\n")
        subprocess.run(["python3",S+"/repin.py",p,*files],capture_output=True)
        subprocess.run(["python3",S+"/addwidth.py",p],capture_output=True)
        subprocess.run(["python3",S+"/addrows.py",p,"tools/fmtcheck.mjs"],capture_output=True)
        m=json.load(open(p)); dedupe(m); json.dump(m,open(p,'w'),indent=2); open(p,'a').write("\n")
pin(sys.argv[1:])
for i in range(30):
    out=subprocess.run(["tools/build-ted.sh"],capture_output=True,text=True,errors="replace"); t=out.stdout+out.stderr
    m=re.search(r"([A-Z0-9]+\.ASM):(\d+):\d+: relative jump out of range",t)
    if not m:
        f=re.search(r'"faults":(\[[^\]]*\])',t); e=re.findall(r"[A-Z0-9]+\.ASM:\d+:\d+: [^\n|\\]*",t)
        if f and f.group(1)!="[]": print("faults",f.group(1)[:800])
        if e: print("errors",e[:3])
        print("\n".join(l for l in t.splitlines() if "tas.mjs" in l or "build.json" in l)[-400:]); break
    f="ted/src/"+m.group(1).lower(); n=int(m.group(2)); L=open(f).read().split("\n"); print("jp:",f,n,L[n-1].strip())
    assert L[n-1].startswith("  jr "); L[n-1]="  jp "+L[n-1][5:]; open(f,"w").write("\n".join(L)); pin([f])
