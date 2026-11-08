// Isolated source-only block-restart revision; UNRUN, no product reader.
// Original7904 source and packet remain unchanged.
import {readFileSync} from 'node:fs';
import {resolve, dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
export class DecoderError extends Error {
  constructor(code) { super(code); this.name='DecoderError'; }
}
const fail = s => { throw new DecoderError(s); };
const bound = (n, max, why) => {
  if (!Number.isSafeInteger(n) || n < 0 || n > max) fail(why);
  return n;
};
const ceil = (n, d) => Math.ceil(n / d);
const word = (b, p) => b[p] + 256*b[p+1];
const alphabet = ' ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_';
function packed(b, flags = true) {
  const f = b[5];
  if (flags ? ((f & 8) || !(f & 64) || ((f & 48) === 48)) : (f & 248)) fail('symbol-flags');
  const a = word(b, 0), c = word(b, 2), d = b[4] + 256*(f & 7);
  if (a >= 64000 || c >= 64000 || d >= 1600) fail('packed-name');
  const triple = n => [Math.floor(n/1600), Math.floor(n/40)%40, n%40];
  const digits=[...triple(a), ...triple(c), Math.floor(d/40), d%40];
  if (digits.some(i=>i>=alphabet.length)) fail('packed-name');
  const name = digits.map(i => alphabet[i]).join('').trimEnd();
  if (!/^[A-Z_][A-Z0-9_]{0,7}$/.test(name)) fail('packed-name');
  return {name, private:!!(f&128), label:!!(f&16), negative:!!(f&32), value:flags ? word(b,6) : null};
}
function zero(b, start, end, why) {
  for (let p=start; p<end; p++) if (b[p] !== 0) fail(why);
}
export function decode(b, image, {encoding, imageBase} = {}) {
  if (!(b instanceof Uint8Array) || !(image instanceof Uint8Array)) fail('binary-input');
  if (!['v2','A','B'].includes(encoding)) fail('external-encoding');
  bound(imageBase,65535,'image-base');
  if (b.length < 256 || b.length % 128) fail('file-records');
  // Largest file with globalsStart <= FFFF and 65535 eight-byte globals.
  if (b.length > (65535+4096+1)*128) fail('file-capacity');
  const h=b.length-128;
  if (String.fromCharCode(...b.subarray(h,h+4)) !== 'TDBG') fail('signature');
  const version=b[h+4];
  if (version !== (encoding === 'v2' ? 2 : 3) || b[h+5]) fail('version-flags');
  zero(b,h+16,b.length,'header-padding');
  const first=word(b,h+6), end=word(b,h+8)||65536, sum=word(b,h+10);
  const globalStart=word(b,h+12)*128, n=word(b,h+14);
  if (first >= end || first < imageBase || end-imageBase > image.length) fail('image-range');
  let checksum=0;
  for (let p=first-imageBase;p<end-imageBase;p++) checksum=(checksum+image[p])&65535;
  if (checksum !== sum) fail('checksum');
  if (globalStart < 128 || globalStart + ceil(n*8,128)*128 !== h) fail('globals-extent');
  const globals=[], byName=new Map();
  for (let i=0;i<n;i++) {
    const g=packed(b.subarray(globalStart+i*8,globalStart+i*8+8));
    if (g.private || byName.has(g.name)) fail('global-identity');
    if (i && g.value < globals[i-1].value) fail('globals-order');
    globals.push(g); byName.set(g.name,{...g, ordinal:i});
  }
  zero(b,globalStart+n*8,h,'globals-padding');
  let p=0,address=0,line=0,part=255,owner=0,closed=false,ordinal=0,ended=false;
  const statements=[], regions=[], groups=[], owners=[], lengths=new Map();
  const seenOwners=new Set(); let parts=null;
  const entries=[];
  const take = count => {
    if (p+count > globalStart) fail('stream-truncated');
    const out=b.subarray(p,p+count); p+=count; return out;
  };
  const u8=()=>take(1)[0], u16=()=>word(take(2),0);
  const inImage = a => {if (a < first || a >= end) fail('address-range');};
  const statement = () => {
    if (part === 255 || !line) fail('statement-location');
    if (closed) fail('statement-after-close');
    inImage(address); bound(++ordinal,65535,'statement-capacity');
    statements.push({address,line,part,owner,ordinal:ordinal-1,offset:entries.at(-1).offset});
  };
  while (p < globalStart && !ended) {
    entries.push({offset:p,address,line,part,owner,ordinal,closed});
    const c=u8();
    if (c) {
      address=c>>4 ? address+(c>>4) : u16();
      line=c&15 ? line+(c&15) : u16();
      bound(address,65535,'address-overflow'); bound(line,65535,'line-overflow'); statement(); continue;
    }
    const tag=u8();
    if (tag===1 || tag===16) {
      if (tag===16) part=u8();
      address=u16(); line=u16(); statement();
    } else if (tag>=32 && tag<=35) {
      const a=u16(); inImage(a); bound(regions.length+1,65535,'region-capacity');
      regions.push({address:a,kind:tag-32,ordinal:regions.length});
    } else if (tag===48) {
      const count=u16(), offset=p;
      if (!count) fail('empty-group');
      if (version===3 && (!owner || closed)) fail('group-owner');
      const symbols=[], names=new Set();
      for (let i=0;i<count;i++) {
        const s=packed(take(8));
        if (!s.private || names.has(s.name)) fail('private-identity');
        names.add(s.name); symbols.push(s);
      }
      bound(groups.length+1,65535,'group-capacity');
      groups.push({offset,count,owner,symbols});
      if (owner) owners[owner-1].group=groups.length; closed=version===3;
    } else if (tag===49) {
      if (version!==3) fail('scope-in-v2');
      // An empty close has no wire bytes.
      const s=packed(take(encoding==='A' ? 8 : 6),encoding==='A');
      const g=byName.get(s.name);
      if (!g || !g.label || g.negative || (encoding==='A' && (s.private || !s.label || s.negative || s.value!==g.value))) fail('scope-identity');
      if (seenOwners.has(s.name)) fail('duplicate-scope');
      bound(owners.length+1,65535,'owner-capacity');
      seenOwners.add(s.name); owners.push({name:s.name,globalOrdinal:g.ordinal,group:0});
      owner=owners.length; closed=false;
    } else if (tag===80) {
      if (parts!==null) fail('duplicate-parts');
      const count=u8(); parts=[];
      for (let i=0;i<count;i++) {
        const bytes=take(11);
        const field = f => /^[\x21-\x7e]+ *$/.test(f);
        const name=String.fromCharCode(...bytes);
        if (!field(name.slice(0,8)) || (name.slice(8)!=='   ' && !field(name.slice(8)))) fail('part-name');
        parts.push(name);
      }
    } else if (tag===96) {
      const id=u8(), v=take(3), length=v[0]+256*v[1]+65536*v[2];
      if (id===255 || lengths.has(id)) fail('part-length');
      lengths.set(id,length);
    } else if (tag===255) ended=true;
    else fail('tag');
  }
  if (!ended) fail('stream-end');
  if (ceil(p,128)*128!==globalStart) fail('stream-extent');
  zero(b,p,globalStart,'stream-padding');
  if (parts===null || parts.length!==lengths.size) fail('part-metadata');
  for (const id of lengths.keys()) if (id>=parts.length) fail('part-reference');
  for (const s of statements) if (s.part>=parts.length) fail('part-reference');
  if (version===3 && globals.filter(g=>g.label).length!==owners.length) fail('missing-scope');
  return {version,encoding,first,end,sum,globalStart,streamBytes:p,fileBytes:b.length,
    globals,parts,partLengths:parts.map((_,i)=>lengths.get(i)),statements,regions,groups,owners,entries};
}
// Exact lookups replayed from checkpoints in a target implementation. No inferred intervals.
export function lookup(d,q) {
  let id;
  if (d.version===2) return {status:'scope-unavailable'};
  if (q.kind==='owner') {
    id=d.owners.findIndex(o=>o.name===q.owner)+1;
    if (!id) return {status:'unavailable'};
  } else if (q.kind==='statement') {
    bound(q.ordinal,65535,'query-ordinal');
    if (q.ordinal>=d.statements.length) return {status:'unavailable'};
    id=d.statements[q.ordinal].owner;
  } else if (q.kind==='pc') {
    bound(q.address,65535,'query-address');
    const ids=new Set(d.statements.filter(s=>s.address===q.address).map(s=>s.owner));
    if (!ids.size) return {status:'unavailable'};
    if (ids.size>1) return {status:'ambiguous'};
    [id]=ids;
  } else fail('query-kind');
  const group=id ? d.groups[d.owners[id-1].group-1] : undefined;
  const s=group?.symbols.find(s=>s.name===q.name);
  return s ? {status:'found',ownerId:id,value:s.value} : {status:'not-found',ownerId:id};
}
// All fields are explicit target byte allocations, not JavaScript heap estimates.
export function layout(d,c) {
  const {base,limit,policy,stride,cacheSlots,sourceCheckpoints,native}=c;
  bound(base,65535,'arena-base'); bound(limit,65536,'arena-limit');
  if (limit<=base) fail('arena-range');
  if (base<d.end && limit>d.first) fail('arena-image-overlap');
  if (!['sparse','all'].includes(policy)) fail('checkpoint-policy');
  bound(stride,65535,'checkpoint-stride'); if (!stride) fail('checkpoint-stride');
  bound(cacheSlots,255,'cache-slots'); if (!cacheSlots) fail('cache-slots');
  bound(sourceCheckpoints,65535,'source-checkpoints');
  const nativeKeys=['codeBytes','constantBytes','workspaceBytes','stackBytes','loadCycles','lookupCycles','sourceSeekCycles'];
  if (!native || Object.keys(native).length!==nativeKeys.length || nativeKeys.some(k=>!Object.hasOwn(native,k))) fail('native-cost-required');
  for (const k of nativeKeys) if (native[k]!==null) bound(native[k],Number.MAX_SAFE_INTEGER,'native-cost');
  const nodes=[]; let at=base;
  const add=(name,bytes,alignment=1)=>{
    bound(bytes,65535,'structure-capacity');
    const padding=(alignment-at%alignment)%alignment;
    if (padding) {nodes.push({name:`${name}.alignment`,offset:at,bytes:padding}); at+=padding;}
    nodes.push({name,offset:at,bytes}); at+=bytes;
    if (at>limit) fail('arena-exhausted');
  };
  const checkpoints=d.statements.filter((_,i)=>policy==='all'||i%stride===0);
  const blocks=[];
  for (let start=0;start<d.globalStart;start+=512) {
    // Last complete entry start at or before the block; may replay a long group.
    let entry=d.entries[0];
    for (const e of d.entries) {if(e.offset>start) break; entry=e;}
    blocks.push(entry);
  }
  add('filterJump',3); add('commandTail',129);
  add('retainedHeader',128); add('debugAndSourceFcbs',72);
  add('dmaBounce',128); add('symbolScratch',8);
  add('decodeCursor',13); add('queryCursor',13);
  // Eight 24-bit positions; eight 16-bit counts; four status bytes.
  add('transactionPositionsCountsStatus',44);
  add('publishedDirectory',32,2); // sixteen word pointers/counts, committed last
  add('cacheReplacementHand',1);
  add('recordCache',134*cacheSlots); // valid/namespace/part/u24 record/data[128]
  add('partDirectory',16*d.parts.length,2);
  add('ownerDirectory',10*d.owners.length,2);
  add('privateGroupDirectory',7*d.groups.length);
  add('regionDirectory',5*d.regions.length);
  add('blockCursors',13*blocks.length);
  add('statementCheckpoints',13*checkpoints.length);
  add('globalRecordFirstValues',2*ceil(d.globals.length,16),2);
  add('sourceLineCheckpoints',8*sourceCheckpoints,2);
  const arenaBytes=at-base;
  const quantities=nativeKeys.filter(k=>native[k]===null);
  const totalBytes=quantities.some(k=>k.endsWith('Bytes')) ? null :
    arenaBytes+native.codeBytes+native.constantBytes+native.workspaceBytes+native.stackBytes;
  return {nodes,arenaBytes,arenaEnd:at,freeBytes:limit-at,blocks,checkpointCount:checkpoints.length,
    checkpoints,sourceRecordMax:131071,debugRecordMax:69631,totalBytes,native,unmeasured:quantities,
    nativeIntegration:false};
}
// Keys never steal a namespace bit from a record or use FFFF as an empty key.
export function cacheKey(namespace,part,record) {
  if (!['debug','source'].includes(namespace)) fail('cache-namespace');
  bound(record,namespace==='debug'?69631:131071,'cache-record');
  if (namespace==='debug' ? part!==255 : (!Number.isInteger(part)||part<0||part>254)) fail('cache-part');
  return [1,namespace==='debug'?0:1,part,record%256,Math.floor(record/256)%256,Math.floor(record/65536)];
}
function canonical(name) {
  const c=name.padEnd(8,' ').split('').map(x=>alphabet.indexOf(x));
  const a=c[0]*1600+c[1]*40+c[2], b=c[3]*1600+c[4]*40+c[5], e=c[6]*40+c[7];
  return [a%256,Math.floor(a/256),b%256,Math.floor(b/256),e%256,Math.floor(e/256)];
}
export function materializeArena(d,a) {
  const base=a.nodes[0].offset, bytes=new Uint8Array(a.arenaBytes);
  const node=name=>a.nodes.find(n=>n.name===name);
  const put=(name,rows)=>{
    const n=node(name); let p=n.offset-base;
    for(const row of rows) for(const value of row) {bound(value,255,'arena-byte');bytes[p++]=value;}
    if(p>n.offset-base+n.bytes) fail('arena-serialization');
  };
  const u16=n=>[bound(n,65535,'arena-word')%256,Math.floor(n/256)];
  const u24=n=>[bound(n,16777215,'arena-u24')%256,Math.floor(n/256)%256,Math.floor(n/65536)];
  const cursor=e=>[...u24(e.offset),...u16(e.address),...u16(e.line),e.part,...u16(e.owner),...u16(e.ordinal),e.closed?1:0];
  const directory=[];
  for(const [name,count] of [['blockCursors',a.blocks.length],['regionDirectory',d.regions.length],
    ['privateGroupDirectory',d.groups.length],['ownerDirectory',d.owners.length],
    ['partDirectory',d.parts.length],['statementCheckpoints',a.checkpointCount],
    ['globalRecordFirstValues',ceil(d.globals.length,16)],['sourceLineCheckpoints',node('sourceLineCheckpoints').bytes/8]]) {
    const address=node(name).offset;
    directory.push([...u16(address===65536&&!count?0:address),...u16(count)]);
  }
  put('publishedDirectory',directory);
  put('transactionPositionsCountsStatus',[
    [d.streamBytes,d.globalStart,d.globalStart,d.fileBytes-128,0,0,0,a.arenaEnd].flatMap(u24),
    [d.globals.length,d.owners.length,d.groups.length,d.regions.length,a.checkpointCount,a.blocks.length,
      node('sourceLineCheckpoints').bytes/8,0].flatMap(u16),
    [1,d.version,d.encoding==='v2'?0:d.encoding==='A'?1:2,1]
  ]);
  put('partDirectory',d.parts.map((name,i)=>[...name.split('').map(c=>c.charCodeAt(0)),...u24(d.partLengths[i]),0,0]));
  put('ownerDirectory',d.owners.map(o=>[...canonical(o.name),...u16(o.globalOrdinal),...u16(o.group)]));
  put('privateGroupDirectory',d.groups.map(g=>[...u24(g.offset),...u16(g.count),...u16(g.owner)]));
  put('regionDirectory',d.regions.map(r=>[...u16(r.address),r.kind,...u16(r.ordinal)]));
  put('blockCursors',a.blocks.map(cursor));
  put('statementCheckpoints',a.checkpoints.map(s=>cursor(d.entries.find(e=>e.offset===s.offset))));
  put('globalRecordFirstValues',d.globals.filter((_,i)=>i%16===0).map(g=>u16(g.value)));
  // Invalid source checkpoints and invalid cache slots stay zero. Neither can hit.
  // Header, executable jump and FCBs need the native loader;
  // reserved bytes are counted. This candidate directory is not native publication.
  return bytes;
}
// Independent readback consumes only candidate bytes and three root addresses.
// It never receives decoder arrays or allocator nodes/counts/checkpoints.
export function readArena(bytes,{base,directoryAddress,headerAddress,transactionAddress}) {
  if(!(bytes instanceof Uint8Array)) fail('arena-readback-input');
  bound(base,65535,'arena-readback-base');
  const slice=(address,n)=>{
    if(!Number.isInteger(address)||!Number.isInteger(n)||n<0||address<base||address+n>base+bytes.length) fail('arena-readback-bound');
    return bytes.subarray(address-base,address-base+n);
  };
  const u24=(b,p)=>b[p]+256*b[p+1]+65536*b[p+2];
  const roots=slice(directoryAddress,32), header=slice(headerAddress,128), tx=slice(transactionAddress,44);
  const streamBytes=u24(tx,0), streamBound=u24(tx,3), version=header[4], encoding=['v2','A','B'][tx[42]];
  if(String.fromCharCode(...header.subarray(0,4))!=='TDBG'||header[5]||
    !encoding||version!==(encoding==='v2'?2:3)||tx[41]!==version||!tx[40]||tx[43]!==1||
    streamBytes<2||streamBytes>streamBound||streamBound!==word(header,12)*128) fail('arena-readback-header');
  const widths=[13,5,7,10,16,13,2,8], tables=[];
  const ranges=[[directoryAddress,directoryAddress+32],[headerAddress,headerAddress+128],
    [transactionAddress,transactionAddress+44]];
  for(let i=0;i<8;i++) {
    const address=word(roots,i*4),count=word(roots,i*4+2);
    const raw=count?slice(address,count*widths[i]):new Uint8Array();
    if(count) {
      if(ranges.some(([lo,hi])=>address<hi&&address+raw.length>lo)) fail('arena-readback-overlap');
      ranges.push([address,address+raw.length]);
    }
    tables.push({address,count,raw,width:widths[i]});
  }
  const rows=i=>Array.from({length:tables[i].count},(_,j)=>tables[i].raw.subarray(j*widths[i],(j+1)*widths[i]));
  const partCount=tables[4].count, ownerCount=tables[3].count, groupCount=tables[2].count;
  if(partCount>255) fail('arena-readback-part');
  const owners=rows(3).map(row=>({name:packed(row.subarray(0,6),false).name,globalOrdinal:word(row,6),group:word(row,8)}));
  const names=new Set();
  for(const o of owners) {
    if(names.has(o.name)||o.globalOrdinal>=word(header,14)||o.group>groupCount) fail('arena-readback-owner');
    names.add(o.name);
  }
  const groups=rows(2).map(row=>({offset:u24(row,0),count:word(row,3),owner:word(row,5)}));
  groups.forEach((g,i)=>{
    if(!g.count||g.offset+8*g.count>streamBytes||g.owner>ownerCount||
      (version===3&&(!g.owner||owners[g.owner-1].group!==i+1))) fail('arena-readback-group');
  });
  owners.forEach((o,i)=>{if(o.group&&groups[o.group-1].owner!==i+1) fail('arena-readback-owner');});
  const cursors=i=>rows(i).map(row=>{
    const e={offset:u24(row,0),address:word(row,3),line:word(row,5),part:row[7],owner:word(row,8),ordinal:word(row,10),closed:!!row[12]};
    if(e.offset>=streamBytes||e.owner>ownerCount||row[12]>1||(e.part!==255&&e.part>=partCount)) fail('arena-readback-cursor');
    return e;
  });
  const blocks=cursors(0),checkpoints=cursors(5);
  if(blocks.length!==ceil(streamBound,512)) fail('arena-readback-block-count');
  blocks.forEach((e,i)=>{
    if(e.offset>i*512) fail('arena-readback-block-boundary');
    if(i&&e.offset<blocks[i-1].offset) fail('arena-readback-block-order');
  });
  checkpoints.forEach((e,i)=>{
    if((i===0&&e.ordinal!==0)||(i&& (e.ordinal<=checkpoints[i-1].ordinal||e.offset<=checkpoints[i-1].offset))) fail('arena-readback-checkpoint-order');
  });
  return {version,encoding,streamBytes,streamBound,owners,groups,checkpoints,blocks,partCount,
    first:word(header,6),end:word(header,8)||65536};
}
// One internal kernel; seeds come only from the independently deserialized view.
// No decoder arrays, address index, checkpoint fallback or hidden prefix replay.
function replayKernel(view,b,seed,wanted=null,trace=null) {
  let {offset:p,address,line,part,owner,ordinal,closed}=seed;
  const result=[];
  const take=n=>{if(p+n>view.streamBytes||p+n>b.length) fail('replay-bound');const v=b.subarray(p,p+n);p+=n;return v;};
  const byte=()=>take(1)[0], w=()=>word(take(2),0);
  const emit=()=>{
    if(view.version===3&&closed) fail('replay-statement-after-close');
    if(part===255||part>=view.partCount||!line) fail('replay-statement-location');
    bound(address,65535,'replay-address');
    if(address<view.first||address>=view.end)fail('replay-address');
    bound(line,65535,'replay-line');
    bound(ordinal,65534,'replay-ordinal');
    const row={address,line,part,owner,ordinal:ordinal++};
    if(trace) trace.emittedOrdinals.push(row.ordinal);
    if(wanted===null||row.ordinal===wanted) result.push(row);
  };
  while(p<view.streamBytes) {
    if(trace&&trace.firstConsumedOffset===null)trace.firstConsumedOffset=p;
    const c=byte();
    if(c) {address=c>>4?address+(c>>4):w();line=c&15?line+(c&15):w();emit();}
    else {
      const tag=byte();
      if(tag===1||tag===16) {if(tag===16)part=byte();address=w();line=w();emit();}
      else if(tag>=32&&tag<=35)take(2);
      else if(tag===48) {
        const count=w();if(!count)fail('replay-empty-group');
        if(view.version===3&&(!owner||closed))fail('replay-group-owner');
        take(count*8);closed=view.version===3;
      } else if(tag===49) {
        if(view.version!==3)fail('replay-scope-in-v2');
        const s=packed(take(view.encoding==='A'?8:6),view.encoding==='A');
        owner=view.owners.findIndex(o=>o.name===s.name)+1;
        if(!owner)fail('replay-owner');closed=false;
      } else if(tag===80)take(byte()*11);
      else if(tag===96)take(4);
      else if(tag===255)break;
      else fail('replay-tag');
    }
    if(wanted!==null&&ordinal>wanted)break;
  }
  return {statements:result,finalState:{offset:p,address,line,part,owner,ordinal,closed}};
}
// Existing statement-checkpoint path, with its original return shape.
export function replay(view,b,wanted=null) {
  if(!view.checkpoints.length)return [];
  let checkpoint=view.checkpoints[0];
  if(wanted!==null)for(const c of view.checkpoints){if(c.ordinal>wanted)break;checkpoint=c;}
  return replayKernel(view,b,checkpoint,wanted).statements;
}
// Explicit host-model block path; never substitutes a statement checkpoint.
export function replayBlock(view,b,index,{wanted=null}={}) {
  bound(index,view.blocks.length-1,'replay-block-index');
  if(wanted!==null)bound(wanted,65535,'query-ordinal');
  const seed={...view.blocks[index]};
  const trace={selectedBlock:index,startState:{...seed},firstConsumedOffset:null,emittedOrdinals:[]};
  try {
    if(wanted!==null&&wanted<seed.ordinal)fail('replay-block-before-seed');
    return {...replayKernel(view,b,seed,wanted,trace),trace};
  }
  catch(error){if(error instanceof DecoderError)error.blockTrace=trace;throw error;}
}
// Literal fixture oracles are host-only, not wire fields or native validation.
// Check semantic rows before seed diagnostics so field-consumption controls cannot
// pass merely because an ignored field was copied into a diagnostic trace.
function checkBlockObservation(actual,expected) {
  if(Object.hasOwn(expected,'rows')) {
    const rows=actual.statements.map(s=>[s.address,s.line,s.part,s.owner,s.ordinal]);
    if(JSON.stringify(rows)!==JSON.stringify(expected.rows))fail('block-oracle-rows');
  }
  if(expected.startState)for(const [key,value]of Object.entries(expected.startState)) {
    if(actual.trace.startState[key]!==value)fail('block-oracle-start:'+key);
  }
  if(Object.hasOwn(expected,'firstConsumedOffset')&&actual.trace.firstConsumedOffset!==expected.firstConsumedOffset)fail('block-oracle-first-offset');
  if(expected.emittedOrdinals&&JSON.stringify(actual.trace.emittedOrdinals)!==JSON.stringify(expected.emittedOrdinals))fail('block-oracle-emitted-ordinals');
  if(expected.finalState)for(const [key,value]of Object.entries(expected.finalState)){if(actual.finalState[key]!==value)fail('block-oracle-final:'+key);}
}
export function arenaLookup(view,b,q) {
  if(view.version===2)return {status:'scope-unavailable'};
  let id;
  if(q.kind==='owner') {
    id=view.owners.findIndex(o=>o.name===q.owner)+1;
    if(!id)return {status:'unavailable'};
  } else if(q.kind==='statement') {
    bound(q.ordinal,65535,'query-ordinal');
    const selected=Object.hasOwn(q,'block')?replayBlock(view,b,q.block,{wanted:q.ordinal}).statements:replay(view,b,q.ordinal);
    const row=selected.find(s=>s.ordinal===q.ordinal);
    if(!row)return {status:'unavailable'};
    id=row.owner;
  } else if(q.kind==='pc') {
    bound(q.address,65535,'query-address');
    const ids=new Set(replay(view,b).filter(s=>s.address===q.address).map(s=>s.owner));
    if(!ids.size)return {status:'unavailable'};
    if(ids.size>1)return {status:'ambiguous'};
    [id]=ids;
  } else fail('query-kind');
  const group=id?view.groups[view.owners[id-1].group-1]:undefined;
  if(group) for(let i=0;i<group.count;i++) {
    const s=packed(b.subarray(group.offset+i*8,group.offset+(i+1)*8));
    if(!s.private)fail('arena-lookup-private');
    if(s.name===q.name)return {status:'found',ownerId:id,value:s.value};
  }
  return {status:'not-found',ownerId:id};
}
export function transact(b,image,request) {
  const blockRestarts=[];
  // A failed transaction exposes no partial directories or previous session symbols.
  try {
    const d=decode(b,image,request), arena=layout(d,request.layout);
    const arenaImage=materializeArena(d,arena);
    const headerNode=arena.nodes.find(n=>n.name==='retainedHeader');
    arenaImage.set(b.subarray(b.length-128),headerNode.offset-request.layout.base);
    // Only root addresses cross the serialization boundary; queries use readback.
    const roots={base:request.layout.base,directoryAddress:arena.nodes.find(n=>n.name==='publishedDirectory').offset,
      headerAddress:headerNode.offset,transactionAddress:arena.nodes.find(n=>n.name==='transactionPositionsCountsStatus').offset};
    for(const [offset,value] of request.arenaPatches??[]) {
      bound(offset,arenaImage.length-1,'arena-patch-offset');bound(value,255,'arena-patch-value');arenaImage[offset]=value;
    }
    // Named table-field fault injection is confined to this isolated host model.
    const fields={offset:[0,3],address:[3,2],line:[5,2],part:[7,1],owner:[8,2],ordinal:[10,2],closed:[12,1]};
    for(const patch of request.cursorPatches??[]) {
      if(!['blockCursors','statementCheckpoints'].includes(patch.table))fail('cursor-patch-table');
      const node=arena.nodes.find(n=>n.name===patch.table),field=fields[patch.field];
      if(!field)fail('cursor-patch-field');bound(patch.index,node.bytes/13-1,'cursor-patch-index');
      bound(patch.value,256**field[1]-1,'cursor-patch-value');
      for(let i=0;i<field[1];i++)arenaImage[node.offset-request.layout.base+patch.index*13+field[0]+i]=Math.floor(patch.value/256**i)%256;
    }
    for(const patch of request.readbackCountPatches??[]) {
      const slots={blockCursors:[0,34],statementCheckpoints:[5,32]},slot=slots[patch.table];
      if(!slot)fail('readback-count-table');bound(patch.count,65535,'readback-count-value');
      for(let i=0;i<2;i++) {
        const value=Math.floor(patch.count/256**i)%256;
        arenaImage[roots.directoryAddress-request.layout.base+slot[0]*4+2+i]=value;
        arenaImage[roots.transactionAddress-request.layout.base+slot[1]+i]=value;
      }
    }
    // Corrupted replay payloads are distinct from malformed-wire decode cases.
    let payload=b.slice();
    for(const [offset,value]of request.replayPatches??[]){bound(offset,payload.length-1,'replay-patch-offset');bound(value,255,'replay-patch-value');payload[offset]=value;}
    if(request.replayLimit!==undefined){bound(request.replayLimit,payload.length,'replay-limit');payload=payload.subarray(0,request.replayLimit);}
    const view=readArena(arenaImage,roots);
    for(const probe of request.blockRestarts??[]) {
      const actual=replayBlock(view,payload,probe.block,{wanted:probe.wanted??null});
      blockRestarts.push(actual);
      if(probe.expect)checkBlockObservation(actual,probe.expect);
    }
    const answers=(request.queries??[]).map(q=>arenaLookup(view,payload,q));
    const cacheKeys=(request.cacheRequests??[]).map(k=>cacheKey(k.namespace,k.part,k.record));
    return {ok:true,decoded:d,arena,arenaImageBytes:arenaImage.length,answers,cacheKeys,blockRestarts,
      readbackCounts:{blocks:view.blocks.length,statementCheckpoints:view.checkpoints.length}};
  } catch(e) {
    if(!(e instanceof DecoderError)) throw e;
    return {ok:false,error:e.message,errorType:e.name,published:null,dbgOk:false,
      blockRestarts:e.blockTrace?[...blockRestarts,{statements:null,trace:e.blockTrace,error:e.message}]:blockRestarts};
  }
}
function hex(s) {
  if (typeof s!=='string' || !/^(?:[0-9a-fA-F]{2})*$/.test(s)) fail('hex');
  return Uint8Array.from(s.match(/../g)??[],x=>parseInt(x,16));
}
// Recipes produce real bytes before decode; no event-array compatibility adapter.
export function fixture(f) {
  let stream;
  if(f.repeat) {
    const prefix=hex(f.prefixHex), chunk=hex(f.repeat.hex), suffix=hex(f.suffixHex);
    bound(f.repeat.count,65535,'fixture-repeat');
    stream=new Uint8Array(prefix.length+chunk.length*f.repeat.count+suffix.length);
    stream.set(prefix);
    for(let i=0;i<f.repeat.count;i++)stream.set(chunk,prefix.length+i*chunk.length);
    stream.set(suffix,prefix.length+chunk.length*f.repeat.count);
  } else stream=hex(f.streamHex);
  const globals=hex(f.globalsHex), header=hex(f.headerHex);
  if(header.length!==16) fail('fixture-header');
  const b=new Uint8Array((ceil(stream.length,128)+ceil(globals.length,128)+1)*128);
  b.set(stream); b.set(globals,ceil(stream.length,128)*128); b.set(header,b.length-128);
  return b;
}
// One-case API lets the driver retain each complete result under its finite caller.
export function runCase(m,root,id) {
  const matches=m.cases.filter(c=>c.id===id);if(matches.length!==1)fail('case-identity');
  const c=matches[0],f=c.fixture?m.fixtures[c.fixture]:null;
  let b=f?fixture(f):new Uint8Array(readFileSync(resolve(root,c.dbgPath)));
  const image=f?hex(f.imageHex):new Uint8Array(readFileSync(resolve(root,c.imagePath)));
  for(const [offset,value]of c.patches??[]){bound(offset,b.length-1,'patch-offset');bound(value,255,'patch-value');b[offset]=value;}
  if(c.truncate!==undefined)b=b.subarray(0,c.truncate);
  const request={...m.request,...c.request,layout:{...m.request.layout,...c.layout}};
  const result=transact(b,image,request);
  for(const [key,want]of Object.entries(c.expect)) {
    const actual=key.split('.').reduce((v,k)=>v?.[k],result);
    if(JSON.stringify(actual)!==JSON.stringify(want))fail(`case:${c.id}:${key}`);
  }
  return {id:c.id,ok:result.ok,error:result.error??null,errorType:result.errorType??null,result};
}
export function matrix(m,root) {
  const ids=m.cases.map(c=>c.id);if(new Set(ids).size!==ids.length)fail('case-identity');
  const cases=ids.map(id=>{const row=runCase(m,root,id);return {id:row.id,ok:row.ok,error:row.error,errorType:row.errorType,blockRestarts:row.result.blockRestarts??[]};});
  return {status:'prospective-execution',cases,nativeIntegration:false};
}
if (process.argv[1]===fileURLToPath(import.meta.url)) {
  const [command,path,id]=process.argv.slice(2);
  if (!['decode','cases','case'].includes(command)||!path||process.argv.length!==(command==='case'?5:4)) fail('usage: node model.mjs decode request.json | cases cases.json | case cases.json CASE_ID');
  const request=JSON.parse(readFileSync(path,'utf8')), root=dirname(resolve(path));
  const result=command==='cases'?matrix(request,root):command==='case'?runCase(request,root,id):transact(
    new Uint8Array(readFileSync(resolve(root,request.dbgPath))),
    new Uint8Array(readFileSync(resolve(root,request.imagePath))),request);
  console.log(JSON.stringify(result,null,2));
  // A matched negative case is a successful case invocation, not a decode success.
  if(command==='decode'&&result.ok===false) process.exitCode=1;
}
