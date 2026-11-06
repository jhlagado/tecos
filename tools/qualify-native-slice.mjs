import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
const [root,packet,compilerPath,buildPath,out,group="all"]=process.argv.slice(2),h=await createHarness(root,packet),compiler=readFileSync(compilerPath),build=JSON.parse(readFileSync(buildPath));assert.equal(sha(compiler),build.compilerSha256);
const rows=[];
function observe(m,{end,stackBase,stackTop,fault,loadedBytes,mutateLoaded,helperAddress,normalizationPhase}={}){
 const state={entries:0,active:false,ownWritesOutside:[],outsideTPAReads:[],stackMinimum:65535,applicationStackMinimum:65535,guardIntact:true,exitCode:null,programOutput:'',faultInjected:false,abiChecks:0,normalizationPeakEnd:end,normalizationArenaWrites:0,compilerTablePeakEnd:end,compilerTableWrites:0};const step=m.step.bind(m),write=m.cpu.hardware.memWrite,read=m.cpu.hardware.memRead,tpaCeiling=m.read(6)|(m.read(7)<<8);m.cpu.hardware.memRead=addr=>{if(state.active&&m.pc>=0x100&&m.pc<end&&(addr&65535)>=tpaCeiling)state.outsideTPAReads.push({pc:m.pc,address:addr&65535});return read(addr);};let begin=0,guard,awaitReturn,faultSeen=0,helperReturn;
 m.cpu.hardware.memWrite=(addr,value)=>{if(state.active&&m.pc>=0x100&&m.pc<end){const inImage=addr>=0x100&&addr<end,inStack=addr>=stackBase&&addr<stackTop,inArena=normalizationPhase&&[1,2].includes(m.read(normalizationPhase))&&addr>=end&&addr<tpaCeiling;if(inArena){if(m.read(normalizationPhase)===1){state.normalizationPeakEnd=Math.max(state.normalizationPeakEnd,addr+1);state.normalizationArenaWrites++;}else{state.compilerTablePeakEnd=Math.max(state.compilerTablePeakEnd,addr+1);state.compilerTableWrites++;}}if(!inImage&&!inStack&&!inArena)state.ownWritesOutside.push({pc:m.pc,address:addr,value});}write(addr,value);};
 m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===0x100){state.entries++;if(mutateLoaded)m.write(0x100+loadedBytes-1,m.read(0x100+loadedBytes-1)^1);state.loadedImageSha256=sha(Uint8Array.from({length:loadedBytes},(_,i)=>m.read(0x100+i)));state.active=true;begin=m.output.length;guard=Uint8Array.from({length:16},(_,i)=>0xa0+i);for(let i=0;i<16;i++)m.write(stackBase+i,guard[i]);}
 if(state.active){if(helperAddress&&m.pc===helperAddress&&!helperReturn){const values={ix:0x1234,iy:0x5678,a_prime:37,b_prime:41,c_prime:43,d_prime:47,e_prime:53,h_prime:59,l_prime:61};Object.assign(cpu,values);cpu.flags_prime={S:1,Z:0,Y:1,H:0,X:1,P:0,N:1,C:0};helperReturn={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:(cpu.sp+2)&65535,values,flags:structuredClone(cpu.flags_prime)};}if(helperReturn&&m.pc===helperReturn.pc&&cpu.sp===helperReturn.sp){for(const [k,v]of Object.entries(helperReturn.values))assert.equal(cpu[k],v,'public helper preserves '+k);assert.deepEqual(cpu.flags_prime,helperReturn.flags);state.abiChecks++;helperReturn=null;}if(m.pc>=0x100&&m.pc<end&&cpu.sp<state.applicationStackMinimum)state.applicationStackMinimum=cpu.sp;if(cpu.sp>=stackBase&&cpu.sp<=stackTop&&cpu.sp<state.stackMinimum)state.stackMinimum=cpu.sp;if(fault&&(!state.faultInjected||fault.repeat)&&m.pc===5&&cpu.c===fault.function){faultSeen++;if(faultSeen>(fault.skip||0)){awaitReturn={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:(cpu.sp+2)&65535};if(fault.invalidateRenameSource||fault.invalidateDeleteSource){awaitReturn.fcb=(cpu.d<<8)|cpu.e;awaitReturn.old=m.read(awaitReturn.fcb+1);m.write(awaitReturn.fcb+1,'X'.charCodeAt(0));}}}if(awaitReturn&&m.pc===awaitReturn.pc&&cpu.sp===awaitReturn.sp){if(fault.mutateSourceRead)m.write(build.addresses.sourceBuffer+10,m.read(build.addresses.sourceBuffer+10)^1);if(fault.invalidateRenameSource||fault.invalidateDeleteSource){m.write(awaitReturn.fcb+1,awaitReturn.old);assert.equal(cpu.a,255,'real BDOS refused missing source name');}else if(!fault.mutateSourceRead)cpu.a=fault.returnA;state.faultInjected=true;awaitReturn=null;}
 if(m.pc===0){state.active=false;state.programOutput=m.text(begin);state.exitCode=m.read(m.sym('PRGCODE'))|(m.read(m.sym('PRGCODE')+1)<<8);state.guardIntact=Array.from(guard).every((b,i)=>m.read(stackBase+i)===b);}}
 return step();};return state;
}
function requireMemory(state,m){assert.equal(state.entries,1);assert.equal(state.guardIntact,true);assert.deepEqual(state.ownWritesOutside,[]);assert.deepEqual(state.outsideTPAReads,[]);assert.deepEqual(m.violations,[]);}
function requireProvenance(row){assert.equal(row.compiler.entries,1);assert.equal(row.compiler.loadedImageSha256,sha(compiler));assert.ok(row.compilerCalls.some(c=>c.function===20&&c.returnA===0));assert.ok(row.compilerCalls.some(c=>c.function===21&&c.returnA===0));assert.ok(row.compilerCalls.some(c=>c.function===23&&c.returnA!==undefined&&c.returnA!==255));assert.equal(row.fresh.entries,1);assert.equal(row.compilerAbsent,true);assert.equal(row.sourceAbsent,true);assert.equal(row.generatedSha256,row.executedSha256);}
function run({id,source,name='HELLO.BAS',argument='HELLO',output='HELLO.COM',expected,extra={},failure,fault,corrupt=false,mutateLoaded=false,secondary,drive='A',profile='starter',fillDisk=false,fillDirectory=false,maxCycles=400000000,runtimeError=false,selectedRuntime}){
 if(group==='core'&&(id.startsWith('editor-')||id.startsWith('control-')))return null;if(group==='normalization'&&!id.startsWith('editor-')&&id!=='hello')return null;
 if(group==='control'&&!id.startsWith('control-')&&id!=='hello')return null;
 const image=h.card(profile),v=h.volume(image,drive);h.volume(image).write('BAZA.COM',compiler);v.write(name,Buffer.from(source),{text:true});for(const [n,b]of Object.entries(extra))v.write(n,typeof b==='string'?Buffer.from(b):b,{text:n.endsWith('.BAS')||n.endsWith('.BAZ')});
 if(fillDisk)v.write('FULL.DAT',new Uint8Array(v.freeBytes()).fill(0xcc));if(fillDirectory){for(let i=0;v.scan().length<v.entries;i++)v.write('F'+String(i).padStart(7,'0')+'.DAT',new Uint8Array());}
 const sourceFileSha256=sha(v.read(name));const before=new Map(v.list().map(f=>[f.name,sha(v.read(f.name))]));const m=h.boot(image),calls=h.trace(m),state=observe(m,{end:build.addresses.imageEnd,stackBase:build.addresses.stackBase,stackTop:build.addresses.stackTop,fault,loadedBytes:compiler.length,normalizationPhase:build.addresses.normalizationPhase});const start=m.cycles,stdout=m.command('BAZA '+argument,{maxCycles});requireMemory(state,m);const after=h.volume(image,drive),own=calls.filter(c=>c.returnAddress>=0x100&&c.returnAddress<build.addresses.imageEnd);
 const row={id,source,argument,profile,sourceFileSha256,tpaCeiling:m.read(6)|(m.read(7)<<8),compiler:state,compilerCalls:own,compilerCycles:m.cycles-start,compilerCycleAllowance:maxCycles,compilerStdout:stdout};
 if(failure){assert.match(state.programOutput,new RegExp(failure));assert.equal(state.exitCode,1);if(!before.has(output))assert.equal(after.find(output),undefined);else assert.equal(sha(after.read(output)),before.get(output));if(fault)assert.equal(state.faultInjected,true);if(secondary)assert.match(state.programOutput,new RegExp(secondary));row.failureExpected=true;row.retainedTemps=after.list().filter(f=>f.name.endsWith('.$$$')).map(f=>f.name);if(row.retainedTemps.length)assert.match(state.programOutput,new RegExp(row.retainedTemps[0].replace(/[.$]/g,'\\$&')));rows.push(row);return row;}
 assert.match(state.programOutput,/COM written\r\n/);assert.equal(state.exitCode,0);const bytes=after.read(output);assert.equal(after.list().filter(f=>f.name.endsWith('.$$$')&&!before.has(f.name)).length,0);for(const [n,digest]of before)if(n.endsWith('.$$$'))assert.equal(sha(after.read(n)),digest,'preexisting temp preserved');
 const footer=Buffer.from(bytes).lastIndexOf(Buffer.from('BZ01'));assert.ok(footer>=0);const end=bytes[footer+4]|bytes[footer+5]<<8;assert.equal(end,0x100+footer+10);assert.ok(bytes.subarray(end-0x100).every(b=>b===0));if(build.templateAddresses){const o=build.templateAddresses.entryPointerOffset;row.selectedRuntimeBytes=(bytes[o]|bytes[o+1]<<8)-0x100;if(selectedRuntime!==undefined)assert.equal(row.selectedRuntimeBytes,selectedRuntime);}
 row.generatedSha256=sha(bytes);row.logicalImageBytes=end-0x100;row.recordBytes=bytes.length;
 h.volume(image).erase('BAZA.COM');after.erase(name);h.volume(image).erase('TAS.COM');for(const f of after.list())if(/\.(BAS|BAZ|ASM|INC)$/.test(f.name))after.erase(f.name);
 row.compilerAbsent=!h.volume(image).find('BAZA.COM');row.sourceAbsent=!after.find(name);if(corrupt){const bad=Uint8Array.from(bytes);if(corrupt==='minimum'){bad[footer+6]=0;bad[footer+7]=0;}else if(corrupt==='imageEnd'){bad[footer+4]=0;bad[footer+5]=0;}else if(corrupt==='startup'){bad[footer+8]=0;bad[footer+9]=0;}else if(corrupt==='pointer'){bad[3]=0xff;bad[4]=0xff;}else bad[footer]^=1;after.write(output,bad);}
 const fresh=h.boot(image),ceiling=fresh.read(6)|(fresh.read(7)<<8),fstate=observe(fresh,{end,stackBase:ceiling-768,stackTop:ceiling,loadedBytes:bytes.length,mutateLoaded,helperAddress:0x105});const freshStart=fresh.cycles;row.executionStdout=fresh.command((drive==='A'?'':drive+':')+output.split('.')[0]);requireMemory(fstate,fresh);assert.equal(fstate.exitCode,corrupt||runtimeError?1:0);assert.equal(fstate.programOutput,corrupt?'':expected);row.runtimeError=runtimeError;row.fresh=fstate;row.executionCycles=fresh.cycles-freshStart;row.executedSha256=fstate.loadedImageSha256;if(mutateLoaded){assert.throws(()=>requireProvenance(row));row.loadedSubstitutionRejected=true;}else if(!corrupt)requireProvenance(row);rows.push(row);return row;
}
const first=run({id:'hello',source:'10 PRINT "HELLO FROM BAZA"\n20 END\n',expected:'HELLO FROM BAZA\r\n'});
const repeat=run({id:'hello-repeat',source:first.source,expected:'HELLO FROM BAZA\r\n'});if(repeat)assert.equal(first.generatedSha256,repeat.generatedSha256);
run({id:'different-input',name:'SECOND.BAZ',argument:'SECOND',output:'SECOND.COM',source:'7 PRINT "CHANGED INPUT"\n9 END\n',expected:'CHANGED INPUT\r\n'});
run({id:'colon-and-separator',source:'10 PRINT "A";"B":PRINT "C"\n20 END:PRINT "BAD"\n',expected:'AB\r\nC\r\n'});
run({id:'lowercase-cr-empty',source:'1 print "mixed";\r2 print "Case":print ""\r',expected:'mixedCase\r\n\r\n'});
run({id:'lookup-prefers-BAS',source:'10 PRINT "BAS FIRST"\n',extra:{'HELLO.BAZ':'10 PRINT "WRONG"\n'},expected:'BAS FIRST\r\n'});
run({id:'explicit-BAZ',name:'HELLO.BAZ',argument:'HELLO.BAZ',source:'10 PRINT "EXPLICIT"\n',extra:{'HELLO.BAS':'10 PRINT "WRONG"\n'},expected:'EXPLICIT\r\n'});
run({id:'existing-temp-preserved',source:'10 PRINT \"TEMP SAFE\"\n',extra:{'BZ000000.$$$':Buffer.from('UNRELATED')},expected:'TEMP SAFE\r\n'});
run({id:'work-drive',drive:'B',argument:'B:HELLO',source:'10 PRINT \"WORK DISK\"\n',expected:'WORK DISK\r\n'});
for(const records of [127,128,129]){const n=Math.ceil(((records-1)*128+1-((build.templates?.console??build.allocation.runtimeTemplate)+13))/25);const source=Array.from({length:n},(_,i)=>`${i+1} PRINT \"A\"\n`).join('');const row=run({id:'output-records-'+records,source,expected:'A\r\n'.repeat(n)});if(row)assert.equal(row.recordBytes,records*128);}
const small=run({id:'four-g8m-TPA',profile:'four-g8m',source:'10 PRINT \"SMALL TPA\"\n',expected:'SMALL TPA\r\n'});if(small)assert.equal(small.tpaCeiling,0xb6e4);
run({id:'existing-output',source:'10 PRINT "A"\n',extra:{'HELLO.COM':Buffer.from('PROTECT ME')},failure:'Output already exists'});
run({id:'actual-disk-full',source:first.source,fillDisk:true,failure:'File I/O failed'});
run({id:'actual-directory-full',source:first.source,fillDirectory:true,failure:'File I/O failed'});
run({id:'source-read-mutation',source:first.source,fault:{function:20,skip:1,mutateSourceRead:true},failure:'Source changed between scans'});
for(const code of [0,1,127,255])run({id:'invalid-source-byte-'+code,source:'10 PRINT \"A'+String.fromCharCode(code)+'B\"\n',failure:'Invalid source byte'});
run({id:'literal-tab',source:'10 PRINT \"A\tB\"\n',expected:'A\tB\r\n'});
run({id:'unsupported-slice',source:'10 PRINT 123\n',failure:'not yet implemented'});
run({id:'line-order-normalized',source:'20 PRINT "B"\n10 PRINT "A"\n',expected:'A\r\nB\r\n'});
run({id:'source-line-255',source:'10 PRINT \"'+'X'.repeat(244)+'\"\n',expected:('X'.repeat(80)+'\r\n').repeat(3)+'XXXX\r\n'});
run({id:'source-line-256',source:'10 PRINT "'+'X'.repeat(245)+'"\n',failure:'capacity exceeded'});
run({id:'real-write-status-fault',source:first.source,fault:{function:21,returnA:1},failure:'File I/O failed'});
run({id:'real-close-status-fault',source:first.source,fault:{function:16,returnA:255,skip:3},failure:'File I/O failed'});
run({id:'real-rename-status-fault',source:first.source,fault:{function:23,invalidateRenameSource:true},failure:'File I/O failed'});
for(const field of ['magic','imageEnd','minimum','startup','pointer'])run({id:'bad-footer-'+field,source:first.source,expected:'',corrupt:field});
run({id:'source-cleanup-close-failure',source:first.source,fault:{function:16,returnA:255,repeat:true},failure:'File I/O failed',secondary:'Secondary: source close failed'});
run({id:'cleanup-close-failure',source:first.source,fault:{function:16,returnA:255,skip:3,repeat:true},failure:'File I/O failed',secondary:'Secondary: temporary close failed'});
run({id:'existing-final-close-failure',source:first.source,extra:{'HELLO.COM':Buffer.from('KEEP')},fault:{function:16,returnA:255},failure:'Output already exists',secondary:'Secondary: final close failed'});
run({id:'loaded-RAM-substitution',source:first.source,expected:'HELLO FROM BAZA\r\n',mutateLoaded:true});
run({id:'editor-replace-delete',source:'30 PRINT "OLD"\n20 PRINT "REMOVE"\n10 PRINT "A"\n30 PRINT "C"\n20\n99\n',expected:'A\r\nC\r\n'});
run({id:'editor-spaced-digits',source:'1 0 PRINT "OLD"\n10 PRINT "NEW"\n20 END\n',expected:'NEW\r\n'});
run({id:'editor-all-deleted',source:'10 PRINT "NO"\n10\n',expected:''});
run({id:'editor-leading-zero-replace',source:'00001 PRINT "OLD"\n1 PRINT "NEW"\n',expected:'NEW\r\n'});
run({id:'editor-three-record-line',source:'\n'.repeat(127)+'10 PRINT "'+'X'.repeat(244)+'"\n',expected:('X'.repeat(80)+'\r\n').repeat(3)+'XXXX\r\n'});
run({id:'editor-raw-over-64KiB',source:'10 PRINT "OLD"\n'.repeat(5000)+'10 PRINT "NEW"\n',expected:'NEW\r\n'});
run({id:'editor-reverse-2048',maxCycles:1000000000,source:Array.from({length:2048},(_,i)=>`${2047-i} END\n`).join(''),expected:''});
for(const skip of [0,1])run({id:'editor-random-read-byte-fault-'+skip,source:'10 PRINT "ORIGINAL"\n',fault:{function:33,skip,mutateSourceRead:true},failure:'Source changed between scans'});
for(const skip of [0,1])run({id:'editor-random-read-status-fault-'+skip,source:'10 PRINT "ORIGINAL"\n',fault:{function:33,skip,returnA:1},failure:'File I/O failed'});
run({id:'editor-canonical-delete-failure',source:'10 PRINT "ORIGINAL"\n',fault:{function:19,invalidateDeleteSource:true},failure:'File I/O failed'});
run({id:'control-forward',source:'10 GOTO30\n20 PRINT "BAD"\n30 PRINT "FORWARD"\n',expected:'FORWARD\r\n',selectedRuntime:build.templates.console+build.templates.goto});
run({id:'control-backward',source:'10 GOTO30\n20 PRINT "BACK":END\n30 GOTO20\n',expected:'BACK\r\n'});
run({id:'control-go-to',source:'10 GO TO20\n20 PRINT "SPACED"\n',expected:'SPACED\r\n'});
run({id:'control-undefined',source:'10 GOTO999\n',expected:"?UNDEF'D STATEMENT ERROR IN 10\r\n",runtimeError:true});
run({id:'control-no-target-digits',source:'10 GOTO )\n',expected:"?UNDEF'D STATEMENT ERROR IN 10\r\n",runtimeError:true});
run({id:'control-target-overflow',source:'10 GOTO64000\n',expected:'?SYNTAX ERROR IN 10\r\n',runtimeError:true});
run({id:'control-large-source-line',source:'63999 GOTO999\n',expected:"?UNDEF'D STATEMENT ERROR IN 63999\r\n",runtimeError:true});
run({id:'control-unreached-target',source:'10 END:GOTO999\n',expected:''});
run({id:'control-unreached-target-syntax',source:'10 END:GOTO64000\n',expected:''});
run({id:'control-rem-line-alias',source:'10 GOTO20\n20 REM :PRINT "BAD"\n30 PRINT "DONE"\n',expected:'DONE\r\n'});
run({id:'control-rem-omits-module',source:'10 REM GOTO999:PRINT "BAD"\n20 PRINT "SAFE"\n',expected:'SAFE\r\n',selectedRuntime:336});
run({id:'control-replaced-goto-omits-module',source:'10 GOTO999\n10 PRINT "SAFE"\n',expected:'SAFE\r\n',selectedRuntime:336});
run({id:'control-tab-target',source:'10 GOTO\t20\n20 PRINT "TAB OK"\n',expected:'TAB OK\r\n'});
run({id:'control-tab-go-to',source:'10 GO\tTO20\n20 PRINT "TAB OK"\n',expected:'TAB OK\r\n'});
run({id:'control-negative-target',source:'10 GOTO-1\n20 END\n',expected:"?UNDEF'D STATEMENT ERROR IN 10\r\n",runtimeError:true});
run({id:'control-tab-line-header',source:'\t1\t0 PRINT\t"PROFILE"\n',expected:'PROFILE\r\n'});
run({id:'control-error-prefix',source:'10 PRINT "A";:GOTO999\n',expected:"A\r\n?UNDEF'D STATEMENT ERROR IN 10\r\n",runtimeError:true});
run({id:'control-zero-source-line',source:'0 GOTO999\n',expected:"?UNDEF'D STATEMENT ERROR IN 0\r\n",runtimeError:true});
// Integration checks exercise token dispatch through native BAZA.COM.
run({id:'control-token-question',source:'10 ?"QUESTION"\n',expected:'QUESTION\r\n'});
run({id:'control-token-adjacent',source:'10 PRINT"A":?"B":END\n',expected:'A\r\nB\r\n'});
run({id:'control-token-quoted',source:'10 PRINT"GOTO REM DATA ? end":END\n',expected:'GOTO REM DATA ? end\r\n'});
run({id:'control-token-rem-raw',source:'10 REMlowerCase:PRINT"BAD"\n20 ?"SAFE"\n',expected:'SAFE\r\n',selectedRuntime:336});
run({id:'control-token-open-quote',source:'10 PRINT"REM:GOTO?\n',expected:'REM:GOTO?\r\n'});
run({id:'control-token-data-refusal',source:'10 DATA PRINT,REM:PRINT"BAD"\n',failure:'construct not yet implemented'});
run({id:'control-token-identifier-refusal',source:'10 XPRINT"BAD"\n',failure:'construct not yet implemented'});
run({id:'control-token-gosub-refusal',source:'10 GOSUB20\n20 END\n',failure:'construct not yet implemented'});
const forged=structuredClone(first);forged.compiler.entries=0;assert.throws(()=>requireProvenance(forged));const substituted=structuredClone(first);substituted.executedSha256='host-substitute';assert.throws(()=>requireProvenance(substituted));
assert.ok(["all","core","normalization","control"].includes(group),"known qualification group");
const report={group,kind:'BZ2-minimal-native-BASIC-slice',stackMetric:'minimum SP within the application-owned stack window at any PC,including caller frames through OS entry;OS private stacks excluded;application-only-PC minimum retained separately',pins:h.pins,compilerSha256:sha(compiler),allocation:build.allocation,rows,deterministicOutput:true,forgedTraceRejected:true,hostSubstitutionRejected:true,scope:'Initial PRINT-string/semicolon/colon/END slice only. Write/close status overrides occur after real BDOS returns; rename uses a deliberately missing source FCB and real BDOS failure. Actual disk/directory-full cases are separately labelled. Editor source normalization is integrated; full language/runtime/capacity gates remain open.'};writeFileSync(out,JSON.stringify(report,null,2)+'\n');console.log(JSON.stringify({cases:rows.length,nativeCompilations:rows.filter(r=>!r.failureExpected).length,forgedTraceRejected:true,hostSubstitutionRejected:true,allocation:build.allocation}));
