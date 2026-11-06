"""Run externally supplied pinned historical-derived reference; not Baza."""
import hashlib,json,pathlib,subprocess,sys,tempfile
executable,corpus,out=sys.argv[1:];binary=pathlib.Path(executable)
rows=[]
with tempfile.TemporaryDirectory(prefix='bz1-observe-')as directory:
    for case in json.loads(pathlib.Path(corpus).read_text()):
        source=pathlib.Path(directory)/'CASE.BAS';source.write_text(case['source'])
        run=subprocess.run([str(binary.resolve()),str(source)],input=bytes.fromhex(case.get('inputHex','')),capture_output=True,timeout=5,check=True)
        rows.append(dict(case,stdoutHex=run.stdout.hex(),stderrHex=run.stderr.hex(),exitCode=run.returncode))
report=dict(reference='mist64/cbmbasic',commit='3b9e48d370241deded3bc3341ef7c8fc319bbb1f',executableSha256=hashlib.sha256(binary.read_bytes()).hexdigest(),scope='Historical-derived C translation, adapted KERNAL/console; raw bytes retained; ESC[C represents cursor-right projection. Not raw ROM, TEC-OS or Baza.',rows=rows)
pathlib.Path(out).write_text(json.dumps(report,indent=2)+'\n');print(json.dumps(dict(observed=len(rows),nativeBazaExecutions=0)))
