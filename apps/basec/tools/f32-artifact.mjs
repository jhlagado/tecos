import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
// Parser for Vea object-format.md sections4–7. Analysis tool only.
export function parseLibrary(path){
 const b=readFileSync(path);let at=12;const dir=b.readUInt32LE(at),byteBase=b.readUInt32LE(at+4),byteLength=b.readUInt32LE(at+8),length=b.readUInt32LE(at+16);
 if(b.subarray(0,4).toString()!=='BSIR'||length!==b.length)throw Error('library header/length');
 function crc(buf){let c=65535;for(const n of buf){c^=n<<8;for(let k=0;k<8;k++)c=((c<<1)^((c&32768)?0x1021:0))&65535;}return c;}
 if(crc(b.subarray(0,-2))!==b.readUInt16LE(b.length-2))throw Error('library CRC');
 at=dir;let next=1,offset=byteBase;const blobs=new Map(),aliases=new Map();
 const u8=()=>b[at++],u16=()=>{const n=b.readUInt16LE(at);at+=2;return n;};
 while(b[at]!==255){const header=u8(),kind=header&7;
  if(kind===6){if(header!==6)throw Error('unsupported control');aliases.set(u16(),{base:u16(),offset:u16()});continue;}
  if(kind>4)throw Error('invalid blob kind');
  const ordinal=header&8?u16():next;next=ordinal+1;const size=u16();let count=u8();if(count===255)count=u16();const refs=[];let field=0;
  for(let i=0;i<count;i++){const control=u8();field=(control&63)===63?u16():field+(control&63);const form=control&128?u8():0;const target=u16();const addend=control&64?u16():0;refs.push({offset:field,form,target,addend});}
  const data=kind===3?new Uint8Array():new Uint8Array(b.subarray(offset,offset+size));if(kind!==3)offset+=size;
  blobs.set(ordinal,{ordinal,kind,size,refs,data,align:header>>>5});
 }
 if(offset!==byteBase+byteLength)throw Error('byte section accounting');
 return {blobs,aliases,sha256:createHash('sha256').update(b).digest('hex'),fileBytes:b.length,dir,byteBase};
}
export function linkStudy(lib,roots,externals=new Map()){
 const needed=new Set();function visit(n){if(externals.has(n))return;if(needed.has(n))return;if(lib.aliases.has(n)){visit(lib.aliases.get(n).base);return;}const b=lib.blobs.get(n);if(!b)throw Error('unsupported pseudo object '+n);needed.add(n);for(const r of b.refs)visit(r.target);}
 roots.forEach(visit);const memory=new Uint8Array(65536),address=new Map();let at=0x1000;
 for(const n of [...needed].sort((a,b)=>a-b)){const b=lib.blobs.get(n),align=b.align===7?256:1<<b.align;at=Math.ceil(at/align)*align;address.set(n,at);at+=b.size;}
 const addr=n=>{if(externals.has(n))return externals.get(n);const alias=lib.aliases.get(n);return alias?addr(alias.base)+alias.offset:address.get(n);};
 for(const n of needed){const b=lib.blobs.get(n),base=addr(n);memory.set(b.data,base);for(const r of b.refs){const size=lib.blobs.get(r.target)?.size;const raw=(r.form===3?size:addr(r.target))+r.addend;if(!Number.isFinite(raw))throw Error('unresolved reference');const val=raw&65535;if(r.form===0||r.form===3){memory[base+r.offset]=val&255;memory[base+r.offset+1]=val>>>8;}else if(r.form===1)memory[base+r.offset]=val&255;else if(r.form===2)memory[base+r.offset]=val>>>8;else throw Error('bad reference form');}}
 return {memory,address:addr,needed:[...needed],allocationBytes:at-0x1000,codeBytes:[...needed].reduce((s,n)=>s+(lib.blobs.get(n).kind===3?0:lib.blobs.get(n).size),0),bssBytes:[...needed].reduce((s,n)=>s+(lib.blobs.get(n).kind===3?lib.blobs.get(n).size:0),0)};
}
