// Decode a generated program in the postfix layout (BZ-25): JP START at
// 0100h, the application from 0103h, then the console from its offset 3,
// the optional transfer and control modules and integer printer, the
// numeric groups, scalar cells and the footer. Each copied template is checked byte for byte
// against the compiler's template after its relocation words are adjusted
// by the module deltas, so a wrong base or a damaged byte is rejected. The
// tables themselves are checked against the templates by build-native.mjs. The numeric groups are left to their own verifiers.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const read=f=>readFileSync(new URL('../src/generated/'+f,import.meta.url),'utf8');
function include(file,label){
 const text=read(file),symbols={};
 for(const m of text.matchAll(/^(\w+) EQU \$([0-9A-F]+)$/gm))symbols[m[1]]=parseInt(m[2],16);
 const at=text.indexOf(label+':');assert.ok(at>=0,label);
 const bytes=[];for(const line of text.slice(at).split('\n').slice(1)){if(!line.startsWith('  DB '))break;for(const b of line.slice(5).split(','))bytes.push(parseInt(b.slice(1),16));}
 return{symbols,bytes:Uint8Array.from(bytes)};
}
const con=include('runtime.inc','RTDATA'),go=include('goto.inc','GODATA'),ct=include('control.inc','CTDATA');
const fix={RT_FIX:include('rtfix.inc','RT_FIX').bytes,GO_FIX:include('rtfix.inc','GO_FIX').bytes,CT_FIX:include('rtfix.inc','CT_FIX').bytes};
export const templates={console:con.symbols,transfer:go.symbols,control:ct.symbols,consoleBytes:con.bytes.length,transferBytes:go.bytes.length,controlBytes:ct.bytes.length};

// The packed table NMSTREAM reads: [offset, class] for each word.
export function fixups(table){
 const out=[];let prev=0;
 for(let i=0;table[i]!==0;){const b=table[i];if((b&63)===0){prev=table[i+1]|table[i+2]<<8;out.push([prev,table[i+3]]);i+=4;}else{prev+=b&63;out.push([prev,b>>6]);i++;}}
 return out;
}
function relocated(bytes,table,deltas){
 const out=Buffer.from(bytes);
 for(const [o,c] of fixups(table)){assert.ok(o+1<out.length,'fixup within template');assert.ok(Number.isInteger(deltas[c]),'class '+c+' has a delta');out.writeUInt16LE((out.readUInt16LE(o)+deltas[c])&65535,o);}
 return out;
}
const word=(b,a)=>b[a-0x100]|b[a-0x0ff]<<8;
const same=(bytes,at,expected)=>at-0x100+expected.length<=bytes.length&&Buffer.compare(Buffer.from(bytes.subarray(at-0x100,at-0x100+expected.length)),expected)===0;

// The integer printer, INTPRT.ASM's NIpr, which the compiler copies after
// the templates for a PRINT of a proven word. Its one fixup, the word at
// offset 5, is its own address plus 71, the trailing space's place.
// build-native.mjs requires the compiler to hold exactly these bytes.
export const intPrinter=Buffer.from('7c179f4f110000d53e20cb79280daf956f3e009c673e00994f3e2df50618af29cb1117fe0a3803d60a2c10f3c6301b127cb5b120e7f11b12e17d933c47ebc9000000000000000020','hex');
export const intPrinterAt=at=>{const b=Buffer.from(intPrinter);b.writeUInt16LE(at+71,5);return b;};

export function decodeImage(bytes){
 const C=con.symbols,G=go.symbols,T=ct.symbols;
 assert.equal(bytes[0],0xc3,'image starts with JP');
 const start=bytes[1]|bytes[2]<<8,rt=start-C.RTSTART,appEnd=0x103+rt;
 assert.ok(appEnd>0x103&&appEnd-0x100+C.RTLEN-3<=bytes.length,'console follows the application');
 const footer=Buffer.from(bytes).lastIndexOf(Buffer.from('BZ01'))+0x100;
 // The footer pointer, entry word and the arena's base that RST 5
 // restores are written by the compiler after relocation, so they are read
 // from the image and checked separately. The base is 0 without an arena,
 // else inside the image, past the console and before the footer.
 const consoleBase=0x100+rt,entry=word(bytes,consoleBase+C.RTENTRY),arenaBase=word(bytes,consoleBase+C.RT_EVB);
 // The console table's offsets count from offset 3, where copying starts.
 const span=relocated(con.bytes.subarray(3),fix.RT_FIX,[rt]);
 span.writeUInt16LE(footer,C.RTPTR-3);span.writeUInt16LE(entry,C.RTENTRY-3);span.writeUInt16LE(arenaBase,C.RT_EVB-3);
 assert.ok(arenaBase===0||(arenaBase>=consoleBase+C.RTLEN&&arenaBase<footer),'arena base inside the image');
 const diff=[];for(let i=0;i<span.length;i++)if(bytes[appEnd-0x100+i]!==span[i])diff.push(i+3);
 assert.equal(diff.length,0,'relocated console template differs at template offsets '+diff.slice(0,12).join(','));
 let p=consoleBase+C.RTLEN,transfer=false,control=false,go_=null,ct_=null;
 const goDelta=p-G.GOTOADDR;
 if(same(bytes,p,relocated(go.bytes,fix.GO_FIX,[rt,goDelta]))){transfer=true;go_=goDelta;p+=go.bytes.length;
  const ctDelta=p-T.CT_BOOT;
  if(same(bytes,p,relocated(ct.bytes,fix.CT_FIX,[rt,goDelta,ctDelta]))){control=true;ct_=ctDelta;p+=ct.bytes.length;
   assert.ok(same(bytes,p,Buffer.from([0xc3,0x03,0x01])),'control continues to the application');p+=3;}}
 let printer=null;if(same(bytes,p,intPrinterAt(p))){printer=p;p+=intPrinter.length;}
 return{start,consoleDelta:rt,transferDelta:go_,controlDelta:ct_,applicationEnd:appEnd,entry,footer,transfer,control,numericBase:p,
  addresses:{print:C.RT_PRINT+rt,printInline:C.RT_LIT+rt,printNewline:C.RT_EOL+rt,exit:C.RT_EXIT+rt,context:C.RT_CTX+rt,setSource:C.RT_SRC+rt,setStatement:C.RT_SRS+rt,arenaBase,fail:C.RT_FAIL+rt,error:transfer?G.GORAIS+go_:null,controlBoot:control?T.CT_BOOT+ct_:null,controlNext:control?T.CT_NEXT+ct_:null,controlApp:control?T.CT_APP+ct_:null,intPrinter:printer}};
}
