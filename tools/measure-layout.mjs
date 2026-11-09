// Count the address words that the console, transfer and control templates
// would need relocated if they no longer sat at fixed addresses. Native TAS
// assembles each module at its inherited origin and again with its own base,
// or its imported addresses, moved by 100h. A word whose high byte rises by
// one while its low byte is unchanged is an address that follows that move.
// The first assembly must reproduce the template the compiler carries now.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';

const [root,packet,out]=process.argv.slice(2);
assert.ok(root&&packet&&out,'usage: measure-layout.mjs TECOS_ROOT PACKET_OUTPUT REPORT.json');
const h=await createHarness(root,packet);
const src=p=>readFileSync(new URL('../src/'+p,import.meta.url),'utf8');

// The bytes and symbols of a generated template include file.
function template(file,label){
 const text=src('generated/'+file),symbols={};
 for(const m of text.matchAll(/^(\w+) EQU \$([0-9A-F]+)$/gm))symbols[m[1]]=parseInt(m[2],16);
 const body=text.slice(text.indexOf(label+':')),bytes=[];
 for(const line of body.split('\n').slice(1)){if(!line.startsWith('  DB '))break;for(const b of line.slice(5).split(','))bytes.push(parseInt(b.slice(1),16));}
 return{symbols,bytes:Uint8Array.from(bytes)};
}

// Offsets of the words in a that moved by exactly 100h in b. Every other
// difference is an error, so a change of instruction width is caught.
function moved(a,b){
 assert.equal(a.length,b.length,'same template length at both origins');
 const words=[];
 for(let i=0;i<a.length;i++){
  if(a[i]===b[i])continue;
  assert.ok(i>0&&b[i]===((a[i]+1)&255)&&a[i-1]===b[i-1],'only whole address words move, at offset '+i);
  words.push(i-1);
 }
 return words;
}

const hex=v=>'$'+v.toString(16).toUpperCase();
const consoleNow=template('runtime.inc','RTDATA'),gotoNow=template('goto.inc','GODATA'),controlNow=template('control.inc','CTDATA');
const rt=consoleNow.symbols,go=gotoNow.symbols;

// Console: its source fixes ORG 0100h. Moving it pads 100h after that ORG.
const consoleSource=src('runtime/console.asm');
function consoleAt(shift){
 const text=shift?consoleSource.replace('  ORG $0100\n','  ORG $0100\n  DS $'+shift.toString(16)+'\n'):consoleSource;
 assert.ok(!shift||text!==consoleSource,'console origin found');
 const a=h.assemble(text,'RTCON'),marker=Buffer.from(a.bytes).indexOf('BZRT');
 return Uint8Array.from(a.bytes.slice(shift,marker));
}

// Transfer and control take their base and imports as EQU lines, as their
// prepare tools supply them, so each kind of move is measured separately.
function moduleAt(name,body,base,imports,marker,files){
 const inc=Object.entries({...imports,[base[0]]:base[1]}).map(([n,v])=>`${n} EQU ${hex(v)}`).join('\n')+'\n';
 const wrapper=`%include "${name}.INC"\n  ORG $0100\n  DS ${base[0]}-$0100\n%include "${body}"\n`;
 const a=h.assemble(wrapper,'RT'+name,{[name+'.INC']:inc,...files}),start=base[1]-0x100,end=Buffer.from(a.bytes).indexOf(marker,start);
 assert.ok(end>start&&a.bytes.slice(0,start).every(x=>x===0));
 return Uint8Array.from(a.bytes.slice(start,end));
}
const shiftAll=o=>Object.fromEntries(Object.entries(o).map(([n,v])=>[n,v+0x100]));

const rows=[];
function record(name,now,at,base,imports){
 const home=at(base,imports);
 assert.equal(sha(home),sha(now.bytes),name+' reassembles to the carried template');
 const own=moved(home,at([base[0],base[1]+0x100],imports)),external=Object.keys(imports).length?moved(home,at(base,shiftAll(imports))):[];
 rows.push({module:name,bytes:home.length,base:base[1],imports:Object.keys(imports),ownWords:own.length,importWords:external.length,ownOffsets:own,importOffsets:external});
}

const c0=consoleAt(0);assert.equal(sha(c0),sha(consoleNow.bytes),'console reassembles to the carried template');
const cOwn=moved(c0,consoleAt(0x100));
rows.push({module:'console',bytes:c0.length,base:0x100,imports:[],ownWords:cOwn.length,importWords:0,ownOffsets:cOwn,importOffsets:[]});

const gotoFiles={'GOTO.ASM':src('runtime/goto.asm')};
record('transfer',gotoNow,(b,i)=>moduleAt('GO','GOTO.ASM',b,i,'BZGO',gotoFiles),['GOBASE',rt.RT_APP],{RT_PRINT:rt.RT_PRINT,RT_FAIL:rt.RT_FAIL,RT_COL:rt.RT_COL,RT_CTX:rt.RT_CTX});
const ctrlFiles={'CTRLBOOT.ASM':src('runtime/ctrlboot.asm'),'CONTROL.ASM':src('runtime/control.asm')};
record('control',controlNow,(b,i)=>moduleAt('CT','CTRLBOOT.ASM',b,i,'BZCT',ctrlFiles),['CTLINK',go.GOAPP],{RT_CTX:rt.RT_CTX,CTERROR:go.GORAIS,RT_FAIL:rt.RT_FAIL});

const report={kind:'native-layout-relocation-count',pins:h.pins,method:'Native TAS assembly at the inherited origin and with the base or imports moved by 100h; whole-word differences only',rows:rows.map(({ownOffsets,importOffsets,...r})=>r),offsets:Object.fromEntries(rows.map(r=>[r.module,{own:r.ownOffsets,imports:r.importOffsets}])),scope:'Relocation word counts for the three fixed-address templates; not a compiler build or BASIC qualification'};
writeFileSync(out,JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify(report.rows));
