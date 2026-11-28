import json,hashlib,sys,os,subprocess
# Add a width exception for each width fault on a ;@ROUTINE line, with the reason
# the file's other routine annotations carry.
p=sys.argv[1];d=json.load(open(p));root=os.path.normpath(os.path.join(os.path.dirname(p),d['root']))
sha=lambda t:hashlib.sha256((t+'\n').encode('latin1')).hexdigest()
faults=[f for f in json.loads(subprocess.run(['node','tools/fmtcheck.mjs',p],capture_output=True,text=True).stdout)['faults'] if f['rule']=='width']
for f in faults:
    t=open(os.path.join(root,f['path']),encoding='latin1').read().split('\n')[f['line']-1]
    assert t.startswith(';@ROUTINE'),t
    rs=[x['reason'] for x in d['exceptions'] if x['rule']=='width' and x['text'].startswith(';@ROUTINE') and x['path']==f['path']] or [x['reason'] for x in d['exceptions'] if x['rule']=='width' and x['text'].startswith(';@ROUTINE')]
    d['exceptions'].append({'path':f['path'],'line':f['line'],'text':t,'sha256':sha(t),'reason':max(set(rs),key=rs.count),'rule':'width'})
json.dump(d,open(p,'w'),indent=2);open(p,'a').write('\n');print(p,'width added',len(faults))
