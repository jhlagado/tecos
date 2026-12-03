import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tecos-harness.mjs';
import {verifyGeneratedExpression} from './expression-artifact.mjs';
import {verifyGeneratedNumeric} from './numeric-provenance.mjs';
import {decodeImage} from './postfix-image.mjs';
import {validateControlOracles,validateNativeCorpus,STATIC} from './corpus-evidence.mjs';
const [root,packet,compilerPath,buildPath,out,group="all",helloPath]=process.argv.slice(2),h=await createHarness(root,packet),compiler=readFileSync(compilerPath),build=JSON.parse(readFileSync(buildPath)),library=readFileSync(compilerPath.replace(/\.COM$/,'.RTL'));assert.equal(sha(library),build.librarySha256,'BAZC.RTL is the library this build made');assert.equal(sha(compiler),build.compilerSha256);
const rows=[];
// Runtime bytes after the application in the postfix layout (BZ-25): the
// console is copied from offset 3 and control adds a 3-byte JP onward.
const POSTFIX={console:build.templates.console-3,transfer:build.templates.console-3+build.templates.goto,control:build.templates.console-3+build.templates.goto+build.templates.control+3};
function observe(m,{end,stackBase,stackTop,dataLow,dataHigh,fault,loadedBytes,mutateLoaded,helperAddress,printInline,printNewline,normalizationPhase,context,setSource,setStatement,controlArena=false,symbols,scalarCells=[],byteCallback,clobberByteBdos=false,residentArithmetic,expressionCallbacks=[],evaluationArena,mathLayout,numericMutations=[],progress=false,program=false}={}){
 const rstBefore=Array.from({length:0x30},(_,i)=>m.read(8+i));const state={evaluationPublications:0,evaluationPeakSlots:0,evaluationInitializations:0,mathUnaryCalls:0,mathFloorCalls:0,mathBinaryCalls:0,mathLoadCalls:0,runtimeNumericMutationsApplied:[],expressionCallbackAbiChecks:0,expressionCallbackBdosClobbers:0,evaluationArena,residentArithmeticRange:residentArithmetic,residentArithmeticChecks:0,residentArithmeticExecutions:[],controlPeakEnd:dataLow??end,controlArenaWrites:0,sourceContexts:[],printHelperChecks:0,entries:0,active:false,ownWritesOutside:[],outsideTPAReads:[],stackMinimum:65535,applicationStackMinimum:65535,guardIntact:true,exitCode:null,programOutput:'',faultInjected:false,abiChecks:0,byteCallbackAbiChecks:0,byteCallbackBdosClobbers:0,normalizationPeakEnd:end,normalizationArenaWrites:0,compilerTablePeakEnd:end,compilerTableWrites:0};if(dataLow===undefined)dataLow=end;if(dataHigh===undefined)dataHigh=stackBase;const step=m.step.bind(m),write=m.cpu.hardware.memWrite,read=m.cpu.hardware.memRead,tpaCeiling=m.read(6)|(m.read(7)<<8);m.cpu.hardware.memRead=addr=>{if(state.active&&m.pc>=0x100&&m.pc<end&&(addr&65535)>=tpaCeiling)state.outsideTPAReads.push({pc:m.pc,address:addr&65535});return read(addr);};let begin=0,guard,awaitReturn,faultSeen=0,helperReturn,printReturn,sourceReturn,byteReturn,byteIO,expressionReturn,expressionIO;
 const inspectEvaluation=()=>{const top=m.read(context+8)|(m.read(context+9)<<8),{base,slots}=evaluationArena;assert.ok(top>=base&&top<=base+slots*5&&((top-base)%5)===0,'live evaluation frontier in admitted arena');state.evaluationTop=top;state.liveEvaluationSlots=(top-base)/5;state.evaluationPeakSlots=Math.max(state.evaluationPeakSlots,state.liveEvaluationSlots);for(let i=0;i<state.liveEvaluationSlots;i++){const p=base+i*5;assert.ok(m.read(p)<=2,'numeric, string or word root tag');if(m.read(p)===2)continue;if(m.read(p)){const len=m.read(p+1),ptr=m.read(p+2)|m.read(p+3)<<8,low=m.read(context+12)|m.read(context+13)<<8;if(len)assert.ok(ptr>=0x100&&ptr+len<=end||ptr>=low&&ptr+len<=dataHigh,'live string slot names image or string-space bytes');else assert.equal(ptr,0,'empty live string has address 0');continue;}const bits=(m.read(p+1)+m.read(p+2)*256+m.read(p+3)*65536+m.read(p+4)*16777216)>>>0,e=(bits>>>23)&255;assert.ok(e!==255&&(e!==0||bits===0),'canonical live f32 root');}};
 m.cpu.hardware.memWrite=(addr,value)=>{if(state.active&&m.pc>=0x100&&m.pc<end){const inImage=addr>=0x100&&addr<end,inStack=addr>=stackBase&&addr<stackTop,inArena=normalizationPhase&&[1,2].includes(m.read(normalizationPhase))&&addr>=end&&addr<tpaCeiling;if(inArena){if(m.read(normalizationPhase)===1){state.normalizationPeakEnd=Math.max(state.normalizationPeakEnd,addr+1);state.normalizationArenaWrites++;}else{state.compilerTablePeakEnd=Math.max(state.compilerTablePeakEnd,addr+1);state.compilerTableWrites++;}}const ctxw=o=>m.read(context+o)|m.read(context+o+1)<<8,ctlEnd=controlArena?ctxw(20):0,arrEnd=controlArena?ctxw(10):0,strLow=controlArena?ctxw(12):0,inPartition=ctlEnd&&addr<ctlEnd||ctlEnd&&addr>=ctlEnd&&addr<arrEnd||strLow&&addr>=strLow,inControl=controlArena&&addr>=dataLow&&addr<dataHigh&&inPartition;if(inControl){state.controlPeakEnd=Math.max(state.controlPeakEnd,addr+1);state.controlArenaWrites++;}if(!inImage&&!inStack&&!inArena&&!inControl)state.ownWritesOutside.push({pc:m.pc,address:addr,value,old:m.read(addr)});}write(addr,value);if(state.active&&evaluationArena&&state.evaluationInitializations&&addr===context+9&&m.pc>=0x100&&m.pc<end){inspectEvaluation();state.evaluationPublications++;}};
 m.step=()=>{const cpu=m.cpu.cpu;if(state.entries&&m.pending&&m.pending.length)m.pumpInput();if(m.pc===0x100){state.entries++;if(mutateLoaded)m.write(0x100+loadedBytes-1,m.read(0x100+loadedBytes-1)^1);state.loadedImageSha256=sha(Uint8Array.from({length:loadedBytes},(_,i)=>m.read(0x100+i)));state.active=true;if(residentArithmetic)state.residentArithmeticSha256=sha(Uint8Array.from({length:residentArithmetic.immutableEnd-residentArithmetic.start},(_,i)=>m.read(residentArithmetic.start+i)));begin=m.output.length;guard=Uint8Array.from({length:16},(_,i)=>0xa0+i);for(let i=0;i<16;i++)m.write(stackBase+i,guard[i]);}
 if(state.active){if(mathLayout){if(m.pc===mathLayout.app)state.evaluationInitializations++;if(m.pc===mathLayout.loader)state.mathLoadCalls++;if(mathLayout.unary&&m.pc===mathLayout.unary)state.mathUnaryCalls++;if(mathLayout.binary&&m.pc===mathLayout.binary)state.mathBinaryCalls++;if(mathLayout.floor&&m.pc===mathLayout.floor)state.mathFloorCalls++;}if(residentArithmetic){state.residentArithmeticChecks++;if(m.pc>=residentArithmetic.start&&m.pc<residentArithmetic.end){state.residentArithmeticExecutions.push(m.pc);assert.fail('compiler executed resident arithmetic template');}}if(expressionCallbacks.includes(m.pc)){assert.equal(expressionReturn,undefined,'no nested compiler expression callback');expressionReturn={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:cpu.sp+2,registers:Object.fromEntries(['ix','iy','a_prime','b_prime','c_prime','d_prime','e_prime','h_prime','l_prime'].map(k=>[k,cpu[k]])),flags_prime:structuredClone(cpu.flags_prime)};}
 if(expressionReturn&&clobberByteBdos&&m.pc===5){assert.equal(expressionIO,undefined);expressionIO={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:cpu.sp+2};}
 if(expressionIO&&m.pc===expressionIO.pc&&cpu.sp===expressionIO.sp){Object.assign(cpu,{ix:0x5361,iy:0x8abc,a_prime:0x91,b_prime:0x23,c_prime:0x45,d_prime:0x67,e_prime:0x89,h_prime:0xab,l_prime:0xcd});cpu.flags_prime={S:1,Z:0,Y:1,H:1,X:0,P:0,N:1,C:1};expressionIO=undefined;state.expressionCallbackBdosClobbers++;}
 if(expressionReturn&&m.pc===expressionReturn.pc&&cpu.sp===expressionReturn.sp){for(const[k,v]of Object.entries(expressionReturn.registers))assert.equal(cpu[k],v,'compiler expression callback preserves '+k);assert.deepEqual(cpu.flags_prime,expressionReturn.flags_prime);expressionReturn=undefined;state.expressionCallbackAbiChecks++;}
 if(byteCallback&&m.pc===byteCallback&&!byteReturn){byteReturn={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:cpu.sp+2,registers:Object.fromEntries(['a','b','c','d','e','h','l','ix','iy','a_prime','b_prime','c_prime','d_prime','e_prime','h_prime','l_prime'].map(k=>[k,cpu[k]])),flags:structuredClone(cpu.flags),flags_prime:structuredClone(cpu.flags_prime)};}
 if(byteReturn&&clobberByteBdos&&m.pc===5){assert.equal(byteIO,undefined);byteIO={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:cpu.sp+2};}
 if(byteIO&&m.pc===byteIO.pc&&cpu.sp===byteIO.sp){Object.assign(cpu,{ix:0x5361,iy:0x8abc,a_prime:0x91,b_prime:0x23,c_prime:0x45,d_prime:0x67,e_prime:0x89,h_prime:0xab,l_prime:0xcd});cpu.flags_prime={S:1,Z:0,Y:1,H:1,X:0,P:0,N:1,C:1};byteIO=undefined;state.byteCallbackBdosClobbers++;}
 if(byteReturn&&m.pc===byteReturn.pc&&cpu.sp===byteReturn.sp){for(const[k,v]of Object.entries(byteReturn.registers))assert.equal(cpu[k],v,'file byte callback preserves '+k);assert.deepEqual(cpu.flags,byteReturn.flags);assert.deepEqual(cpu.flags_prime,byteReturn.flags_prime);byteReturn=undefined;state.byteCallbackAbiChecks++;}
 if((m.pc===printInline||m.pc===printNewline)&&!printReturn){const values={ix:0x1234,iy:0x5678,a_prime:37,b_prime:41,c_prime:43,d_prime:47,e_prime:53,h_prime:59,l_prime:61};Object.assign(cpu,values);cpu.flags_prime={S:1,Z:0,Y:1,H:0,X:1,P:0,N:1,C:0};const data=m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),inline=m.pc===printInline;printReturn={pc:inline?data+1+m.read(data):data,sp:(cpu.sp+2)&65535,values:{...values,c:cpu.c},flags:structuredClone(cpu.flags_prime),inline};}
 if(printReturn&&m.pc===printReturn.pc&&cpu.sp===printReturn.sp){for(const[k,v]of Object.entries(printReturn.values))assert.equal(cpu[k],v,'print helper preserves '+k);assert.deepEqual(cpu.flags_prime,printReturn.flags);assert.equal(cpu.b,0,'print consumes complete literal');if(printReturn.inline)assert.equal(cpu.h*256+cpu.l,printReturn.pc,'inline continuation matches literal end');state.printHelperChecks++;printReturn=undefined;}
 if(setSource&&(m.pc===setSource||m.pc===setStatement)){assert.equal(sourceReturn,undefined);const data=m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),later=m.pc===setStatement;sourceReturn={pc:data+(later?3:2),sp:(cpu.sp+2)&65535,registers:{...Object.fromEntries(['a','h','l','ix','iy','a_prime','b_prime','c_prime','d_prime','e_prime','h_prime','l_prime'].map(k=>[k,cpu[k]])),d:m.read(data+1),e:m.read(data),b:0,c:later?m.read(data+2):0},flags:structuredClone(cpu.flags)};}if(sourceReturn&&m.pc===sourceReturn.pc&&cpu.sp===sourceReturn.sp){for(const[k,v]of Object.entries(sourceReturn.registers))assert.equal(cpu[k],v,'source recorder preserves '+k);assert.deepEqual(cpu.flags,sourceReturn.flags);const line=m.read(context)|(m.read(context+1)<<8),statement=m.read(context+2)|(m.read(context+3)<<8);assert.equal(line,cpu.d*256+cpu.e);assert.equal(statement,cpu.b*256+cpu.c);state.sourceContexts.push({line,statement});for(const change of numericMutations){if(line!==change.line||statement!==(change.statement??0)||state.runtimeNumericMutationsApplied.some(x=>x.name===change.name&&x.line===line))continue;const cell=scalarCells.find(c=>c.key[2]===0&&String.fromCharCode(c.key[0])+(c.key[1]?String.fromCharCode(c.key[1]):'')===change.name);assert.ok(cell,'fault-injected numeric cell exists');for(let j=0;j<4;j++)write(cell.address+j,(change.bits>>>(8*j))&255);state.runtimeNumericMutationsApplied.push({...change,address:cell.address});}sourceReturn=undefined;}if(helperAddress&&m.pc===helperAddress&&!helperReturn){const values={ix:0x1234,iy:0x5678,a_prime:37,b_prime:41,c_prime:43,d_prime:47,e_prime:53,h_prime:59,l_prime:61};Object.assign(cpu,values);cpu.flags_prime={S:1,Z:0,Y:1,H:0,X:1,P:0,N:1,C:0};helperReturn={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:(cpu.sp+2)&65535,values,flags:structuredClone(cpu.flags_prime)};}if(helperReturn&&m.pc===helperReturn.pc&&cpu.sp===helperReturn.sp){for(const [k,v]of Object.entries(helperReturn.values))assert.equal(cpu[k],v,'public helper preserves '+k);assert.deepEqual(cpu.flags_prime,helperReturn.flags);state.abiChecks++;helperReturn=null;}if(m.pc>=0x100&&m.pc<end&&cpu.sp<state.applicationStackMinimum)state.applicationStackMinimum=cpu.sp;if(cpu.sp>=stackBase&&cpu.sp<=stackTop&&cpu.sp<state.stackMinimum)state.stackMinimum=cpu.sp;if(fault&&(!state.faultInjected||fault.repeat)&&m.pc===5&&cpu.c===fault.function&&(!fault.insideByteCallback||byteReturn)&&(!fault.insideExpressionCallback||expressionReturn)){faultSeen++;if(faultSeen>(fault.skip||0)){awaitReturn={pc:m.read(cpu.sp)|(m.read(cpu.sp+1)<<8),sp:(cpu.sp+2)&65535};if(fault.invalidateRenameSource||fault.invalidateDeleteSource){awaitReturn.fcb=(cpu.d<<8)|cpu.e;awaitReturn.old=m.read(awaitReturn.fcb+1);m.write(awaitReturn.fcb+1,'X'.charCodeAt(0));}}}if(awaitReturn&&m.pc===awaitReturn.pc&&cpu.sp===awaitReturn.sp){if(fault.mutateSourceRead)m.write(build.addresses.sourceBuffer+10,m.read(build.addresses.sourceBuffer+10)^1);if(fault.invalidateRenameSource||fault.invalidateDeleteSource){m.write(awaitReturn.fcb+1,awaitReturn.old);assert.equal(cpu.a,255,'real BDOS refused missing source name');}else if(!fault.mutateSourceRead){state.faultOriginalReturnA=cpu.a;state.faultInjectedInsideByteCallback=Boolean(byteReturn);state.faultInjectedInsideExpressionCallback=Boolean(expressionReturn);cpu.a=fault.returnA;}state.faultInjected=true;awaitReturn=null;}
 if(program&&state.active&&m.pc===5&&(m.cpu.cpu.c===2||m.cpu.cpu.c===10)){for(let i=0;i<0x30;i++)assert.equal(m.read(8+i),rstBefore[i],'the old RST vectors are back across BDOS function '+m.cpu.cpu.c);state.rstGivenBack=(state.rstGivenBack||0)+1;}if((m.pc===0||m.pc===5&&m.cpu.cpu.c===0)){state.byteCallbackAbandoned=!!byteReturn;state.expressionCallbackAbandoned=!!expressionReturn;if(residentArithmetic)assert.equal(sha(Uint8Array.from({length:residentArithmetic.immutableEnd-residentArithmetic.start},(_,i)=>m.read(residentArithmetic.start+i))),state.residentArithmeticSha256,'resident arithmetic and metadata remain immutable');state.active=false;state.programOutput=m.text(begin);if(progress){const marks=state.programOutput.match(/[|\/\\-]\x08/g)||[];state.progressMarks=marks.length;state.programOutput=state.programOutput.replace(/[|\/\\-]\x08/g,'');assert.ok(!state.programOutput.includes('\x08'),'every backspace follows a progress mark');assert.ok(state.progressMarks>=1,'the loader shows the first progress mark');}if(symbols){const word=p=>m.read(p)|(m.read(p+1)<<8),base=word(symbols.base),last=word(symbols.end),limit=word(symbols.limit);assert.ok(last>=base&&(last-base)%8===0);assert.ok(last<=limit);state.symbolBounds={base,end:last,limit,lineEnd:word(symbols.lineEnd)};state.compilerSymbols=Array.from({length:(last-base)/8},(_,i)=>{const p=base+i*8;return{key:Array.from({length:4},(_,j)=>m.read(p+j)),address:word(p+4),auxiliary:word(p+6)};});}if(scalarCells.length){state.scalarValues={};state.scalarNumericBits={};for(const cell of scalarCells){const p=cell.address;if(cell.key[3]===4||cell.key[3]===5)continue;if(cell.key[3]){const b=m.read(p)|m.read(p+1)<<8,lo=m.read(context+20)|m.read(context+21)<<8,hi=m.read(context+10)|m.read(context+11)<<8;if(b){assert.ok(lo>=end&&b>=lo&&b+2<hi,'array block in the array space');const n=m.read(b),size=m.read(b+1);assert.ok(n>=1&&[2,3,4].includes(size),'array block header');let count=1;for(let k=0;k<n;k++)count*=m.read(b+2+2*k)|m.read(b+3+2*k)<<8;assert.ok(b+2+2*n+count*size<=hi,'array block within the array space');}continue;}if(cell.key[2]===0){assert.ok(p>=0x100&&p+4<=end);const name=String.fromCharCode(cell.key[0])+(cell.key[1]?String.fromCharCode(cell.key[1]):'');state.scalarNumericBits[name]=(m.read(p)+m.read(p+1)*256+m.read(p+2)*65536+m.read(p+3)*16777216)>>>0;continue;}if(cell.key[2]===1){assert.ok(p>=0x100&&p+2<=end);const name=String.fromCharCode(cell.key[0])+(cell.key[1]?String.fromCharCode(cell.key[1]):'')+'%';state.scalarIntegers=state.scalarIntegers||{};state.scalarIntegers[name]=((m.read(p)|m.read(p+1)<<8)<<16)>>16;continue;}assert.equal(cell.key[2],2);assert.ok(p>=0x100&&p+3<=end);const length=m.read(p),pointer=m.read(p+1)|(m.read(p+2)<<8);if(length===0)assert.equal(pointer,0,'canonical empty descriptor');else assert.ok(pointer>=0x100&&(pointer+length<=Math.min(...scalarCells.filter(c=>c.key[3]!==5).map(c=>c.address))||pointer>=dataLow&&pointer+length<=dataHigh),'literal in the image or bytes in string space');const name=String.fromCharCode(cell.key[0])+(cell.key[1]?String.fromCharCode(cell.key[1]):'')+'$';state.scalarValues[name]=Buffer.from(Array.from({length},(_,i)=>m.read(pointer+i))).toString('latin1');}}if(evaluationArena){assert.equal(state.evaluationInitializations,1,'expression arena initialized once');inspectEvaluation();}
 state.exitCode=m.read(m.sym('PRGCODE'))|(m.read(m.sym('PRGCODE')+1)<<8);state.guardIntact=Array.from(guard).every((b,i)=>m.read(stackBase+i)===b);}}
 return step();};return state;
}
// RST 1 to 5 are free to a COM file that gives them back, and RST 6 is
// the debugger's. The compiler, and a compiled program once its START
// has passed, claim RST 1 to 5 and never RST 6. Each vector byte is claimed and given back in pairs, the
// old byte back each time: a program gives them back across the BDOS
// calls whose ^C warm boots, and at its exit. A corrupt image, which
// START refuses, writes none.
function claimRst(state,who,required){const rst=state.ownWritesOutside.filter(w=>w.address>=8&&w.address<0x38);if(required||rst.length){assert.deepEqual([...new Set(rst.map(w=>w.address))].sort((x,y)=>x-y),[8,9,10,16,17,18,24,25,26,32,33,34,40,41,42],who+' claims RST 1 to RST 5');for(const ad of new Set(rst.map(w=>w.address))){const ws=rst.filter(w=>w.address===ad);assert.ok(ws.length>=2&&ws.length%2===0,'claimed and given back in pairs');ws.forEach((w,k)=>assert.equal(w.value,k%2?ws[0].old:ws[0].value,'RST vector byte '+ad+(k%2?' restored':' claimed')));}state.rstClaimed=true;}state.ownWritesOutside=state.ownWritesOutside.filter(w=>!(w.address>=8&&w.address<0x38));}
function requireMemory(state,m,compiler=false){if(compiler){claimRst(state,'the compiler',!!state.entries);state.ownWritesOutside=state.ownWritesOutside.filter(w=>!(w.address>=0x5c&&w.address<0x100));}else claimRst(state,'the program',false);assert.equal(state.entries,1);assert.deepEqual(state.residentArithmeticExecutions,[]);if(state.residentArithmeticRange)assert.ok(state.residentArithmeticChecks>0);assert.equal(state.guardIntact,true);assert.deepEqual(state.ownWritesOutside,[]);assert.deepEqual(state.outsideTPAReads,[]);assert.deepEqual(m.violations,[]);}
function requireProvenance(row){assert.equal(row.compiler.entries,1);assert.equal(row.compiler.loadedImageSha256,sha(compiler));assert.ok(row.compilerCalls.some(c=>c.function===20&&c.returnA===0));assert.ok(row.compilerCalls.some(c=>c.function===21&&c.returnA===0));assert.ok(row.compilerCalls.some(c=>c.function===23&&c.returnA!==undefined&&c.returnA!==255));assert.equal(row.fresh.entries,1);assert.equal(row.compilerAbsent,true);assert.equal(row.sourceAbsent,true);assert.equal(row.generatedSha256,row.executedSha256);}
// BZ_COLLECT=1 records each failing case and carries on, for triage only;
// a qualification run never sets it.
const collected=[];
function run(o){if(!process.env.BZ_COLLECT){const row=runCase(o);if(row&&process.env.BZ_PROGRESS&&rows.length%25===0)console.log(JSON.stringify({completed:rows.length,latest:row.id}));return row;}try{return runCase(o);}catch(e){collected.push({id:o.id,source:o.source,error:String(process.env.BZ_STACK?e.stack:e.message).split('\n').slice(0,process.env.BZ_STACK?9:3).join(' | ')});return null;}}
function runCase({id,source,name='HELLO.BAS',argument='HELLO',output='HELLO.COM',expected,extra={},failure,fault,corrupt=false,mutateLoaded=false,secondary,drive='A',profile='starter',fillDisk=false,fillDirectory=false,maxCycles=400000000,runtimeError=false,selectedRuntime,expectedContexts,controlExhaustion=false,expectedSymbols,expectedVariables,expectedNumericBits,requireExpressionClobber=false,expectedEvaluationPeak,expectedUnaryCalls,expectedBinaryCalls,expectedFloorCalls,runtimeNumericMutations=[],corpusCaseId,allowUnimplemented=false,libraryBytes=library,compileError,input,expectedNear,pokes=[],atDrive,afterCheck,mustLink=[],mustOmit=[]}){if(compileError){assert.equal(failure,undefined);failure='^'+compileError.replace(/[?']/g,'\\$&')+'\r\n$';}
 if(group==='files:attributes'&&id!=='hello'&&!id.startsWith('temp-attr-')&&!id.startsWith('library-')&&!id.startsWith('ted-'))return null;
 if(group.startsWith('numeric')&&id!=='hello'&&!id.startsWith('numeric-'))return null;
 if(!group.startsWith('numeric')&&group!=='all'&&id.startsWith('numeric-'))return null;
 if(group==='core:records'&&id!=='hello'&&!id.startsWith('output-records-'))return null;
 if(group==='core:other'&&id.startsWith('output-records-'))return null;
 if(group.startsWith('numeric-expression')&&id!=='hello'&&!id.startsWith('numeric-expr-'))return null;
 if(!group.startsWith('numeric-expression')&&group!=='all'&&id.startsWith('numeric-expr-'))return null;
 if(group==='numeric-expression:int'&&id!=='hello'&&!id.startsWith('numeric-expr-int-'))return null;
 if(group.startsWith('numeric-expression:')&&group!=='numeric-expression:int'&&id.startsWith('numeric-expr-int-'))return null;
 if(group==='numeric-expression:functions'&&id!=='hello'&&!id.startsWith('numeric-expr-func-'))return null;
 if(group.startsWith('numeric-expression:')&&group!=='numeric-expression:functions'&&id.startsWith('numeric-expr-func-'))return null;
 if(group==='numeric-expression:artifact'&&id!=='hello'&&!['numeric-expr-precedence','numeric-expr-repeat','numeric-expr-profile-small'].includes(id))return null;
 if(group==='numeric-expression:bounds'&&id!=='hello'&&!id.startsWith('numeric-expr-bound-'))return null;
 if(group==='numeric-expression:core'&&id.startsWith('numeric-expr-bound-'))return null;
 if(group==='arrays'&&id!=='hello'&&!id.startsWith('array-'))return null;
 if(group==='range'&&id!=='hello'&&!id.startsWith('range-'))return null;
 if(group==='maths'&&id!=='hello'&&!id.startsWith('math-'))return null;
 if(group==='level2'&&id!=='hello'&&!id.startsWith('l2-'))return null;
 if(group!=='level2'&&group!=='all'&&id.startsWith('l2-'))return null;
 if(group==='v2'&&id!=='hello'&&!id.startsWith('v2-'))return null;
 if(group==='basic80'&&id!=='hello'&&!id.startsWith('mb-'))return null;
 if(group!=='v2'&&group!=='all'&&id.startsWith('v2-'))return null;
 if(group==='data'&&id!=='hello'&&!id.startsWith('data-')&&!id.startsWith('input-')&&!id.startsWith('fn-'))return null;
 if(group==='numeric-review'&&id!=='hello'&&!id.startsWith('numeric-review-'))return null;
 if(group!=='numeric-review'&&group!=='all'&&id.startsWith('numeric-review-'))return null;
 if(group==='syntax'&&id!=='hello'&&!id.startsWith('syntax-'))return null;
 if(group!=='syntax'&&group!=='all'&&id.startsWith('syntax-'))return null;
 if(group==='print'&&id!=='hello'&&!id.startsWith('print-helper-')&&!id.startsWith('arena-free-')&&!['output-records-127','output-records-128','output-records-129','lowercase-cr-empty','colon-and-separator','literal-tab','print-comma-zones','string-literal-assignment','string-input-prompt','source-context-long-statement-index'].includes(id))return null;
 if(group==='artifact'&&id!=='hello')return null;
 if(group==='corpus'&&id!=='hello'&&!corpusCaseId)return null;
 if(group!=='corpus'&&group!=='all'&&corpusCaseId)return null;
 if(group==='capacity'&&id!=='hello'&&!id.startsWith('capacity-'))return null;
 if(group!=='capacity'&&group!=='all'&&id.startsWith('capacity-'))return null;
 if(group==='strings'&&!id.startsWith('string-')&&id!=='hello')return null;
 if(group!=='strings'&&group!=='all'&&group!=='print'&&id.startsWith('string-'))return null;
 if(group==='control:oom'&&id!=='hello'&&id!=='control-gosub-recursive-OOM')return null;
 if(group.startsWith('arena')&&!id.startsWith('arena-')&&id!=='hello')return null;
 if(group.startsWith('arena:')&&id!=='hello'&&id!=='arena-free-'+group.split(':')[1])return null;
 if(!group.startsWith('arena')&&group!=='all'&&group!=='print'&&id.startsWith('arena-'))return null;
 if(group.startsWith('core')&&(id.startsWith('editor-')||id.startsWith('control-')))return null;if(group==='normalization'&&!id.startsWith('editor-')&&id!=='hello')return null;
 if(group==='control'&&!id.startsWith('control-')&&id!=='hello')return null;
 if(group==='linking'&&id!=='hello'&&!id.startsWith('link-'))return null;
 const image=h.card(profile),v=h.volume(image,drive);h.volume(image).write('BAZC.COM',compiler);if(libraryBytes)h.volume(image).write('BAZC.RTL',libraryBytes);v.write(name,Buffer.from(source),{text:true});for(const [n,b]of Object.entries(extra)){const f=typeof b==='string'||b instanceof Uint8Array?{bytes:b}:b;v.write(n,typeof f.bytes==='string'?Buffer.from(f.bytes):f.bytes,{text:n.endsWith('.BAS')||n.endsWith('.BAZ'),readOnly:!!f.readOnly,system:!!f.system});}
 if(fillDisk)v.write('FULL.DAT',new Uint8Array(v.freeBytes()).fill(0xcc));if(fillDirectory){for(let i=0;v.scan().length<v.entries;i++)v.write('F'+String(i).padStart(7,'0')+'.DAT',new Uint8Array());}
 const sourceFileSha256=sha(v.read(name));const before=new Map(v.list().map(f=>[f.name,sha(v.read(f.name))]));const m=h.boot(image),calls=h.trace(m),state=observe(m,{progress:true,end:build.addresses.imageEnd,stackBase:build.addresses.stackBase,stackTop:build.addresses.stackTop,fault,loadedBytes:compiler.length,normalizationPhase:build.addresses.normalizationPhase,residentArithmetic:build.arithmeticAddresses?.core?{start:build.arithmeticAddresses.core,end:build.arithmeticAddresses.metadata,immutableEnd:build.arithmeticAddresses.end}:undefined,expressionCallbacks:build.arithmeticAddresses?[build.arithmeticAddresses.atomCallback,build.arithmeticAddresses.reduceCallback]:[],byteCallback:build.numericAddresses?.byteCallback,clobberByteBdos:id.startsWith('numeric-'),symbols:{base:build.addresses.symbolBaseWord,end:build.addresses.symbolEndWord,limit:build.addresses.symbolLimitWord,lineEnd:build.addresses.normalizationIndexEnd}});if(atDrive)m.command(atDrive+':');const start=m.cycles,stdout=m.command('BAZC '+argument,{maxCycles});requireMemory(state,m,true);const after=h.volume(image,drive),own=calls.filter(c=>c.returnAddress>=0x100&&c.returnAddress<build.addresses.imageEnd);
 if(afterCheck)afterCheck(after,state,own);const row={id,corpusCaseId,runtimeNumericMutations,source,argument,profile,sourceFileSha256,sourceFileHex:corpusCaseId?Buffer.from(v.read(name)).toString('hex'):undefined,tpaCeiling:m.read(6)|(m.read(7)<<8),compiler:state,compilerCalls:own,compilerCycles:m.cycles-start,compilerCycleAllowance:maxCycles,compilerStdout:stdout};
 if(allowUnimplemented&&state.exitCode===0xff00&&/^Not implemented\r\n/.test(state.programOutput)){assert.equal(after.find(output),undefined);row.outputAbsent=true;row.blockedUnimplemented=true;rows.push(row);return row;}
 if(failure){assert.match(state.programOutput,new RegExp(failure));assert.equal(state.exitCode,0xff00,'a failure returns FF00h, so a chained & piece is skipped');if(!before.has(output))assert.equal(after.find(output),undefined);else assert.equal(sha(after.read(output)),before.get(output));row.outputAbsent=!after.find(output);if(fault){assert.equal(state.faultInjected,true);if(fault.insideByteCallback){assert.equal(state.faultInjectedInsideByteCallback,true);assert.equal(state.faultOriginalReturnA,0);assert.equal(state.byteCallbackAbandoned,true);}if(fault.insideExpressionCallback){assert.equal(state.faultInjectedInsideExpressionCallback,true);assert.equal(state.faultOriginalReturnA,0);assert.equal(state.expressionCallbackAbandoned,true);}}if(secondary)assert.match(state.programOutput,new RegExp(secondary));row.failureExpected=true;for(const[n,digest]of before)if(n.endsWith('.$$$'))assert.equal(sha(after.read(n)),digest,'preexisting temp preserved on failure');row.retainedTemps=after.list().filter(f=>f.name.endsWith('.$$$')&&!before.has(f.name)).map(f=>f.name);if(row.retainedTemps.length)assert.match(state.programOutput,new RegExp(row.retainedTemps[0].replace(/[.$]/g,'\\$&')));rows.push(row);return row;}
 if(requireExpressionClobber){assert.ok(state.expressionCallbackAbiChecks>0);assert.ok(state.expressionCallbackBdosClobbers>0,'real BDOS clobbers inside expression code emission');}
 assert.match(state.programOutput,/COM written\r\n/);assert.ok(state.progressMarks>=2,'a compile that reads its source shows the compiler\'s marks');assert.equal(state.exitCode,0);const bytes=after.read(output),published=after.list().find(f=>f.name===output);assert.ok(!published.readOnly&&!published.system,'output inherits no attribute from a probed temporary');assert.equal(after.list().filter(f=>f.name.endsWith('.$$$')&&!before.has(f.name)).length,0);for(const [n,digest]of before)if(n.endsWith('.$$$'))assert.equal(sha(after.read(n)),digest,'preexisting temp preserved');
 const footer=Buffer.from(bytes).lastIndexOf(Buffer.from('BZ01'));assert.ok(footer>=0);const end=bytes[footer+4]|bytes[footer+5]<<8;assert.equal(end,0x100+footer+10);assert.ok(bytes.subarray(end-0x100).every(b=>b===0));if(build.templateAddresses){const L=decodeImage(bytes);row.layout={consoleDelta:L.consoleDelta,transferDelta:L.transferDelta,controlDelta:L.controlDelta,applicationEnd:L.applicationEnd,entry:L.entry};row.controlSelected=L.control;row.transferSelected=L.transfer;row.numericSelected=!!(build.numericAddresses&&m.read(build.numericAddresses.selectionWord));row.mathFlags=build.arithmeticAddresses?m.read(build.arithmeticAddresses.selectionWord):0;row.mathSelected=!!row.mathFlags;row.expressionDepth=build.arithmeticAddresses?m.read(build.arithmeticAddresses.depthWord)+m.read(build.integerAddresses.fnSlotWord):0;if(id.startsWith('numeric-')&&row.numericSelected){assert.ok(state.byteCallbackAbiChecks>0);assert.ok(state.byteCallbackBdosClobbers>0,'real BDOS callback clobber qualification');}let runtimeEnd;if(row.mathSelected){row.expressionArtifactProof=verifyGeneratedExpression(bytes,L,JSON.parse(readFileSync(new URL('../test/numeric-binding.json',import.meta.url))),JSON.parse(readFileSync(new URL('../test/arithmetic-binding.json',import.meta.url))),{display:row.numericSelected,mathFlags:row.mathFlags,depth:row.expressionDepth,arrays:!!m.read(build.integerAddresses.arraySelection),strings:!!m.read(build.integerAddresses.stringSelection),vals:!!m.read(build.integerAddresses.valSelection),datas:!!m.read(build.integerAddresses.dataSelection),inputs:m.read(build.integerAddresses.inputSelection),fns:!!m.read(build.integerAddresses.fnSelection),mfs:!!m.read(build.integerAddresses.mfSelection),rnds:!!m.read(build.integerAddresses.rndSelection),wrds:!!m.read(build.integerAddresses.wordSelection)},JSON.parse(readFileSync(new URL('../test/floor-binding.json',import.meta.url))),JSON.parse(readFileSync(new URL('../test/logic-binding.json',import.meta.url))));runtimeEnd=row.expressionArtifactProof.addresses.end;const ar=build.arithmeticAddresses,a=row.expressionArtifactProof.addresses;for(const[name,p]of [['loader',ar.outputLoaderWord],['unary',ar.outputUnaryWord],['core',ar.outputCoreWord],['binary',ar.outputBinaryWord],['division',ar.outputDivisionWord],['overflow',ar.outputOverflowWord],['work',ar.outputWorkWord],['arena',ar.outputArenaWord]])assert.equal(m.read(p)|(m.read(p+1)<<8),a[name],'bound arithmetic layout '+name);}else if(row.numericSelected){row.numericArtifactProof=verifyGeneratedNumeric(bytes,L,JSON.parse(readFileSync(new URL('../test/numeric-binding.json',import.meta.url))));runtimeEnd=row.numericArtifactProof.addresses.end;}else{runtimeEnd=L.numericBase;assert.equal(L.entry,L.control?L.addresses.controlBoot:0x103,'console enters control or the application');}row.selectedRuntimeBytes=runtimeEnd-L.applicationEnd;row.runtimeEnd=runtimeEnd;row.runtimeAddresses=L.addresses;if(selectedRuntime!==undefined)assert.equal(row.selectedRuntimeBytes,selectedRuntime);}
 const linked=row.expressionArtifactProof?.selectedGroups??[];for(const module of mustLink)assert.ok(linked.includes(module),id+' links '+module);for(const module of mustOmit)assert.ok(!linked.includes(module),id+' omits '+module);
 const compilerSymbols=state.compilerSymbols;assert.equal(state.symbolBounds.lineEnd,state.symbolBounds.limit,'symbols stop at the line table');assert.equal(state.symbolBounds.base,build.addresses.imageEnd,'symbols start at the compiler end');assert.ok(state.symbolBounds.lineEnd<=row.tpaCeiling&&(row.tpaCeiling-state.symbolBounds.lineEnd)%4===0,'whole line entries below the ceiling');if(expectedSymbols!==undefined)assert.equal(compilerSymbols.length,expectedSymbols);let cellCursor=0x100+footer-compilerSymbols.filter(s=>s.key[3]!==5).reduce((n,s)=>n+(s.key[3]===1?2:s.key[3]===4?3:[4,2,3][s.key[2]]),0);for(const [i,symbol]of [...compilerSymbols].filter(s=>s.key[3]!==5).sort((x,y)=>x.address-y.address).entries()){assert.ok([0,1,2].includes(symbol.key[2])||(symbol.key[2]===3&&symbol.key[3]===4));assert.ok([0,1,4].includes(symbol.key[3]));const width=symbol.key[3]===1?2:symbol.key[3]===4?3:[4,2,3][symbol.key[2]];assert.equal(symbol.address,cellCursor);assert.deepEqual(Array.from(bytes.subarray(symbol.address-0x100,symbol.address-0x100+width)),Array(width).fill(0));cellCursor+=width;}for(let i=1;i<compilerSymbols.length;i++)assert.ok(Buffer.compare(Buffer.from(compilerSymbols[i-1].key),Buffer.from(compilerSymbols[i].key))<0);
 if(id==='numeric-expr-precedence')writeFileSync(new URL('../build/EXPRESSION-PROOF.COM',import.meta.url),bytes);
 if(id==='numeric-literal')writeFileSync(new URL('../build/NUMERIC-PROOF.COM',import.meta.url),bytes);row.generatedSha256=sha(bytes);row.logicalImageBytes=end-0x100;row.recordBytes=bytes.length;
 h.volume(image).erase('BAZC.COM');if(h.volume(image).find('BAZC.RTL'))h.volume(image).erase('BAZC.RTL');after.erase(name);h.volume(image).erase('TAS.COM');for(const f of after.list())if(/\.(BAS|BAZ|ASM|INC)$/.test(f.name))after.erase(f.name);
 row.compilerAbsent=!h.volume(image).find('BAZC.COM');row.libraryAbsent=!h.volume(image).find('BAZC.RTL');assert.ok(row.libraryAbsent,'program runs without BAZC.RTL');row.sourceAbsent=!after.find(name);if(corrupt){const bad=Uint8Array.from(bytes);if(corrupt==='minimum'){bad[footer+6]=0;bad[footer+7]=0;}else if(corrupt==='imageEnd'){bad[footer+4]=0;bad[footer+5]=0;}else if(corrupt==='startup'){bad[footer+8]=0;bad[footer+9]=0;}else if(corrupt==='pointer'){bad[row.layout.applicationEnd-0x100]=0xff;bad[row.layout.applicationEnd-0x0ff]=0xff;}else bad[footer]^=1;after.write(output,bad);}
 const fresh=h.boot(image),ceiling=fresh.read(6)|(fresh.read(7)<<8),fstate=observe(fresh,{program:true,end,stackBase:end,stackTop:end+768,dataLow:end+768,dataHigh:ceiling,loadedBytes:bytes.length,mutateLoaded,helperAddress:row.runtimeAddresses.print,printInline:row.runtimeAddresses.printInline,printNewline:row.runtimeAddresses.printNewline,context:row.runtimeAddresses.context,setSource:row.runtimeAddresses.setSource,setStatement:row.runtimeAddresses.setStatement,controlArena:row.controlSelected||!!(build.integerAddresses&&m.read(build.integerAddresses.stringSelection)),scalarCells:compilerSymbols,numericMutations:runtimeNumericMutations,mathLayout:row.expressionArtifactProof&&!corrupt?row.expressionArtifactProof.addresses:undefined,evaluationArena:row.expressionArtifactProof&&!corrupt?{base:row.expressionArtifactProof.addresses.arena,slots:row.expressionDepth}:undefined});if(input!==undefined)fresh.enqueueInput(input);const freshStart=fresh.cycles;row.executionStdout=fresh.command((drive==='A'?'':drive+':')+output.split('.')[0]);(claimRst(fstate,'the program',false),pokes.length&&(assert.deepEqual([...new Set(fstate.ownWritesOutside.map(w=>w.address))].sort(),[...pokes].sort(),'POKE writes exactly the named addresses'),fstate.ownWritesOutside=[]),requireMemory(fstate,fresh));if(!corrupt&&!fault)assert.ok(fstate.rstClaimed,'the program claims and restores RST 1 to 5');if(corrupt)assert.ok(!fstate.rstClaimed,'a refused image leaves the vectors alone');assert.equal(fstate.exitCode,corrupt||runtimeError?1:0);assert.equal(fstate.runtimeNumericMutationsApplied.length,runtimeNumericMutations.length,'registered runtime memory fault injections applied');if(expectedEvaluationPeak!==undefined)assert.equal(fstate.evaluationPeakSlots,expectedEvaluationPeak);if(expectedUnaryCalls!==undefined)assert.equal(fstate.mathUnaryCalls,expectedUnaryCalls);if(expectedBinaryCalls!==undefined)assert.equal(fstate.mathBinaryCalls,expectedBinaryCalls);if(expectedFloorCalls!==undefined)assert.equal(fstate.mathFloorCalls,expectedFloorCalls);if(row.expressionArtifactProof&&!runtimeError&&!corrupt)assert.equal(fstate.evaluationTop,row.expressionArtifactProof.addresses.arena,'empty arena at normal termination');assert.equal(fstate.programOutput,corrupt?'':expected);if(expectedNumericBits)assert.deepEqual(fstate.scalarNumericBits,expectedNumericBits);if(expectedNear)for(const[name,[ref,ulps]]of Object.entries(expectedNear)){const bits=fstate.scalarNumericBits[name];assert.ok(bits!==undefined,'variable '+name);const b=Buffer.alloc(4);b.writeUInt32LE(bits);const got=b.readFloatLE(0),r=Math.fround(ref),e=r===0?-149:Math.floor(Math.log2(Math.abs(r))),ulp=r===0?2**-149:2**(Math.max(e,-126)-23),err=Math.abs(got-ref)/ulp;row.ulpErrors=row.ulpErrors||{};row.ulpErrors[name]=err;assert.ok(err<=ulps,`${name}=${got} against ${ref}: ${err.toFixed(2)} ULP, allowed ${ulps}`);}if(expectedVariables)assert.deepEqual(fstate.scalarValues,expectedVariables);if(controlExhaustion){row.controlCapacity=Math.floor((Math.min(end+768+1024,ceiling)-(end+768))/7);assert.equal(fstate.controlPeakEnd,end+768+row.controlCapacity*7);assert.equal(fresh.read(row.runtimeAddresses.controlNext)|(fresh.read(row.runtimeAddresses.controlNext+1)<<8),fstate.controlPeakEnd);assert.equal(fresh.read(row.runtimeAddresses.context+6)|(fresh.read(row.runtimeAddresses.context+7)<<8),row.controlCapacity?end+768+(row.controlCapacity-1)*7:0);row.controlExhaustionChecked=true;}if(expectedContexts&&!corrupt)assert.deepEqual(fstate.sourceContexts,expectedContexts);if(id==='hello'||id.startsWith('print-helper-'))assert.ok(fstate.printHelperChecks>=2,'native print helper ABI and continuation observed');row.runtimeError=runtimeError;row.fresh=fstate;row.executionCycles=fresh.cycles-freshStart;row.executedSha256=fstate.loadedImageSha256;if(mutateLoaded){assert.throws(()=>requireProvenance(row));row.loadedSubstitutionRejected=true;}else if(!corrupt)requireProvenance(row);if(id==='hello'&&helloPath)writeFileSync(helloPath,bytes);if(id==='numeric-expr-int-floor-negative')writeFileSync(new URL('../build/INT-PROOF.COM',import.meta.url),bytes);rows.push(row);return row;
}
const first=run({id:'hello',source:'10 PRINT "HELLO FROM BAZC"\n20 END\n',expected:'HELLO FROM BAZC\r\n',expectedContexts:[{line:10,statement:0},{line:20,statement:0}]});
run({id:'context-many-statements',source:'10 '+Array(126).fill('?').join(':')+'\n20 END\n',expected:'\r\n'.repeat(126),expectedContexts:[...Array.from({length:126},(_,statement)=>({line:10,statement})),{line:20,statement:0}]});
const repeat=run({id:'hello-repeat',source:first.source,expected:'HELLO FROM BAZC\r\n'});if(repeat)assert.equal(first.generatedSha256,repeat.generatedSha256);
run({id:'different-input',name:'SECOND.BAS',argument:'SECOND',output:'SECOND.COM',source:'7 PRINT "CHANGED INPUT"\n9 END\n',expected:'CHANGED INPUT\r\n'});
run({id:'colon-and-separator',source:'10 PRINT "A";"B":PRINT "C"\n20 END:PRINT "BAD"\n',expected:'AB\r\nC\r\n'});
run({id:'print-helper-inline-continuations',source:'10 PRINT "";"CALL JP RET";"":PRINT:PRINT "AFTER":END\n',expected:'CALL JP RET\r\n\r\nAFTER\r\n'});
run({id:'print-helper-wrap-boundary',source:'10 PRINT "'+'X'.repeat(79)+'";"YZ":PRINT "'+'Q'.repeat(80)+'";:PRINT "!"\n',expected:'X'.repeat(79)+'Y\r\nZ\r\n'+'Q'.repeat(80)+'\r\n!\r\n'});
run({id:'lowercase-cr-empty',source:'1 print "mixed";\r2 print "Case":print ""\r',expected:'mixedCase\r\n\r\n'});
run({id:'lookup-BAS-only',name:'HELLO.BAZ',argument:'HELLO',source:'10 PRINT "WRONG"\n',failure:'File I/O failed'});
run({id:'explicit-type',name:'HELLO.TXT',argument:'HELLO.TXT',source:'10 PRINT "EXPLICIT"\n',extra:{'HELLO.BAS':'10 PRINT "WRONG"\n'},expected:'EXPLICIT\r\n'});
run({id:'existing-temp-preserved',source:'10 PRINT \"TEMP SAFE\"\n',extra:{'BZ000000.$$$':Buffer.from('UNRELATED')},expected:'TEMP SAFE\r\n'});
// BAZC.RTL failures (RV01-04): each ends compilation with its diagnostic and
// leaves no output. The read fault comes during pass2 module copying, after
// the temporary is claimed, so cleanup and the retained-temporary report run.
{const rec=(after)=>{const f=after.find('TED.ERR');assert.ok(f,'TED.ERR written');const b=Buffer.from(after.read('TED.ERR'));assert.equal(b.length,128,'one record');const n=b.indexOf(0x1a);assert.ok(n>0&&b.subarray(n).every(x=>x===0x1a),'padded with ^Z');return b.subarray(0,n).toString('latin1');};
 const ses={'TED.SES':Buffer.from('SESSION')};
 run({id:'ted-error-place',source:'10 PRINT "A"\n\n20 GOTO 99\n',extra:{...ses},failure:"UNDEF'D STATEMENT ERROR IN 20",afterCheck:a=>((v,w)=>assert.equal(v,w,JSON.stringify(v)))(rec(a),"HELLO.BAS:3:1: ?UNDEF'D STATEMENT ERROR IN 20\r\n")});
 run({id:'ted-error-syntax',source:'10 PRINT "A"\n20 PRINT (\n',extra:{...ses,'TED.ERR':Buffer.from('build did not finish')},failure:'SYNTAX',afterCheck:a=>((v,w)=>assert.equal(v,w,JSON.stringify(v)))(rec(a),'HELLO.BAS:2:1: ?SYNTAX ERROR IN 20\r\n')});
 run({id:'ted-error-typed-name',argument:'HELLO.BAS',source:'10 PRINT (\n',extra:{...ses},failure:'SYNTAX',afterCheck:a=>((v,w)=>assert.equal(v,w,JSON.stringify(v)))(rec(a),'HELLO.BAS:1:1: ?SYNTAX ERROR IN 10\r\n')});
 run({id:'ted-error-no-place',source:first.source,libraryBytes:null,extra:{...ses},failure:'BAZC.RTL not found',afterCheck:a=>assert.match(rec(a),/^Runtime library BAZC\.RTL not found\r\n$/)});
 run({id:'ted-good-deletes',source:first.source,extra:{...ses,'TED.ERR':Buffer.from('build did not finish')},expected:'HELLO FROM BAZC\r\n',afterCheck:a=>assert.equal(a.find('TED.ERR'),undefined,'a good compile deletes TED.ERR')});
 run({id:'ted-no-session-good',source:first.source,extra:{'TED.ERR':Buffer.from('STALE')},expected:'HELLO FROM BAZC\r\n',afterCheck:a=>{const v=Buffer.from(a.read('TED.ERR')).toString('latin1');assert.ok(/^STALE[\x00\x1a]*$/.test(v),JSON.stringify(v));}});
 run({id:'ted-no-session-error',source:'10 PRINT (\n',extra:{'TED.ERR':Buffer.from('STALE')},failure:'SYNTAX',afterCheck:a=>{const v=Buffer.from(a.read('TED.ERR')).toString('latin1');assert.ok(/^STALE[\x00\x1a]*$/.test(v),JSON.stringify(v));}});
 run({id:'ted-read-only-kept',source:'10 PRINT (\n',extra:{...ses,'TED.ERR':{bytes:Buffer.from('STALE'),readOnly:true}},failure:'SYNTAX',afterCheck:a=>{const v=Buffer.from(a.read('TED.ERR')).toString('latin1');assert.ok(/^STALE[\x00\x1a]*$/.test(v),JSON.stringify(v));}});
 run({id:'ted-replace-after-error',source:first.source,extra:{...ses,'HELLO.COM':Buffer.from('OLD')},expected:'HELLO FROM BAZC\r\n',afterCheck:a=>assert.equal(a.find('TED.ERR'),undefined)});
 run({id:'ted-error-cr-only',source:'10 PRINT "A"\r\r20 PRINT (\r',extra:{...ses},failure:'SYNTAX',afterCheck:a=>((v,w)=>assert.equal(v,w,JSON.stringify(v)))(rec(a),'HELLO.BAS:3:1: ?SYNTAX ERROR IN 20\r\n')});
 run({id:'ted-error-crlf',source:'10 PRINT "A"\r\n\r\n20 PRINT (\r\n',extra:{...ses},failure:'SYNTAX',afterCheck:a=>((v,w)=>assert.equal(v,w,JSON.stringify(v)))(rec(a),'HELLO.BAS:3:1: ?SYNTAX ERROR IN 20\r\n')});
 run({id:'ted-error-mode',source:first.source,expected:'HELLO FROM BAZC\r\n',afterCheck:(a,st,own)=>{const first=own.find(r=>r.function!==6);assert.equal(own.findIndex(r=>r.function!==6),own.findIndex(r=>r.function===45),'error mode is the first BDOS call but progress marks');assert.equal(first.function,45,'error mode comes before any disk call');assert.equal(first.de&255,0xfe,'mode FEh: errors return');}});
 const noBackup=a=>assert.equal(a.list().filter(f=>f.name.endsWith('.$$B')).length,0,'no backup left');
 run({id:'ted-replace-no-backup',source:first.source,extra:{'HELLO.COM':Buffer.from('OLD')},expected:'HELLO FROM BAZC\r\n',afterCheck:noBackup});
 run({id:'ted-rename-fails-keeps-old',source:first.source,extra:{'HELLO.COM':Buffer.from('KEEP ME')},fault:{function:23,skip:1,invalidateRenameSource:true},failure:'File I/O failed',afterCheck:noBackup});
 run({id:'ted-backup-fails-keeps-old',source:first.source,extra:{'HELLO.COM':Buffer.from('KEEP ME')},fault:{function:23,invalidateRenameSource:true},failure:'File I/O failed',afterCheck:noBackup});
 run({id:'ted-backup-name-taken',source:first.source,extra:{'HELLO.COM':Buffer.from('KEEP ME'),'BZ000000.$$B':Buffer.from('AN OLD COM')},expected:'HELLO FROM BAZC\r\n',afterCheck:a=>{assert.equal(Buffer.from(a.read('BZ000000.$$B')).toString('latin1').replace(/[\x00\x1a]+$/,''),'AN OLD COM');assert.deepEqual(a.list().filter(f=>/\.\$\$[$B]$/.test(f.name)).map(f=>f.name),['BZ000000.$$B'],'only the old backup is left');}});
 run({id:'ted-library-load-drive',drive:'B',atDrive:'B',argument:'HELLO',source:'10 PRINT "FROM B"\n',expected:'FROM B\r\n'});
}run({id:'library-missing',source:first.source,libraryBytes:null,failure:'BAZC.RTL not found'});
{const foreign=Buffer.from(library);foreign[5]^=1;run({id:'library-foreign',source:first.source,libraryBytes:foreign,failure:'BAZC.RTL does\\s+not match'});}
run({id:'library-read-fault',source:first.source,fault:{function:33,skip:1,returnA:1},failure:'File I/O failed'});
run({id:'temp-attr-read-only',source:'10 PRINT \"RO SKIPPED\"\n',extra:{'BZ000000.$$$':{bytes:Buffer.from('UNRELATED'),readOnly:true}},expected:'RO SKIPPED\r\n'});
run({id:'temp-attr-system',source:'10 PRINT \"SYS SKIPPED\"\n',extra:{'BZ000000.$$$':{bytes:Buffer.from('UNRELATED'),system:true}},expected:'SYS SKIPPED\r\n'});
run({id:'work-drive',drive:'B',argument:'B:HELLO',source:'10 PRINT \"WORK DISK\"\n',expected:'WORK DISK\r\n'});
for(const records of [127,128,129]){const n=Math.ceil(((records-1)*128+1-((build.templates?.console??build.allocation.runtimeTemplate)+13))/7);const source=Array.from({length:n},(_,i)=>`${i+1} PRINT \"A\"\n`).join('');const row=run({id:'output-records-'+records,source,expected:'A\r\n'.repeat(n)});if(row)assert.equal(row.recordBytes,records*128);}
const small=run({id:'four-g8m-TPA',profile:'four-g8m',source:'10 PRINT \"SMALL TPA\"\n',expected:'SMALL TPA\r\n'});if(small)assert.equal(small.tpaCeiling,0xb6e4);
run({id:'existing-output',source:'10 PRINT "A"\n',extra:{'HELLO.COM':Buffer.from('REPLACE ME')},expected:'A\r\n'});run({id:'existing-output-read-only',source:'10 PRINT "A"\n',extra:{'HELLO.COM':{bytes:Buffer.from('PROTECT ME'),readOnly:true}},failure:'Output is read-only'});run({id:'existing-output-failed-compile',source:'10 PRINT (\n',extra:{'HELLO.COM':Buffer.from('KEEP ME')},failure:'SYNTAX'});
run({id:'actual-disk-full',source:first.source,fillDisk:true,failure:'File I/O failed'});
run({id:'actual-directory-full',source:first.source,fillDirectory:true,failure:'File I/O failed'});
run({id:'source-read-mutation',source:first.source,fault:{function:20,skip:1,mutateSourceRead:true},failure:'Source changed'});
for(const code of [0,1,127,255])run({id:'invalid-source-byte-'+code,source:'10 PRINT \"A'+String.fromCharCode(code)+'B\"\n',failure:'Invalid source byte'});
run({id:'literal-tab',source:'10 PRINT \"A\tB\"\n',expected:'A\tB\r\n'});
run({id:'unsupported-slice',source:'10 PRINT USR(0)\n',failure:'Not implemented'});
run({id:'math-sin-print',source:'10 PRINT SIN(1)\n',expected:' .841471 \r\n'});
// 1.5 keeps these on the slot path and its arithmetic: a whole-number
// item would go to the integer printer.
const expressionFirst=run({id:'numeric-expr-precedence',source:'10 PRINT 1.5+2*3\n',expected:' 7.5 \r\n'});
// BZ5: relations give -1 or 0; AND, OR and NOT work on signed 16-bit
// values, and both operands are evaluated before either is converted.
// BZ5 integer variables: two-byte cells; assignment floors and raises
// ILLEGAL QUANTITY outside -32768..32767; reads convert to f32.
run({id:'numeric-expr-int-var-floor',source:'10 A%=-1.2:B%=2.9:PRINT A%;B%\n',expected:'-2  2 \r\n'});
run({id:'numeric-expr-int-var-arith',source:'10 A%=7:B%=A%*3+1:PRINT B%;B%/4\n',expected:' 22  5.5 \r\n'});
run({id:'numeric-expr-int-var-limits',source:'10 A%=32767:B%=-32768:PRINT A%;B%\n',expected:' 32767 -32768 \r\n'});
run({id:'numeric-expr-int-var-range',source:'10 A%=32768\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'numeric-expr-int-var-copy',source:'10 A%=5:B=A%:C%=B+0.5:PRINT B;C%\n',expected:' 5  5 \r\n'});
run({id:'numeric-expr-int-var-distinct',source:'10 A=1.5:A%=3:PRINT A;A%\n',expected:' 1.5  3 \r\n'});
run({id:'numeric-expr-int-var-type',source:'10 A%="X"\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'numeric-expr-int-var-loop',source:'10 I%=0\n20 I%=I%+1:IF I%<3 THEN 20\n30 PRINT I%\n',expected:' 3 \r\n'});
run({id:'numeric-expr-logic-relations',source:'10 PRINT 1<2;2<1;1=1;1<>1;2>=2;1<=0\n',expected:'-1  0 -1  0 -1  0 \r\n'});
run({id:'numeric-expr-logic-operators',source:'10 PRINT 5 AND 3;1 OR 2;NOT 0;NOT -1\n',expected:' 1  3 -1  0 \r\n'});
run({id:'numeric-expr-logic-precedence',source:'10 PRINT 1+1=2 AND 3>2;NOT 1=2\n',expected:'-1 -1 \r\n'});
run({id:'numeric-expr-logic-reversed',source:'10 PRINT 2=>2;2=<1;1><1\n',expected:'-1  0  0 \r\n'});
run({id:'numeric-expr-logic-assign',source:'10 A=3:B=A>2:C=B AND 7:PRINT B;C\n',expected:'-1  7 \r\n'});
run({id:'numeric-expr-logic-not-assign',source:'10 A=NOT 0:B=NOT A:PRINT A;B\n',expected:'-1  0 \r\n'});
run({id:'numeric-expr-logic-range',source:'10 PRINT 40000 AND 1\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'numeric-expr-logic-eager',source:'10 PRINT 0 AND 1/0\n',expected:'?DIVISION BY ZERO ERROR IN 10\r\n',runtimeError:true});
run({id:'numeric-expr-logic-repeat',source:'10 PRINT 1<<2\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'numeric-expr-parentheses',source:'10 PRINT (1+2)*3\n',expected:' 9 \r\n'});
run({id:'numeric-expr-sub-left',source:'10 PRINT 10-3-2\n',expected:' 5 \r\n'});
run({id:'numeric-expr-div-left',source:'10 PRINT 8/4/2\n',expected:' 1 \r\n'});
run({id:'numeric-expr-two-targets',source:'10 A=1+2:B=4+5:PRINT A;B\n',expected:' 3  9 \r\n',expectedNumericBits:{A:0x40400000,B:0x41100000}});
run({id:'numeric-expr-self-update',source:'10 A=2:A=A*(A+1):PRINT A\n',expected:' 6 \r\n',expectedNumericBits:{A:0x40c00000}});
run({id:'numeric-expr-default-scalar',source:'10 PRINT (A+B)*2\n',expected:' 0 \r\n',expectedNumericBits:{A:0,B:0}});
run({id:'numeric-expr-plus-variable',source:'10 A=2:PRINT +A\n',expected:' 2 \r\n',expectedNumericBits:{A:0x40000000}});
run({id:'numeric-expr-neg-variable',source:'10 A=2:PRINT -A\n',expected:'-2 \r\n',expectedNumericBits:{A:0x40000000}});
run({id:'numeric-expr-sign-chains',source:'10 A=2:PRINT --A;---A;-(A+1)\n',expected:' 2 -2 -3 \r\n',expectedNumericBits:{A:0x40000000}});
run({id:'numeric-expr-negative-zero',source:'10 PRINT -(0+0)\n',expected:' 0 \r\n'});
run({id:'numeric-expr-group-adjacent',source:'10 PRINT (1)(2);3(4)\n',expected:' 1  2  3  4 \r\n'});
run({id:'numeric-expr-decimal',source:'10 PRINT .1+.2\n',expected:' .3 \r\n'});
run({id:'numeric-expr-round-each',source:'10 PRINT (16777216+1)-16777216\n',expected:' 0 \r\n'});
run({id:'numeric-expr-normal-carry',source:'10 A=1.1754943508222875E-38:A=A*.9999999403953552:PRINT A\n',expected:' 1.175494E-38 \r\n',expectedNumericBits:{A:0x800000}});
run({id:'numeric-expr-underflow',source:'10 A=1.1754943508222875E-38:A=A*.9999998807907104:PRINT A\n',expected:' 0 \r\n',expectedNumericBits:{A:0}});
run({id:'numeric-expr-store-no-display',source:'10 A=1+2:PRINT"OK"\n',expected:'OK\r\n',expectedNumericBits:{A:0x40400000}});
run({id:'numeric-expr-gosub',source:'10 A=1+2:GOSUB100:PRINT A:END\n100 A=A*3:RETURN\n',expected:' 9 \r\n',expectedNumericBits:{A:0x41100000}});
run({id:'numeric-expr-string-target',source:'10 A$=1+2\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
// C64 BASIC reports DIVISION BY ZERO here; the static type mismatch is
// found first at compile time under BZ-22 (an approved difference).
run({id:'numeric-expr-type-before-div',source:'10 A$=1/0\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'numeric-expr-overflow-before-type',source:'10 A$=(1E999)\n',compileError:'?OVERFLOW ERROR IN 10'});
run({id:'numeric-expr-division-prefix',source:'10 PRINT"A";1/0+1\n',expected:'A\r\n?DIVISION BY ZERO ERROR IN 10\r\n',runtimeError:true});
// C64 BASIC evaluates 1/0 before reaching the bad tail; the syntax error
// is found first at compile time under BZ-22 (an approved difference).
run({id:'numeric-expr-syntax-before-div',source:'10 PRINT 1/0+\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'numeric-expr-syntax-relation-after-div',source:'10 PRINT 1/0<<2\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'numeric-expr-literal-overflow-prefix',source:'10 PRINT (1E999+(\n',compileError:'?OVERFLOW ERROR IN 10'});
run({id:'numeric-expr-binary-overflow',source:'10 A=9:A=3E38+3E38\n',expected:'?OVERFLOW ERROR IN 10\r\n',runtimeError:true,expectedNumericBits:{A:0x41100000}});
run({id:'numeric-expr-syntax',source:'10 PRINT (1+)\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'numeric-expr-empty-parenthesis',source:'10 PRINT ()\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'numeric-expr-unreachable',source:'10 GOTO30\n20 PRINT (1/0+\n30 PRINT"OK"\n',compileError:'?SYNTAX ERROR IN 20'});
run({id:'numeric-expr-invalid-load',source:'10 A=1:B=9\n20 PRINT"X";(A+B)\n',runtimeNumericMutations:[{line:20,name:'A',bits:0x7f800000}],expected:'X\r\n?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true,expectedNumericBits:{A:0x7f800000,B:0x41100000}});
run({id:'numeric-expr-subnormal-load',source:'10 A=1:B=9\n20 PRINT(A+B)\n',runtimeNumericMutations:[{line:20,name:'A',bits:1}],expected:' 9 \r\n',expectedNumericBits:{A:1,B:0x41100000}});
run({id:'numeric-expr-negative-zero-load',source:'10 A=1:B=9\n20 PRINT(A+B)\n',runtimeNumericMutations:[{line:20,name:'A',bits:0x80000000}],expected:' 9 \r\n',expectedNumericBits:{A:0x80000000,B:0x41100000}});
const expressionLong='10 A='+Array.from({length:40},(_,i)=>i+1).join('+')+'\n20 PRINT A\n';
run({id:'numeric-expr-writer-clobber',source:expressionLong,expected:' 820 \r\n',expectedNumericBits:{A:0x444d0000},requireExpressionClobber:true});
run({id:'numeric-expr-writer-failure',source:expressionLong,extra:{'BZ000000.$$$':Buffer.from('UNRELATED')},fault:{function:21,returnA:1,insideExpressionCallback:true},failure:'File I/O failed'});
// POS keeps the item on the slot path, which the pipeline's PRINT would
// otherwise take, and 121 brackets keep the line to 255 bytes.
run({id:'numeric-expr-bound-parentheses',source:'0?'+ '('.repeat(121)+'POS(0)+1.5'+')'.repeat(121)+'\n',expected:' 1.5 \r\n',expectedEvaluationPeak:2});
run({id:'numeric-expr-bound-prefixes',source:'0?'+ '-'.repeat(252)+'A'+'\n',expected:' 0 \r\n',expectedNumericBits:{A:0},expectedEvaluationPeak:1,expectedUnaryCalls:252,requireExpressionClobber:true});
run({id:'numeric-expr-bound-values',source:'0?'+ '1+('.repeat(63)+'1'+')'.repeat(63)+'\n',expected:' 64 \r\n',expectedEvaluationPeak:64,expectedBinaryCalls:0,requireExpressionClobber:true});
// Whole numbers add as words above. The same depth in f32, from a
// variable, so the line stays within 255 bytes:
run({id:'numeric-expr-bound-values-f32',source:'0A=.5\n1?'+ 'A+('.repeat(63)+'A'+')'.repeat(63)+'\n',expected:' 32 \r\n',expectedEvaluationPeak:64,expectedBinaryCalls:63,requireExpressionClobber:true});
run({id:'numeric-expr-bound-left-chain',source:'0?'+ 'A+'.repeat(126)+'A'+'\n',expected:' 0 \r\n',expectedNumericBits:{A:0},expectedEvaluationPeak:2,expectedBinaryCalls:126,requireExpressionClobber:true});
run({"id":"numeric-expr-func-sgn-zero","source":"10 PRINT SGN(0)\n","expected":" 0 \r\n"});
run({"id":"numeric-expr-func-sgn-negative","source":"10 PRINT SGN(-.1)\n","expected":"-1 \r\n"});
run({"id":"numeric-expr-func-sgn-positive","source":"10 PRINT SGN(1E30)\n","expected":" 1 \r\n"});
run({"id":"numeric-expr-func-sgn-negzero","source":"10 PRINT SGN(-0)\n","expected":" 0 \r\n"});
run({"id":"numeric-expr-func-abs-negative","source":"10 PRINT ABS(-1.25)\n","expected":" 1.25 \r\n"});
run({"id":"numeric-expr-func-abs-sgn","source":"10 PRINT ABS(SGN(-2))\n","expected":" 1 \r\n"});
run({"id":"numeric-expr-func-sgn-abs","source":"10 PRINT SGN(ABS(-2))\n","expected":" 1 \r\n"});
run({"id":"numeric-expr-func-arithmetic","source":"10 PRINT -ABS(-3)+1\n","expected":"-2 \r\n"});
run({"id":"numeric-expr-func-adjacent","source":"10 PRINT ABS(-1)SGN(-2)\n","expected":" 1 -1 \r\n"});
run({"id":"numeric-expr-func-assignment","source":"10 A=ABS(-3):B=SGN(A-4):PRINT A;B\n","expected":" 3 -1 \r\n"});
run({"id":"numeric-expr-func-division","source":"10 PRINT ABS(1/0)\n","expected":"?DIVISION BY ZERO ERROR IN 10\r\n","runtimeError":true});
run({"id":"numeric-expr-func-empty","source":"10 PRINT\"X\";ABS()\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-func-missing-open","source":"10 PRINT SGN A\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-func-missing-close","source":"10 PRINT SGN(1\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-func-fault-before-syntax","source":"10 PRINT ABS(1/0+)\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-func-target-error-order","source":"10 A$=ABS(1/0)\n",compileError:'?TYPE MISMATCH ERROR IN 10'});
run({"id":"numeric-expr-func-double-group","source":"10 PRINT ABS((1)+2)\n","expected":" 3 \r\n"});
run({"id":"numeric-expr-func-literal-adjacent","source":"10 PRINT 1ABS(-2)\n","expected":" 1  2 \r\n"});
run({"id":"numeric-expr-func-scalar-adjacent","source":"10 A=3:PRINT A ABS(-2)\n","expected":" 3  2 \r\n"});
run({"id":"numeric-expr-func-group-adjacent","source":"10 PRINT ABS(1)(2)\n","expected":" 1  2 \r\n"});
run({"id":"numeric-expr-func-extra-close","source":"10 PRINT ABS(1))\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-func-comma","source":"10 PRINT ABS(1,2)\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-func-missing-close-div","source":"10 PRINT ABS(1/0\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-func-missing-close-overflow","source":"10 PRINT ABS(1E999\n",compileError:'?OVERFLOW ERROR IN 10'});
run({"id":"numeric-expr-func-unreachable","source":"10 GOTO30\n20 PRINT ABS(\n30 PRINT\"OK\"\n",compileError:'?SYNTAX ERROR IN 20'});
run({id:'numeric-expr-func-invalid-scalar',source:'10 A=1\n20 PRINT ABS(A)\n',runtimeNumericMutations:[{line:20,name:'A',bits:0x7f800000}],expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true,expectedNumericBits:{A:0x7f800000}});
run({id:'numeric-expr-func-subnormal-scalar',source:'10 A=1\n20 PRINT SGN(A)\n',runtimeNumericMutations:[{line:20,name:'A',bits:1}],expected:' 0 \r\n',expectedNumericBits:{A:1}});
run({id:'numeric-expr-func-negzero-scalar',source:'10 A=1\n20 PRINT ABS(A)\n',runtimeNumericMutations:[{line:20,name:'A',bits:0x80000000}],expected:' 0 \r\n',expectedNumericBits:{A:0x80000000}});
run({id:'numeric-expr-func-assignment-no-display',source:'10 A=ABS(-3):B=SGN(A):PRINT"OK"\n',expected:'OK\r\n',expectedNumericBits:{A:0x40400000,B:0x3f800000}});
// POS keeps each statement on the slot path, whose callbacks these test:
// f32 assignments without a string function take no slots.
const functionLong='10 A=0\n'+Array.from({length:35},(_,i)=>(20+i*10)+' A=A+ABS(-POS(0)-1)\n').join('')+'400 PRINT A\n';
run({id:'numeric-expr-func-writer-clobber',source:functionLong,expected:' 35 \r\n',expectedNumericBits:{A:0x420c0000},requireExpressionClobber:true});
run({id:'numeric-expr-func-writer-failure',source:functionLong,extra:{'BZ000000.$$$':Buffer.from('UNRELATED')},fault:{function:21,returnA:1,insideExpressionCallback:true},failure:'File I/O failed'});
run({id:'numeric-expr-func-deep',source:'0?'+ 'ABS('.repeat(50)+'1'+')'.repeat(50)+'\n',expected:' 1 \r\n',expectedEvaluationPeak:1,expectedUnaryCalls:50,requireExpressionClobber:true});
run({id:'numeric-expr-func-string-target',source:'10 A$=SGN(1)\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({"id":"numeric-expr-int-floor-negative","source":"10 PRINT INT(-1.2)\n","expected":"-2 \r\n"});
run({"id":"numeric-expr-int-floor-positive","source":"10 PRINT INT(1.9)\n","expected":" 1 \r\n"});
run({"id":"numeric-expr-int-zero","source":"10 PRINT INT(0)\n","expected":" 0 \r\n"});
run({"id":"numeric-expr-int-negzero","source":"10 PRINT INT(-0)\n","expected":" 0 \r\n"});
run({"id":"numeric-expr-int-large-positive","source":"10 PRINT INT(32768)\n","expected":" 32768 \r\n"});
run({"id":"numeric-expr-int-large-negative","source":"10 PRINT INT(-32768.5)\n","expected":"-32769 \r\n"});
run({"id":"numeric-expr-int-small-negative","source":"10 PRINT INT(-.000001)\n","expected":"-1 \r\n"});
run({"id":"numeric-expr-int-small-positive","source":"10 PRINT INT(.000001)\n","expected":" 0 \r\n"});
run({"id":"numeric-expr-int-nested","source":"10 PRINT INT(ABS(-1.9))\n","expected":" 1 \r\n"});
run({"id":"numeric-expr-int-nested-reverse","source":"10 PRINT ABS(INT(-1.9))\n","expected":" 2 \r\n"});
run({"id":"numeric-expr-int-double","source":"10 PRINT INT(INT(-1.2))\n","expected":"-2 \r\n"});
run({"id":"numeric-expr-int-assignment","source":"10 A=INT(-1.2):B=INT(A+.5):PRINT A;B\n","expected":"-2 -2 \r\n"});
run({"id":"numeric-expr-int-adjacent","source":"10 PRINT INT(1.5)ABS(-2)INT(-.1)\n","expected":" 1  2 -1 \r\n"});
run({"id":"numeric-expr-int-division-before-close","source":"10 PRINT INT(1/0\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-int-overflow-before-close","source":"10 PRINT INT(1E999\n",compileError:'?OVERFLOW ERROR IN 10'});
run({"id":"numeric-expr-int-missing-open","source":"10 PRINT INT 1\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-int-missing-close","source":"10 PRINT INT(1\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-int-empty","source":"10 PRINT INT()\n",compileError:'?SYNTAX ERROR IN 10'});
run({"id":"numeric-expr-int-type-target","source":"10 A$=INT(1.2)\n",compileError:'?TYPE MISMATCH ERROR IN 10'});
run({"id":"numeric-expr-int-unreachable","source":"10 GOTO30\n20 PRINT INT(\n30 PRINT\"OK\"\n",compileError:'?SYNTAX ERROR IN 20'});
run({id:'numeric-expr-int-normal-min-negative',source:'10 PRINT INT(-1.1754943508222875E-38)\n',expected:'-1 \r\n'});
run({id:'numeric-expr-int-max-positive',source:'10 PRINT INT(3.4028234663852886E38)\n',expected:' 3.402823E+38 \r\n'});
run({id:'numeric-expr-int-max-negative',source:'10 PRINT INT(-3.4028234663852886E38)\n',expected:'-3.402823E+38 \r\n'});
run({id:'numeric-expr-int-invalid-scalar',source:'10 A=1\n20 PRINT INT(A)\n',runtimeNumericMutations:[{line:20,name:'A',bits:0x7f800000}],expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true,expectedNumericBits:{A:0x7f800000}});
run({id:'numeric-expr-int-subnormal-scalar',source:'10 A=1\n20 PRINT INT(A)\n',runtimeNumericMutations:[{line:20,name:'A',bits:0x80000001}],expected:' 0 \r\n',expectedNumericBits:{A:0x80000001}});
run({id:'numeric-expr-int-negative-zero-scalar',source:'10 A=1\n20 PRINT INT(A)\n',runtimeNumericMutations:[{line:20,name:'A',bits:0x80000000}],expected:' 0 \r\n',expectedNumericBits:{A:0x80000000}});
run({id:'numeric-expr-int-no-display',source:'10 A=INT(1.9):PRINT"OK"\n',expected:'OK\r\n',expectedNumericBits:{A:0x3f800000}});
// POS keeps each statement on the slot path.
const integerLong='10 A=0\n'+Array.from({length:35},(_,i)=>(20+i*10)+' A=A+INT((-POS(0)-1)/10)\n').join('')+'400 PRINT A\n';
run({id:'numeric-expr-int-writer-clobber',source:integerLong,expected:'-35 \r\n',expectedNumericBits:{A:0xc20c0000},requireExpressionClobber:true});
run({id:'numeric-expr-int-writer-failure',source:integerLong,extra:{'BZ000000.$$$':Buffer.from('UNRELATED')},fault:{function:21,returnA:1,insideExpressionCallback:true},failure:'File I/O failed'});
run({id:'numeric-expr-int-deep',source:'0?'+ 'INT('.repeat(50)+'1'+')'.repeat(50)+'\n',expected:' 1 \r\n',expectedEvaluationPeak:1,expectedFloorCalls:50,requireExpressionClobber:true});
run({id:'numeric-expr-int-gosub',source:'10 A=INT(-1.2):GOSUB100:PRINT A:END\n100 A=INT(A+.9):RETURN\n',expected:'-2 \r\n',expectedNumericBits:{A:0xc0000000}});
run({id:'numeric-expr-int-gosub-error',source:'10 GOSUB100:END\n100 PRINT INT(1/0)\n',expected:'?DIVISION BY ZERO ERROR IN 100\r\n',runtimeError:true});
run({id:'numeric-expr-int-unreached-valid',source:'10 GOTO30\n20 PRINT INT(1)\n30 PRINT"OK"\n',expected:'OK\r\n',expectedFloorCalls:0});
const expressionRepeat=run({id:'numeric-expr-repeat',source:'10 PRINT 1.5+2*3\n',expected:' 7.5 \r\n'});
if(expressionFirst&&expressionRepeat)assert.equal(expressionFirst.generatedSha256,expressionRepeat.generatedSha256,'native expression output reproducible');
const expressionSmall=run({id:'numeric-expr-profile-small',profile:'four-g8m',source:'10 PRINT 1.5+2*3\n',expected:' 7.5 \r\n'});if(expressionFirst&&expressionSmall)assert.equal(expressionFirst.generatedSha256,expressionSmall.generatedSha256,'expression output independent of card geometry/TPA');
run({id:'numeric-legacy123',source:'10 PRINT 123\n',expected:' 123 \r\n'});
run({id:'line-order-descending-refused',source:'20 PRINT "B"\n10 PRINT "A"\n',failure:'Line numbers must ascend'});
run({id:'source-line-255',source:'10 PRINT \"'+'X'.repeat(244)+'\"\n',expected:('X'.repeat(80)+'\r\n').repeat(3)+'XXXX\r\n'});
run({id:'source-line-256',source:'10 PRINT "'+'X'.repeat(245)+'"\n',failure:'Capacity exceeded'});
run({id:'real-write-status-fault',source:first.source,fault:{function:21,returnA:1},failure:'File I/O failed'});
// Closes are pass1 source, pass2 source, then the temporary at publication.
run({id:'real-close-status-fault',source:first.source,fault:{function:16,returnA:255,skip:2},failure:'File I/O failed'});
run({id:'real-rename-status-fault',source:first.source,fault:{function:23,invalidateRenameSource:true},failure:'File I/O failed'});
for(const field of ['magic','imageEnd','minimum','startup','pointer'])run({id:'bad-footer-'+field,source:first.source,expected:'',corrupt:field});
run({id:'source-cleanup-close-failure',source:first.source,fault:{function:16,returnA:255,repeat:true},failure:'File I/O failed',secondary:'Source close failed'});
run({id:'publish-close-failure-repeat',source:first.source,fault:{function:16,returnA:255,skip:2,repeat:true},failure:'File I/O failed',secondary:'Temporary close failed'});
run({id:'cleanup-close-failure',source:first.source,fault:{function:16,returnA:255,skip:1,repeat:true},failure:'File I/O failed',secondary:'Temporary close failed'});
run({id:'existing-final-close-failure',source:first.source,extra:{'HELLO.COM':Buffer.from('KEEP')},fault:{function:16,returnA:255},failure:'File I/O failed',secondary:'Final close failed'});
run({id:'loaded-RAM-substitution',source:first.source,expected:'HELLO FROM BAZC\r\n',mutateLoaded:true});
// Source is compiled as written (BZ-22): line numbers must ascend, and a
// replaced, deleted or reordered line is a compile error, not an edit.
run({id:'editor-order-descending',source:'30 PRINT "C"\n20 PRINT "B"\n',failure:'Line numbers must ascend'});
run({id:'editor-order-duplicate',source:'10 PRINT "OLD"\n10 PRINT "NEW"\n',failure:'Line numbers must ascend'});
run({id:'editor-order-leading-zero-duplicate',source:'00001 PRINT "OLD"\n1 PRINT "NEW"\n',failure:'Line numbers must ascend'});
run({id:'editor-order-late-descent',source:Array.from({length:500},(_,i)=>`${i+1} REM\n`).join('')+'7 END\n',failure:'Line numbers must ascend'});
run({id:'editor-bare-line-number',source:'10 PRINT "A"\n20\n',compileError:'?SYNTAX ERROR IN 20'});
run({id:'editor-spaced-digits',source:'1 0 PRINT "SPACED"\n20 END\n',expected:'SPACED\r\n'});
run({id:'editor-leading-zero-line',source:'00001 PRINT "ONE"\n2 END\n',expected:'ONE\r\n'});
run({id:'editor-raw-over-64KiB',maxCycles:1000000000,source:Array.from({length:1600},(_,i)=>`${i+1} REM ${'X'.repeat(36)}\n`).join('')+'1601 PRINT "END"\n',expected:'END\r\n'});
run({id:'editor-ascending-2048',maxCycles:1000000000,source:Array.from({length:2048},(_,i)=>`${i} END\n`).join(''),expected:''});
run({id:'editor-ascending-1000-goto',maxCycles:1000000000,source:'0 GOTO 999\n'+Array.from({length:998},(_,i)=>`${i+1} PRINT "BAD"\n`).join('')+'999 PRINT "LAST":GOTO 1000\n1000 END\n',expected:'LAST\r\n'});
run({id:'editor-three-record-line',source:'\n'.repeat(127)+'10 PRINT "'+'X'.repeat(244)+'"\n',expected:('X'.repeat(80)+'\r\n').repeat(3)+'XXXX\r\n'});
// BZ5 IF: a false condition skips the rest of the physical line.
run({id:'control-if-then-line',source:'10 IF 1 THEN 30\n20 PRINT "BAD"\n30 PRINT "OK"\n',expected:'OK\r\n'});
run({id:'control-if-false-skips-line',source:'10 IF 0 THEN PRINT "BAD":PRINT "BAD2"\n20 PRINT "OK"\n',expected:'OK\r\n'});
run({id:'control-if-true-statements',source:'10 A=2:IF A>1 THEN PRINT "BIG":PRINT "MORE"\n20 END\n',expected:'BIG\r\nMORE\r\n'});
run({id:'control-if-goto',source:'10 IF 2>1 GOTO 30\n20 PRINT "BAD"\n30 PRINT "OK"\n',expected:'OK\r\n'});
run({id:'control-if-last-line-false',source:'10 PRINT "A"\n20 IF 0 THEN PRINT "B"\n',expected:'A\r\n'});
run({id:'control-if-nested',source:'10 IF 1 THEN IF 0 THEN PRINT "X"\n20 PRINT "Y"\n',expected:'Y\r\n'});
run({id:'control-if-loop',source:'10 I=0\n20 I=I+1\n30 IF I<5 THEN 20\n40 PRINT I\n',expected:' 5 \r\n'});
run({id:'control-if-negative-zero',source:'10 A=-0:IF A THEN PRINT "BAD"\n20 PRINT "OK"\n',expected:'OK\r\n'});
run({id:'control-if-gosub',source:'10 IF 1 THEN GOSUB 100:PRINT "BACK"\n20 END\n100 PRINT "SUB":RETURN\n',expected:'SUB\r\nBACK\r\n'});
run({id:'control-if-missing-then',source:'10 IF 1 PRINT "X"\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'control-if-undefined-target',source:'10 IF 1 THEN 99\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
// BZ5 ON: the floored value selects a line; 0 or past the list falls
// through; outside 0..255 is ILLEGAL QUANTITY.
run({id:'control-on-goto-select',source:'10 ON 2 GOTO 30,40,50\n20 PRINT "NONE":END\n30 PRINT "ONE":END\n40 PRINT "TWO":END\n50 PRINT "THREE"\n',expected:'TWO\r\n'});
run({id:'control-on-goto-zero',source:'10 ON 0 GOTO 30\n20 PRINT "FELL":END\n30 PRINT "BAD"\n',expected:'FELL\r\n'});
run({id:'control-on-goto-past',source:'10 ON 4 GOTO 30,30\n20 PRINT "FELL":END\n30 PRINT "BAD"\n',expected:'FELL\r\n'});
run({id:'control-on-goto-floor',source:'10 A=2.9:ON A GOTO 30,40\n30 PRINT "ONE":END\n40 PRINT "TWO"\n',expected:'TWO\r\n'});
run({id:'control-on-goto-negative',source:'10 ON -1 GOTO 30\n30 END\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'control-on-goto-256',source:'10 ON 256 GOTO 30\n30 END\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'control-on-gosub-select',source:'10 A=1\n20 ON A GOSUB 100,200:PRINT "BACK";A\n30 A=A+1:IF A<3 THEN 20\n40 END\n100 PRINT "ONE":RETURN\n200 PRINT "TWO":RETURN\n',expected:'ONE\r\nBACK 1 \r\nTWO\r\nBACK 2 \r\n'});
run({id:'control-on-gosub-fall',source:'10 ON 3 GOSUB 100:PRINT "FELL"\n20 END\n100 PRINT "BAD":RETURN\n',expected:'FELL\r\n'});
run({id:'control-on-undefined',source:'10 ON 1 GOTO 30,99\n30 END\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'control-on-missing-keyword',source:'10 ON 1 PRINT\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'control-on-empty-entry',source:'0 X=X+1:IF X=2 THEN PRINT "Z":END\n10 ON 2 GOTO 30,,40\n30 END\n40 END\n',expected:'Z\r\n'});
run({id:'control-on-empty-undef',source:'10 ON 1 GOTO 30,,40\n30 END\n40 END\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'string-cat',source:'10 A$="AB":B$=A$+"CD":PRINT B$\n',expected:'ABCD\r\n'});
run({id:'string-print-expr',source:'10 PRINT "X"+"Y";"Z"\n',expected:'XYZ\r\n'});
run({id:'string-compare',source:'10 A$="ABC":PRINT A$="ABC";A$<"ABD";A$>"AB";"A"<>"A"\n',expected:'-1 -1 -1  0 \r\n'});
run({id:'string-compare-empty',source:'10 PRINT ""<"A";""="";"A">"";"B"<"A"\n',expected:'-1 -1 -1  0 \r\n'});
run({id:'string-if',source:'10 A$="Y":IF A$="Y" THEN PRINT "YES"\n20 IF A$<>"Y" THEN PRINT "NO"\n',expected:'YES\r\n'});
run({id:'string-empty-cat',source:'10 A$="":B$=A$+A$:PRINT B$;"|"\n',expected:'|\r\n'});
run({id:'string-collect',source:'10 FOR I=1 TO 200\n20 IF I<41 THEN B$=B$+"Y"\n30 A$="":FOR J=1 TO 30:A$=A$+"X":NEXT J\n40 NEXT I\n50 PRINT A$;B$\n',expected:'X'.repeat(30)+'Y'.repeat(40)+'\r\n'});
run({id:'string-array',source:'10 DIM N$(3):N$(1)="ONE":N$(2)=N$(1)+"TWO":PRINT N$(2);N$(0);"|"\n',expected:'ONETWO|\r\n'});
run({id:'string-array-auto',source:'10 A$(5)="Q":PRINT A$(5)\n',expected:'Q\r\n'});
run({id:'string-array-collect',source:'10 DIM S$(10)\n20 FOR K=1 TO 200:FOR I=0 TO 9:S$(I)=S$(I)+"Z":NEXT I,K\n30 T$="":FOR I=1 TO 200:T$=T$+"Z":NEXT\n40 PRINT S$(7)=T$;S$(0)=S$(9);S$(10)=""\n',expected:'-1 -1 -1 \r\n'});
run({id:'string-dim-after-strings',source:'10 FOR I=1 TO 100:A$=A$+"W":NEXT\n20 DIM B(5000)\n30 B(5000)=7:PRINT B(5000);A$=A$\n',expected:' 7 -1 \r\n'});
run({id:'string-too-long',source:'10 A$="X":FOR I=1 TO 300:A$=A$+"X":NEXT\n',expected:'?STRING TOO LONG ERROR IN 10\r\n',runtimeError:true});
run({id:'string-type-add',source:'10 A$=B$+1\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'string-type-negate',source:'10 PRINT -A$\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'string-type-if',source:'10 IF A$ THEN 10\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'string-type-integer',source:'10 A%=B$\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'string-type-target',source:'10 A$=1+2\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'string-type-subscript',source:'10 PRINT A(B$)\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'string-len-asc',source:'10 A$="HELLO":PRINT LEN(A$);LEN("");ASC(A$);ASC("A")\n',expected:' 5  0  72  65 \r\n'});
run({id:'string-chr',source:'10 PRINT CHR$(72)+CHR$(73);LEN(CHR$(0))\n',expected:'HI 1 \r\n'});
run({id:'string-left-right',source:'10 A$="ABCDE":PRINT LEFT$(A$,2);"|";RIGHT$(A$,2);"|";LEFT$(A$,9);"|";RIGHT$(A$,0);"|"\n',expected:'AB|DE|ABCDE||\r\n'});
run({id:'string-mid',source:'10 A$="ABCDE":PRINT MID$(A$,2,3);"|";MID$(A$,4);"|";MID$(A$,9);"|";MID$(A$,5,9);"|"\n',expected:'BCD|DE||E|\r\n'});
run({id:'string-functions-nested',source:'10 A$="ABC":PRINT LEN(LEFT$(A$+A$,4)+CHR$(ASC(MID$(A$,2))))\n',expected:' 5 \r\n'});
run({id:'string-asc-empty',source:'10 PRINT ASC("")\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'string-chr-range',source:'10 PRINT CHR$(256)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'string-mid-zero',source:'10 PRINT MID$("A",0)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'string-function-count',source:'10 PRINT LEFT$("A")\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'string-function-type',source:'10 PRINT LEN(1)\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'string-function-collect',source:'10 FOR I=1 TO 2000:A$=MID$("ABCDEFGHIJ",1+I-INT(I/10)*10,5)+LEFT$("XYZ",2):NEXT\n20 PRINT A$\n',expected:'ABCDEXY\r\n'});
run({id:'string-str',source:'10 A$=STR$(12):B$=STR$(-1.5):PRINT A$;"|";B$;"|";LEN(STR$(0))\n',expected:' 12|-1.5| 2 \r\n'});
run({id:'string-val',source:'10 PRINT VAL("12");VAL(" -3.5E1X");VAL("");VAL("ABC");VAL("+7")\n',expected:' 12 -35  0  0  7 \r\n'});
run({id:'string-val-str',source:'10 FOR I=1 TO 3:A$=A$+STR$(I*I):NEXT:PRINT A$;VAL(MID$(A$,5))\n',expected:' 1 4 9 9 \r\n'});
run({id:'string-val-overflow',source:'10 PRINT VAL("1E99")\n',expected:'?OVERFLOW ERROR IN 10\r\n',runtimeError:true});
run({id:'string-unary-plus',source:'10 A$="X":PRINT+A$\n',expected:'X\r\n'});
// Forms the compact code round changed: whole-number DATA items, direct
// jumps, integer equality, literals in expressions and a mixed DIM.
run({id:"array-dim-mixed",source:"10 DIM a(3), b, c$(2), d\n20 a(3)=5: c$(2)=\"HI\"+STR$(a(3)): b=2: d=b*a(3)\n30 PRINT a(3); c$(2); b; d\n40 FOR i=1 TO 50: c$(1)=c$(1)+\"X\": NEXT: PRINT LEN(c$(1))\n",expected:" 5 HI 5 2  10 \r\n 50 \r\n"});
run({id:"control-direct-jumps",source:"10 GOSUB 100: PRINT \"B\";\n20 IF 1 THEN 40\n30 PRINT \"X\";\n40 ON 2 GOTO 50,60\n50 PRINT \"Y\";\n60 GOSUB 200: GOTO 80\n70 PRINT \"Z\";\n80 IF 0 THEN 90 ELSE 85\n85 PRINT \"E\": END\n90 PRINT \"W\"\n100 PRINT \"A\";: GOSUB 110: RETURN\n110 PRINT \"C\";: RETURN\n200 FOR I=1 TO 2: GOSUB 210: NEXT: RETURN\n210 PRINT I;: RETURN\n",expected:"ACB 1  2 E\r\n"});
run({id:"control-int-equality",source:"10 DIM v%(4): v%(0)=-32768: v%(1)=-1: v%(2)=0: v%(3)=1: v%(4)=32767\n20 FOR i=0 TO 4: a%=v%(i): FOR j=0 TO 4: b%=v%(j)\n30 IF a%=b% THEN PRINT \"E\";\n40 IF a%<>b% THEN PRINT \"N\";\n50 IF a%<b% THEN PRINT \"<\";\n60 IF a%>b% THEN PRINT \">\";\n70 IF v%(i)=b% THEN PRINT \"e\";\n80 IF a%<>v%(j) THEN PRINT \"n\";\n90 NEXT j: PRINT: NEXT i\n100 a%=-1: IF a%=-1 THEN PRINT \"M1\";\n110 IF a%<>-1 THEN PRINT \"X\";\n120 a%=-32768: IF a%=-32768 THEN PRINT \"MIN\";\n130 a%=32767: IF a%=32767 THEN PRINT \"MAX\";\n140 IF a%<>0 THEN PRINT \"NZ\";\n150 a%=0: IF a%=0 THEN PRINT \"Z\"\n",expected:"EeN<nN<nN<nN<n\r\nN>nEeN<nN<nN<n\r\nN>nN>nEeN<nN<n\r\nN>nN>nN>nEeN<n\r\nN>nN>nN>nN>nEe\r\nM1MINMAXNZZ\r\n"});
run({id:"data-whole-forms",source:"10 READ a,b,c,d,e,f,g,h,i,j,k,l\n20 PRINT a;b;c;d;e;f;g;h;i;j;k;l\n30 RESTORE: FOR n=1 TO 12: READ s$: PRINT s$;\"|\";: NEXT: PRINT\n40 READ x%,y%: PRINT x%;y%\n50 DATA 0,7,-2,255,9999,007,,1.5,-0,10000,+5,1E2\n60 DATA 1000,-9999\n",expected:" 0  7 -2  255  9999  7  0  1.5  0  10000  5  100 \r\n0|7|-2|255|9999|007||1.5|-0|10000|+5|1E2|\r\n 1000 -9999 \r\n",afterCheck:a=>{const b=Buffer.from(a.read('HELLO.COM')),has=x=>b.indexOf(Buffer.from(x))>=0;assert.ok(has([4,1,0x37]),'7 is a tag 4 item');assert.ok(has([4,4,0x39,0x39,0x39,0x39]),'9999 is a tag 4 item');assert.ok(has([2,5,0x31,0x30,0x30,0x30,0x30]),'10000 keeps its f32');assert.ok(has([2,2,0x2d,0x30]),'-0 keeps its f32');}});
run({id:"data-whole-edges",source:"10 READ a,b,c,d,e\n20 PRINT a;b;c;d;e\n30 RESTORE: FOR n=1 TO 5: READ s$: PRINT s$;\"|\";: NEXT: PRINT\n40 DATA 12 ,0000,0009,-00,-5\n",expected:" 12  0  9  0 -5 \r\n12 |0000|0009|-00|-5|\r\n"});
run({id:"math-literal-contexts",source:"10 PRINT 1;-2;1.5;0;3E10;-0.25;65535;1/3\n20 a=7: b=a*2+0.5: PRINT b, a+1, 2^3\n30 FOR i=1 TO 3 STEP 0.5: PRINT i;: NEXT: PRINT\n40 x%=5: IF x%*2=10 THEN PRINT \"TEN\"\n50 PRINT INT(-3.5), ABS(-4), SQR(16), LEN(\"ABC\")+1\n",expected:" 1 -2  1.5  0  3E+10 -.25  65535  .3333333 \r\n 14.5            8               8 \r\n 1  1.5  2  2.5  3 \r\nTEN\r\n-4               4               4               4 \r\n"});
run({id:'data-basic',source:'10 DATA 1,2,"X Y",ABC\n20 READ A,B,C$,D$:PRINT A+B;C$;D$\n',expected:' 3 X YABC\r\n'});
run({id:'data-restore',source:'10 READ A:PRINT A;:READ A:PRINT A;:RESTORE:READ A:PRINT A\n20 DATA 5\n30 DATA 6\n',expected:' 5  6  5 \r\n'});
run({id:'data-out',source:'10 DATA 1\n20 READ A,B\n',expected:'?OUT OF DATA ERROR IN 20\r\n',runtimeError:true});
run({id:'data-none',source:'10 READ A\n',expected:'?OUT OF DATA ERROR IN 10\r\n',runtimeError:true});
run({id:'data-syntax',source:'10 DATA X\n20 READ A\n',expected:'?SYNTAX ERROR IN 10\r\n',runtimeError:true});
run({id:'data-spaces',source:'10 DATA  AB , C \n20 READ A$,B$:PRINT A$;"|";B$;"|"\n',expected:'AB |C |\r\n'});
run({id:'data-array-int',source:'10 DIM A%(2):FOR I=0 TO 2:READ A%(I):NEXT:PRINT A%(0);A%(1);A%(2)\n20 DATA 1.5,-2.5,3\n',expected:' 1 -3  3 \r\n'});
run({id:'data-numeric-forms',source:'10 READ A,B,C:PRINT A;B;C\n20 DATA -1.5E2, .5,\n',expected:'-150  .5  0 \r\n'});
run({id:'data-number-text',source:'10 READ A$,B:PRINT A$;B\n20 DATA 007,007\n',expected:'007 7 \r\n'});
run({id:'data-skipped',source:'10 PRINT "A":DATA 1,2:PRINT "B"\n',expected:'A\r\nB\r\n'});
run({id:'data-quoted',source:'10 DATA "A:B",C,""\n20 READ X$,Y$,Z$:PRINT X$;Y$;Z$;"|"\n',expected:'A:BC|\r\n'});
run({id:'data-string-array',source:'10 DIM N$(2):FOR I=0 TO 2:READ N$(I):NEXT:PRINT N$(2);N$(0)\n20 DATA ONE,TWO,THREE\n',expected:'THREEONE\r\n'});
run({id:'array-scalar-from-element',source:'10 A(1)=7:B=A(1):PRINT B;:B=A(1)+1:PRINT B\n',expected:' 7  8 \r\n'});
run({id:'array-subscript-order-divide',source:'10 PRINT A(-1,1/0)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'array-subscript-order-nested',source:'10 DIM B(1):PRINT A(-1,B(2))\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'array-bounds-after-subscripts',source:'10 DIM A(1,1):PRINT A(3,1/0)\n',expected:'?DIVISION BY ZERO ERROR IN 10\r\n',runtimeError:true});
run({id:'array-dim-bounds-before-redim',source:'10 DIM A(1)\n20 DIM A(-1)\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'print-comma-zones',source:'10 PRINT 1,2\n20 PRINT "AB","C";\n30 PRINT ,"X"\n',expected:' 1               2 \r\nAB              C               X\r\n'});
run({id:'array-print-comma',source:'10 PRINT A(1),2\n',expected:' 0 '+' '.repeat(13)+' 2 \r\n'});
run({id:'input-number',source:'10 INPUT A:PRINT A*2\n',input:'21\r',expected:'? 21\r\n 42 \r\n'});
run({id:'input-prompt-list',source:'10 INPUT "NAME";N$,A:PRINT N$;A\n',input:'BOB, 7\r',expected:'NAME? BOB, 7\r\nBOB 7 \r\n'});
run({id:'input-more',source:'10 INPUT A,B:PRINT A+B\n',input:'1\r2\r',expected:'? 1\r\n?? 2\r\n 3 \r\n'});
run({id:'input-extra',source:'10 INPUT A:PRINT A\n',input:'5,6\r',expected:'? 5,6\r\n?EXTRA IGNORED\r\n 5 \r\n'});
run({id:'input-redo',source:'10 INPUT A:PRINT A\n',input:'X\r9\r',expected:'? X\r\n?REDO FROM START\r\n? 9\r\n 9 \r\n'});
run({id:'input-quoted',source:'10 INPUT A$:PRINT A$;"|"\n',input:'"A,B"\r',expected:'? "A,B"\r\nA,B|\r\n'});
run({id:'input-array',source:'10 DIM A%(2):INPUT A%(1),A%(2):PRINT A%(1)+A%(2)\n',input:'2.5,3\r',expected:'? 2.5,3\r\n 5 \r\n'});
run({id:'input-get',source:'10 GET A$:IF A$="" THEN 10\n20 PRINT A$;ASC(A$)\n',input:'K',expected:'K 75 \r\n'});
run({id:'fn-basic',source:'10 DEF FN SQ(X)=X*X+1\n20 PRINT FN SQ(3);FN SQ(FN SQ(1))\n',expected:' 10  5 \r\n'});
run({id:'fn-param-restored',source:'10 X=7:DEF FN F(X)=X*2\n20 PRINT FN F(5);X\n',expected:' 10  7 \r\n'});
run({id:'fn-globals',source:'10 A=3:DEF FN G(Y)=Y+A\n20 A=10:PRINT FN G(1)\n',expected:' 11 \r\n'});
run({id:'fn-nested-expr',source:'10 DEF FN H(Z)=INT(Z/2)\n20 PRINT 100+FN H(7)*FN H(9)\n',expected:' 112 \r\n'});
run({id:'fn-other-fn',source:'10 DEF FN A(X)=X+1\n20 DEF FN B(X)=FN A(X)*10\n30 PRINT FN B(2)\n',expected:' 30 \r\n'});
run({id:'fn-in-loop-array',source:'10 DEF FN D(N)=N*N\n20 FOR I=1 TO 3:A(I)=FN D(I):NEXT\n30 PRINT A(1);A(2);A(3)\n',expected:' 1  4  9 \r\n'});
run({id:'fn-undefined',source:'10 PRINT FN Q(1)\n20 DEF FN Q(X)=X\n',expected:"?UNDEF'D FUNCTION ERROR IN 10\r\n",runtimeError:true});
run({id:'fn-recursive',source:'10 DEF FN R(X)=FN R(X)\n20 PRINT FN R(1)\n',expected:'?OUT OF MEMORY ERROR IN 20\r\n',runtimeError:true});
run({id:'fn-string-arg',source:'10 DEF FN F(X)=X\n20 PRINT FN F("A")\n',compileError:'?TYPE MISMATCH ERROR IN 20'});
run({id:'fn-syntax',source:'10 DEF FN F(X%)=X\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'fn-allocating-body',source:'10 DEF FN F(X)=LEN(A$+"B")\n',failure:'Not implemented'});
run({id:'fn-string-in-body',source:'10 A$="AB":DEF FN L(X)=LEN(A$)+X\n20 PRINT FN L(1)\n',expected:' 3 \r\n'});
run({id:'string-empty-after-alloc-get',source:'10 A$=CHR$(65):GET B$:PRINT LEN(B$)\n',expected:' 0 \r\n'});
run({id:'input-empty-quoted-after-alloc',source:'10 A$=CHR$(65):INPUT B$:PRINT LEN(B$)\n',input:'""\r',expected:'? ""\r\n 0 \r\n'});
run({id:'string-mid-collect',source:'10 DIM Z%(19000):B$="0123456789"+""\n20 FOR I=1 TO 1000:A$=MID$(B$,2,5):IF A$<>"12345" THEN PRINT I;A$:END\n30 NEXT:PRINT "OK"\n',expected:'OK\r\n'});
run({id:'string-mid-collect-four-g8m',source:'10 DIM Z%(18700):B$="0123456789"+""\n20 FOR I=1 TO 1000:A$=MID$(B$,2,5):IF A$<>"12345" THEN PRINT I;A$:END\n30 NEXT:PRINT "OK"\n',expected:'OK\r\n',profile:'four-g8m'});
{const probe=run({id:'string-exact-fit-probe',source:'10 DIM A%(1):B$=LEFT$("ABC",1):PRINT "XX";LEN(B$)\n',expected:'XX 1 \r\n'});
 if(probe){const free=probe.tpaCeiling-768-(probe.logicalImageBytes+0x100)-1024,k=free%2?1:2,n=(free-6-k)/2;assert.ok(Number.isInteger(n)&&n>0,'exact-fit calibration');
  run({id:'string-exact-fit',source:`10 DIM A%(${n}):B$=LEFT$("ABC",${k}):PRINT "XX";LEN(B$)\n`,expected:`XX ${k} \r\n`});
  run({id:'string-exact-fit-short',source:`10 DIM A%(${n}):B$=LEFT$("ABC",${k+1}):PRINT "XX";LEN(B$)\n`,expected:'?OUT OF MEMORY ERROR IN 10\r\n',runtimeError:true});}}
{let src='';const names=[];for(const l of 'ABCDEFGHI')for(const d of '0123456789')names.push(l+d);
 names.forEach((nm,i)=>{src+=`${10*(i+1)} DEF FN ${nm}(X)=${i<names.length-1?'FN '+names[i+1]+'(X)':'X'}\n`;});
 run({id:'fn-deep-chain',source:src+'1000 B$=CHR$(81):PRINT FN A0(1);ASC(B$)\n',expected:'?OUT OF MEMORY ERROR IN 1000\r\n',runtimeError:true});
 let src2='';const few=names.slice(0,20);few.forEach((nm,i)=>{src2+=`${10*(i+1)} DEF FN ${nm}(X)=${i<few.length-1?'FN '+few[i+1]+'(X)':'X'}\n`;});
 run({id:'fn-chain-20',source:src2+'1000 B$=CHR$(81):PRINT FN A0(1);ASC(B$)\n',expected:' 1  81 \r\n'});}
run({id:'input-blank-abandons',source:'10 A=7:B=9:INPUT A,B:PRINT A;B\n',input:'\r',expected:'? \r\n 7  9 \r\n'});
run({id:'input-blank-at-more',source:'10 A=7:B=9:INPUT A,B:PRINT A;B\n',input:'1\r\r',expected:'? 1\r\n?? \r\n 1  0 \r\n'});
run({id:'input-blank-at-more-string',source:'10 A$="X":B$="Y":INPUT A$,B$:PRINT A$;"|";B$;"|"\n',input:'P\r\r',expected:'? P\r\n?? \r\nP||\r\n'});
run({id:'input-blank-skips-targets',source:'10 INPUT A,B(1/0):PRINT "OK"\n',input:'\r',expected:'? \r\nOK\r\n'});
run({id:'input-blank-after-redo',source:'10 A=7:INPUT A:PRINT A\n',input:'X\r\r',expected:'? X\r\n?REDO FROM START\r\n? \r\n 0 \r\n'});run({id:'input-prefix-before-redo',source:'10 A=7:INPUT A:PRINT A\n',input:'12X\r\r',expected:'? 12X\r\n?REDO FROM START\r\n? \r\n 12 \r\n'});run({id:'data-copy-invalid-scalar',source:'10 B=3:B=B*B*B*7:FOR I=256 TO 12000:IF PEEK(I)=0 THEN IF PEEK(I+1)=0 THEN IF PEEK(I+2)=61 THEN IF PEEK(I+3)=67 THEN 40\n20 NEXT:PRINT "MISSING":END\n40 POKE I+2,128:POKE I+3,127\n50 A=B\n60 PRINT "COPIED"\n',expected:'?ILLEGAL QUANTITY ERROR IN 50\r\n',runtimeError:true});run({id:'data-copy-invalid-grouped',source:'10 B=3:B=B*B*B*7:FOR I=256 TO 12000:IF PEEK(I)=0 THEN IF PEEK(I+1)=0 THEN IF PEEK(I+2)=61 THEN IF PEEK(I+3)=67 THEN 40\n20 NEXT:PRINT "MISSING":END\n40 POKE I+2,128:POKE I+3,127\n50 A=(B)\n60 PRINT "COPIED"\n',expected:'?ILLEGAL QUANTITY ERROR IN 50\r\n',runtimeError:true});run({id:'data-copy-invalid-for',source:'10 B=3:B=B*B*B*7:FOR I=256 TO 12000:IF PEEK(I)=0 THEN IF PEEK(I+1)=0 THEN IF PEEK(I+2)=61 THEN IF PEEK(I+3)=67 THEN 40\n20 NEXT:PRINT "MISSING":END\n40 POKE I+2,128:POKE I+3,127\n50 FOR J=B TO 1\n60 PRINT "COPIED"\n',expected:'?ILLEGAL QUANTITY ERROR IN 50\r\n',runtimeError:true});run({id:'input-later-field-redo',source:'10 A=7:B=7:INPUT A,B:PRINT A;B\n',input:'1,X\r\r',expected:'? 1,X\r\n?REDO FROM START\r\n? \r\n 1  0 \r\n'});
run({id:'input-two-statements',source:'10 INPUT A:INPUT B:PRINT A;B\n',input:'\r4\r',expected:'? \r\n? 4\r\n 0  4 \r\n'});
run({id:'input-blank-array',source:'10 DIM A(2),B%(2):A(1)=5:B%(1)=6:INPUT A(1),B%(1):PRINT A(1);B%(1)\n',input:'\r',expected:'? \r\n 5  6 \r\n'});
run({id:'input-quote-junk',source:'10 INPUT A$,B$:PRINT A$;"|";B$\n',input:'"A"X,Y\rZ,W\r',expected:'? "A"X,Y\r\n?REDO FROM START\r\n? Z,W\r\nZ|W\r\n'});
run({id:'data-overflow-number',source:'10 DATA 1E999\n20 READ A:PRINT A\n',expected:'?OVERFLOW ERROR IN 20\r\n',runtimeError:true});
run({id:'data-overflow-text',source:'10 DATA 1E999\n20 READ A$:PRINT A$\n',expected:'1E999\r\n'});
run({id:'data-quote-junk',source:'10 DATA "A"X,B\n20 READ A$,B$:PRINT A$;"|";B$\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'data-quote-space',source:'10 DATA "A" ,B\n20 READ A$,B$:PRINT A$;"|";B$\n',expected:'A|B\r\n'});
run({id:'string-mid-argument-order',source:'10 PRINT MID$("A",-1,1/0)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'fn-string-parameter',source:'10 DEF FN F(X$)=1\n20 END\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
{const f=x=>Math.fround(x),bits=x=>{const b=Buffer.alloc(4);b.writeFloatLE(x);return b.readUInt32LE(0);};
 run({id:'math-sqr-exact',source:'10 A=SQR(2):B=SQR(16):C=SQR(.25):D=SQR(1E30):E=SQR(3)\n',expected:'',expectedNumericBits:{A:bits(Math.sqrt(f(2))),B:bits(4),C:bits(.5),D:bits(Math.sqrt(f(1e30))),E:bits(Math.sqrt(3))}});
 run({id:'math-sqr-print',source:'10 PRINT SQR(16);SQR(0);SQR(2)\n',expected:' 4  0  1.414214 \r\n'});
 run({id:'math-sqr-negative',source:'10 PRINT SQR(-1)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
 run({id:'math-identities',source:'10 A=EXP(0):B=COS(0):C=SIN(0):D=TAN(0):E=ATN(0):F=LOG(1)\n',expected:'',expectedNumericBits:{A:bits(1),B:bits(1),C:0,D:0,E:0,F:0}});
 run({id:'math-exp',source:'10 A=EXP(1):B=EXP(-1):C=EXP(10):D=EXP(-10):E=EXP(88):F=EXP(.001)\n',expected:'',expectedNear:{A:[Math.E,4],B:[1/Math.E,4],C:[Math.exp(10),4],D:[Math.exp(-10),4],E:[Math.exp(88),4],F:[Math.exp(f(.001)),4]}});
 run({id:'math-log',source:'10 A=LOG(2):B=LOG(10):C=LOG(.001):D=LOG(1E30):E=LOG(1.0001):F=LOG(.5)\n',expected:'',expectedNear:{A:[Math.LN2,4],B:[Math.LN10,4],C:[Math.log(f(.001)),4],D:[Math.log(f(1e30)),4],E:[Math.log(f(1.0001)),4],F:[Math.log(.5),4]}});
 run({id:'math-trig',source:'10 A=SIN(1):B=COS(1):C=TAN(1):D=SIN(-2.5):E=COS(100):F=SIN(1000):G=TAN(-.7)\n',expected:'',expectedNear:{A:[Math.sin(1),4],B:[Math.cos(1),4],C:[Math.tan(1),4],D:[Math.sin(-2.5),4],E:[Math.cos(100),4],F:[Math.sin(1000),4],G:[Math.tan(f(-.7)),4]}});
 run({id:'math-atn',source:'10 A=ATN(1):B=ATN(10):C=ATN(-.3):D=ATN(.2):E=ATN(1E6)\n',expected:'',expectedNear:{A:[Math.PI/4,4],B:[Math.atan(10),4],C:[Math.atan(f(-.3)),4],D:[Math.atan(f(.2)),4],E:[Math.atan(1e6),4]}});
 run({id:'math-power',source:'10 A=2^10:B=2^-1:C=(-2)^3:D=0^0:E=0^2:F=3^2^2\n',expected:'',expectedNumericBits:{A:bits(1024),B:bits(.5),C:bits(-8),D:bits(1),E:0,F:bits(81)}});
 run({id:'math-power-real',source:'10 A=2^.5:B=10^-3:C=1.5^7.25\n',expected:'',expectedNear:{A:[Math.SQRT2,16],B:[.001,16],C:[1.5**7.25,16]}});
 run({id:'math-trig-large-bounded',source:'10 FOR I=1 TO 8:READ X:S=SIN(X):C=COS(X):T=TAN(X)\n20 IF ABS(S)>1 OR ABS(C)>1 THEN PRINT "BAD";X:END\n30 NEXT:PRINT "OK"\n40 DATA 1E10,1E20,-3E15,1E38,12345.678,65536,1E7,-1E30\n',expected:'OK\r\n'});
 run({id:'math-power-whole-large',source:'10 B=(-1)^99999:C=2^-140:D=(-2)^31:E=2^60:F=(-3)^5\n',expected:'',expectedNumericBits:{B:bits(-1),C:0,D:bits(-(2**31)),E:bits(2**60),F:bits(-243)}});
 run({id:'math-power-whole-many',source:'10 A=1.0001^40000:B=(-1.5)^65:C=3^80\n',expected:'',expectedNear:{A:[f(1.0001)**40000,16],B:[(-1.5)**65,16],C:[3**80,96]}});
 run({id:'math-power-overflow',source:'10 PRINT 3^100\n',expected:'?OVERFLOW ERROR IN 10\r\n',runtimeError:true});
// BZ-31 Level II additions.
run({id:'l2-else-true',source:'10 A=1:IF A THEN PRINT "T" ELSE PRINT "F"\n20 PRINT "N"\n',expected:'T\r\nN\r\n'});
run({id:'l2-else-false',source:'10 A=0:IF A THEN PRINT "T" ELSE PRINT "F"\n20 PRINT "N"\n',expected:'F\r\nN\r\n'});
run({id:'l2-else-statements',source:'10 IF 0 THEN PRINT "A":PRINT "B" ELSE PRINT "C":PRINT "D"\n20 PRINT "E"\n',expected:'C\r\nD\r\nE\r\n'});
run({id:'l2-else-statements-true',source:'10 IF 1 THEN PRINT "A":PRINT "B" ELSE PRINT "C":PRINT "D"\n20 PRINT "E"\n',expected:'A\r\nB\r\nE\r\n'});
run({id:'l2-else-after-colon',source:'10 IF 1 THEN PRINT "A": ELSE PRINT "B"\n20 IF 0 THEN PRINT "C": ELSE PRINT "D"\n',expected:'A\r\nD\r\n'});
run({id:'l2-else-lines',source:'10 IF 0 THEN 100 ELSE 200\n100 PRINT "BAD":END\n200 PRINT "OK"\n',expected:'OK\r\n'});
run({id:'l2-else-lines-true',source:'10 IF 1 THEN 100 ELSE 200\n100 PRINT "OK":END\n200 PRINT "BAD"\n',expected:'OK\r\n'});
run({id:'l2-else-if-goto',source:'10 FOR I=0 TO 1:IF I GOTO 30 ELSE PRINT "E";\n20 PRINT "L";\n30 NEXT:PRINT\n',expected:'EL\r\n'});
run({id:'l2-else-nested-both',source:'10 FOR I=0 TO 3:A=I AND 1:B=I AND 2\n20 IF A THEN IF B THEN PRINT "AB"; ELSE PRINT "A"; ELSE PRINT "N";\n30 NEXT:PRINT\n',expected:'NANAB\r\n'});
run({id:'l2-else-nested-inner',source:'10 FOR I=0 TO 3:A=I AND 1:B=I AND 2\n20 IF A THEN IF B THEN PRINT "AB"; ELSE PRINT "A";\n30 NEXT:PRINT\n',expected:'AAB\r\n'});
run({id:'l2-else-if-chain',source:'10 FOR I=0 TO 3\n20 IF I=0 THEN PRINT "Z"; ELSE IF I=1 THEN PRINT "O"; ELSE PRINT "M";\n30 NEXT:PRINT\n',expected:'ZOMM\r\n'});
run({id:'l2-else-skipped-if',source:'10 FOR I=0 TO 1:IF I THEN GOTO 30:IF 1 THEN PRINT "X" ELSE PRINT "Y" ELSE PRINT "E";\n20 PRINT "L";\n30 NEXT:PRINT\n',expected:'EL\r\n'});
run({id:'l2-else-gosub',source:'10 IF 1 THEN GOSUB 100 ELSE PRINT "BAD"\n20 PRINT "OK":END\n100 PRINT "SUB":RETURN\n',expected:'SUB\r\nOK\r\n'});
run({id:'l2-else-return',source:'10 GOSUB 100:PRINT "OK":END\n100 IF 1 THEN RETURN ELSE PRINT "BAD"\n110 PRINT "BAD2"\n',expected:'OK\r\n'});
run({id:'l2-else-assign',source:'10 IF 0 THEN A=1 ELSE A=2\n20 IF 1 THEN B$="X" ELSE B$="Y"\n30 PRINT A;B$\n',expected:' 2 X\r\n'});
run({id:'l2-else-on',source:'10 IF 1 THEN ON 2 GOTO 30,40 ELSE PRINT "BAD"\n30 PRINT "BAD3"\n40 PRINT "OK"\n',expected:'OK\r\n'});
run({id:'l2-else-alone',source:'10 PRINT "A":ELSE PRINT "B"\n20 PRINT "C"\n',expected:'A\r\nC\r\n'});
run({id:'l2-else-quoted',source:'10 IF 0 THEN PRINT "ELSE" ELSE PRINT "B"\n',expected:'B\r\n'});
run({id:'l2-else-rem',source:'10 IF 0 THEN PRINT "A":REM ELSE PRINT "B"\n20 PRINT "C"\n',expected:'C\r\n'});
run({id:'l2-else-end',source:'10 IF 1 THEN END ELSE PRINT "B"\n20 PRINT "C"\n',expected:''});
run({id:'l2-else-empty',source:'10 IF 0 THEN PRINT 1 ELSE\n20 IF 1 THEN PRINT 1 ELSE\n',expected:' 1 \r\n'});
run({id:'l2-else-next',source:'10 FOR I=1 TO 3:IF I=2 THEN PRINT "T"; ELSE PRINT I;:NEXT\n20 PRINT\n',expected:' 1 T\r\n'});
run({id:'l2-else-nest-bound',source:'10 IF 1 THEN IF 1 THEN IF 1 THEN IF 1 THEN IF 1 THEN IF 1 THEN IF 1 THEN IF 1 THEN IF 1 THEN PRINT 1 ELSE PRINT 2 ELSE PRINT 2 ELSE PRINT 2 ELSE PRINT 2 ELSE PRINT 2 ELSE PRINT 2 ELSE PRINT 2 ELSE PRINT 2 ELSE PRINT 2\n',failure:'Capacity exceeded'});
run({id:'l2-cls',source:'10 PRINT "ABCDEFGHIJ";:CLS:PRINT "X","Y"\n',expected:'ABCDEFGHIJ\x1b[2J\x1b[HX'+' '.repeat(15)+'Y\r\n'});
run({id:'l2-inkey-none',source:'10 A$=INKEY$:PRINT LEN(A$)\n',expected:' 0 \r\n'});
run({id:'l2-inkey-key',source:'10 A$=INKEY$:IF A$="" THEN 10\n20 PRINT A$;ASC(A$)\n',input:'K',expected:'K 75 \r\n'});
run({id:'l2-inkey-expression',source:'10 IF INKEY$="" THEN 10\n20 PRINT "GOT"\n',input:'Q',expected:'GOT\r\n'});
run({id:'l2-string',source:'10 PRINT STRING$(5,42);STRING$(3,"AB");STRING$(0,65);"."\n',expected:'*****AAA.\r\n'});
run({id:'l2-string-join',source:'10 A$=STRING$(3,"-")+"X":PRINT A$;LEN(A$)\n',expected:'---X 4 \r\n'});
run({id:'l2-string-collect',source:'10 FOR I=1 TO 300:A$=STRING$(200,"X"):NEXT:PRINT LEN(A$);LEFT$(A$,2)\n',expected:' 200 XX\r\n'});
run({id:'l2-string-empty',source:'10 PRINT STRING$(2,"")\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'l2-string-count',source:'10 PRINT STRING$(256,65)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'l2-string-type',source:'10 PRINT STRING$("A",65)\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'l2-string-arguments',source:'10 PRINT STRING$(5)\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-inp',source:'10 A=INP(0):PRINT A>=0 AND A<256 AND A=INT(A)\n',expected:'-1 \r\n'});
run({id:'l2-inp-range',source:'10 PRINT INP(256)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'l2-inp-fn',source:'10 DEF FNP(X)=INP(X)+1\n20 PRINT FNP(0)>0\n',expected:'-1 \r\n'});
run({id:'l2-out',source:'10 OUT 2,0:OUT 1,0:PRINT "OK"\n',expected:'OK\r\n'});
run({id:'l2-out-range',source:'10 OUT 1,256\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'l2-out-syntax',source:'10 OUT 1\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-randomize-repeat',source:'10 RANDOMIZE 5:A=RND(1):RANDOMIZE 5:B=RND(1):PRINT A=B\n',expected:'-1 \r\n'});
run({id:'l2-randomize-as-rnd',source:'10 X=RND(-5):A=RND(1):RANDOMIZE 5:B=RND(1):PRINT A=B\n',expected:'-1 \r\n'});
run({id:'l2-randomize-seeds-differ',source:'10 RANDOMIZE 5:A=RND(1):RANDOMIZE 6:B=RND(1):PRINT A=B\n',expected:' 0 \r\n'});
run({id:'l2-random',source:'10 RANDOM:A=RND(1):RANDOMIZE:B=RND(1):PRINT A>0 AND A<1 AND B>0 AND B<1\n',expected:'-1 \r\n'});
// The program finds RND's state by its fixed seed, 5A4A1234h, zeroes it,
// shows it reads back as zero, and then draws. Before the fix RND stayed 0.
run({id:'l2-rnd-zero-state',source:'10 N=0:FOR I%=256 TO 32000:IF PEEK(I%)<>52 THEN 30\n20 IF PEEK(I%+1)=18 THEN IF PEEK(I%+2)=74 THEN IF PEEK(I%+3)=90 THEN N=N+1:P=I%\n30 NEXT\n40 FOR K=0 TO 3:POKE P+K,0:NEXT:PRINT N;PEEK(P)+PEEK(P+1)+PEEK(P+2)+PEEK(P+3)\n50 A=RND(1):B=RND(1):PRINT A>0 AND B>0 AND A<>B\n',expected:' 1  0 \r\n-1 \r\n',maxCycles:900000000});
run({id:'l2-random-dice',source:'10 RANDOM:FOR I=1 TO 50:R=RND(6):IF R<1 OR R>6 OR R<>INT(R) THEN PRINT "BAD"\n20 NEXT:PRINT "OK"\n',expected:'OK\r\n'});
run({id:'l2-defint',source:'10 DEFINT A-C,X:A=7.9:B=-2.5:X=3:Y=1.5\n20 PRINT A;B;X;Y;A%\n',expected:' 7 -3  3  1.5  7 \r\n'});
run({id:'l2-defint-array',source:'10 DEFINT I-N:DIM K(3):K(1)=2.7:PRINT K(1)\n',expected:' 2 \r\n'});
run({id:'l2-defstr',source:'10 DEFSTR S-T:S="AB":T=S+"C":PRINT T;LEN(T)\n',expected:'ABC 3 \r\n'});
run({id:'l2-defsng',source:'10 DEFINT A-Z:DEFSNG F:F=1.5:G=1.5:PRINT F;G\n',expected:' 1.5  1 \r\n'});
run({id:'l2-defint-later',source:'10 A=1.5:PRINT A\n20 DEFINT A:A=1.5:PRINT A\n',expected:' 1.5 \r\n 1 \r\n'});
run({id:'l2-defint-for',source:'10 DEFINT I:FOR I=1 TO 3:PRINT I;:NEXT I:PRINT I\n',expected:' 1  2  3  4 \r\n'});
run({id:'l2-for-integer',source:'10 FOR I%=10 TO 1 STEP -3:PRINT I%;:NEXT:PRINT I%\n',expected:' 10  7  4  1 -2 \r\n'});
run({id:'l2-for-integer-nested',source:'10 FOR I%=1 TO 2:FOR J=1 TO 2:PRINT I%*10+J;:NEXT J,I%\n20 PRINT\n',expected:' 11  12  21  22 \r\n'});
run({id:'l2-for-integer-gosub',source:'10 FOR I%=1 TO 2:GOSUB 100:NEXT:END\n100 PRINT I%;:RETURN\n',expected:' 1  2 '});
run({id:'l2-for-integer-step-floored',source:'10 FOR I%=1 TO 2 STEP 1.5:PRINT I%;:NEXT\n',expected:' 1  2 '});
run({id:'l2-for-integer-limit-floored',source:'10 FOR I%=1 TO 2.5:PRINT I%;:NEXT:FOR I%=-1 TO -2.5 STEP -1:PRINT I%;:NEXT\n',expected:' 1  2 -1 -2 -3 '});
run({id:'l2-for-integer-step-zero',source:'10 FOR I%=2 TO 2 STEP .5:PRINT I%;:NEXT:PRINT "X"\n',expected:' 2 X\r\n'});
run({id:'l2-for-integer-far-limit',source:'10 FOR I%=30000 TO -25000 STEP -20000:PRINT I%;:NEXT:PRINT "X"\n',expected:' 30000  10000 -10000 X\r\n'});
run({id:'l2-for-integer-up-far',source:'10 FOR I%=-30000 TO 25000 STEP 20000:PRINT I%;:NEXT:PRINT "X"\n',expected:'-30000 -10000  10000 X\r\n'});
run({id:'l2-integer-floors',source:'10 A%=0.5:B%=-0.5:C%=-1:D%=-1.5:E%=32767.9:F%=-32768:G%=255.99:H%=256\n20 PRINT A%;B%;C%;D%;E%;F%;G%;H%\n',expected:' 0 -1 -1 -2  32767 -32768  255  256 \r\n'});
run({id:'l2-integer-floor-too-low',source:'10 A%=-32768.5\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'l2-array-sizes',source:'10 DIM A%(2,3),B$(2),C(3,2):A%(2,3)=7:A%(1,2)=5:B$(2)="Z":C(3,2)=1.5:C(0,0)=2\n20 PRINT A%(2,3);A%(1,2);B$(2);C(3,2);C(0,0);A%(0,0)\n',expected:' 7  5 Z 1.5  2  0 \r\n'});
run({id:'l2-logic-true-values',source:'10 A=5:PRINT (A>1) AND (A<9);(A>1) AND 6;(A<1) OR (A>9);NOT (A=5);-1.5 AND 7\n',expected:'-1  6  0  0  6 \r\n'});
run({id:'l2-int-relations',source:'10 A% = -5: B% = 7: C% = -32768: D% = 32767\n20 IF A% < B% THEN PRINT "1";\n30 IF A% > B% THEN PRINT "x";\n40 IF A% <= -5 + 0 THEN PRINT "2";\n50 IF B% >= 7 THEN PRINT "3";\n60 IF B% <> A% THEN PRINT "4";\n70 IF B% = 7 THEN PRINT "5";\n80 IF C% < D% THEN PRINT "6";\n90 IF D% > C% THEN PRINT "7";\n100 IF C% >= D% THEN PRINT "x";\n110 IF A% < 0 THEN PRINT "8"; ELSE PRINT "x";\n120 IF 3 > B% THEN PRINT "x"; ELSE PRINT "9";\n130 IF A% = B% GOTO 200\n140 IF B% >< A% THEN PRINT "A";\n150 IF B% => 8 THEN PRINT "x" ELSE PRINT "B";\n160 IF A% =< A% THEN PRINT "C"\n170 END\n200 PRINT "x"\n',expected:'123456789ABC\r\n'});
run({id:'l2-int-assign',source:'10 A%=5:B%=A%+7:C%=B%-A%:D%=C%:E%=32767:F%=A%-32767:G%=7-A%\n20 DEFINT P-Q:P=3:Q=P+P:Q=Q-1\n30 PRINT A%;B%;C%;D%;E%;F%;G%;P;Q\n',expected:' 5  12  7  7  32767 -32762  2  3  5 \r\n'});
run({id:'l2-int-add-overflow',source:'10 E%=32767\n20 E%=E%+1\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-sub-overflow',source:'10 E%=-32768:F%=1\n20 E%=E%-F%\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-forms-fall-back',source:'10 A%=5:B%=A%*2:C%=A%+1.5:D%=-A%:E%=A%+B%+1:IF A%+1>5 THEN PRINT B%;C%;D%;E%\n',expected:' 10  6 -5  16 \r\n'});
run({id:'l2-int-elements',source:'10 DIM F%(20):I%=3:F%(I%)=7:F%(4)=F%(I%)+1:F%(5)=F%(4)-F%(I%)\n20 J%=F%(5):K%=F%(I%)+F%(4):G%(2)=9:F%(0)=G%(2)\n30 PRINT F%(3);F%(4);F%(5);J%;K%;G%(2);F%(0)\n40 IF F%(I%)<F%(4) THEN PRINT "A";\n50 IF F%(4)>=9 THEN PRINT "x"; ELSE PRINT "B";\n60 IF G%(2)=9 THEN PRINT "C"\n',expected:' 7  8  1  1  15  9  9 \r\nABC\r\n'});
run({id:'l2-int-element-bound',source:'10 DIM F%(20)\n20 F%(21)=1\n',expected:'?BAD SUBSCRIPT ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-element-auto-bound',source:'10 G%(10)=4:PRINT G%(10)\n20 I%=11:IF G%(I%)=0 THEN PRINT "x"\n',expected:' 4 \r\n?BAD SUBSCRIPT ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-element-negative',source:'10 I%=-1\n20 G%(I%)=4\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-element-forms-fall-back',source:'10 DIM T%(3,3),F%(5):I%=2:T%(1,2)=5:F%(I%+1)=T%(1,2):F%(1)=F%(3)*2:X=1:F%(X)=F%(3)+F%(1)\n20 PRINT T%(1,2);F%(3);F%(1)\n',expected:' 5  5  15 \r\n'});
run({id:'l2-call-integer-arguments',source:'10 POKE 40000,201:DEF CALL R=40000:DIM T%(3):T%(1)=300:Y%=7:I%=1:N%=-2\n20 CALL R,DE=Y%,HL=T%(I%),A=Y%,BC=N%\n30 PRINT REG("DE");REG("HL");REG("A");REG("BC")\n40 CALL R,A=T%(I%)\n',expected:' 7  300  7 -2 \r\n?ILLEGAL QUANTITY ERROR IN 40\r\n',runtimeError:true,pokes:[40000]});
run({id:'l2-for-counted',source:'10 FOR I = 1 TO 5: PRINT I;: NEXT: PRINT I\n20 FOR I = 5 TO 1 STEP -2: PRINT I;: NEXT: PRINT I\n30 FOR I = 1 TO 2 STEP .5: PRINT I;: NEXT: PRINT I\n40 FOR I = 1 TO 10: IF I = 3 THEN I = 8\n50 PRINT I;: NEXT: PRINT I\n60 FOR I = 32765 TO 32767: PRINT I;: NEXT: PRINT I\n70 FOR I = 1 TO 3: FOR J = 1 TO 2: PRINT I * 10 + J;: NEXT J, I\n80 FOR I = 3 TO 1: PRINT I;: NEXT: PRINT I\n',expected:' 1  2  3  4  5  6 \r\n 5  3  1 -1 \r\n 1  1.5  2  2.5 \r\n 1  2  8  9  10  11 \r\n 32765  32766  32767  32768 \r\n 11  12  21  22  31  32  3  4 \r\n'});
run({id:'l2-for-counted-gosub',source:'10 FOR I=1 TO 3:GOSUB 100:NEXT:PRINT I:END\n100 FOR J=1 TO 2:PRINT I*J;:NEXT:RETURN\n',expected:' 1  2  2  4  3  6  4 \r\n'});
run({id:'l2-int-multiply-divide',source:'10 A%=7:B%=-3:C%=181:D%=0\n20 P%=A%*B%:Q%=A%*100:R%=C%*C%:S%=B%*B%\n30 T%=A%/2:U%=B%/2:V%=A%/B%:W%=32767/A%:X%=D%/5\n40 PRINT P%;Q%;R%;S%;T%;U%;V%;W%;X%\n50 DIM M%(5):I%=2:M%(I%)=A%*9:M%(3)=M%(I%)/4:PRINT M%(2);M%(3)\n60 E%=-32768:F%=E%/1:G%=E%*1:K%=E%/2:PRINT F%;G%;K%\n',expected:'-21  700  32761  9  3 -2 -3  4681  0 \r\n 63  15 \r\n-32768 -32768 -16384 \r\n'});
run({id:'l2-int-multiply-overflow',source:'10 C%=181\n20 Z%=C%*182\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-multiply-both-large',source:'10 A%=300\n20 Z%=A%*A%\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-multiply-least',source:'10 E%=-32768:H%=-1\n20 Z%=E%*H%\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-divide-zero',source:'10 A%=7:D%=0\n20 Z%=A%/D%\n',expected:'?DIVISION BY ZERO ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-int-divide-least',source:'10 E%=-32768:H%=-1\n20 Z%=E%/H%\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-poke-out-integer',source:'10 A%=40000-65536:V%=77:DIM T%(3):T%(1)=200:I%=1\n20 POKE 40000,65:POKE A%,V%:PRINT PEEK(40000);\n30 POKE 40001,T%(I%):POKE 40002,V%+1:POKE 40000+3,9:PRINT PEEK(40001);PEEK(40002);PEEK(40003);\n40 B%=40004-65536:POKE B%,255:PRINT PEEK(40004)\n50 PRINT TAB(V%);"T"\n60 POKE 40005,1.9:PRINT PEEK(40005)\n',expected:' 77  200  78  9  255 \r\n'+' '.repeat(77)+'T\r\n 1 \r\n',pokes:[40000,40001,40002,40003,40004,40005]});
run({id:'l2-poke-integer-too-large',source:'10 V%=256\n20 POKE 40000,V%\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-poke-number-too-large',source:'10 POKE 40000,300\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'l2-out-integer-negative',source:'10 V%=-1\n20 OUT 255,V%\n',expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'mb-swap',source:'10 A=1.5:B=2.5:SWAP A,B:PRINT A;B\n20 I%=3:J%=-4:SWAP I%,J%:PRINT I%;J%\n30 A$="LEFT":B$="RIGHT"+"":SWAP A$,B$:PRINT A$;" ";B$\n40 DIM N(5),M%(5),S$(3):N(1)=10:N(4)=40:SWAP N(1),N(4):PRINT N(1);N(4)\n50 M%(2)=7:K%=2:SWAP M%(K%),I%:PRINT M%(2);I%\n60 S$(0)="AA":S$(3)="ZZ":SWAP S$(0),S$(3):PRINT S$(0);S$(3)\n70 FOR P=0 TO 4:N(P)=5-P:NEXT\n80 FOR P=0 TO 3:FOR Q=0 TO 3-P:IF N(Q)>N(Q+1) THEN SWAP N(Q),N(Q+1)\n90 NEXT:NEXT:FOR P=0 TO 4:PRINT N(P);:NEXT:PRINT\n',expected:' 2.5  1.5 \r\n-4  3 \r\nRIGHT LEFT\r\n 40  10 \r\n-4  7 \r\nZZAA\r\n 1  2  3  4  5 \r\n'});
run({id:'mb-swap-kinds-differ',source:'10 A=1:B%=2:SWAP A,B%\n',failure:'TYPE MISMATCH ERROR IN 10'});
run({id:'mb-wait',source:'10 M%=1:WAIT 255,255:PRINT "A":WAIT 255,M%,254:PRINT "B"\n',expected:'A\r\nB\r\n'});
run({id:'mb-hex-constants',source:'10 PRINT &HFF;&H10;&H7FFF;&HFFFF;&H8000;&HA000;&H0;&H1B00\n20 X%=&HFF:Y%=-5:Z%=-32768:PRINT X%;Y%;Z%\n30 POKE &H9C40,65:POKE -25535,66:PRINT PEEK(40000);PEEK(40001)\n40 IF Y%<-1 THEN PRINT "NEG OK"\n50 A=5-&HFFFF:B=&H10*2:PRINT A;B\n60 Q%=Y%- -3:PRINT Q%\n',expected:' 255  16  32767 -1 -32768 -24576  0  6912 \r\n 255 -5 -32768 \r\n 65  66 \r\nNEG OK\r\n 6  32 \r\n-2 \r\n',pokes:[40000,40001]});
run({id:'mb-hex-negative-power',source:'10 A=&HFFFF:PRINT &HFFFF^2;A^2;&H8000^0;-2^2;&HFFFE*3\n20 C%=&HFFF0:D%=&HFFF0+1:PRINT C%;D%;&HFFFF+1;-&HFFFF;&H10-&HFFFF\n',expected:' 1  1  1 -4 -6 \r\n-16 -15  0  1  17 \r\n'});
run({id:'mb-hex-string',source:'10 PRINT HEX$(255);" ";HEX$(0);" ";HEX$(-1);" ";HEX$(40960);" ";HEX$(4096.9);" ";HEX$(&H1B00)\n20 A$="0X"+HEX$(65535):PRINT A$;LEN(HEX$(16))\n30 N%=26:PRINT HEX$(N%);HEX$(N%*10)\n',expected:'FF 0 FFFF A000 1000 1B00\r\n0XFFFF 2 \r\n1A104\r\n'});
run({id:'mb-hex-string-too-large',source:'10 PRINT HEX$(65536)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'mb-operators',source:'10 A%=12:B%=10:C%=-7:D%=2\n20 PRINT A% AND B%;A% OR B%;A% XOR B%;C%\\D%;C% MOD D%;7\\2;7 MOD 2\n30 X%=A% AND B%:Y%=A% OR B%:Z%=A% XOR B%:P%=C%\\D%:Q%=C% MOD D%:R%=C%/D%\n40 PRINT X%;Y%;Z%;P%;Q%;R%\n50 PRINT 10.9\\3.9;10.9 MOD 3.9;2+7 MOD 4*2;20\\3*2;-1 XOR 1;1 XOR 1 OR 2\n60 E=17:F=5:PRINT E\\F;E MOD F;E XOR F\n70 IF A% AND 4 THEN PRINT "BIT"\n80 S%=100\\7:T%=100 MOD 7:PRINT S%;T%\n',expected:' 8  14  6 -3 -1  3  1 \r\n 8  14  6 -3 -1 -4 \r\n 3  1  9  3 -2  2 \r\n 3  2  20 \r\nBIT\r\n 14  2 \r\n'});
run({id:'mb-integer-divide-zero',source:'10 A%=5:B%=0\n20 C%=A%\\B%\n',expected:'?DIVISION BY ZERO ERROR IN 20\r\n',runtimeError:true});
run({id:'mb-mod-zero',source:'10 A%=5:B%=0\n20 C%=A% MOD B%\n',expected:'?DIVISION BY ZERO ERROR IN 20\r\n',runtimeError:true});
run({id:'mb-f32-divide-zero',source:'10 A=5\n20 PRINT A\\0\n',expected:'?DIVISION BY ZERO ERROR IN 20\r\n',runtimeError:true});
run({id:'mb-f32-mod-zero',source:'10 A=5\n20 PRINT A MOD 0\n',expected:'?DIVISION BY ZERO ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-for-integer-overflow',source:'10 FOR I%=32766 TO 32767:NEXT\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'l2-defint-fn',source:'10 DEFINT A-Z:DEF FNA(X)=1\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-defint-fn-name',source:'10 DEFINT F:DEF FNF(Q)=Q*2:PRINT FNF(1.5)\n',expected:' 3 \r\n'});
run({id:'l2-def-syntax',source:'10 DEFSTX A\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-def-range-order',source:'10 DEFINT Z-A\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-def-range-letter',source:'10 DEFINT 1\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-onerror',source:'10 ON ERROR GOTO 100\n20 PRINT 1/0\n30 END\n100 PRINT "ERR";ERR;"ERL";ERL\n',expected:'ERR 11 ERL 20 \r\n'});
run({id:'l2-onerror-resume',source:'10 ON ERROR GOTO 100\n20 X=SQR(-1)\n30 PRINT "BACK":END\n100 PRINT ERR;:RESUME 30\n',expected:' 5 BACK\r\n'});
run({id:'l2-onerror-disarm',source:'10 ON ERROR GOTO 100:ON ERROR GOTO 0\n20 PRINT 1/0\n100 PRINT "BAD"\n',expected:'?DIVISION BY ZERO ERROR IN 20\r\n',runtimeError:true});
run({id:'l2-onerror-once',source:'10 ON ERROR GOTO 100\n20 PRINT 1/0\n100 PRINT "T":A(11)=1\n',expected:'T\r\n?BAD SUBSCRIPT ERROR IN 100\r\n',runtimeError:true});
run({id:'l2-onerror-rearm',source:'10 N=0:ON ERROR GOTO 100\n20 N=N+1:IF N<4 THEN PRINT 1/0\n30 PRINT "DONE";N:END\n100 ON ERROR GOTO 100:RESUME 20\n',expected:'DONE 4 \r\n'});
run({id:'l2-onerror-gosub',source:'10 ON ERROR GOTO 100:GOSUB 50:END\n50 PRINT 1/0\n100 PRINT "H":RETURN\n',expected:'H\r\n'});
run({id:'l2-onerror-for',source:'10 ON ERROR GOTO 100:FOR I=1 TO 3:IF I=2 THEN PRINT 1/0\n20 PRINT I;:NEXT:END\n100 RESUME 20\n',expected:' 1  2  3 '});
run({id:'l2-onerror-codes',source:'10 ON ERROR GOTO 100\n20 READ X\n100 PRINT ERR:ON ERROR GOTO 200:RETURN\n200 PRINT ERR:ON ERROR GOTO 300:DIM B(2):DIM B(3)\n300 PRINT ERR\n',expected:' 4 \r\n 3 \r\n 10 \r\n'});
run({id:'l2-onerror-fn',source:'10 DEF FNF(X)=1/X\n20 ON ERROR GOTO 100\n30 PRINT FNF(0)\n40 PRINT FNF(2):END\n100 PRINT ERR;ERL:RESUME 40\n',expected:' 11  30 \r\n .5 \r\n'});
run({id:'l2-onerror-fn-handler',source:'10 DEF FNF(X)=1/X\n20 ON ERROR GOTO 100\n30 PRINT FNF(0)\n100 PRINT FNF(4)\n',expected:' .25 \r\n'});
run({id:'l2-onerror-fn-parameter',source:'10 X=7:DEF FNF(X)=1/X\n20 ON ERROR GOTO 100\n30 PRINT FNF(0)\n40 PRINT X:END\n100 RESUME 40\n',expected:' 7 \r\n'});
run({id:'l2-onerror-fn-nested',source:'10 DEF FNA(X)=1/X:DEF FNB(Y)=FNA(Y)+1\n20 X=6:Y=5:ON ERROR GOTO 100\n30 PRINT FNB(0)\n40 PRINT X;Y;FNB(1):END\n100 RESUME 40\n',expected:' 6  5  2 \r\n'});
run({id:'v2-call-rom-joy',source:'10 DEF CALL JOY=ROM 5\n20 CALL JOY:PRINT REG("B")\n',expected:' 0 \r\n'});run({id:'v2-call-before-def',source:'10 CALL X\n20 DEF CALL X=ROM 5\n',expected:'?UNDEF\'D FUNCTION ERROR IN 10\r\n',runtimeError:true});run({id:'v2-call-no-service',source:'10 DEF CALL X="NOSUCH",1,0\n20 PRINT "NO"\n',expected:'?UNDEF\'D FUNCTION ERROR IN 10\r\n',runtimeError:true});run({id:'v2-call-registers',source:'10 POKE 40000,120:POKE 40001,129:POKE 40002,71:POKE 40003,35:POKE 40004,201\n20 DEF CALL ADD=40000\n30 CALL ADD,B=3,C=4,HL=1000:PRINT REG("B");REG("HL");REG("C")\n',expected:' 7  1001  4 \r\n',pokes:[40000, 40001, 40002, 40003, 40004]});run({id:'v2-call-string-address',source:'10 POKE 40000,126:POKE 40001,71:POKE 40002,201\n20 DEF CALL R=40000:A$="Z"+""\n30 CALL R,HL=A$:PRINT REG("B")\n',expected:' 90 \r\n',pokes:[40000, 40001, 40002]});run({id:'v2-call-array-address',source:'10 POKE 40000,126:POKE 40001,71:POKE 40002,201\n20 DEF CALL R=40000:DIM T%(3):T%(0)=258\n30 CALL R,HL=T%():PRINT REG("B")\n',expected:' 2 \r\n',pokes:[40000, 40001, 40002]});run({id:'v2-call-array-undimensioned',source:'10 POKE 40000,201\n20 DEF CALL R=40000\n30 CALL R,HL=U%()\n',expected:'?ILLEGAL QUANTITY ERROR IN 30\r\n',pokes:[40000],runtimeError:true});run({id:'v2-call-carry',source:'10 POKE 40000,55:POKE 40001,201\n20 DEF CALL S=40000\n30 CALL S:PRINT REG("CY")\n',expected:' 1 \r\n',pokes:[40000, 40001]});run({id:'v2-call-word-negative',source:'10 POKE 40000,201\n20 DEF CALL R=40000\n30 CALL R,DE=-1:PRINT REG("DE");REG("D")\n',expected:'-1  255 \r\n',pokes:[40000]});run({id:'v2-call-bad-register',source:'10 DEF CALL X=ROM 5\n20 CALL X,Q=1\n',compileError:'?SYNTAX ERROR IN 20'});run({id:'v2-call-long-name',source:'10 DEF CALL X="TOOLONGNAME",1,0\n',compileError:'?SYNTAX ERROR IN 10'});run({id:'v2-call-reg-name',source:'10 PRINT REG("Q")\n',compileError:'?SYNTAX ERROR IN 10'});run({id:'v2-varptr-scalar',source:'10 x = 5: a = varptr(x): print peek(a + 3)\n20 s$ = "HI": print peek(varptr(s$))\n',expected:' 64 \r\n 2 \r\n'});run({id:'v2-varptr-array',source:'10 dim m%(20): b = varptr(m%(0)): poke b, 7: print m%(0)\n20 i = 2: print varptr(m%(3)) - b; varptr(m%(i + 1)) - b\n',expected:' 7 \r\n 6  6 \r\n'});run({id:'v2-varptr-machine-code',source:'10 dim m%(20): a = varptr(m%(0))\n20 for i = 0 to 4: read b: poke a + i, b: next\n30 def call ad = a\n40 call ad, b = 3, c = 4, hl = 1000: print reg("B"); reg("HL")\n50 data 120, 129, 71, 35, 201\n',expected:' 7  1001 \r\n'});run({id:'v2-varptr-not-variable',source:'10 print varptr(5)\n',compileError:'?SYNTAX ERROR IN 10'});run({id:'v2-peek-poke',source:'10 POKE 40000,123:PRINT PEEK(40000)\n',expected:' 123 \r\n',pokes:[40000]});
run({id:'v2-poke-negative',source:'10 POKE -25536,7:PRINT PEEK(40000);PEEK(-25536)\n',expected:' 7  7 \r\n',pokes:[40000]});
run({id:'v2-peek-expression',source:'10 A=40000:POKE A+1,PEEK(A)+1:PRINT PEEK(A+1)-PEEK(A)\n',expected:' 1 \r\n',pokes:[40001]});
run({id:'v2-poke-range',source:'10 POKE 65536,1\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'v2-poke-value',source:'10 POKE 40000,256\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'v2-peek-range',source:'10 PRINT PEEK(-32769)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'v2-tab',source:'10 PRINT "AB";TAB(5);"C";TAB(2);"D"\n',expected:'AB   CD\r\n'});
run({id:'v2-tab-adjacent',source:'10 PRINT TAB(3)"X"SPC(2)"Y"\n',expected:'   X  Y\r\n'});
run({id:'v2-tab-end',source:'10 PRINT "A";SPC(3)\n20 PRINT "B"\n',expected:'A   B\r\n'});
run({id:'v2-tab-expression',source:'10 FOR I=1 TO 3:PRINT TAB(I*2);I:NEXT\n',expected:'   1 \r\n     2 \r\n       3 \r\n'});
run({id:'v2-spc-zero',source:'10 PRINT "A";SPC(0);"B"\n',expected:'AB\r\n'});
run({id:'v2-tab-range',source:'10 PRINT TAB(256)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'v2-tab-syntax',source:'10 PRINT TAB(5\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'v2-pos',source:'10 PRINT "ABC";POS(0)\n',expected:'ABC 3 \r\n'});
run({id:'v2-pos-string',source:'10 PRINT POS("X")\n',expected:' 0 \r\n'});
run({id:'v2-fre',source:'10 F=FRE(0):A$=STRING$(100,"X"):G=FRE(0)\n20 PRINT F-G;F>1000\n',expected:' 100 -1 \r\n'});
run({id:'v2-stop',source:'10 PRINT "A":STOP\n20 PRINT "B"\n',expected:'A\r\n'});
run({id:'v2-usr',source:'10 PRINT USR(0)\n',compileError:'Not implemented'});
run({id:'l2-onerror-large-line',source:'10 ON ERROR GOTO 50000\n40000 X=1/0\n50000 PRINT ERL\n',expected:' 40000 \r\n'});
run({id:'l2-err-before',source:'10 PRINT ERR;ERL\n',expected:' 0  0 \r\n'});
run({id:'l2-onerror-missing',source:'10 ON ERROR GOTO 50\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'l2-onerror-syntax',source:'10 ON ERROR 100\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-resume-alone',source:'10 RESUME\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'l2-resume-next',source:'10 RESUME NEXT\n',compileError:'?SYNTAX ERROR IN 10'});
 run({id:'math-power-zero-negative',source:'10 PRINT 0^-1\n',expected:'?DIVISION BY ZERO ERROR IN 10\r\n',runtimeError:true});
 run({id:'math-power-domain',source:'10 PRINT (-8)^.5\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
 run({id:'math-exp-overflow',source:'10 PRINT EXP(100)\n',expected:'?OVERFLOW ERROR IN 10\r\n',runtimeError:true});
 run({id:'math-exp-underflow',source:'10 PRINT EXP(-200)\n',expected:' 0 \r\n'});
 run({id:'math-log-domain',source:'10 PRINT LOG(0)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
 run({id:'math-string-arg',source:'10 PRINT SQR("A")\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
 // xorshift32 from 5A4A1234, value (s>>>8)*2^-24 (BZ-14).
 let s=0x5A4A1234>>>0;const next=()=>{s^=s<<13;s>>>=0;s^=s>>>17;s^=s<<5;s>>>=0;return (s>>>8)*2**-24;};
 const r1=next(),r2=next();const seed=x=>{const b=Buffer.alloc(4);b.writeFloatLE(Math.abs(x));let t=(b.readUInt32LE(0)^0xA5A5A5A5)>>>0;s=t||1;return next();};
 const r3=seed(-5),r4=next(),r5=next();const die=Math.floor(Math.fround(r5*6))+1;
 run({id:'math-rnd-sequence',source:'10 A=RND(1):B=RND(.5):C=RND(-5):D=RND(1):E=RND(6)\n',expected:'',expectedNumericBits:{A:bits(r1),B:bits(r2),C:bits(r3),D:bits(r4),E:bits(die)}});
 run({id:'math-rnd-dice',source:'10 FOR I=1 TO 200:R=RND(6):IF R<1 OR R>6 OR R<>INT(R) THEN PRINT "BAD";R:END\n20 NEXT:PRINT "OK"\n',expected:'OK\r\n'});}
run({id:'array-print-list',source:'10 B=1:PRINT B;A(1);C\n',expected:' 1  0  0 \r\n'});
run({id:'array-auto',source:'10 A(3)=7:PRINT A(3);A(0)\n',expected:' 7  0 \r\n'});
run({id:'array-dim',source:'10 DIM A(20):A(20)=5:PRINT A(20)\n',expected:' 5 \r\n'});
run({id:'array-two',source:'10 DIM B(2,3)\n20 FOR I=0 TO 2:FOR J=0 TO 3:B(I,J)=I*10+J:NEXT J,I\n30 PRINT B(2,3);B(1,2);B(0,0)\n',expected:' 23  12  0 \r\n'});
run({id:'array-integer',source:'10 DIM C%(4):C%(1)=-2.5:C%(2)=C%(1)*3:PRINT C%(1);C%(2)\n',expected:'-3 -9 \r\n'});
run({id:'array-nested',source:'10 A(1)=2:A(2)=9:PRINT A(A(1))\n',expected:' 9 \r\n'});
run({id:'array-floor',source:'10 A(1)=4:PRINT A(1.9)\n',expected:' 4 \r\n'});
run({id:'array-expr-subscript',source:'10 I=2:A(I+1)=6:PRINT A(3)+A(I*2-1)\n',expected:' 12 \r\n'});
run({id:'array-scalar-apart',source:'10 A=1:A(1)=2:PRINT A;A(1)\n',expected:' 1  2 \r\n'});
run({id:'array-bad-subscript',source:'10 PRINT A(11)\n',expected:'?BAD SUBSCRIPT ERROR IN 10\r\n',runtimeError:true});
run({id:'array-bad-dims',source:'10 DIM A(3):PRINT A(1,1)\n',expected:'?BAD SUBSCRIPT ERROR IN 10\r\n',runtimeError:true});
run({id:'array-dim-bound',source:'10 DIM A(3):A(4)=1\n',expected:'?BAD SUBSCRIPT ERROR IN 10\r\n',runtimeError:true});
run({id:'array-negative',source:'10 PRINT A(-1)\n',expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'array-int-index-offset',
 source:'10 DIM A%(3):I%=1:B%=7\n20 A%(I%+2)=B%:B%=A%(I%+2):A%(I%-1)=B%\n30 B%=A%(I%-1):PRINT B%\n',
 expected:' 7 \r\n',mustOmit:['wrd']});
run({id:'array-int-index-offset-bounds',
 source:'10 DIM A%(3):I%=2\n20 A%(I%+2)=7\n',
 expected:'?BAD SUBSCRIPT ERROR IN 20\r\n',runtimeError:true});
for(const [id,initial,op] of [['positive','32767','+'],['negative','-32768','-']])
 run({id:'array-int-index-offset-overflow-'+id,
  source:`10 DIM A%(3):I%=${initial}\n20 B%=A%(I%${op}1)\n`,
  expected:'?ILLEGAL QUANTITY ERROR IN 20\r\n',runtimeError:true});
run({id:'array-int-index-offset-fallback',
 source:'10 DIM A%(2):I%=1\n20 A%(I%+.5)=3:B%=A%(I%+1-1):PRINT B%\n',
 expected:' 3 \r\n'});
// Range analysis (src/range.asm to src/rgwide.asm): compound integer
// assignments compiled from proven ranges. Values come from
// tools/range-pipeline.mjs's reference, which matches the expression path.
const rangeNum=n=>(n<0?'':' ')+n+' ';
const rangeIn=[-32768,-7,-4,-1,0,3,4,32767],rangeSeeds=[[-8191,-16381,-4098],[0,0,-2],[0,1,-2],[1,3,-2],[1,3,-2],[1,4,-2],[2,5,-2],[8192,16386,4093]];
// The bytes between LD HL,(I%) and LD (A%),HL, as the host lowers them.
const rangeCode=(seq,n=1)=>a=>{const b=Buffer.from(a.read('HELLO.COM')),q=Buffer.from(seq);let c=0;for(let i=b.indexOf(0x2A);i>=0;i=b.indexOf(0x2A,i+1))if(Buffer.compare(b.subarray(i+3,i+3+q.length),q)===0&&b[i+3+q.length]===0x22)c++;assert.equal(c,n,'range code sequences');};
const RANGE_Q4=[0xCB,0x7C,0x28,3,0x23,0x23,0x23,0xCB,0x2C,0xCB,0x1D,0xCB,0x2C,0xCB,0x1D,0x23];
run({id:'range-seeds',
 source:'10 FOR K%=1 TO 8:READ I%:A%=(I%\\4)+1:B%=(I%\\2)+3:C%=(I%\\8)-2:PRINT A%;B%;C%:NEXT K%\n20 DATA '+rangeIn.join(',')+'\n',
 expected:rangeSeeds.map(r=>r.map(rangeNum).join('')+'\r\n').join(''),afterCheck:rangeCode(RANGE_Q4),mustOmit:['wrd']});
run({id:'range-byte-dividend',
 source:'10 I%=-300:A%=(I%\\256+128)\\2:B%=(I%\\256+127)\\2:PRINT A%;B%\n',
 expected:' 63  63 \r\n',mustOmit:['wrd'],
 afterCheck:rangeCode([0xCB,0x7C,0x28,4,0x11,0xFF,0,0x19,0x6C,0x7C,0x17,0x9F,0x67,0x11,128,0,0x19,0xCB,0x3D])});
run({id:'range-self',
 source:'10 I%=-32768:I%=(I%\\4)+1:PRINT I%:I%=32767:I% = ( I% \\ 4 ) + 1:PRINT I%\n',
 expected:'-8191 \r\n 8192 \r\n',afterCheck:rangeCode(RANGE_Q4,2)});
run({id:'range-continue',
 source:'10 I%=7:A%=(I%\\4)+1:C=A%/4:PRINT A%;C\n20 IF I%>0 THEN B%=(I%\\4)+1 ELSE B%=9\n30 PRINT B%\n',
 expected:' 2  .5 \r\n 2 \r\n',afterCheck:rangeCode(RANGE_Q4,2)});
run({id:'range-store-range',
 source:'10 I%=-32768:A%=(I%\\2)*-2\n',
 expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
run({id:'range-fallback',
 source:'10 I%=-7:D%=4:X=-7\n20 A%=(I%\\4)+1:B%=(I%/4)+1:C%=(I%\\D%)+1:E%=(X\\4)+1:F%=(I%\\3)+1:G%=I%*2-I%:PRINT A%;B%;C%;E%;F%;G%\n',
 expected:' 0 -1  0  0 -1 -7 \r\n',afterCheck:rangeCode(RANGE_Q4,1)});
// A wide region: CAVERNS.BAS's room exit and score, computed in 24 bits
// and checked once, LD A,H, RLA, SBC A,A, CP C, JP NZ. 16000*4 passes a
// word on the way to 31997; 20000*2 does too.
const rangeWide=n=>a=>{const b=Buffer.from(a.read('HELLO.COM')),q=Buffer.from([0x7C,0x17,0x9F,0xB9,0xC2]);let c=0;for(let i=b.indexOf(q);i>=0;i=b.indexOf(q,i+1))c++;assert.equal(c,n,'24-bit checks');};
run({id:'range-wide',
 source:'10 FOR K%=1 TO 7:READ R%,C%:E%=R%*4+C%-3:S%=C%+R%*2:PRINT E%;S%:NEXT K%\n20 R%=20000:C%=-32000:S%=C%+R%*2:PRINT S%\n30 DATA 12,3,-5,7,8191,2,-8192,3,0,32767,100,-32768,16000,-32000\n',
 expected:[[48,27],[-16,-3],[32763,16384],[-32768,-16381],[32764,32767],[-32371,-32568],[31997,0],[8000]].map(r=>r.map(rangeNum).join('')+'\r\n').join(''),
 afterCheck:rangeWide(3),mustOmit:['wrd']});
run({id:'range-wide-store',
 source:'10 R%=8191:C%=8:E%=R%*4+C%-3:PRINT E%\n',
 expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
// Integer conditions and logic: relations and AND, OR, XOR and NOT in
// IF and in integer assignments. An IF's AND of relations jumps to its
// false branch once per relation; OR combines truths in A.
run({id:'range-if',
 source:'10 FOR K%=1 TO 6:READ I%,J%\n20 IF I%=255 AND J%=21 THEN PRINT "A"; ELSE PRINT "a";\n30 IF I%<>1 AND I%<>4 AND I%<>6 THEN PRINT "B"; ELSE PRINT "b";\n40 IF I%=0 OR J%<230 THEN PRINT "C"; ELSE PRINT "c";\n50 IF NOT I%>J% THEN PRINT "D";\n60 IF J% THEN IF I%\\2>=J% THEN PRINT "E";\n70 PRINT:NEXT K%\n80 DATA 255,21,4,-32768,0,230,6,32767,1,229,-7,0\n',
 expected:'ABCE\r\nabCE\r\naBCD\r\nabcD\r\nabCD\r\naBCD\r\n',
 afterCheck:a=>{const b=Buffer.from(a.read('HELLO.COM'));let c=0;for(let i=b.indexOf(0xC2);i>=0;i=b.indexOf(0xC2,i+1))c++;assert.ok(c>=2,'JP NZ chain');},mustOmit:['wrd']});
run({id:'range-if-goto',
 source:'10 I%=3:J%=4\n20 IF I%<J% AND J%>0 THEN 50\n30 PRINT "NO":END\n50 IF I%=3 OR I%=5 GOTO 70\n60 PRINT "NO":END\n70 PRINT "YES"\n',
 expected:'YES\r\n',mustOmit:['wrd']});
run({id:'range-logic-let',
 source:'10 I%=-6:J%=5\n20 A%=I%>J%:B%=I% AND 7:C%=I% OR J%:D%=NOT I%:E%=(I%<0) OR (J%=1):F%=(I%+1) AND J%:PRINT A%;B%;C%;D%;E%;F%\n',
 expected:' 0  2 -1  5 -1  1 \r\n',mustOmit:['wrd']});
run({id:'range-logic-store',
 source:'10 I%=32767:J%=1:A%=(I%+J%) AND 7\n',
 expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
// A function inside a recorded value stops the recording before any
// code is emitted, so the statement takes the existing path.
run({id:'range-function-fallback',
 source:'10 I%=256:J%=PEEK(I%)\n20 IF PEEK(I%)<>J% THEN PRINT "NO":END\n30 IF PEEK(I%)=J% AND I%>0 THEN PRINT "YES";\n40 A%=PEEK(I%)+1-J%:B%=LEN("AB")*2:PRINT A%;B%\n',
 expected:'YES 1  4 \r\n'});
// Integer elements in recorded values: AR_ONE checks each subscript.
run({id:'range-elem',
 source:'10 DIM P%(8),A%(5):P%(8)=-1:A%(1)=2:A%(3)=4:I%=3:J%=1\n20 IF P%(8)=-1 OR P%(8)=I% THEN PRINT "A";\n30 IF A%(I%)=4 AND A%(J%)=2 THEN PRINT "B";\n40 B%=A%(I%-2)*2+J%:C%=A%(A%(J%)+1)+P%(8):D%=J%+A%(3):PRINT B%;C%;D%\n',
 expected:'AB 5  3  5 \r\n',mustOmit:['wrd']});
// A sum of two elements is computed in 24 bits: the left element's
// sign byte must be kept with its value while the right one is read.
run({id:'range-elem-wide',
 source:'10 DIM A%(3):A%(1)=2:A%(2)=-3:A%(3)=32767:I%=3\n20 PRINT A%(1)+A%(2);A%(3)+A%(3);A%(I%)-A%(2)*2;-A%(1)+A%(I%)\n30 X%=A%(1)+A%(2):Y%=A%(1)-A%(3)+A%(3):PRINT X%;Y%\n',
 expected:'-1  65534  32773  32765 \r\n-1  2 \r\n'});
run({id:'range-elem-bound',
 source:'10 DIM A%(3):I%=4:B%=A%(I%)+1\n',
 expected:'?BAD SUBSCRIPT ERROR IN 10\r\n',runtimeError:true});
run({id:'range-elem-negative',
 source:'10 DIM A%(3):I%=-1:IF A%(I%+0)=0 OR I%=0 THEN PRINT "X"\n',
 expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
// \ and MOD by the runtime's I16IDV and I16MOD: truncation, the
// dividend's sign, a zero divisor and -32768 \ -1.
run({id:'range-divmod',
 source:'10 I%=-7:J%=2:K%=0\n20 A%=I%\\3+1:B%=I%\\J%:C%=I% MOD 3:D%=I% MOD J%+K%:E%=(I%+J%) MOD 10:F%=I%\\-4+K%:PRINT A%;B%;C%;D%;E%;F%\n',
 expected:'-1 -3 -1 -1 -5  1 \r\n',mustOmit:['wrd']});
run({id:'range-divzero',
 source:'10 I%=5:J%=0:A%=I%\\J%+1\n',
 expected:'?DIVISION BY ZERO ERROR IN 10\r\n',runtimeError:true});
run({id:'range-div-quantity',
 source:'10 I%=-32768:J%=-1:A%=I%\\J%+1\n',
 expected:'?ILLEGAL QUANTITY ERROR IN 10\r\n',runtimeError:true});
// f32 assignments without slots (src/f32let.asm): the right operand by
// its address, the left one in a temporary, X = X op b in place.
run({id:'range-f32-let',
 source:'10 Y=1.5:Z=2.25:W=-3.75:I%=7\n20 X=Y+Z:PRINT X:X=Y*Z:PRINT X:X=Y+Z*W:PRINT X\n30 X=Y+1:PRINT X:X=Y+I%:PRINT X:X=X+Y:PRINT X:X=-Y-Z/W:PRINT X:X=1/3:PRINT X\n',
 expected:' 3.75 \r\n 3.375 \r\n-6.9375 \r\n 2.5 \r\n 8.5 \r\n 10 \r\n-.9 \r\n .3333333 \r\n'});
run({id:'range-f32-divzero',
 source:'10 Y=1.5:X=2:X=X/(Y-Y)\n',
 expected:'?DIVISION BY ZERO ERROR IN 10\r\n',runtimeError:true});
run({id:'range-f32-overflow',
 source:'10 ON ERROR GOTO 100:Y=3E38:X=1:X=Y*Y:PRINT "NO":END\n100 PRINT ERR;X\n',
 expected:' 6  1 \r\n'});
run({id:'range-malformed',source:'10 I%=1:A%=(I%\\4)+\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'range-malformed-tail',source:'10 I%=1:A%=(I%\\4)+1)\n',compileError:'Not implemented'});
run({id:'array-redim',source:'10 DIM A(3)\n20 DIM A(3)\n',expected:"?REDIM'D ARRAY ERROR IN 20\r\n",runtimeError:true});
run({id:'array-redim-auto',source:'10 A(1)=1:DIM A(5)\n',expected:"?REDIM'D ARRAY ERROR IN 10\r\n",runtimeError:true});
run({id:'array-out-of-memory',source:'10 DIM A(30000)\n',expected:'?OUT OF MEMORY ERROR IN 10\r\n',runtimeError:true});
run({id:'array-dim-list',source:'10 DIM A(2),B%(3),C$(4),D\n20 B%(3)=7:PRINT B%(3);D\n',expected:' 7  0 \r\n'});
run({id:'array-gosub-frames',source:'10 DIM A(100):FOR I=1 TO 3:GOSUB 30:NEXT:PRINT A(3)\n20 END\n30 A(I)=I*I:RETURN\n',expected:' 9 \r\n'});
run({id:'array-syntax',source:'10 PRINT A(1\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'array-empty',source:'10 PRINT A()\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'array-string-value',source:'10 A=1:PRINT A$(1);"|"\n',expected:'|\r\n'});
run({id:'int-read-gosub-forms',source:"10 A%=5:B%=-3:C%=32767:D%=-32768\n20 PRINT A%;B%;C%;D%;A%+B%;A%*2.5;-A%\n30 GOSUB 100:PRINT \"BACK\";A%\n40 IF A%=5 THEN GOSUB 100:PRINT \"IF\";A%\n50 FOR I%=1 TO 3:ON I% GOSUB 110,120,130:NEXT\n60 GOSUB 200\n70 PRINT \"R\";R%;S\n80 X=A%:Y=B%/2:PRINT X;Y;ABS(B%);SGN(D%)\n90 END\n100 A%=A%+1:RETURN\n110 PRINT \"ONE\";:RETURN\n120 PRINT \"TWO\";:RETURN\n130 PRINT \"THREE\":RETURN\n200 R%=7:S=R%*R%:GOSUB 210:RETURN\n210 PRINT \"DEEP\";R%:RETURN\n",expected:" 5 -3  32767 -32768  2  12.5 -5 \r\nBACK 6 \r\nONETWOTHREE\r\nDEEP 7 \r\nR 7  49 \r\n 6 -1.5  3 -1 \r\n"});
run({id:'gosub-context-line',source:"10 GOSUB 100:PRINT 1/0\n100 RETURN\n",expected:"?DIVISION BY ZERO ERROR IN 10\r\n",runtimeError:true});
run({id:'gosub-on-error-erl',source:"10 ON ERROR GOTO 100\n20 GOSUB 200\n30 PRINT \"AFTER\";ERL:END\n100 PRINT \"ERR\";ERR;ERL:RESUME 30\n200 PRINT 1/0:RETURN\n",expected:"ERR 11  200 \r\nAFTER 200 \r\n"});
run({id:'for-constant-forms',source:"10 FOR I%=1 TO 3:PRINT I%;:NEXT:PRINT\n20 FOR J%=5 TO 2:PRINT \"ONCE\";J%:NEXT\n40 FOR L%=0 TO 0:PRINT \"Z\";L%:NEXT\n80 FOR N%=2 TO 4 STEP 2:PRINT N%;:NEXT:PRINT\n90 FOR O%=1 TO 2.5:PRINT O%;:NEXT:PRINT\n100 FOR P%= 3 TO  4 :PRINT P%;:NEXT:PRINT\n110 FOR Q%=1TO2:PRINT Q%;:NEXT Q%:PRINT\n120 FOR R=1 TO 2:PRINT R;:NEXT:PRINT\n130 IF 1 THEN FOR S%=1 TO 2:PRINT S%;:NEXT:PRINT\n140 FOR T%=1 TO 3:FOR U%=1 TO 2:PRINT T%*U%;:NEXT U%,T%:PRINT\n150 FOR V%=7 TO 9\n160 PRINT V%;\n170 NEXT V%:PRINT V%\n",expected:" 1  2  3 \r\nONCE 5 \r\nZ 0 \r\n 2  4 \r\n 1  2 \r\n 3  4 \r\n 1  2 \r\n 1  2 \r\n 1  2 \r\n 1  2  2  4  3  6 \r\n 7  8  9  10 \r\n"});
run({id:'for-constant-start-range',source:"10 FOR I%=40000 TO 1:NEXT\n",expected:"?ILLEGAL QUANTITY ERROR IN 10\r\n",runtimeError:true});
run({id:'for-once',source:'10 FOR I=2 TO 1:PRINT I:NEXT\n',expected:' 2 \r\n'});
run({id:'for-final-value',source:'10 FOR I=1 TO 2:NEXT I:PRINT I\n',expected:' 3 \r\n'});
run({id:'for-count',source:'10 FOR I=1 TO 3\n20 PRINT I;\n30 NEXT\n',expected:' 1  2  3 '});
run({id:'for-step-down',source:'10 FOR I=3 TO 1 STEP -1:PRINT I;:NEXT\n',expected:' 3  2  1 '});
run({id:'for-step-half',source:'10 FOR I=0 TO 1 STEP .5:PRINT I;:NEXT\n',expected:' 0  .5  1 '});
run({id:'for-step-zero',source:'10 FOR I=1 TO 1 STEP 0:PRINT I;:NEXT\n',expected:' 1 '});
run({id:'for-nested',source:'10 FOR I=1 TO 2:FOR J=1 TO 2:PRINT I*10+J;:NEXT J,I\n',expected:' 11  12  21  22 '});
run({id:'for-nested-bare',source:'10 FOR I=1 TO 2\n20 FOR J=1 TO 2\n30 PRINT J;\n40 NEXT\n50 NEXT\n',expected:' 1  2  1  2 '});
run({id:'for-reenter',source:'10 FOR I=1 TO 2:FOR J=1 TO 2:NEXT:FOR J=5 TO 6:PRINT J;:NEXT:NEXT\n',expected:' 5  6  5  6 '});
run({id:'for-next-outer',source:'10 FOR I=1 TO 2:FOR J=1 TO 9:NEXT I:PRINT J\n',expected:' 1 \r\n'});
run({id:'for-without',source:'10 NEXT\n',expected:'?NEXT WITHOUT FOR ERROR IN 10\r\n',runtimeError:true});
run({id:'for-without-var',source:'10 FOR I=1 TO 2:NEXT J\n',expected:'?NEXT WITHOUT FOR ERROR IN 10\r\n',runtimeError:true});
run({id:'for-gosub-scope',source:'10 FOR I=1 TO 2:GOSUB 30:NEXT:END\n30 NEXT\n',expected:'?NEXT WITHOUT FOR ERROR IN 30\r\n',runtimeError:true});
run({id:'for-integer',source:'10 FOR I%=1 TO 2:PRINT I%;:NEXT\n',expected:' 1  2 '});
run({id:'for-string',source:'10 FOR A$=1 TO 2\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'for-no-to',source:'10 FOR I=1\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'for-if-exit',source:'10 FOR I=1 TO 9:IF I=3 THEN 30\n20 NEXT\n30 PRINT I\n',expected:' 3 \r\n'});

run({id:'control-forward',source:'10 GOTO30\n20 PRINT "BAD"\n30 PRINT "FORWARD"\n',expected:'FORWARD\r\n',selectedRuntime:POSTFIX.console});
run({id:'control-backward',source:'10 GOTO30\n20 PRINT "BACK":END\n30 GOTO20\n',expected:'BACK\r\n'});
run({id:'control-go-to',source:'10 GO TO20\n20 PRINT "SPACED"\n',expected:'SPACED\r\n'});
run({id:'control-undefined',source:'10 GOTO999\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'control-no-target-digits',source:'10 GOTO )\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'control-target-overflow',source:'10 GOTO64000\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'control-large-source-line',source:'63999 GOTO999\n',compileError:"?UNDEF'D STATEMENT ERROR IN 63999"});
run({id:'control-unreached-target',source:'10 END:GOTO999\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'control-unreached-target-syntax',source:'10 END:GOTO64000\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'control-rem-line-alias',source:'10 GOTO20\n20 REM :PRINT "BAD"\n30 PRINT "DONE"\n',expected:'DONE\r\n'});
run({id:'control-rem-omits-module',source:'10 REM GOTO999:PRINT "BAD"\n20 PRINT "SAFE"\n',expected:'SAFE\r\n',selectedRuntime:POSTFIX.console});
run({id:'control-tab-target',source:'10 GOTO\t20\n20 PRINT "TAB OK"\n',expected:'TAB OK\r\n'});
run({id:'control-tab-go-to',source:'10 GO\tTO20\n20 PRINT "TAB OK"\n',expected:'TAB OK\r\n'});
run({id:'control-negative-target',source:'10 GOTO-1\n20 END\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'control-tab-line-header',source:'\t1\t0 PRINT\t"PROFILE"\n',expected:'PROFILE\r\n'});
run({id:'control-error-prefix',source:'10 PRINT "A";:GOTO999\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'control-zero-source-line',source:'0 GOTO999\n',compileError:"?UNDEF'D STATEMENT ERROR IN 0"});
// Integration checks exercise token dispatch through native BAZC.COM.
run({id:'control-token-question',source:'10 ?"QUESTION"\n',expected:'QUESTION\r\n'});
run({id:'control-token-adjacent',source:'10 PRINT"A":?"B":END\n',expected:'A\r\nB\r\n'});
run({id:'control-token-quoted',source:'10 PRINT"GOTO REM DATA ? end":END\n',expected:'GOTO REM DATA ? end\r\n'});
run({id:'control-token-rem-raw',source:'10 REMlowerCase:PRINT"BAD"\n20 ?"SAFE"\n',expected:'SAFE\r\n',selectedRuntime:POSTFIX.console});
run({id:'control-token-open-quote',source:'10 PRINT"REM:GOTO?\n',expected:'REM:GOTO?\r\n'});
run({id:'control-token-data-raw',source:'10 DATA PRINT,REM:PRINT"OK"\n20 READ A$,B$:PRINT A$;B$\n',expected:'OK\r\nPRINTREM\r\n'});
run({id:'control-token-identifier-refusal',source:'10 XPRINT"BAD"\n',failure:'Not implemented'});
run({id:'control-gosub-unbalanced',source:'10 GOSUB20\n20 END\n',expected:''});
run({id:'control-context-statements',source:'10 PRINT"A";"B";:PRINT"C":GOTO30\n20 PRINT"BAD"\n30 END\n',expected:'ABC\r\n',expectedContexts:[{line:10,statement:0},{line:10,statement:1},{line:10,statement:2},{line:30,statement:0}]});
run({id:'control-context-rem-alias',source:'10 GOTO20\n20 REM raw\n30 PRINT"OK":END\n',expected:'OK\r\n',expectedContexts:[{line:10,statement:0},{line:30,statement:0},{line:30,statement:1}]});
run({id:'control-gosub-same-line',source:'10 GOSUB100:PRINT"DONE":END\n100 PRINT"SUB":RETURN\n',expected:'SUB\r\nDONE\r\n'});
run({id:'control-gosub-next-line',source:'10 GOSUB100\n20 PRINT"DONE":END\n100 PRINT"SUB":RETURN\n',expected:'SUB\r\nDONE\r\n'});
run({id:'control-gosub-nested',source:'10 GOSUB100:PRINT"M":END\n100 PRINT"A";:GOSUB200:PRINT"B";:RETURN\n200 PRINT"X";:RETURN\n',expected:'AXBM\r\n'});
run({id:'control-gosub-backward',source:'0 GOTO100\n10 PRINT"SUB":RETURN\n100 GOSUB10:END\n',expected:'SUB\r\n'});
run({id:'control-gosub-undefined',source:'10 GOSUB999\n',compileError:"?UNDEF'D STATEMENT ERROR IN 10"});
run({id:'control-gosub-overflow',source:'10 GOSUB64000\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'control-return-empty',source:'63999 RETURN\n',expected:'?RETURN WITHOUT GOSUB ERROR IN 63999\r\n',runtimeError:true});
run({id:'control-return-syntax-first',source:'10 RETURN )\n',compileError:'?SYNTAX ERROR IN 10'});
run({id:'control-return-unreached',source:'10 END:RETURN\n',expected:''});
run({id:'control-gosub-quoted-tail',source:'10 GOSUB100"x:y":PRINT"DONE":END\n100 RETURN\n',expected:'DONE\r\n'});
run({id:'control-gosub-raw-rem-tail',source:'10 GOSUB100REM:PRINT"BAD"\n100 RETURN\n',failure:'Not implemented'});
run({id:'control-gosub-recursive-OOM',source:'10 GOSUB10:END\n',expected:'?OUT OF MEMORY ERROR IN 10\r\n',runtimeError:true,controlExhaustion:true});
// Native startup at exact free-control boundaries in the smaller TPA.
// Source records of 3 or 4 bytes: GOSUB+END 22, RETURN 7, entry/footer 13.
// Each PRINT adds 6 bytes plus text; the filler preserves exact free bytes.
for(const free of [0,6,7]){let runtime=POSTFIX.control+3,logical=0xb6e4-0x100-768-free,base=runtime+16+7+13,padding=logical-base,count=Math.floor(padding/206),tail=padding%206;if(tail<6){count--;tail+=206;}assert.ok(tail>=6&&tail-6<=230);let source='10 GOSUB100:END\n100 RETURN\n';for(let i=0;i<count;i++)source+=`${1000+i} PRINT "${'X'.repeat(200)}"\n`;source+=`${1000+count} PRINT "${'X'.repeat(tail-6)}"\n`;const row=run({id:'arena-free-'+free,profile:'four-g8m',maxCycles:1000000000,source,expected:free<7?'?OUT OF MEMORY ERROR IN 10\r\n':'',runtimeError:free<7,controlExhaustion:free<7});if(row){assert.equal(row.logicalImageBytes,logical);assert.equal(row.tpaCeiling-768-(row.logicalImageBytes+0x100),free);assert.equal(row.fresh.controlPeakEnd,row.logicalImageBytes+0x100+768+(free>=7?7:0));}}
run({id:'string-literal-assignment',source:'10 A$="HELLO":PRINT A$\n',expected:'HELLO\r\n',expectedSymbols:1,expectedVariables:{'A$':'HELLO'}});
run({id:'string-explicit-lowercase',source:'10 let message$="MiXeD":print me$\n',expected:'MiXeD\r\n',expectedSymbols:1,expectedVariables:{'ME$':'MiXeD'}});
run({id:'string-two-character-alias',source:'10 ABCD$="ALIAS":PRINT AB$\n',expected:'ALIAS\r\n',expectedSymbols:1,expectedVariables:{'AB$':'ALIAS'}});
run({id:'string-default-empty',source:'10 PRINT A$\n',expected:'\r\n',expectedSymbols:1,expectedVariables:{'A$':''}});
run({id:'string-copy-empty',source:'10 B$=A$:PRINT B$\n',expected:'\r\n',expectedSymbols:2,expectedVariables:{'A$':'','B$':''}});
run({id:'string-copy-alias-reassign',source:'10 A$="OLD":B$=A$:A$="NEW":PRINT A$;B$\n',expected:'NEWOLD\r\n',expectedSymbols:2,expectedVariables:{'A$':'NEW','B$':'OLD'}});
run({id:'string-self-copy',source:'10 A$="SELF":A$=A$:PRINT A$\n',expected:'SELF\r\n',expectedSymbols:1,expectedVariables:{'A$':'SELF'}});
run({id:'string-empty-literal',source:'10 A$="":PRINT A$\n',expected:'\r\n',expectedSymbols:1,expectedVariables:{'A$':''}});
run({id:'string-adjacent-items',source:'10 A$="X":PRINT"<"A$">"\n',expected:'<X>\r\n',expectedSymbols:1,expectedVariables:{'A$':'X'}});
run({id:'string-gosub-write',source:'10 GOSUB100:PRINT A$:END\n100 A$="SUB":RETURN\n',expected:'SUB\r\n',expectedSymbols:1,expectedVariables:{'A$':'SUB'}});
run({id:'string-unreached-assignment',source:'10 GOTO30\n20 A$="NEVER"\n30 PRINT A$\n',expected:'\r\n',expectedSymbols:1,expectedVariables:{'A$':''}});
run({id:'string-read-before-write',source:'10 PRINT A$\n20 A$="LATE"\n30 PRINT A$\n',expected:'\r\nLATE\r\n',expectedSymbols:1,expectedVariables:{'A$':'LATE'}});
run({id:'string-ordinary-ST-suffix',source:'10 STUFF$="ORDINARY":PRINT ST$\n',expected:'ORDINARY\r\n',expectedSymbols:1,expectedVariables:{'ST$':'ORDINARY'}});
for(const name of ['TI$','TIMER$'])run({id:'string-ordinary-timer-'+name,source:'10 '+name+'="123456":PRINT TI$\n',expected:'123456\r\n'});
run({id:'string-source-whitespace',source:'10 A \tB $ = "SPACES":PRINT AB$\n',expected:'SPACES\r\n',expectedSymbols:1,expectedVariables:{'AB$':'SPACES'}});
run({id:'string-unclosed-literal',source:'10 A$="OPEN\n20 PRINT A$\n',expected:'OPEN\r\n',expectedSymbols:1,expectedVariables:{'A$':'OPEN'}});
run({id:'string-reverse-name-order',source:'10 Z$="Z":A$="A":Y$=Z$:B$=A$:PRINT Z$;A$;Y$;B$\n',expected:'ZAZA\r\n',expectedSymbols:4,expectedVariables:{'A$':'A','B$':'A','Y$':'Z','Z$':'Z'}});
for(const [id,source]of [['array','10 A$(0)="X"\n'],['concatenation','10 A$="A"+"B"\n']])run({id:'string-now-'+id,source,expected:''});
const scalarNames=Array.from({length:256},(_,i)=>String.fromCharCode(65+Math.floor(i/10))+(i%10)+'$');run({id:'string-256-scalars',source:scalarNames.map((n,i)=>`${i+1} ${n}="V"`).join('\n')+'\n300 PRINT '+scalarNames.at(-1)+'\n',expected:'V\r\n',expectedSymbols:256});
run({id:'string-255-byte-assignment',source:'10 A$="'+'X'.repeat(247)+'"\n20 PRINT A$\n',expected:('X'.repeat(80)+'\r\n').repeat(3)+'X'.repeat(7)+'\r\n',expectedSymbols:1,expectedVariables:{'A$':'X'.repeat(247)}});
const strProfileSource='10 A$="PROFILE":PRINT A$\n',strLarge=run({id:'string-profile-starter',source:strProfileSource,expected:'PROFILE\r\n',expectedSymbols:1,expectedVariables:{'A$':'PROFILE'}}),strSmall=run({id:'string-profile-small',profile:'four-g8m',source:strProfileSource,expected:'PROFILE\r\n',expectedSymbols:1,expectedVariables:{'A$':'PROFILE'}});if(strLarge&&strSmall)assert.equal(strLarge.generatedSha256,strSmall.generatedSha256,'string binding independent of TPA/card profile');
run({id:'string-TI-array',source:'10 TI$(0)="X":PRINT TI$(0)\n',expected:'X\r\n'});
run({id:'string-ordinary-TI-integer',source:'10 TI%=1:PRINT TI%\n',expected:' 1 \r\n'});
const combinedSource=Array.from({length:2048},(_,i)=>`${i+1} ${i<256?scalarNames[i]+'="V"':'END'}`).join('\n')+'\n';run({id:'capacity-2048-lines-256-scalars',profile:'four-g8m',maxCycles:1000000000,source:combinedSource,expected:'',expectedSymbols:256,expectedVariables:Object.fromEntries(scalarNames.map(n=>[n,'V']))});
for(const c of JSON.parse(readFileSync(new URL('../test/deferred-syntax-cases.json',import.meta.url))))run(c);

const numericFirst=run({id:'numeric-literal',source:'10 PRINT 2\n',expected:' 2 \r\n',expectedSymbols:0});
run({id:'numeric-negative',source:'10 PRINT -.1\n',expected:'-.1 \r\n'});
run({id:'numeric-zero-signs',source:'10 PRINT -0;--0;-1E-999\n',expected:' 0  0  0 \r\n'});
run({id:'numeric-unary-chains',source:'10 PRINT ++1;--1;+-1;-+1;---1\n',expected:' 1  1 -1 -1 -1 \r\n'});
run({id:'numeric-adjacent-print',source:'10 PRINT ."A"..5:PRINT "X"1\n',expected:' 0 A 0  .5 \r\nX 1 \r\n'});
run({id:'numeric-spaces-join',source:'10 PRINT 1 2;1 E - 2\n',expected:' 12  .01 \r\n'});
run({id:'numeric-display-ties',source:'10 PRINT 1.0078125;1.0234375\n',expected:' 1.007812  1.023438 \r\n'});
run({id:'numeric-display-scientific',source:'10 PRINT 10000000;.001\n',expected:' 1E+07  1E-03 \r\n'});
run({id:'numeric-let',source:'10 LET A=2:PRINT A\n',expected:' 2 \r\n',expectedSymbols:1,expectedNumericBits:{A:0x40000000}});
run({id:'numeric-copy',source:'10 ABCD=2:B=AB:PRINT B;AB\n',expected:' 2  2 \r\n',expectedSymbols:2,expectedNumericBits:{AB:0x40000000,B:0x40000000}});
run({id:'numeric-default-zero',source:'10 PRINT A\n',expected:' 0 \r\n',expectedSymbols:1,expectedNumericBits:{A:0}});
run({id:'numeric-mixed-kinds',source:'10 A=2:A$="S":PRINT A$;A\n',expected:'S 2 \r\n',expectedSymbols:2,expectedVariables:{'A$':'S'},expectedNumericBits:{A:0x40000000}});
run({id:'numeric-string-target',source:'10 LET A$=2\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'numeric-string-source',source:'10 A="S"\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'numeric-overflow-prefix',source:'10 PRINT"A";1E999\n',compileError:'?OVERFLOW ERROR IN 10'});
run({id:'numeric-overflow-before-type',source:'10 A$=1E999\n',compileError:'?OVERFLOW ERROR IN 10'});
run({id:'numeric-overflow-unreached',source:'10 GOTO30\n20 PRINT 1E999\n30 PRINT"OK"\n',compileError:'?OVERFLOW ERROR IN 20'});
run({id:'numeric-control',source:'10 GOSUB100:PRINT A:END\n100 A=2:RETURN\n',expected:' 2 \r\n',expectedNumericBits:{A:0x40000000}});
run({id:'numeric-ST-default',source:'10 PRINT ST:PRINT ST$\n',expected:' 0 \r\n\r\n',expectedNumericBits:{ST:0},expectedVariables:{'ST$':''}});
run({id:'numeric-ST-ordinary',source:'10 STUFF=1E999\n',compileError:'?OVERFLOW ERROR IN 10'});
run({id:'numeric-ST-variable',source:'10 ST=2:FOR ST=1 TO 2:NEXT:PRINT ST\n',expected:' 3 \r\n'});
run({id:'numeric-ordinary-TI',source:'10 TI=5:PRINT TI\n',expected:' 5 \r\n'});

run({id:'numeric-typed-self-copy',source:'10 AB=2:AB$="S":CD=AB:CD$=AB$:AB=AB:AB$=AB$:PRINT CD$;CD\n',expected:'S 2 \r\n',expectedNumericBits:{AB:0x40000000,CD:0x40000000},expectedVariables:{'AB$':'S','CD$':'S'}});
run({id:'numeric-name-type-string-source',source:'10 A$="S":B=A$\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'numeric-name-type-number-source',source:'10 A=2:B$=A\n',compileError:'?TYPE MISMATCH ERROR IN 10'});
run({id:'numeric-nested-control',source:'10 A=1:GOSUB100:PRINT A:END\n100 PRINT A;:A=2:GOSUB200:RETURN\n200 A=3:PRINT A;:RETURN\n',expected:' 1  3  3 \r\n',expectedNumericBits:{A:0x40400000}});
run({id:'numeric-control-oom',source:'10 GOSUB10\n20 PRINT 1\n',expected:'?OUT OF MEMORY ERROR IN 10\r\n',runtimeError:true,controlExhaustion:true});
run({id:'numeric-long-leading-zeros',source:'10 PRINT '+'0'.repeat(245)+'1\n',expected:' 1 \r\n'});
run({id:'numeric-long-overflow',source:'10 PRINT '+'9'.repeat(246)+'\n',compileError:'?OVERFLOW ERROR IN 10'});
run({id:'numeric-duplicate-line-refused',source:'10 PRINT 1\n10 REM DELETED\n20 PRINT "OK"\n',failure:'Line numbers must ascend'});
run({id:'numeric-store-no-display',source:'10 A=2:PRINT"OK"\n',expected:'OK\r\n',expectedNumericBits:{A:0x40000000},selectedRuntime:POSTFIX.console});
run({id:'numeric-binder-write-failure',source:'10 PRINT 2\n',extra:{'BZ000000.$$$':Buffer.from('UNRELATED')},fault:{function:21,returnA:1,insideByteCallback:true},failure:'File I/O failed'});
const numericRepeat=run({id:'numeric-repeat',source:'10 PRINT 2\n',expected:' 2 \r\n'});const numericSmall=run({id:'numeric-profile-small',profile:'four-g8m',source:'10 PRINT 2\n',expected:' 2 \r\n'});if(numericFirst&&numericRepeat&&numericSmall){assert.equal(numericFirst.generatedSha256,numericRepeat.generatedSha256,'numeric output reproducible');assert.equal(numericFirst.generatedSha256,numericSmall.generatedSha256,'numeric output independent of card/TPA');}
run({id:'numeric-power-precedence',source:'10 PRINT -2^2\n',expected:'-4 \r\n'});
run({id:'numeric-unary-string-mismatch',source:'10 PRINT --"X"\n',compileError:'?TYPE MISMATCH ERROR IN 10'});

let independentNumericFixtureSha256;if(group==='numeric-review'||group==='all'){const raw=readFileSync(new URL('../test/numeric-integration-review.json',import.meta.url));independentNumericFixtureSha256=sha(raw);for(const c of JSON.parse(raw).rows)run(c);}
// Link selection must reflect the entire source, including later INPUTs.
run({id:'link-rnd-only',source:'10 A=RND(-7):B=RND(1):PRINT "OK"\n',expected:'OK\r\n',mustLink:['rnd'],mustOmit:['mf','dec','in','ins','i16']});
run({id:'link-rnd-with-transcendental',source:'10 A=RND(-7):B=SIN(0):PRINT "OK"\n',expected:'OK\r\n',mustLink:['rnd','mf'],mustOmit:['dec']});
run({id:'link-string-input',source:'10 INPUT A$:PRINT A$\n',input:'HELLO\r',expected:'? HELLO\r\nHELLO\r\n',mustLink:['ins'],mustOmit:['in','dec','mf','rnd']});
run({id:'link-later-numeric-input',source:'10 INPUT A$:INPUT B:PRINT A$;B\n',input:'HELLO\r7\r',expected:'? HELLO\r\n? 7\r\nHELLO 7 \r\n',mustLink:['in','dec'],mustOmit:['ins','mf','rnd']});
run({id:'link-earlier-numeric-input',source:'10 INPUT B:INPUT A$:PRINT A$;B\n',input:'7\rHELLO\r',expected:'? 7\r\n? HELLO\r\nHELLO 7 \r\n',mustLink:['in','dec'],mustOmit:['ins']});
run({id:'link-numeric-get-no-parser',source:'10 GET A:PRINT A\n',expected:' 0 \r\n',mustLink:['ins'],mustOmit:['dec','in']});
run({id:'link-string-input-with-val',source:'10 INPUT A$:PRINT VAL(A$)\n',input:'7\r',expected:'? 7\r\n 7 \r\n',mustLink:['ins','dec'],mustOmit:['in']});
let corpusQualification;
if(group==='corpus'){const cases=JSON.parse(readFileSync(new URL('../test/cases.json',import.meta.url))),manifest=JSON.parse(readFileSync(new URL('../test/oracles-control.json',import.meta.url)));validateControlOracles(manifest,cases);for(const oracle of manifest.rows){const c=cases.find(c=>c.id===oracle.id);const historical=Buffer.from(oracle.target.stdoutHex,'hex').toString('latin1');if(STATIC.test(historical)){const row=run({id:'corpus:'+c.id,corpusCaseId:c.id,source:c.source,compileError:historical.slice(0,-2)});if(row)row.compileTimeError=true;}else run({id:'corpus:'+c.id,corpusCaseId:c.id,source:c.source,expected:historical,runtimeError:oracle.target.exit===1,allowUnimplemented:true});}corpusQualification=validateNativeCorpus({group,pins:h.pins,compilerSha256:sha(compiler),rows},manifest,cases,sha(compiler));}
const forged=structuredClone(first);forged.compiler.entries=0;assert.throws(()=>requireProvenance(forged));const substituted=structuredClone(first);substituted.executedSha256='host-substitute';assert.throws(()=>requireProvenance(substituted));
assert.ok(["all","print","linking","arrays","range","data","maths","level2","v2","core","normalization","control","artifact","arena","arena:0","arena:6","arena:7","control:oom","strings","capacity","corpus","syntax","basic80","numeric","numeric-review","numeric-expression","numeric-expression:bounds","numeric-expression:core","numeric-expression:artifact","numeric-expression:functions","numeric-expression:int","core:records","core:other","files:attributes"].includes(group),"known qualification group");
if(process.env.BZ_COLLECT){writeFileSync(out+'.failures.json',JSON.stringify(collected,null,1));console.log('collected failures',collected.length);process.exit(collected.length?1:0);}
const report={group,independentNumericFixtureSha256,corpusQualification,kind:'BZ2-minimal-native-BASIC-slice',stackMetric:'minimum SP within the application-owned stack window at any PC,including caller frames through OS entry;OS private stacks excluded;application-only-PC minimum retained separately',pins:h.pins,compilerSha256:sha(compiler),allocation:build.allocation,rows,numericOutputReproducible:!!(numericFirst&&numericRepeat&&numericSmall),deterministicOutput:!!repeat,deterministicOutputChecked:!!repeat,forgedTraceRejected:true,hostSubstitutionRejected:true,scope:group==='corpus'?'40 qualified frozen control/arithmetic fixtures attempted; unimplemented refusals remain blocked. Approved prior-D1 exclusions leave233active inventory cases. Other inventory cases unattempted; full language gates remain open.':'Implemented native BASIC subset regression, not full language acceptance. Write/close status overrides occur after real BDOS returns; rename uses a deliberately missing source FCB and real BDOS failure. Actual disk/directory-full cases are separately labelled. Editor source normalization is integrated; full language/runtime/capacity gates remain open.'};writeFileSync(out,JSON.stringify(report,null,2)+'\n');console.log(JSON.stringify({corpusQualification,cases:rows.length,nativeCompilations:rows.filter(r=>!r.failureExpected&&!r.blockedUnimplemented).length,forgedTraceRejected:true,hostSubstitutionRejected:true,allocation:build.allocation}));
