// Native classic Save: the document to NAME.$$$ with a running CRC and one
// read-back, then NAME.BAK out, NAME.TXT to NAME.BAK and NAME.$$$ to
// NAME.TXT, a two-copy phase marker in NAME.$SV between them. Cold CLRECOV
// after a stop at every sector write of the marker and the names, and at
// sampled writes of NAME.$$$. CLAGAIN reopens the engine on the saved file:
// two resizing Saves in a row, the whole document read back through the
// engine after each.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {resolve,join,dirname} from 'node:path';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig} from './clfixtur.mjs';
const {volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const canonical=b=>{const out=Buffer.alloc(Math.ceil(b.length/128)*128,26);b.copy(out);return out;};
const DRIVES={1:'A',2:'B'};
const has=(image,d,n)=>volume(image,DRIVES[d]).list().map(f=>f.name??f).includes(n);
const read=(image,d,n)=>Buffer.from(volume(image,DRIVES[d]).read(n));
const names=(image,d)=>volume(image,DRIVES[d]).list().map(f=>f.name??f).filter(n=>n.startsWith('SOURCE.')).sort();

// Files go on the card before the boot, so TEC-OS sees them as a program would.
function setup({size,drive=1,bak=null,copy=drive!==1,extra=[]}){
  const text=Buffer.from(Array.from({length:size},(_,i)=>i%64===63?10:i%64===62?13:65+i%26));
  const body=Buffer.concat([text,Buffer.from([26])]),d=DRIVES[drive];
  const userFiles=[...(copy?[{drive:d,name:'SOURCE.TXT',bytes:body}]:[]),...(bak?[{drive:d,name:'SOURCE.BAK',bytes:bak}]:[]),...extra];
  const r=rig({text:body,userFiles});
  for(const[k,v]of Object.entries({CRCFAST:1,VFMODE:1,VTMODE:3,VQMODE:1,VQSIZE:32,VEMODE:1,JSKIP:1}))r.m.write(s[k],v);
  assert.equal(r.call('VOOPEN').error,0);
  r.select(r.leaf({kind:0,offset:0,length:size}));
  r.expected=Buffer.from(text);
  r.drive=drive;r.m.write(s.CLNAME,drive);
  r.old=has(r.image,drive,'SOURCE.TXT')?read(r.image,drive,'SOURCE.TXT'):null;
  r.bak=bak?read(r.image,drive,'SOURCE.BAK'):null;
  return r;
}
function edit(r,pos,cut,data){put(r.m,s.VPOS,pos);put(r.m,s.VECUT,cut);setword(r.m,s.VACOUNT,data.length);data.forEach((b,i)=>r.m.write(s.VAPUT+i,b));assert.equal(r.call('VAEDIT').error,0);r.expected=Buffer.concat([r.expected.subarray(0,pos),data,r.expected.subarray(pos+cut)]);}
function edits(r){edit(r,0,0,Buffer.from('; start\r\n'));edit(r,Math.floor(r.expected.length/2),9,Buffer.from('middle\r\n'));edit(r,r.expected.length,0,Buffer.from('; end\r\n'));}
// The complete result: NAME.TXT new, NAME.BAK the old file, nothing else.
function complete(image,r){assert.deepEqual(names(image,r.drive),['SOURCE.BAK','SOURCE.TXT']);assert.deepEqual(read(image,r.drive,'SOURCE.TXT'),canonical(r.expected));assert.deepEqual(read(image,r.drive,'SOURCE.BAK'),r.old);}
// Nothing published: NAME.TXT old, the previous NAME.BAK as it was.
function untouched(image,r,bak){assert.deepEqual(names(image,r.drive),bak?['SOURCE.BAK','SOURCE.TXT']:['SOURCE.TXT']);assert.deepEqual(read(image,r.drive,'SOURCE.TXT'),r.old);if(bak)assert.deepEqual(read(image,r.drive,'SOURCE.BAK'),r.bak);}

// Runs CLSAVE, keeping a copy of the card after the sector writes WANT picks.
function save(r,want=()=>false){
  const at=r.trace.length,previous=r.m.sd.onWrite,cuts=[];let sectors=0;
  r.m.sd.onWrite=image=>{sectors++;const state=r.m.read(s.CLSTATE);if(want(sectors,state))cuts.push({write:sectors,state,image:Buffer.from(image)});if(previous)previous(image);};
  const q=r.call('CLSAVE');r.m.sd.onWrite=previous;
  const t=r.trace.slice(at);
  return {...q,state:r.m.read(s.CLSTATE),sectorWrites:sectors,bdos:Object.fromEntries([15,16,17,19,20,21,22,23,26,33,34,48].map(fn=>[fn,t.filter(x=>x.fn===fn).length])),cuts};
}
// A cold machine on the stopped card runs CLRECOV.
function recover(card,drive){const c=rig({card:new Uint8Array(card)});c.m.write(s.CLNAME,drive);const q=c.call('CLRECOV');return {...q,state:c.m.read(s.CLSTATE),image:c.image};}
const row=(name,r,q)=>{const {cuts,...rest}=q;rows.push({case:name,drive:DRIVES[r.drive],oldBytes:r.old?.length??0,newBytes:r.expected.length,...rest});console.log(`${rows.length}: ${name} ${rest.secondsAt4MHz?.toFixed(2)} s`);};

// 1. The measured Saves: 30 and 64 KiB on A and B, an existing backup on each.
for(const drive of [1,2])for(const size of [30720,65536]){
  const r=setup({size,drive,bak:Buffer.from('previous backup\r\n\x1a')});edits(r);
  const q=save(r);assert.equal(q.error,0,JSON.stringify(q));assert.equal(q.state,4);complete(r.image,r);
  row(`Save ${size/1024} KiB with a previous backup`,r,q);
}

// 2. A first Save: no NAME.TXT on the drive yet, so nothing becomes NAME.BAK.
{const r=setup({size:1024,drive:2,copy:false});edits(r);const q=save(r);assert.equal(q.error,0);assert.equal(q.state,4);assert.deepEqual(names(r.image,2),['SOURCE.TXT']);assert.deepEqual(read(r.image,2,'SOURCE.TXT'),canonical(r.expected));row('first Save with no old file',r,q);}

// 3. A marker on the card refuses CLSAVE, which writes nothing.
{const r=setup({size:1024,extra:[{drive:'A',name:'SOURCE.$SV',bytes:Buffer.alloc(256)}]});edits(r);const q=save(r);assert.equal(q.error,3);assert.equal(q.sectorWrites,0);assert.equal(q.state,0);row('a marker refuses Save',r,q);}

// 4. A stale NAME.$$$ with no marker is a cut write: CLSAVE replaces it.
{const r=setup({size:1024,extra:[{drive:'A',name:'SOURCE.$$$',bytes:Buffer.from('half\x1a')}]});edits(r);const q=save(r);assert.equal(q.error,0);complete(r.image,r);row('stale NAME.$$$ replaced',r,q);}

// 5. Stops after every sector write of the marker and the names, and every
// eighth of NAME.$$$, then a cold CLRECOV. Before the marker the old state
// stands; once the marker is on the card the Save completes.
for(const drive of [1,2]){
  const bak=Buffer.from('previous backup\r\n\x1a');
  const r=setup({size:30720,drive,bak});edits(r);
  const q=save(r,(n,state)=>state>=2||n%8===0);assert.equal(q.error,0);complete(r.image,r);
  let old=0,done=0;
  for(const cut of q.cuts){
    const c=recover(cut.image,drive);assert.equal(c.error,0,JSON.stringify({write:cut.write,state:cut.state,error:c.error}));
    if(cut.state>=3){complete(c.image,r);done++;}
    else if(cut.state<2){untouched(c.image,r,bak);old++;}
    else{try{complete(c.image,r);done++;}catch{untouched(c.image,r,bak);old++;}}
  }
  rows.push({case:'cold CLRECOV after each stop',drive:DRIVES[drive],stops:q.cuts.length,oldStateStands:old,saveCompleted:done,saveSectorWrites:q.sectorWrites});
  console.log(`${rows.length}: ${q.cuts.length} stops on ${DRIVES[drive]}, ${old} old, ${done} complete`);
}

// 6. A marker with neither copy whole was cut as it was made: CLRECOV drops
// it and NAME.$$$, leaving the old file.
{const r=setup({size:1024,extra:[{drive:'A',name:'SOURCE.$$$',bytes:Buffer.from('new\x1a')},{drive:'A',name:'SOURCE.$SV',bytes:Buffer.alloc(256,7)}]});
 const c=recover(r.image,1);assert.equal(c.error,0);untouched(c.image,r,null);rows.push({case:'torn marker dropped',error:c.error});console.log(`${rows.length}: torn marker dropped`);}

// 7. Save, CLAGAIN, edit, Save, CLAGAIN: the engine reads the saved file, the
// second Save keeps the first as NAME.BAK, and each reopened document reads
// back whole through the engine.
const ram=(r,p,n)=>Buffer.from(Array.from({length:n},(_,i)=>r.m.read(p+i)));
function full(r){r.call('VTDROP');r.m.write(s.OVCVALID,0);assert.equal(r.call('VABEGIN').error,0);for(let at=0;at<r.expected.length;){put(r.m,s.VPOS,at);setword(r.m,s.VTREQ,128);assert.equal(r.call('VAREAD').error,0);const n=r.m.read(s.VTN);assert.ok(n>0);assert.deepEqual(ram(r,s.VTOUT,n),r.expected.subarray(at,at+n));at+=n;}assert.equal(r.call('VAEND').error,0);}
function again(r,name){const q=r.call('CLAGAIN');assert.equal(q.error,0,JSON.stringify({q,verr:r.m.read(s.VERR)}));assert.equal(wide(r.m,s.VDOC),r.expected.length);full(r);rows.push({case:name,drive:DRIVES[r.drive],bytes:r.expected.length,...q});console.log(`${rows.length}: ${name} ${q.secondsAt4MHz.toFixed(2)} s`);}
for(const drive of [1]){
  const r=setup({size:30720,drive,bak:Buffer.from('previous backup\r\n\x1a')});edits(r);
  let q=save(r);assert.equal(q.error,0);complete(r.image,r);row('first of two Saves, 30 KiB',r,q);
  again(r,'CLAGAIN after the first Save');
  const first=canonical(r.expected);r.old=read(r.image,drive,'SOURCE.TXT');assert.deepEqual(r.old,first);
  edit(r,100,4000,Buffer.from('shrunk\r\n'));for(let i=0;i<9;i++)edit(r,r.expected.length,0,Buffer.alloc(1000,0x41+i));
  q=save(r);assert.equal(q.error,0);complete(r.image,r);assert.deepEqual(read(r.image,drive,'SOURCE.BAK'),first);row('second Save after the reopen',r,q);
  again(r,'CLAGAIN after the second Save');
  r.old=read(r.image,drive,'SOURCE.TXT');
  edit(r,0,0,Buffer.from('third\r\n'));q=save(r);assert.equal(q.error,0);complete(r.image,r);row('third Save after the reopen',r,q);
}

for(const [f,h] of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/clsave.json'));mkdirSync(dirname(out),{recursive:true});
writeFileSync(out,JSON.stringify({scope:'Native classic Save over the owned-text engine: one rendering to NAME.$$$ with a running CRC and one read-back; NAME.BAK deleted, NAME.TXT renamed to NAME.BAK and NAME.$$$ to NAME.TXT, with a two-copy phase marker NAME.$SV; cold CLRECOV after stops at sector writes. No engine rebinding after Save, live-editor integration, controller faults or hardware.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),sources,runnerSha256,fixtureSha256,cases:rows.length,rows},null,1)+'\n');
console.log(`Native classic Save: ${rows.length} cases passed; ${out}`);
