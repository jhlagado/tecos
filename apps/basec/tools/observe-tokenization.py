"""Read stored body bytes using BASIC PEEK in a pinned external reference.

The sample line is never executed. No host BASIC tokenizer supplies outcomes.
"""
import hashlib,json,pathlib,re,subprocess,sys,tempfile
binary=pathlib.Path(sys.argv[1]).resolve();out=pathlib.Path(sys.argv[2]);vocabulary=json.loads(pathlib.Path(__file__).resolve().parents[1].joinpath('test/token-spellings.json').read_text())
samples=[v for k,v in vocabulary.items() if k!='FF']
samples += ['PRINT "Hi":END','GOSUB100REM:PRINT "A"','DATA foo,"a:b":PRINT "OK"','PRINTA+1','P R I N T "X"','A=1E-3','?"Q"','REM PRINT "mixed":GOTO10','DATA PRINT,go,? ,"Hi:REM":END','PRINT "REM DATA ?":GOTO10','DATA"a""b:c":?"OK"','REM','DATA','PRINT "unclosed','DATA "unclosed:PRINT','GO\tTO 20','PRINT\t"TAB"','PRINT "A\tB"']
state=0x96519323;words=[v for k,v in vocabulary.items() if k!='FF']
for i in range(96):
 pieces=[]
 for j in range(4):
  state=(state*1664525+1013904223)&0xffffffff;pieces.append(words[state%len(words)])
 samples.append(' '.join(pieces))
probe='0 P=PEEK(43)+256*PEEK(44):FOR J=1 TO3:P=PEEK(P)+256*PEEK(P+1):NEXT:I=4\n1 X=PEEK(P+I):IF X=0 THEN END\n2 PRINT X;:I=I+1:GOTO1\n'
rows=[]
with tempfile.TemporaryDirectory(prefix='baza-token-observe-')as directory:
 p=pathlib.Path(directory)/'CASE.BAS'
 for i,sample in enumerate(samples):
  assert '\n'not in sample and len(sample)<=75
  p.write_text(probe+'10 '+sample+'\n');r=subprocess.run([str(binary),str(p)],capture_output=True,timeout=5,check=True);assert b'ERROR'not in r.stdout,(sample,r.stdout)
  numbers=[int(x)for x in re.findall(rb'\d+',r.stdout)];assert all(0<x<256 for x in numbers)
  rows.append({'id':'token-'+str(i),'source':sample,'tokensHex':bytes(numbers).hex(),'stdoutHex':r.stdout.hex(),'stderrHex':r.stderr.hex()})
report={'reference':'mist64/cbmbasic','referenceCommit':'3b9e48d370241deded3bc3341ef7c8fc319bbb1f','binarySha256':hashlib.sha256(binary.read_bytes()).hexdigest(),'historicalSource':'mist64/c64rom5af165d/basic/code2.s ncrnch and token tables','probeSource':probe,'rows':rows,'scope':'Stored-line PEEK observations from historical-derived adapted reference, not raw ROM or Baza. ESC[C cursor projection is retained; decimal byte values are exact. Lowercase ordinary keyword behavior and TAB grammar differences remain approved profile exceptions.'}
out.write_text(json.dumps(report,indent=2)+'\n');print(json.dumps({'observations':len(rows),'nativeBazaExecutions':0}))
