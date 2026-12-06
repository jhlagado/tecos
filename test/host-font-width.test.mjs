import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,mkdtempSync,mkdirSync,writeFileSync,symlinkSync,rmSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {prepareCard,setDisplayLine} from '../host/card.mjs';
import {createContainer,parseContainer,findVolume,volumePayload} from '../tools/lib/container.mjs';
import {CpmVolume} from '../tools/lib/cpmfs.mjs';
import {VDP_SVC} from './lib/fixtures.mjs';
const root=resolve(import.meta.dirname,'..');
const disk=image=>{const a=findVolume(parseContainer(image),'A');return new CpmVolume(volumePayload(image,a),a.g)};
const card=()=>{const image=createContainer([{geometry:'G1M',label:'SYSTEM',mount:'A'}]);disk(image).write('VDP.SVC',VDP_SVC);return image};
const startup=image=>Buffer.from(disk(image).read('STARTUP.CMD')).toString().split('\x1a')[0];
function mapping(prepare,set){
 for(const width of [32,40,80]){
  const image=card();disk(image).write('STARTUP.CMD',Buffer.from('CON CRT 32\r\nDIR!PICO.SVC!:DIR B:\r\n\x1a'));// an older card's : becomes &
  assert.deepEqual(prepare(image,'tms',width),{problem:null,note:null,changed:true});
  assert.equal(startup(image),`CON VDP ${width}\r\nDIR &DIR B:\r\n`);
  assert.equal(prepare(image,'tms',width).changed,false);assert.equal(set(image,'tms',width),false);
 }
 const implicit=card();prepare(implicit,'tms');assert.equal(startup(implicit),'CON VDP 80\r\n','public default80');
 const readOnly=card();disk(readOnly).write('STARTUP.CMD',Buffer.from('DIR\r\n\x1a'),{readOnly:true});const before=readOnly.slice();assert.match(prepare(readOnly,'tms',80).problem,/read-only/);assert.deepEqual(readOnly,before);
 const full=card(),a=disk(full);for(let i=0;a.list().length<a.entries;i++)a.write(`F${i}.DAT`,new Uint8Array());const old=full.slice();assert.ok(prepare(full,'tms',80).problem);assert.deepEqual(full,old);
}
test('host width choices explicitly select all modes and preserve atomicity and chains',()=>mapping(prepareCard,setDisplayLine));
// KD-488: the LCD, the ROM's console, gets no line, so a card with none boots
// to it; the GLCD gets CON GLCD, which loads GLCD.SVC; WIDTH is the VDP's alone.
test('host display choices: no line for the LCD, CON GLCD for the GLCD, each replacing the others',()=>{
 const image=card();disk(image).write('GLCD.SVC',VDP_SVC);disk(image).write('STARTUP.CMD',Buffer.from('VDP.SVC\r\nGLCD.SVC\r\nCON LCD\r\nDIR\r\n\x1a'));
 assert.equal(prepareCard(image,'glcd',40).changed,true);assert.equal(startup(image),'CON GLCD\r\nDIR\r\n','the GLCD line, the width unused');
 assert.equal(prepareCard(image,'tms',32).changed,true);assert.equal(startup(image),'CON VDP 32\r\nDIR\r\n');
 assert.equal(prepareCard(image,'lcd',80).changed,true);assert.equal(startup(image),'DIR\r\n','no display line: the LCD');
 assert.equal(setDisplayLine(image,'lcd',40),false);
 const noGlcd=card();assert.match(prepareCard(noGlcd,'glcd').problem,/no GLCD\.SVC/);assert.equal(prepareCard(noGlcd,'lcd').problem,null);
});
test('host width validator rejects the old cold80 omission in a disposable source copy',async()=>{
 mkdirSync(resolve(root,'build'),{recursive:true});const temp=mkdtempSync(resolve(root,'build/host-width-'));
 try{
  mkdirSync(temp+'/host');symlinkSync(resolve(root,'tools'),temp+'/tools');
  for(const f of ['sha256.mjs','starter-history.mjs'])symlinkSync(resolve(root,'host',f),temp+'/host/'+f);
  const source=readFileSync(resolve(root,'host/card.mjs'),'utf8'),anchor='tms: `CON VDP ${width}`';assert.ok(source.includes(anchor));
  writeFileSync(temp+'/host/card.mjs',source.replace(anchor,'tms: Number(width) === 80 ? null : `CON VDP ${width}`'));
  const bad=await import(pathToFileURL(temp+'/host/card.mjs'));assert.throws(()=>mapping(bad.prepareCard,bad.setDisplayLine),/CON VDP 80/);
 }finally{rmSync(temp,{recursive:true,force:true})}
});
