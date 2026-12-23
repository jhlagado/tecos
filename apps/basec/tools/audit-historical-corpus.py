# Independent differential observation, not a Baza acceptance runner.
import json,subprocess,tempfile,pathlib,re,sys,hashlib
executable,corpus,output=sys.argv[1:]
cases=json.load(open(corpus));rows=[]
with tempfile.TemporaryDirectory()as d:
 for c in cases:
  if c['assert']['phase']!='runtime' or c['token'] in ['PEEK','POKE','GET','RND','FRE','POS'] or c.get('profile'):continue
  p=pathlib.Path(d)/'CASE.BAS';p.write_text(c['source'])
  try:
   r=subprocess.run([executable,str(p)],input=bytes.fromhex(c.get('keyboard',{}).get('bytesHex','')).replace(b'\r',b'\n'),capture_output=True,timeout=1)
   raw=r.stdout;projected=raw.replace(b'\x1b[C',b' ');a=c['assert'];err=re.search(rb'\?(.+?) +ERROR(?: IN (\d+))?',projected)
   match=None
   if 'error'in a:match=bool(err and err[1].decode().strip()==a['error'] and (not a.get('line')or err[2]and int(err[2])==a['line']))
   elif 'stdoutHex'in a:match=projected.hex()==a['stdoutHex']
   elif 'stdoutPrefixHex'in a:match=projected.startswith(bytes.fromhex(a['stdoutPrefixHex']))
   rows.append(dict(id=c['id'],source=c['source'],expected=a,stdoutHex=raw.hex(),projected=projected.decode('latin1'),match=match,exitCode=r.returncode))
  except subprocess.TimeoutExpired:rows.append(dict(id=c['id'],timeout=True))
json.dump(rows,open(output,'w'),indent=2)
for r in rows:
 if r.get('match')is False or r.get('timeout'):print(json.dumps(r))
print('TOTAL',len(rows),'MISMATCH',sum(r.get('match')is False for r in rows))
