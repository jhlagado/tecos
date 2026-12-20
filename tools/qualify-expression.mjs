// Native parser-component events, never a host BASIC compiler substitute.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tecos-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out,mode]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),cases=[];
const tokens={'+':170,'-':171,'*':172,'/':173,'^':174,AND:175,OR:176,'>':177,'=':178,'<':179,NOT:168,SGN:180,INT:181,ABS:182};
const encode=s=>Buffer.from(s.match(/NOT|AND|OR|SGN|INT|ABS|./g)?.map(x=>tokens[x]??x.charCodeAt(0))??[]);
const prec=op=>op>=225?100:({170:121,171:121,172:123,173:123,174:127,175:80,176:70,168:90,208:125})[op];
// Independent recursive precedence model for valid syntax; no emission or math.
function reference(bytes){let i=0;const trace=[];const skip=()=>{while(bytes[i]===32||bytes[i]===9)i++;};
 function atom(){skip();const a=bytes[i];if(a>=180&&a<=182){i++;skip();assert.equal(bytes[i++],40);expression(0);skip();assert.equal(bytes[i++],41);trace.push(a);return;}if(a===170){i++;return atom();}if(a===171||a===168){i++;expression(a===171?125:90);trace.push(a===171?208:168);return;}if(a===40){i++;expression(0);skip();assert.equal(bytes[i++],41);return;}assert.ok(a>=48&&a<=57||a>=65&&a<=90,'valid model primary');i++;trace.push(a);}
 function operator(){skip();const start=i,a=bytes[i];if(a>=177&&a<=179){let mask=0;while(bytes[i]>=177&&bytes[i]<=179){const bit=1<<(bytes[i++]-177);assert.equal(mask&bit,0);mask|=bit;skip();}return{op:224|mask,start,end:i};}if(a>=170&&a<=176)return{op:a,start,end:i+1};return null;}
 function expression(min){atom();for(;;){const op=operator();if(!op||prec(op.op)<min){if(op)i=op.start;return;}i=op.end;expression(prec(op.op)+1);trace.push(op.op);}}
 expression(0);skip();let depth=0,peak=0;for(const op of trace){if(op<128){depth++;peak=Math.max(peak,depth);}else if(op!==208&&op!==168&&!(op>=180&&op<=182))depth--;}assert.equal(depth,1);return{status:0,trace,tail:i,peak};}
function add(text,expected,fixtureMode=0){const bytes=Buffer.isBuffer(text)?text:encode(text);assert.ok(bytes.length<=255);cases.push({sourceHex:bytes.toString('hex'),fixtureMode,...(expected??reference(bytes))});}
for(const s of ['A','2^3^2','-2^2','(-2)^2','2^-2','-2^2^2','2*-3^2','NOT1=0','NOT1+1','1=1AND2=2','1OR2AND4','NOT1AND3','-NOT1','NOT-1','NOTNOT1','1<2<3','1<2<0','A+B*C','A*B+C','A/(B-C)','A-B-C','A^-B^C','A^+B^C','++A','--A','A+B;C','A+B:C','A+B,C','A+B)C','A B','A\t+\tB'])add(s);
for(const s of ['SGN(A)','ABS(-A)','INT(A+B)','ABS(SGN(-A))','SGN(ABS(A))','ABS(A)+SGN(B)*C','-ABS(-A)','ABS(A)^B','ABS((A+B)*C)','ABS(A);B','SGN( A )'])add(s);
for(const [s,tail,trace,peak] of [['SGNA',1,[],0],['ABS()',2,[],0],['SGN(A',3,[65],1],['ABS(A/B+',6,[65,66,173],2]])add(s,{status:1,trace,tail,peak});
const relationTokens=['<','=','>'];for(let n=1;n<=4;n++){const visit=s=>{if(s.length===n){const valid=new Set(s).size===s.length;add('A'+s+'B',valid?undefined:{status:1,trace:[65],tail:1+new Set(s.slice(0,[...s].findIndex((c,i)=>s.indexOf(c)<i))).size,peak:1});return;}for(const c of relationTokens)visit(s+c);};visit('');}
// Explicit failure checkpoints and callback contract controls.
for(const [s,status,trace,tail,peak] of [['',1,[],0,0],['+',1,[],1,0],['A+',1,[65],2,1],['(A',1,[65],2,1],['(A/B',1,[65,66,173],4,2],['A+()',1,[65],3,1],['A+@',2,[65],2,1],[')',1,[],0,0],['A/B+',1,[65,66,173],4,2],['A/B<<C',1,[65,66],4,2]])add(s,{status,trace,tail,peak});
for(const fixtureMode of [2,3,5])add('A',{status:3,trace:[],tail:0,peak:0},fixtureMode);
add('A/B+',{status:4,trace:[65,66,173],tail:4,peak:2},4);
add('A/B<<C',{status:1,trace:[65,66],tail:4,peak:2},4);
add('('.repeat(127)+'A'+')'.repeat(127));add('-'.repeat(254)+'A');add('A+'.repeat(127)+'A');add('A^'.repeat(127)+'A');add('A+('.repeat(63)+'A'+')'.repeat(63));
let seed=0x25532;const next=()=>seed=(Math.imul(seed,1664525)+1013904223)>>>0;
function generated(depth){if(!depth)return String.fromCharCode(65+next()%6);switch(next()%6){case 0:return '-'+generated(depth-1);case 1:return 'NOT'+generated(depth-1);case 2:return '('+generated(depth-1)+')';default:return generated(depth-1)+['+','-','*','/','^','AND','OR','<','=<','<=>'][next()%10]+generated(depth-1);}}
for(let n=0;n<1024;n++)add(generated(1+next()%5));
let independentVectorSha256;
if(mode?.startsWith('vectors:')){const raw=readFileSync(mode.slice(8));independentVectorSha256=sha(raw);cases.splice(0,cases.length,...JSON.parse(raw).rows);}
let parser=readFileSync(new URL('../src/compiler/expr.asm',import.meta.url),'utf8');const parserSourceSha256=sha(Buffer.from(parser)),mutation=mode?.startsWith('vectors:')?null:mode;
if(mutation){const changes={precedence:['ld a,123','ld a,119'],associativity:['jr nz,xpInsert','jr nc,xpInsert'],unary:['ld a,125','ld a,129'],relations:['jp nz,xpSynt','jp z,xpSynt'],progress:['cp b           ; success must consume','cp 0           ; success must consume']};assert.ok(changes[mutation]);const [before,after]=changes[mutation];assert.ok(parser.includes(before),'mutation applied');parser=parser.replace(before,after);}
const fixture=readFileSync(new URL('../test/programs/exprun.asm',import.meta.url),'utf8'),includes={'EXPR.ASM':parser,'PCOUNT.INC':`NCASES EQU ${cases.length}\n`},a=h.assemble(fixture,'EXPRUN',includes),b=h.assemble(fixture,'EXPRUN',includes);assert.deepEqual(a.bytes,b.bytes,'duplicate native builds');
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('EXPC');assert.ok(tag>=0);const names=['next','call','returned','count','length','mode','status','traceCursor','source','trace','stackBase','stackTop','kernel','codeEnd','end','atom','reduce','append','operatorCount','operators','depth','peak','input','remaining'],addr=Object.fromEntries(names.map((name,i)=>[name,bytes.readUInt16LE(tag+4+i*2)]));
const image=h.card(),v=h.volume(image);v.write('EXPRUN.COM',bytes);const m=h.boot(image),step=m.step.bind(m),write=m.cpu.hardware.memWrite,read=m.cpu.hardware.memRead;
let active=false,index=0,entries=0,loadedHash,caller,minSP=addr.stackTop,callCycle,ceiling,maxOperators=0;const violations=[],outsideReads=[],rows=[];
const snapshot=c=>({ix:c.ix,iy:c.iy,a_prime:c.a_prime,b_prime:c.b_prime,c_prime:c.c_prime,d_prime:c.d_prime,e_prime:c.e_prime,h_prime:c.h_prime,l_prime:c.l_prime,flags_prime:structuredClone(c.flags_prime)});
const owned=()=>m.pc>=256&&m.pc<addr.count,parserPC=()=>m.pc>=addr.kernel&&m.pc<addr.codeEnd,atomPC=()=>m.pc>=addr.atom&&m.pc<addr.reduce;
m.cpu.hardware.memWrite=(p,n)=>{if(active&&owned()){const allowed=p>=addr.stackBase&&p<addr.stackTop||p>=addr.codeEnd&&p<addr.end||p>=addr.trace&&p<addr.trace+512||p>=addr.traceCursor&&p<addr.traceCursor+2||p>=addr.count&&p<addr.count+2||p===addr.status;if(!allowed)violations.push({pc:m.pc,address:p,value:n});}write(p,n);};
m.cpu.hardware.memRead=p=>{if(active&&(parserPC()||atomPC())){
 const sourceEnd=addr.source+Buffer.from(cases[index].sourceHex,'hex').length;
 const inSource=p>=addr.source&&p<sourceEnd,inStack=p>=addr.stackBase&&p<addr.stackTop;
 const allowed=parserPC()?(p>=addr.kernel&&p<addr.end||inSource||inStack):(p>=addr.atom&&p<addr.reduce||p===addr.mode||inSource||inStack);
 if(!allowed){outsideReads.push({pc:m.pc,address:p});assert.fail('read outside component ownership');}
 if(parserPC()&&p>=addr.operators&&p<addr.operators+256){const count=read(addr.operatorCount)|(read(addr.operatorCount+1)<<8);assert.ok(p<addr.operators+count,'read unused operator entry');}
 assert.ok(p<ceiling,'read beyond TPA');}return read(p);};
m.step=()=>{const cpu=m.cpu.cpu;if(m.pc===256){entries++;ceiling=m.read(6)|(m.read(7)<<8);active=true;loadedHash=sha(Uint8Array.from({length:bytes.length},(_,i)=>m.read(256+i)));}
if(active){if(cpu.sp>=addr.stackBase&&cpu.sp<=addr.stackTop)minSP=Math.min(minSP,cpu.sp);
if(parserPC())maxOperators=Math.max(maxOperators,m.read(addr.operatorCount)|(m.read(addr.operatorCount+1)<<8));
if(m.pc===addr.next){const c=cases[index],s=Buffer.from(c.sourceHex,'hex');assert.ok(s.length<=255);for(let j=0;j<256;j++)write(addr.source+j,j<s.length?s[j]:0xf7);write(addr.length,s.length);write(addr.mode,c.fixtureMode??0);for(let j=0;j<512;j++)write(addr.trace+j,0xcc);for(const p of [addr.source+256,addr.trace+512,addr.stackBase-16])for(let j=0;j<16;j++)write(p+j,0xa0+j);}
if(m.pc===addr.call){caller=snapshot(cpu);callCycle=m.cycles;}
if(m.pc===addr.returned){const c=cases[index],len=Buffer.from(c.sourceHex,'hex').length;assert.deepEqual(snapshot(cpu),caller,'parser ABI '+index);assert.equal(cpu.a,c.status,'status '+index+' '+c.sourceHex);const tail=(cpu.h<<8|cpu.l)-addr.source;assert.equal(tail,c.tail,'tail '+index);assert.equal(cpu.b,len-c.tail,'remaining '+index);assert.equal(cpu.c,c.peak,'peak '+index);const end=m.read(addr.traceCursor)|(m.read(addr.traceCursor+1)<<8),trace=Array.from({length:end-addr.trace},(_,j)=>m.read(addr.trace+j));assert.deepEqual(trace,c.trace,'callback sequence '+index+' '+c.sourceHex);for(let j=0;j<len;j++)assert.equal(m.read(addr.source+j),Buffer.from(c.sourceHex,'hex')[j],'immutable source');for(const p of [addr.source+256,addr.trace+512,addr.stackBase-16])for(let j=0;j<16;j++)assert.equal(m.read(p+j),0xa0+j,'guard');rows.push({...c,cycles:m.cycles-callCycle});index++;}
if((m.pc===0||m.pc===5&&m.cpu.cpu.c===0))active=false;}return step();};
const stdout=m.command('EXPRUN',{maxCycles:2000000000});assert.equal(index,cases.length);assert.equal(entries,1);assert.equal(loadedHash,sha(bytes));assert.deepEqual(violations,[]);assert.deepEqual(outsideReads,[]);assert.deepEqual(m.violations,[]);
writeFileSync(out,JSON.stringify({pins:h.pins,parserSourceSha256,fixtureSourceSha256:sha(Buffer.from(fixture)),fixtureSha256:sha(bytes),loadedHash,nativeBuildsIdentical:true,mutation:mutation??null,independentVectorSha256,cases:cases.length,codeBytes:addr.codeEnd-addr.kernel,workspaceBytes:addr.end-addr.codeEnd,operatorArrayBytes:256,maxPendingOperators:maxOperators,observedStackBytes:addr.stackTop-minSP,addresses:addr,tpaCeiling:ceiling,violations,outsideReads,rows,stdout,scope:'Native iterative parser callback/depth/bounds component only; no numeric operation execution, typed-string lowering, generated BASIC expression or formal language coverage claim'},null,2)+'\n');console.log(JSON.stringify({result:'pass',cases:cases.length,codeBytes:addr.codeEnd-addr.kernel,workspaceBytes:addr.end-addr.codeEnd,maxPendingOperators:maxOperators,stackBytes:addr.stackTop-minSP}));
