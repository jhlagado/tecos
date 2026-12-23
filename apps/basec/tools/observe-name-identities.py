"""Observe actual first scalar identity bytes in a pinned historical BASIC.

The host maps historical type bits to the compiler's separate name/kind tuple;
it does not parse names, evaluate BASIC or invent significant-character results.
"""
import hashlib,json,pathlib,re,subprocess,sys,tempfile
binary=pathlib.Path(sys.argv[1]).resolve();out=pathlib.Path(sys.argv[2])
assert hashlib.sha256(binary.read_bytes()).hexdigest()=='00a7f2f7a240519846a26dc1e2d3a5b8d868e6a871c7dae67ee7ab9af2c7375d'
names=[]
for first in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ':
 for suffix in ['', '%', '$']:names.append(first+suffix)
for stem in ['AA','AZ','A0','A9','ZA','ZZ','Z0','Z9','ABCD','AB123','ZZ99999','A B','A 1 2','A'*60]:
 for suffix in ['', '%', '$']:names.append(stem+suffix)
probe='20 PRINT PEEK(PEEK(45)+256*PEEK(46));PEEK(PEEK(45)+256*PEEK(46)+1)\n'
rows=[]
with tempfile.TemporaryDirectory(prefix='baza-name-observe-')as directory:
 p=pathlib.Path(directory)/'CASE.BAS'
 for i,name in enumerate(names):
  assignment='"S"'if name.endswith('$')else'1'
  source='10 '+name+'='+assignment+'\n'+probe;p.write_text(source)
  run=subprocess.run([str(binary),str(p)],capture_output=True,timeout=5,check=True)
  assert b'ERROR'not in run.stdout,(name,run.stdout)
  raw=[int(x)for x in re.findall(rb'\d+',run.stdout)];assert len(raw)==2 and all(0<=n<256 for n in raw),(name,raw,run.stdout)
  flags=tuple(n>>7 for n in raw);assert flags in [(0,0),(1,1),(0,1)]
  kind={(0,0):0,(1,1):1,(0,1):2}[flags]
  rows.append({'id':'name-'+str(i),'sourceName':name,'historicalIdentity':raw,'canonicalName':[n&127 for n in raw],'kind':kind,'probeSource':source,'stdoutHex':run.stdout.hex(),'stderrHex':run.stderr.hex()})
out.write_text(json.dumps({'reference':'mist64/cbmbasic','referenceCommit':'3b9e48d370241deded3bc3341ef7c8fc319bbb1f','binarySha256':hashlib.sha256(binary.read_bytes()).hexdigest(),'historicalSource':'mist64/c64rom5af165d/basic/code11.s ptrget..strnam','probeSource':probe,'rows':rows,'scope':'Actual stored scalar identity bytes; mapping historical type bits only. No native Baza variable allocation, full name/expression semantics or raw ROM proof.'},indent=2)+'\n')
print(json.dumps({'historicalScalarObservations':len(rows),'nativeBazaExecutions':0}))
