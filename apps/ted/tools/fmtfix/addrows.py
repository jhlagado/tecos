import json,hashlib,sys,os,subprocess
p=sys.argv[1];d=json.load(open(p));root=os.path.normpath(os.path.join(os.path.dirname(p),d['root']))
lh=lambda t:hashlib.sha256((t+'\n').encode('latin1')).hexdigest()
out=subprocess.run(['node',sys.argv[2],p],capture_output=True,text=True).stdout
faults=[f for f in json.loads(out)['faults'] if f['rule']=='protected-row']
for f in faults:
    rs=[r['reason'] for r in d['protectedRows'] if r['path']==f['path']] or [r['reason'] for r in d['protectedRows']]
    reason=max(set(rs),key=rs.count)
    t=open(os.path.join(root,f['path']),encoding='latin1').read().split('\n')[f['line']-1]
    d['protectedRows'].append({'path':f['path'],'line':f['line'],'text':t,'sha256':lh(t),'reason':reason})
json.dump(d,open(p,'w'),indent=2);open(p,'a').write('\n');print(p,'added',len(faults))
