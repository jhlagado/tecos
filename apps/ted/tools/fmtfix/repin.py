import json,hashlib,sys,os
changed=set(sys.argv[2:]);p=sys.argv[1];d=json.load(open(p))
root=os.path.normpath(os.path.join(os.path.dirname(p),d['root']))
sha=lambda b:hashlib.sha256(b).hexdigest()
for f in d['files']:
    if f['path'] in changed: f['sha256']=sha(open(os.path.join(root,f['path']),'rb').read())
out=[];drop=[]
lines={}
for f in changed:
    fp=os.path.join(root,f)
    if os.path.exists(fp): lines[f]=open(fp,encoding='latin1').read().split('\n')
cursor={}
for r in d.get('protectedRows',[]):
    if r['path'] not in lines: out.append(r);continue
    L=lines[r['path']];start=cursor.get(r['path'],0)
    try: i=L.index(r['text'],start)
    except ValueError: drop.append((r['path'],r['line'],r['text']));continue
    cursor[r['path']]=i+1;r=dict(r);r['line']=i+1;out.append(r)
d['protectedRows']=out
ex=[];cur={}
for x in sorted(d.get('exceptions',[]),key=lambda x:(x['path'],x['line'])) if False else d.get('exceptions',[]):
    ex.append(x)
order=sorted(range(len(ex)),key=lambda i:(ex[i]['path'],ex[i]['line']))
keep=[True]*len(ex)
for i in order:
    x=ex[i]
    if x['path'] not in lines: continue
    L=lines[x['path']];start=cur.get(x['path'],0)
    try: j=L.index(x['text'],start)
    except ValueError: keep[i]=False;drop.append(('exc',x['path'],x['line']));continue
    cur[x['path']]=j+1;x['line']=j+1
d['exceptions']=[x for i,x in enumerate(ex) if keep[i]]
json.dump(d,open(p,'w'),indent=2);open(p,'a').write('\n')
print(p,'dropped',drop)
