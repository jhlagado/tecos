// Classic Save fixture: vxfixtur.mjs over clprobe.asm, with CLSAVE and CLRECOV allowed to change SOURCE.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {crc32} from 'node:zlib';
import {assemble} from '../../../tools/tas.mjs';
import {symbols} from '../../../tools/dbg-sym.mjs';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../../..');
const tecos=resolve(process.env.TECOS??join(root,'../tec-os'));
const {boot,standardCard,volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const sha=b=>createHash('sha256').update(b).digest('hex');
const files=['vprobe.asm','bdprobe.asm','v32.asm','crc32.asm','vcore.asm','vnode.asm','vbatch.asm','vpack.asm','vsplice.asm','vavl.asm','vstruct.asm','vsplit.asm','vrange.asm','vcoal.asm','vchunk.asm','vtext.asm','vofast.asm','vhread.asm','idcore.asm','vjbridge.asm','vjorig.asm','vjlayout.asm','vjio.asm','jprep.asm','jcheck.asm','japply.asm','jwcore.asm','vjsave.asm','vjprobe.asm','vfappend.asm','xport.asm','clsave.asm','clagain.asm','clprobe.asm'];
const sources=Object.fromEntries(files.map(f=>[f,sha(readFileSync(join(root,'experimental/ted-paged/src',f)))]));
const fixtureSha256=sha(readFileSync(fileURLToPath(import.meta.url)));
const bin=await assemble({dir:join(root,'experimental/ted-paged/src'),root:'clprobe.asm',out:'CL.COM'});assert.equal(bin.code,0,bin.console);
const s=Object.fromEntries(symbols(bin.dbg));
const word=(m,p)=>m.read(p)|m.read(p+1)<<8,wide=(m,p)=>word(m,p)+word(m,p+2)*65536;
const put=(m,p,n)=>{for(let i=0;i<4;i++)m.write(p+i,n>>>i*8&255);};
const setword=(m,p,n)=>{m.write(p,n&255);m.write(p+1,n>>8);};
function rig({card=null,foreign=false,full=false,reserveBytes=null,directoryFree=null,aReserveBytes=null,aDirectoryFree=null,userFiles=[],text=Buffer.from('ordinary original text\r\n\x1a'),insertBytes=Buffer.from('inserted text\x1a')}={}) {
 const image=card??standardCard(),a=volume(image,'A'),b=volume(image,'B');if(!card){a.write('CL.COM',bin.bytes);a.write('SOURCE.TXT',text);b.write('INSERT.TXT',insertBytes);}let source=card?null:Buffer.from(a.read('SOURCE.TXT'));const insertion=Buffer.from(b.read('INSERT.TXT'));
 for(const f of userFiles)(f.drive==='A'?a:b).write(f.name,Buffer.from(f.bytes),{user:f.user});
 if(reserveBytes!==null)b.write('FILL.BIN',Buffer.alloc(b.freeBytes()-reserveBytes));
 if(directoryFree!==null){let i=0;while(b.entries-b.scan().length>directoryFree)b.write('F'+String(i++).padStart(7,'0')+'.TMP',Buffer.alloc(0));}
 if(foreign)b.write('VINDEX.VXP',Buffer.from('foreign workspace'));
 if(full)b.write('FILL.BIN',Buffer.alloc(b.freeBytes()));
 if(aReserveBytes!==null)a.write('FILLA.BIN',Buffer.alloc(a.freeBytes()-aReserveBytes));
 if(aDirectoryFree!==null){let i=0;while(a.entries-a.scan().length>aDirectoryFree)a.write('A'+String(i++).padStart(7,'0')+'.TMP',Buffer.alloc(0));}
 const m=boot(image),cpu=m.cpu.cpu;m.type('CL\r');m.runUntil(()=>m.pc===s.PARK,1_000_000_000);
 const trace=[],step=m.step.bind(m);let injection=null,pending=null;
 let observer=null;
 m.step=()=>{
  if(observer)observer(m);
  if(m.pc===5){const de=cpu.d*256+cpu.e,phase=m.read(s.VBPHASE);trace.push({fn:cpu.c,de,phase,jphase:m.read(s.JPHASE),xphase:m.read(s.XPHASE),record:wide(m,s.JRNUM),node:word(m,s.VNODE)});
   if(injection&&!injection.hit&&cpu.c===injection.fn&&(injection.target===undefined||de===s[injection.target])&&(injection.phase===undefined||phase===injection.phase)&&(injection.jphase===undefined||m.read(s.JPHASE)===injection.jphase)&&(injection.xphase===undefined||m.read(s.XPHASE)===injection.xphase)&&--injection.left===0){
    injection.hit=true;const ret={pc:word(m,cpu.sp),sp:cpu.sp+2,mode:injection.mode};
    if(ret.mode==='before'){cpu.pc=ret.pc;cpu.sp=ret.sp;cpu.a=cpu.l=255;cpu.h=cpu.b=1;}else pending=ret;
   }
  }
  const result=step();if(pending&&m.pc===pending.pc&&cpu.sp===pending.sp){
   if(pending.mode==='valid'||pending.mode==='damage'){
    const dataAt=['JFCB0','JFCB1','JSRCFCB'].includes(injection.target)?word(m,s.JBUF):injection.target==='IDFCB'?s.IDBUF:injection.target==='OVDFCB'?word(m,s.OVIOPTR):injection.target==='VAFCB'?s.VTBUF:injection.target==='XFCB'?s.XBUF:s.VBUF,data=Buffer.from(Array.from({length:128},(_,i)=>m.read(dataAt+i)));
    if(pending.mode==='valid'){assert.ok(data[0]===0||data[0]===1||data[0]===2);const at=data[0]===2?13:12;data.writeUInt32LE(data.readUInt32LE(at)+1,at);data.writeUInt32LE(crc32(data.subarray(0,124)),124);}else data[17]^=1;
    data.forEach((b,i)=>m.write(dataAt+i,b));
   }else{cpu.a=cpu.l=255;cpu.h=cpu.b=1;}pending=null;
  }return result;
 };
 function call(name) {
  const at=trace.length,start=m.cycles;cpu.sp=s.STACK-2;m.write(cpu.sp,s.PARK&255);m.write(cpu.sp+1,s.PARK>>8);cpu.pc=s[name];
  m.runUntil(()=>m.pc===s.PARK,6_000_000_000,name);assert.deepEqual(m.violations,[]);if(card){}else if(name.startsWith('CL')){try{source=Buffer.from(volume(image,'A').read('SOURCE.TXT'));}catch{}}else if(name==='VOCTRL'||name==='VJSAVE')source=Buffer.from(volume(image,'A').read('SOURCE.TXT'));else assert.deepEqual(Buffer.from(volume(image,'A').read('SOURCE.TXT')),source);assert.deepEqual(Buffer.from(volume(image,'B').read('INSERT.TXT')),insertion);
  const t=trace.slice(at);return {error:m.read(name.startsWith('CL')?s.CLERR:name==='XPORT'?s.XERR:name==='VJSAVE'||name.startsWith('J')?s.JERR:name.startsWith('OV')?s.OVERR:name.startsWith('ID')?s.IDERR:s.VERR),result:word(m,s.VRESULT),root:word(m,s.VROOT),next:word(m,s.VNEXT),ready:m.read(s.VREADY),cycles:m.cycles-start,secondsAt4MHz:(m.cycles-start)/4_000_000,nodeWrites:t.filter(x=>x.fn===34).length,nodeReads:t.filter(x=>x.fn===33).length,flushes:t.filter(x=>x.fn===48).length};
 }
 const fault=(fn,n=1,options={})=>{injection={fn,left:n,hit:false,mode:'after',...options};return()=>{assert.ok(injection.hit);injection=null;};};
 const spec=({kind=0,offset=0,length})=>{m.write(s.VSPEC,kind);put(m,s.VSPEC+1,offset);put(m,s.VSPEC+5,length);};
 const leaf=span=>{spec(span);const r=call('VLEAF');assert.equal(r.error,0,JSON.stringify(r));return r.result;};
 const packed=spans=>{assert.ok(spans.length>=1&&spans.length<=12);for(let i=0;i<128;i++)m.write(s.VCHECK+i,0);spans.forEach((x,i)=>{const p=s.VCHECK+i*9;m.write(p,x.kind??0);put(m,p+1,x.offset??0);put(m,p+5,x.length);});m.write(s.VPCOUNT,spans.length);const x=call('VPLEAF');assert.equal(x.error,0,JSON.stringify(x));return x.result;};
 const branch=(l,r)=>{setword(m,s.VLEFT,l);setword(m,s.VRIGHT,r);const x=call('VBRANCH');assert.equal(x.error,0,JSON.stringify(x));return x.result;};
 const select=id=>{setword(m,s.VTARGET,id);const r=call('VSELECT');assert.equal(r.error,0,JSON.stringify(r));};
 const seek=pos=>{put(m,s.VPOS,pos);const r=call('VSEEK');return {...r,span:{kind:m.read(s.VSPAN),offset:wide(m,s.VSPAN+1),length:wide(m,s.VSPAN+5)}};};
 const replace=(pos,span)=>{spec(span);put(m,s.VPOS,pos);return call('VREPL');};
 const insert=(pos,span)=>{spec(span);put(m,s.VPOS,pos);return call('VINSERT');};
 const remove=pos=>{put(m,s.VPOS,pos);return call('VDELETE');};
 const join=(l,r)=>{setword(m,s.VLEFT,l);setword(m,s.VRIGHT,r);return call('VJOIN');};
 const xinsert=(pos,span)=>{spec(span);put(m,s.VPOS,pos);return call('VXINSERT');};
 const xremove=pos=>{put(m,s.VPOS,pos);return call('VXDELETE');};
 const split=(id,pos)=>{setword(m,s.VTARGET,id);put(m,s.VPOS,pos);const x=call('VSPLIT');return {...x,left:word(m,s.VSLEFT),right:word(m,s.VSRIGHT)};};
 const edit=(pos,count,span=null)=>{put(m,s.VPOS,pos);put(m,s.VECUT,count);m.write(s.VEHAS,span===null?0:1);if(span!==null)spec(span);return call('VEDIT');};
 const cjoin=(l,r)=>{setword(m,s.VLEFT,l);setword(m,s.VRIGHT,r);return call('VCJOIN');};
 const init=call('VINIT');if(!foreign&&!card){assert.equal(init.error,0,JSON.stringify(init));}
 return {m,cpu,image,trace,call,fault,spec,leaf,packed,branch,select,seek,replace,insert,remove,join,xinsert,xremove,split,edit,cjoin,init,watch:fn=>{observer=fn;}};
}
function decode(r) {
 const b=Buffer.from(volume(r.image,'B').read('VINDEX.VXP'));assert.equal(b.length%128,0);
 const nodes=new Map();for(let at=0;at<b.length;at+=128){const n=b.subarray(at,at+128);if(!n.some(x=>x!==0&&x!==26))continue;assert.equal(crc32(n.subarray(0,124)),n.readUInt32LE(124));const id=at/128+1;assert.equal(n.readUInt16LE(2),id);assert.ok(n.readUInt32LE(4)>0);nodes.set(id,Buffer.from(n));}
 return {bytes:b,nodes};
}
function treeView(nodes,id){
 const n=nodes.get(id);assert.ok(n,`node ${id}`);
 if(n[0]===0){assert.equal(n[1],1);return {height:1,length:n.readUInt32LE(4),spans:[{kind:n[8],offset:n.readUInt32LE(12),length:n.readUInt32LE(4)}]};}
 if(n[0]===2){assert.equal(n[1],1);assert.ok(n[8]>=1&&n[8]<=12);const spans=Array.from({length:n[8]},(_,i)=>({kind:n[12+i*9],offset:n.readUInt32LE(13+i*9),length:n.readUInt32LE(17+i*9)}));for(const x of spans){assert.ok(x.kind<2&&x.length>0&&x.offset+x.length<0x1000000);}assert.equal(spans.reduce((sum,x)=>sum+x.length,0),n.readUInt32LE(4));return {height:1,length:n.readUInt32LE(4),spans};}
 assert.equal(n[0],1);const l=n.readUInt16LE(8),r=n.readUInt16LE(10);assert.ok(l<id&&r<id&&l>0&&r>0);
 const a=treeView(nodes,l),b=treeView(nodes,r);assert.ok(Math.abs(a.height-b.height)<=1);assert.equal(n[1],Math.max(a.height,b.height)+1);
 assert.equal(n.readUInt32LE(12),a.length);assert.equal(n.readUInt32LE(4),a.length+b.length);
 return {height:n[1],length:a.length+b.length,spans:[...a.spans,...b.spans]};
}
function pathNodes(nodes,id,pos){let count=1;for(;;){const n=nodes.get(id);if(n[0]!==1)return count;const left=n.readUInt32LE(12);if(pos<left)id=n.readUInt16LE(8);else{pos-=left;id=n.readUInt16LE(10);}count++;}}
function sample(r,spans){const length=spans.reduce((n,x)=>n+x.length,0);for(const pos of [0,Math.floor(length/2),length-1]){const q=r.seek(pos);assert.equal(q.error,0);assert.deepEqual(q.span,expectedAt(spans,pos));}assert.equal(wide(r.m,s.VDOC),length);}
function expectedAt(spans,pos){for(const x of spans){if(pos<x.length)return {kind:x.kind,offset:x.offset+pos,length:x.length-pos};pos-=x.length;}return null;}
function check(r,spans){let at=0;for(const x of spans){for(const delta of new Set([0,Math.floor(x.length/2),x.length-1])){const q=r.seek(at+delta);assert.equal(q.error,0,JSON.stringify(q));assert.deepEqual(q.span,expectedAt(spans,at+delta));}at+=x.length;}assert.equal(r.seek(at).error,1);assert.equal(wide(r.m,s.VDOC),at);return at;}

export {root,tecos,sha,files,sources,fixtureSha256,bin,s,word,wide,put,setword,rig,decode,treeView,pathNodes,expectedAt,sample,check};
