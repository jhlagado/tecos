import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,verifyRom,sha} from './tec-os-harness.mjs';
const [root,packet,out]=process.argv.slice(2),h=await createHarness(root,packet);
const bad=Uint8Array.from(h.rom);bad[0]^=1;assert.throws(()=>verifyRom(bad));
const source=readFileSync(new URL('../test/programs/probe.asm',import.meta.url),'utf8');
const a=h.assemble(source,'NPROBE'),b=h.assemble(source,'NPROBE');assert.deepEqual(a.bytes,b.bytes);
const v=h.volume(a.image);v.erase('NPROBE.ASM');v.erase('TAS.COM');const fresh=h.boot(a.image),calls=h.trace(fresh),start=fresh.cycles,stdout=fresh.command('NPROBE');assert.match(stdout,/BZ2 NATIVE\r\n/);assert.equal(fresh.violations.length,0);assert.ok(calls.some(c=>c.function===9));
const report={kind:'BZ2-real-TECOS-native-TAS-harness-probe',pins:h.pins,qualifiedArtifacts:h.qualifiedArtifacts,romMutationRejected:true,nativeBuildsIdentical:true,executableSha256:sha(a.bytes),recordBytes:a.bytes.length,nativeAssemblyCycles:[a.cycles,b.cycles],freshExecutionCycles:fresh.cycles-start,compilerAndSourceAbsent:!h.volume(a.image).find('TAS.COM')&&!h.volume(a.image).find('NPROBE.ASM'),assemblyStdout:a.stdout,executionStdout:stdout,bdosTrace:calls,violations:fresh.violations,nativeBazaCompilations:0,scope:'Native TAS probe under pinned whole-ROM/card model; not a Baza compiler pass or physical board proof.'};writeFileSync(out,JSON.stringify(report,null,2)+'\n');console.log(JSON.stringify({qualifiedArtifacts:h.qualifiedArtifacts,nativeBuildsIdentical:true,freshExecution:true,recordBytes:a.bytes.length,nativeBazaCompilations:0}));
