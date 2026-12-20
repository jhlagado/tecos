// Pack the compiler image into a self-extracting BAZC.COM. The loader and
// decoder in src/compiler/unpack.asm are assembled by native TAS; this module only
// chooses the packed bit stream and the addresses. The stream format:
//   0, gamma(n), n literal bytes
//   1, gamma(length-1), gamma(high+1), low byte    distance-1 = high*256+low
// A gamma code of v writes, for each bit of v after its leading 1, a 0 and
// then that bit, and ends with a 1. Bits are taken high first from bytes
// placed in the stream where the decoder next needs one.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const gammaBits=v=>2*(32-Math.clz32(v))-1;
const MAXLIT=255,MAXDIST=32768,CHAIN=4000;

// The cheapest parse, by dynamic programming over output positions.
export function parse(d){
  const n=d.length,cost=new Float64Array(n+1).fill(Infinity),from=new Int32Array(n+1),dist=new Int32Array(n+1);
  cost[0]=0;const heads=new Map(),prev=new Int32Array(n).fill(-1);
  for(let i=0;i<n;i++){
    const c=cost[i];
    for(let L=1;L<=MAXLIT&&i+L<=n;L++){const k=c+1+gammaBits(L)+8*L;if(k<cost[i+L]){cost[i+L]=k;from[i+L]=i;dist[i+L]=0;}}
    if(i+1<n){
      const key=d[i]|d[i+1]<<8;
      for(let j=heads.has(key)?heads.get(key):-1,s=0;j>=0&&s<CHAIN;j=prev[j],s++){
        const off=i-j;if(off>MAXDIST)break;
        let L=0;while(i+L<n&&d[j+L]===d[i+L])L++;
        const oc=1+gammaBits(((off-1)>>8)+1)+8;
        for(let l=2;l<=L;l++){const k=c+oc+gammaBits(l-1);if(k<cost[i+l]){cost[i+l]=k;from[i+l]=i;dist[i+l]=off;}}
      }
      prev[i]=heads.has(key)?heads.get(key):-1;heads.set(key,i);
    }
  }
  const tokens=[];for(let i=n;i>0;i=from[i])tokens.push({at:from[i],length:i-from[i],distance:dist[i]});
  return tokens.reverse();
}

// The stream for those tokens, and for each copy or literal run the output
// and input offsets the in-place check needs.
export function encode(d,tokens){
  const out=[],marks=[];let held=-1,mask=0;
  const bit=b=>{if(!mask){held=out.length;out.push(0);mask=128;}if(b)out[held]|=mask;mask>>=1;};
  const gamma=v=>{assert.ok(v>=1&&v<65536);const top=31-Math.clz32(v);for(let k=top-1;k>=0;k--){bit(0);bit((v>>k)&1);}bit(1);};
  for(const t of tokens){
    if(!t.distance){bit(0);gamma(t.length);marks.push({write:t.at,read:out.length});for(let i=0;i<t.length;i++)out.push(d[t.at+i]);}
    else{bit(1);gamma(t.length-1);const v=t.distance-1;gamma((v>>8)+1);out.push(v&255);marks.push({write:t.at+t.length,read:out.length});}
  }
  return {bytes:Uint8Array.from(out),marks};
}

// A reference decoder, the same steps as DEPACK.
export function decode(p,n){
  const o=new Uint8Array(n);let r=0,w=0,a=0x80;
  const bit=()=>{let c=a>>7;a=(a<<1)&255;if(a)return c;a=p[r++];c=a>>7;a=((a<<1)|1)&255;return c;};
  const gamma=()=>{let v=1;while(!bit())v=(v<<1|bit())&65535;return v;};
  while(w<n){
    if(!bit()){let k=gamma();while(k--)o[w++]=p[r++];}
    else{const len=gamma()+1,hi=gamma()-1,dist=(hi<<8|p[r++])+1;for(let i=0;i<len;i++,w++)o[w]=o[w-dist];}
  }
  return o;
}

const constant=(s,name,v)=>{const re=new RegExp('^'+name+'( +)EQU   \\S+$','m');assert.match(s,re,'unpack.asm constant '+name);return s.replace(re,(_,gap)=>name+gap+'EQU   $'+v.toString(16).toUpperCase().padStart(4,'0'));};

// The packed BAZC.COM for image, a TAS-built compiler that loads at 0100h,
// whose stack ends at stackTop and starts at stackBase.
export function packCompiler(h,image,{stackTop,stackBase}){
  const src=readFileSync(new URL('../src/compiler/unpack.asm',import.meta.url),'utf8');
  const tokens=parse(image),{bytes:packed,marks}=encode(image,tokens);
  assert.deepEqual(decode(packed,image.length),Uint8Array.from(image),'the packed stream decodes to the image');
  const outEnd=0x100+image.length;
  // TAS pads its output to whole records, so each part's length is found
  // by a probe assembly that ends the part with a marker.
  const marker='PKEND',part=(loader,v,probe)=>{let s=constant(src,'LOADER',loader);for(const [k,x] of Object.entries(v))s=constant(s,k,x);if(probe)s=s.replace(/\n%ENDIF\n/g,'\n  DB "'+marker+'"\n%ENDIF\n');let b=Buffer.from(h.assemble(s,'UNPACK').bytes);if(!loader){assert.ok(b.subarray(0,v.DECADDR-0x100).every(x=>x===0));b=b.subarray(v.DECADDR-0x100);}if(!probe)return b;const at=b.indexOf(marker);assert.ok(at>0&&b.indexOf(marker,at+1)<0);return b.subarray(0,at);};
  const trial={STKTOP:stackTop,OUTEND:outEnd,PACKED:0x1000,DECADDR:0x8000,DECEND:0x8100,BODYLEN:1,FILEEND:0x200};
  const decoderLength=part(0,trial,true).length,loaderLength=part(1,trial,true).length;
  const deficit=Math.max(0,...marks.map(m=>m.write-m.read));
  const decAddr=Math.max(outEnd,0x100+deficit+packed.length),packedAt=decAddr-packed.length;
  const v={STKTOP:stackTop,OUTEND:outEnd,PACKED:packedAt,DECADDR:decAddr,DECEND:decAddr+decoderLength,BODYLEN:packed.length+decoderLength,FILEEND:0x100+loaderLength+packed.length+decoderLength};
  const decoder=part(0,v).subarray(0,decoderLength),loader=part(1,v).subarray(0,loaderLength);
  assert.deepEqual(part(0,v,true),decoder);assert.deepEqual(part(1,v,true),loader);
  assert.ok(v.DECEND<=stackBase,'the decoder ends below the compiler stack');
  assert.ok(packedAt>=0x100+loaderLength,'the moved bytes go up, so LDDR is safe');
  const file=new Uint8Array(Math.ceil((v.FILEEND-0x100)/128)*128);
  file.set(loader,0);file.set(packed,loaderLength);file.set(decoder,loaderLength+packed.length);
  return {file,layout:{...v,loaderBytes:loaderLength,packedBytes:packed.length,decoderBytes:decoderLength,tokens:tokens.length,inPlaceMargin:packedAt-0x100-deficit}};
}

// The compiler image inside a packed BAZC.COM, read through the loader's
// constants: LDDR's destination end at offset 19, the decoder's address at
// 41, after the first progress mark, and, in the decoder, OUTEND at 10.
export function unpackFile(file){
  const f=Buffer.from(file),w=i=>f[i]|f[i+1]<<8;
  assert.deepEqual([f[0],f[15],f[18],f[21],f[24],f[25],f[40]],[0x2a,0x21,0x11,0x01,0xed,0xb8,0xc3],'a packed BAZC.COM loader');
  const fileEnd=w(16)+1,decEnd=w(19)+1,decAddr=w(41),body=w(22),at=fileEnd-0x100-(decEnd-decAddr);
  assert.equal(f[at],0x21);const outEnd=w(at+10);
  return decode(f.subarray(fileEnd-0x100-body),outEnd-0x100);
}
