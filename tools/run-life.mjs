// Run examples/LIFE.BAS on the emulated TEC-1G with its TMS9918 and
// matrix keyboard, once interpreted by BAZ and once compiled by BAZC.
// Report the cycles to the first generation and each generation after
// it, check that Q gives the display back, and with an output directory
// save each way's screen as a PNG.
// node tools/run-life.mjs TECOS [GENERATIONS] [PNG-DIR]
// BAZ_DIST names another directory holding BAZ.COM, BAZC.COM and
// BAZC.RTL; the default is oracle. WAYS picks bazc, baz or both. LIFE
// names another program, such as examples/BOUNCE.BAS.
// TECOS is a Tecos checkout with its dist built: the ROM, its symbols
// and the starter card. LIFE calls the ROM's video service and the
// VDP console through the BF40h entry, which the harness's pinned
// Tecos predates.
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {deflateSync} from 'node:zlib';
const [tecos,gens='3',pngDir]=process.argv.slice(2);
const load=p=>import(pathToFileURL(resolve(tecos,p)));
const [{Machine,symbolsFromD8},{parseContainer,findVolume,volumePayload},{CpmVolume}]=await Promise.all([load('host/machine.mjs'),load('tools/lib/container.mjs'),load('tools/lib/cpmfs.mjs')]);
const rom=readFileSync(resolve(tecos,'dist/tecos.rom')),symbols=symbolsFromD8(JSON.parse(readFileSync(resolve(tecos,'dist/tecos.d8.json'))));
const file=p=>readFileSync(new URL('../'+p,import.meta.url));
const dist=resolve(process.env.BAZ_DIST||new URL('../oracle',import.meta.url).pathname);
const life=process.env.LIFE||'examples/LIFE.BAS',name=life.replace(/^.*\//,'').replace(/\.BAS$/i,'').toUpperCase();
const source=file(life).toString();
const limit=40000000000,n=Number(gens);

// The TMS9918 palette, and the screen as RGB with a border: text mode,
// 40 x 24 characters of 6 x 8 dots in register 7's colours, or
// Graphics I, 32 x 24 characters of 8 x 8 dots, each group of eight
// characters in the colours of its byte in the colour table.
const palette=[[0,0,0],[0,0,0],[33,200,66],[94,220,120],[84,85,237],[125,118,252],[212,82,77],[66,235,245],[252,85,84],[255,121,120],[212,193,84],[230,206,128],[33,176,59],[201,91,186],[204,204,204],[255,255,255]];
function render(m,scale=3){
 const {vram,registers:r}=m.tec1g.state.display.tms9918.stateSnapshot();
 const text=(r[1]&0x10)!==0,cw=text?6:8,cols=text?40:32,names=(r[2]&15)<<10,pats=(r[4]&7)<<11,colours=r[3]<<6;
 const pad=8,W=cols*cw+2*pad,H=192+2*pad,px=Buffer.alloc(W*H*3),back=palette[r[7]&15];
 for(let y=0;y<H;y++)for(let x=0;x<W;x++){
  let c=back;const sx=x-pad,sy=y-pad;
  if(sx>=0&&sx<cols*cw&&sy>=0&&sy<192){
   const ch=vram[names+(sy>>3)*cols+Math.floor(sx/cw)],ink=text?r[7]:vram[colours+(ch>>3)];
   const fg=palette[ink>>4],bg=palette[ink&15],on=vram[pats+ch*8+(sy&7)]&(128>>(sx%cw));
   c=on?(ink>>4?fg:back):(ink&15?bg:back);
  }
  px.set(c,(y*W+x)*3);
 }
 return png(px,W,H,scale);
}
function png(px,W,H,s){
 const rows=Buffer.alloc((W*s*3+1)*H*s);let o=0;
 for(let y=0;y<H*s;y++){rows[o++]=0;for(let x=0;x<W*s;x++){const i=(Math.floor(y/s)*W+Math.floor(x/s))*3;rows[o++]=px[i];rows[o++]=px[i+1];rows[o++]=px[i+2];}}
 const crcT=Array.from({length:256},(_,n)=>{let c=n;for(let k=0;k<8;k++)c=c&1?0xedb88320^(c>>>1):c>>>1;return c>>>0;});
 const crc=b=>{let c=~0;for(const x of b)c=crcT[(c^x)&255]^(c>>>8);return (~c)>>>0;};
 const chunk=(t,d)=>{const l=Buffer.alloc(4);l.writeUInt32BE(d.length);const td=Buffer.concat([Buffer.from(t),d]),c=Buffer.alloc(4);c.writeUInt32BE(crc(td));return Buffer.concat([l,td,c]);};
 const ihdr=Buffer.alloc(13);ihdr.writeUInt32BE(W*s,0);ihdr.writeUInt32BE(H*s,4);ihdr[8]=8;ihdr[9]=2;
 return Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',ihdr),chunk('IDAT',deflateSync(rows)),chunk('IEND',Buffer.alloc(0))]);
}

// A machine with LIFE.BAS, BAZ and BAZC on its card, at the prompt, the
// program compiled when the way is BAZC.
function machine(way){
 const image=new Uint8Array(readFileSync(resolve(tecos,'dist/starter.img')));
 const info=parseContainer(image),vol=findVolume(info,'A'),v=new CpmVolume(volumePayload(image,vol),vol.g,{readOnly:false});
 for(const f of ['BAZ.COM','BAZC.COM','BAZC.RTL',name+'.BAS',name+'.COM'])if(v.list().some(e=>e.name===f))v.erase(f);
 for(const f of ['BAZ.COM','BAZC.COM','BAZC.RTL'])v.write(f,readFileSync(resolve(dist,f)));
 v.write(name+'.BAS',Buffer.from(source),{text:true});
 const m=new Machine({rom,symbols,sdImage:image,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')});
 m.runUntil(()=>m.ready(),400000000,'the first prompt');
 if(way==='bazc'){const out=m.command('BAZC '+name,{maxCycles:limit});if(!/COM written/.test(out))throw new Error('compile failed: '+out);}
 return m;
}
const command=way=>way==='bazc'?name:'BAZ '+name;

// The generation LIFE shows under the field, "GENERATION n", read from
// the name table; 0 before the first.
function shown(m){
 const {vram,registers:r}=m.tec1g.state.display.tms9918.stateSnapshot();
 const names=(r[2]&15)<<10,t=String.fromCharCode(...vram.slice(names,names+768)).match(/GENERATION *(\d+)/);
 return t?Number(t[1]):0;
}

// Generations 1 to 1+n, each one's cycles from the counter's change.
function timed(way){
 const m=machine(way);m.type(command(way)+'\r');
 const start=m.cycles,at=[];
 for(let g=1;g<=1+n;g++){m.runUntilChecked(()=>shown(m)>=g,limit,'generation '+g,way==='bazc'?2000:20000);at.push(m.cycles);}
 const each=at.slice(1).map((c,i)=>c-at[i]),mean=each.reduce((a,b)=>a+b,0)/n;
 return{row:{way,toFirstGeneration:at[0]-start,cyclesPerGeneration:Math.round(mean),secondsPerGenerationAt4MHz:Number((mean/4e6).toFixed(3)),each},m};
}

// Q after a generation gives the display back and prints the count.
function quits(way){
 const m=machine(way);m.type(command(way)+'\r');
 m.runUntilChecked(()=>shown(m)>=1,limit,'the first generation',100000);
 m.typeMatrix('Q',limit);const out=m.expect(/\r\n[A-P]:?\w*>$/,{maxCycles:limit});
 if(!/ \d+ GENERATIONS\r\n/.test(out))throw new Error('no count after Q: '+JSON.stringify(out));
 return Number(out.match(/ (\d+) GENERATIONS/)[1]);
}

const rows=[];
for(const way of (process.env.WAYS||'bazc,baz').split(',')){
 const {row,m}=timed(way);
 if(pngDir){mkdirSync(pngDir,{recursive:true});writeFileSync(`${pngDir}/${name.toLowerCase()}-${way}.png`,render(m));}
 row.quitAfterGenerations=quits(way);
 rows.push(row);console.log(JSON.stringify(row));
}
if(rows.length===2)console.log(JSON.stringify({timesFaster:Number((rows[1].cyclesPerGeneration/rows[0].cyclesPerGeneration).toFixed(1))}));
