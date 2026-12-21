// KS40 software contracts. Native NMI is suppressed, not qualified here.
// After the swap (KD-485) the VDP's console is VDP.SVC: a board with the VDP
// and the matrix keyboard boots with a STARTUP.CMD line VDP.SVC, and its
// driver's labels are VDP.SVC's, at the page it loaded at.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {createHash} from 'node:crypto';
import {Machine,symbolsFromD8} from '../host/machine.mjs';
import {createContainer} from '../tools/lib/container.mjs';
import {assembleProgram} from '../tools/lib/assemble.mjs';
import {makeSvc} from '../tools/lib/svc.mjs';
import {VDP_SVC,startupFile,volume} from './lib/fixtures.mjs';
const root=resolve(import.meta.dirname,'..');
/** VDP.SVC's symbols, as offsets from its first page. */
const SVC=(await makeSvc(root+'/services/vdp.asm',{work:root+'/build/svc'})).symbols;
/** Where VDP.SVC's label NAME is: it is the only service, so its first page is SVCHEAD's. */
const at=(m,name)=>{const page=m.read(m.sym('SVCHEAD'));assert.ok(page,'VDP.SVC loaded');return (page<<8)+SVC[name]};
const sha=b=>createHash('sha256').update(b).digest('hex');
const word=(m,a)=>m.read(a)|(m.read(a+1)<<8);
const setword=(m,a,v)=>{m.write(a,v&255);m.write(a+1,v>>8)};
// A board cold-booted to its prompt, with the GLCD absent. With the VDP and
// the matrix, VDP.SVC is loaded by a STARTUP.CMD line and is CRT's console at
// 40 columns. MUTATE changes the ROM before the boot; PATCH changes VDP.SVC's
// image in RAM after it has loaded, given the address of a label.
function make(variant,{matrix=true,tms=true,mutate,patch,ramFill=0}={}) {
 const dir=root+'/build/tecos/';
 const sy=symbolsFromD8(JSON.parse(readFileSync(dir+'tecos.d8.json')));
 const rom=Buffer.from(readFileSync(dir+'tecos.rom'));
 if(mutate)mutate(rom,n=>sy.get(n)-0xc000);
 const sdImage=createContainer([{geometry:'G1M',label:'SYSTEM',mount:'A'}]);
 if(tms&&matrix){const a=volume(sdImage,'A');a.write('VDP.SVC',VDP_SVC);a.write('STARTUP.CMD',startupFile('VDP.SVC'))}
 const m=new Machine({rom,symbols:sy,sdImage,tms,matrix,glcd:false,ramFill,clock:new Date('2026-01-01T12:00:00Z')});
 // Suppress native NMI delivery: this checks register/shadow ordering only.
 const vdp=m.tec1g.state.display.tms9918, consume=vdp.consumeNmi.bind(vdp);
 vdp.consumeNmi=()=>{consume();return false};
 m.expect(/A(:\S*)?>$/,{from:0,maxCycles:200_000_000});m.runUntil(()=>m.ready(),200_000_000,'the prompt');
 if(tms&&matrix)assert.equal(word(m,m.sym('VDVEC')),at(m,'VDBLK'),'VDP.SVC is CRT\'s console');
 if(patch)patch(m,n=>at(m,n));
 m.minsp=65535;m.vdpPorts=[];m.trace=[];m.addr=0;m.latch=null;
 const wr=m.cpu.hardware.ioWrite,rd=m.cpu.hardware.ioRead;
 m.cpu.hardware.ioWrite=(port,value)=>{
  const p=port&255;
  if(p===190||p===191)m.vdpPorts.push({direction:'write',port:p,value});
  if(p===191){if(m.latch===null)m.latch=value;else{if(!(value&128))m.addr=((value&63)<<8)|m.latch;m.latch=null}}
  if(p===190){m.trace.push(m.addr);m.addr=(m.addr+1)&16383}
  return wr(port,value);
 };
 m.cpu.hardware.ioRead=(port)=>{const p=port&255;if(p===190||p===191)m.vdpPorts.push({direction:'read',port:p});if(p===191)m.latch=null;return rd(port)};
 const step=m.step.bind(m);
 m.step=()=>{m.minsp=Math.min(m.minsp,m.cpu.cpu.sp);return step()};
 return m;
}
function call(m,addr,regs={}) {
 const cpu=m.cpu.cpu, stop=0x63;
 [0xcd,addr&255,addr>>8,0x18,0xfe].forEach((v,i)=>m.write(0x60+i,v));
 Object.assign(cpu,{a:0,b:0,c:0,d:0,e:0,h:0,l:0,sp:0x7000,pc:0x60},regs);
 m.minsp=0x7000;const start=m.cycles,begin=m.trace.length;
 m.runUntil(()=>m.pc===stop,3_000_000,'return');
 return {cycles:m.cycles-start,stack:0x7000-m.minsp,writes:m.trace.slice(begin),a:cpu.a,flags:{...cpu.flags}};
}
function select(m){const p=at(m,'VDBLK');call(m,m.sym('CONSWV'),{h:p>>8,l:p&255,b:1})}
const state=m=>m.tec1g.state.display.tms9918.stateSnapshot();
const ie=m=>state(m).registers[1]&32;
const shadow=m=>m.read(at(m,'VDTIE'))&32;
function find(m,least=2,expected=true) {
 [...'VDP     '].forEach((v,i)=>m.write(0x2100+i,v.charCodeAt(0)));
 const r=call(m,m.sym('TEC_SVC'),{b:least,c:m.sym('TN_FIND'),d:0x21,e:0});
 assert.equal(r.flags.C,expected?0:1);return expected?((m.cpu.cpu.h<<8)|m.cpu.cpu.l):null;
}
function claim(m,b){return call(m,m.sym('TEC_SVC'),{b,c:m.sym('TN_VIDEO')})}
function reg(m,table,b,a){return call(m,word(m,table+m.sym('VDPREG')),{a,b})}
const geometry=w=>({base:w===80?0x1000:0x800,step:w===80?0x1000:0x400,size:w*24});
const overlaps=(a,b)=>a[0]<b[1]&&b[0]<a[1];
function mapcheck(base,w,reserved) {
 const {base:n,step,size}=geometry(w);
 const consolePages=[[n,n+size],[n+step,n+step+size]];
 const fixed=[[0,0x800],[0x3fff,0x4000],...(w===32?[[0x2000,0x2020],[0x1b00,0x1b80],[0x3800,0x4000]]:[])];
 const reserve=[base,base+reserved];
 assert.ok(![...fixed,...consolePages].some(x=>overlaps(reserve,x)));
 return {width:w,base,occupied:w*24,reserved:reserve[1]-base,consolePages,fixed};
}
function noWrites(writes,base,reserved){assert.ok(writes.every(a=>a<base||a>=base+reserved),'console touched reserved VRAM')}
const fresh=()=>{const m=make('bit');const table=find(m,4);assert.equal(table,at(m,'VDBLK'));return {m,table}};
const assertionOnly=e=>e.code==='ERR_ASSERTION';
function armed(m,table,w,bit=32){claim(m,0);call(m,word(m,table+m.sym('VDPWID')),{a:w});select(m);claim(m,1);reg(m,table,1,(w===32?0xc0:0xd0)|bit)}
function warm(m){m.cpu.cpu.pc=m.sym('WBOOTR');m.runUntil(()=>m.cpu.cpu.sp===m.sym('BSTK'),500_000,'warm stack');m.minsp=m.sym('BSTK');m.runUntil(()=>m.pc===m.sym('PZINIT'),3_000_000,'PZINIT');return m.sym('BSTK')-m.minsp}

test('KS40 common 3000h reservation survives console writes at every width and rejects boundary faults',()=>{
 const {m,table}=fresh();
 for(const w of [32,40,80]){
  armed(m,table,w,0);const writes=[...call(m,word(m,table+6)).writes];
  for(let row=0;row<24;row++){
   writes.push(...call(m,at(m,'TMSCLR'),{b:row,c:0}).writes);
   writes.push(...call(m,at(m,'TMSPUT'),{a:65,b:row,c:w-1}).writes);
  }
  writes.push(...call(m,at(m,'TMSMBEG'),{b:1,c:22}).writes);
  for(let row=1;row<=22;row++)writes.push(...call(m,at(m,'TMSWRR'),{b:row}).writes);
  noWrites(writes,0x3000,0x800);mapcheck(0x3000,w,0x800);
 }
 noWrites([0x2fff,0x3800],0x3000,0x800);
 for(const at of [0x3000,0x3400,0x37ff])assert.throws(()=>noWrites([at],0x3000,0x800),assertionOnly);
 assert.throws(()=>mapcheck(0x1000,80,0x800),assertionOnly);
 assert.throws(()=>assert.equal(0x3000>>10,15),assertionOnly);
 for(const [width,high]of [[80,0x30],[40,0x34],[32,0x34]]){
  const bad=make('bit',{patch:(b,at)=>{
   const image=Buffer.from(Array.from({length:at('TMSPAT')-at('TMSSET')},(_,i)=>b.read(at('TMSSET')+i)));
   const p=image.indexOf(Buffer.from([0x21,0,0]));assert.ok(p>=0);b.write(at('TMSSET')+p+2,high);
  }});
  const t=find(bad,4);
  armed(bad,t,width,0);const result=call(bad,word(bad,t+6));
  assert.throws(()=>noWrites(result.writes,0x3000,0x800),assertionOnly);
 }
});

test('KS40 VDPREG tracks claimed R1 IE while other registers and raw writes stay untracked',()=>{
 const {m,table}=fresh();armed(m,table,40);
 assert.equal(shadow(m),32);assert.equal(ie(m),32);
 for(const b of [0,2,3,4,5,6,7]){reg(m,table,b,0);assert.equal(shadow(m),32)}
 reg(m,table,1,0xd0);assert.equal(shadow(m),0);
 m.cpu.hardware.ioWrite(191,0xf0);m.cpu.hardware.ioWrite(191,0x81);
 assert.equal(ie(m),32);assert.equal(shadow(m),0);
 call(m,word(m,table+6));assert.equal(ie(m),0);
});

test('KS40 restore and ordinary release preserve tracked IE at 32 40 and 80 columns',()=>{
 const {m,table}=fresh();
 for(const w of [32,40,80])for(const bit of [0,32]){
  armed(m,table,w,bit);for(let n=0;n<2;n++){call(m,word(m,table+6));assert.equal(ie(m),bit);assert.equal(shadow(m),bit);assert.equal(state(m).registers[1],(w===32?0xc0:0xd0)|bit)}
  reg(m,table,2,w===80?15:12);assert.equal(state(m).registers[2],w===80?15:12);
  claim(m,0);assert.equal(ie(m),bit);assert.equal(shadow(m),bit);
 }
 const bad=make('bit',{patch:(b,at)=>{const p=at('TMSR')+6;assert.equal(b.read(p),0x3a);[0xaf,0,0].forEach((v,i)=>b.write(p+i,v))}});
 const t=find(bad,4);armed(bad,t,40);call(bad,word(bad,t+6));
 assert.throws(()=>assert.equal(ie(bad),32),assertionOnly);
});

test('KS40 accepted widths preserve IE and claimed or invalid widths change nothing',()=>{
 const {m,table}=fresh();
 for(const w of [32,40,80])for(const bit of [0,32]){
  armed(m,table,w,bit);
  assert.equal(call(m,word(m,table+m.sym('VDPWID')),{a:w===80?40:80}).flags.C,1);
  assert.equal(m.read(table+14),w);assert.equal(shadow(m),bit);
  claim(m,0);const next=w===32?40:32;
  assert.equal(call(m,word(m,table+m.sym('VDPWID')),{a:next}).flags.C,0);
  call(m,word(m,table+6));assert.equal(ie(m),bit);assert.equal(shadow(m),bit);
  for(const a of [0,31,81]){assert.equal(call(m,word(m,table+m.sym('VDPWID')),{a}).flags.C,1);assert.equal(m.read(table+14),next);assert.equal(shadow(m),bit)}
 }
});

test('KS40 real warm boot clears hardware and shadow before PZINIT claimed or unclaimed',()=>{
 for(const held of [false,true]){
  const {m,table}=fresh();armed(m,table,40);if(!held)claim(m,0);
  assert.equal(ie(m),32);const depth=warm(m);assert.equal(ie(m),0);assert.equal(shadow(m),0);assert.equal(depth,held?12:4,"KD-250 warm depth");
  call(m,word(m,table+6));assert.equal(ie(m),0);
 }
 for(const kind of ['skip-clear','stale-shadow']){
  // The clear is VDP.SVC's VDICLR (page function 3), which the ROM's VIDICLR calls.
  const bad=kind==='stale-shadow'
   ?make('bit',{patch:(b,at)=>{const p=at('VDICLR')+1;assert.equal(b.read(p),0x32);[0,0,0].forEach((v,i)=>b.write(p+i,v))}})
   :make('bit',{mutate:(rom,at)=>{const target=at('VIDICLR')+0xc000,p=rom.indexOf(Buffer.from([0xcd,target&255,target>>8]),at('WBOOTR'));assert.ok(p>=at('WBOOTR')&&p<at('PZINIT'));rom.set([0,0,0],p)}});
  const t=find(bad,4);armed(bad,t,40);claim(bad,0);warm(bad);
  assert.throws(()=>{assert.equal(ie(bad),0);assert.equal(shadow(bad),0)},assertionOnly);
 }
});

test('KS40 quit and abort clear before vector teardown and incompatible ownership cannot arm',()=>{
 // A provisional transient client, not an installed IRQ handler.
 for(const exit of ['quit','abort']){
  const {m,table}=fresh(),owner=0x2200;let owns=false;
  const arm=()=>{assert.ok(owns);assert.equal(m.read(0x38),0xc3);assert.equal(word(m,0x39),owner);reg(m,table,1,0xf0)};
  assert.equal(claim(m,1).a,0);owns=true;m.write(0x38,0xc3);setword(m,0x39,owner);arm();
  claim(m,0);assert.equal(ie(m),32,'hooked target retains the session');
  claim(m,1);reg(m,table,1,0xd0);assert.equal(ie(m),0,exit+' clear before vector teardown');assert.equal(shadow(m),0);
  setword(m,0x39,0x2300);assert.throws(arm,assertionOnly);assert.equal(ie(m),0);assert.equal(shadow(m),0);claim(m,0);
 }
});

test('KS40 bare and absent VDP paths clear safely without absent-device port access',()=>{
 // Without the matrix VDP.SVC cannot load: no driver, so the ROM's VIDICLR clears R1 itself.
 const bare=make('bit',{matrix:false});assert.equal(word(bare,bare.sym('VDVEC')),0,'no VDP.SVC');
 bare.cpu.hardware.ioWrite(191,0xe0);bare.cpu.hardware.ioWrite(191,0x81);warm(bare);
 assert.equal(ie(bare),0);
 // XR-04: a bare VDP is left blanked (80h), not unblanked by the 32-column C0h.
 assert.equal(state(bare).registers[1],0x80,'bare warm boot writes blanked R1');
 assert.deepEqual(bare.vdpPorts.filter(p=>p.direction==='write').slice(-2).map(p=>p.value),[0x80,0x81]);
 const missing=make('bit',{tms:false,matrix:false});warm(missing);
 assert.deepEqual(missing.vdpPorts,[]);
 const bad=make('bit',{tms:false,matrix:false,mutate:(rom,at)=>{const p=at('VIDICLR')+5;assert.equal(rom[p],0xc8);rom[p]=0}});
 warm(bad);assert.throws(()=>assert.deepEqual(bad.vdpPorts,[]),assertionOnly);
});

// The ROM keeps no VDP state at cold boot now: VDP.SVC's IE shadow starts
// clear over RAM that held FFh, and its console starts at 40 columns.
test('KS40 VDP.SVC loads over stale RAM with its IE shadow clear and its console at 40 columns',()=>{
 const m=make('bit',{ramFill:0xff});
 assert.equal(m.read(at(m,'VDWID')),40);assert.equal(m.read(m.sym('VWID')),40);assert.equal(shadow(m),0);assert.deepEqual(m.violations,[]);
});

test('KS40 VDP version4 keeps width minimum3 ABI6.10 and every public state offset',()=>{
 const {m,table}=fresh();assert.equal(m.sym('VDPVER'),4);assert.equal(m.sym('VDPWVER'),3);
 assert.equal(m.read(m.sym('ABIMAJ')),6);assert.equal(m.read(m.sym('ABIMIN')),12);
 m.write(table+m.sym('VDPVRB'),3);find(m,4,false);assert.equal(find(m,3),table);
 m.write(table+m.sym('VDPVRB'),2);find(m,3,false);find(m,4,false);m.write(table+m.sym('VDPVRB'),5);assert.equal(find(m,4),table);
 for(const [name,value]of Object.entries({VDPREG:16,VDPFIL:18,VDPWR:20,VDPRD:22,VDPWID:24,VDPVRB:36,VDPTPD:41,VDPTPS:42,VDNT32:0x3000,VDNT40:0x3000,VDNT80:0x3000,VDPMNT:0x3000,VDR132:0xc0,VDR140:0xd0,VDR180:0xd0,LATCHV:0x40,SYSLAT:0xff,LATEXP:4,LCDCMD:4,LCDDAT:0x84,VDPDAT:0xbe,VDPCTL:0xbf}))assert.equal(m.sym(name),value,name);
 // VDP.SVC's VDBLK; its row table, no public offset, is no longer at 47.
 for(const [name,value]of Object.entries({VDWID:14,VDREC:26,VDTIE:39,VDTPD:41,VDTPS:42,VDREGP:45}))assert.equal(SVC[name]-SVC.VDBLK,value,name);
 const con=Buffer.from(Array.from({length:m.sym('CONWD')-m.sym('CMDCON')},(_,i)=>m.read(m.sym('CMDCON')+i)));
 const tecSvc=m.sym('TEC_SVC');
 assert.ok(con.includes(Buffer.from([1,m.sym('TN_FIND'),3,0xcd,tecSvc&255,tecSvc>>8])));
});

test('KS40 DEMO and VIDMODE match their expected native bytes and DEMO equals actual TAS media',async()=>{
 for(const [name,length,hash]of [['demo',1378,'9d5bc0c6f402241c1618235a0a4a87b0b90f2b5920c1054550bbec264260684b'],['vidmode',61,'db1ea487e5cd573149bdfa61853366efefc19e450b0920094ab111dc2ba665df']]){
  const {bytes}=await assembleProgram(root+(name==='demo'?'/programs/DEMO.ASM':'/test/programs/'+name+'.asm'));assert.equal(bytes.length,length);assert.equal(sha(bytes),hash,'exact measured baseline native '+name);
  if(name==='demo')assert.ok(Buffer.from(bytes).equals(readFileSync(root+'/dist/DEMO.COM')),'actual TAS media DEMO');
 }
 // DEMO.ASM's exact text: the card ships it, comments and all, so a
 // change to any line, not only to the code, must be seen.
 assert.equal(sha(readFileSync(root+'/programs/DEMO.ASM')),'fd2420962afabbb8897eb874c151eacecc8b324bc55690ded8d87172ccc1338d');
 // HELLO3.ASM's too: the card ships test/programs/hello3.asm as it is.
 assert.equal(sha(readFileSync(root+'/test/programs/hello3.asm')),'f0c93f35b475007cc7b2e22fef4ad21ba30900210570d018f0f2d41bae5ae3d5');
});
