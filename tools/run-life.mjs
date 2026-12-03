// Run examples/LIFE.BAS on the emulated TEC-1G with its TMS9918 and
// matrix keyboard, once interpreted by BAZ and once compiled by BAZC.
// Report the cycles each generation takes each way, check that Q gives
// the display back, and with an output directory save each way's screen
// as a PNG.
// node tools/run-life.mjs TECOS [GENERATIONS] [PNG-DIR]
// BAZ_DIST names another directory holding BAZ.COM, BAZC.COM and
// BAZC.RTL; the default is dist.
// TECOS is a Tecos checkout with its dist built: the ROM, its symbols
// and the starter card. LIFE calls the ROM's video service through the
// BF40h entry, which the harness's pinned Tecos predates.
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {deflateSync} from 'node:zlib';
const [tecos,gens='4',pngDir]=process.argv.slice(2);
const load=p=>import(pathToFileURL(resolve(tecos,p)));
const [{Machine,symbolsFromD8},{parseContainer,findVolume,volumePayload},{CpmVolume}]=await Promise.all([load('host/machine.mjs'),load('tools/lib/container.mjs'),load('tools/lib/cpmfs.mjs')]);
const rom=readFileSync(resolve(tecos,'dist/tecos.rom')),symbols=symbolsFromD8(JSON.parse(readFileSync(resolve(tecos,'dist/tecos.d8.json'))));
const file=p=>readFileSync(new URL('../'+p,import.meta.url));
const dist=resolve(process.env.BAZ_DIST||new URL('../dist',import.meta.url).pathname);
const source=file('examples/LIFE.BAS').toString();
const limit=40000000000,n=Number(gens);

// The program as written, or with each generation's number written to
// VRAM 1000h, past the name table, for the timer to read.
const counted=source.replace(/^710 .*$/m,'710 g% = g% + 1: OUT 191, 0: OUT 191, 80: OUT 190, g%');

// The TMS9918 palette, and the text screen as RGB: 40 x 24 characters
// of 6 x 8 dots in the colours of register 7, with a border.
const palette=[[0,0,0],[0,0,0],[33,200,66],[94,220,120],[84,85,237],[125,118,252],[212,82,77],[66,235,245],[252,85,84],[255,121,120],[212,193,84],[230,206,128],[33,176,59],[201,91,186],[204,204,204],[255,255,255]];
function render(m,scale=3){
 const {vram,registers:r}=m.tec1g.state.display.tms9918.stateSnapshot();
 const names=(r[2]&15)<<10,pats=(r[4]&7)<<11,fg=palette[r[7]>>4],bg=palette[r[7]&15];
 const pad=8,W=240+2*pad,H=192+2*pad,px=Buffer.alloc(W*H*3);
 for(let y=0;y<H;y++)for(let x=0;x<W;x++){
  let c=bg;const sx=x-pad,sy=y-pad;
  if(sx>=0&&sx<240&&sy>=0&&sy<192){const ch=vram[names+(sy>>3)*40+Math.floor(sx/6)];if(vram[pats+ch*8+(sy&7)]&(128>>(sx%6)))c=fg;}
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
function machine(way,text){
 const image=new Uint8Array(readFileSync(resolve(tecos,'dist/starter.img')));
 const info=parseContainer(image),vol=findVolume(info,'A'),v=new CpmVolume(volumePayload(image,vol),vol.g,{readOnly:false});
 for(const f of ['BAZ.COM','BAZC.COM','BAZC.RTL']){if(v.list().some(e=>e.name===f))v.erase(f);v.write(f,readFileSync(resolve(dist,f)));}
 v.write('LIFE.BAS',Buffer.from(text),{text:true});
 const m=new Machine({rom,symbols,sdImage:image,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')});
 m.runUntil(()=>m.ready(),400000000,'the first prompt');
 if(way==='bazc'){const out=m.command('BAZC LIFE',{maxCycles:limit});if(!/COM written/.test(out))throw new Error('compile failed: '+out);}
 return m;
}
const command=way=>way==='bazc'?'LIFE':'BAZ LIFE';
const vram=m=>m.tec1g.state.display.tms9918.stateSnapshot().vram;

// Generations 1 to 1+n, each one's cycles read from the counter in VRAM.
function timed(way){
 const m=machine(way,counted);m.type(command(way)+'\r');
 const start=m.cycles,at=[];
 for(let g=1;g<=1+n;g++){m.runUntilChecked(()=>vram(m)[0x1000]===g,limit,'generation '+g,200000);at.push(m.cycles);}
 const each=at.slice(1).map((c,i)=>c-at[i]),mean=each.reduce((a,b)=>a+b,0)/n;
 return{row:{way,startAndFirstGeneration:at[0]-start,cyclesPerGeneration:Math.round(mean),secondsPerGenerationAt4MHz:Number((mean/4e6).toFixed(2)),each},m};
}

// The program as written: Q after a generation gives the display back.
function quits(way){
 const m=machine(way,source);m.type(command(way)+'\r');
 const regs=()=>m.tec1g.state.display.tms9918.stateSnapshot().registers;
 m.runUntilChecked(()=>regs()[7]===177,limit,'text mode',200000);
 m.typeMatrix('Q',limit);const out=m.expect(/\r\n[A-P]:?\w*>$/,{maxCycles:limit});
 if(!/ \d+ GENERATIONS\r\n/.test(out))throw new Error('no count after Q: '+JSON.stringify(out));
 return out.match(/ (\d+) GENERATIONS/)[1];
}

const rows=[];
for(const way of (process.env.WAYS||'bazc,baz').split(',')){
 const {row,m}=timed(way);
 if(pngDir){mkdirSync(pngDir,{recursive:true});writeFileSync(`${pngDir}/life-${way}.png`,render(m));}
 if(way==='bazc')row.quitAfterGenerations=Number(quits(way));
 rows.push(row);console.log(JSON.stringify(row));
}
if(rows.length===2)console.log(JSON.stringify({timesFaster:Number((rows[1].cyclesPerGeneration/rows[0].cyclesPerGeneration).toFixed(1))}));
