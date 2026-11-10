// Run the bench/ programs compiled by Baza and interpreted by MBASIC on the
// emulated TEC-1G, and print the cycles each takes less its start-up cost.
// node tools/bench-mbasic.mjs TECOS-ROOT PACKET BAZA.COM MBASIC.COM|- [names]
import {readFileSync,readdirSync} from 'node:fs';
import {createHarness} from './tec-os-harness.mjs';
const [root,packet,bazaPath,mbasicPath,...only]=process.argv.slice(2);
const h=await createHarness(root,packet),dir=new URL('../bench/',import.meta.url);
const limit=30000000000;
function interpreted(text){
  if(mbasicPath==='-')return null;
  const image=h.card('starter'),v=h.volume(image);
  v.write('MBASIC.COM',readFileSync(mbasicPath));
  const source=text.replace(/^(\d+) END$/m,'$1 SYSTEM').trimEnd()+'\n9999 SYSTEM\n';
  v.write('T.BAS',Buffer.from(source.replace(/\n/g,'\r\n')),{text:true});
  const m=h.boot(image),start=m.cycles,out=m.command('MBASIC T',{maxCycles:limit});
  return{out:(out.split('Bytes free\r\n')[1]||out).replace(/\r\n\r\nA>$/,'').trim(),cycles:m.cycles-start};
}
function compiled(text){
  const image=h.card('starter'),v=h.volume(image);
  v.write('BAZA.COM',readFileSync(bazaPath));
  v.write('BAZA.RTL',readFileSync(bazaPath.replace(/\.COM$/,'.RTL')));
  v.write('T.BAS',Buffer.from(text),{text:true});
  const m=h.boot(image),built=m.command('BAZA T',{maxCycles:limit});
  if(!/COM written/.test(built))throw new Error('compile failed: '+built);
  const start=m.cycles,out=m.command('T',{maxCycles:limit});
  return{out:out.replace(/^T\r\r\n/,'').replace(/\r\n\r\nA>$/,'').trim(),cycles:m.cycles-start};
}
const base={a:interpreted('10 PRINT "HI"\n'),b:compiled('10 PRINT "HI"\n')};
const rows=[];
for(const file of readdirSync(dir).filter(f=>/^b\d+\.bas$/.test(f)).sort((x,y)=>parseInt(x.slice(1))-parseInt(y.slice(1)))){
  const name=file.slice(0,-4);if(only.length&&!only.includes(name))continue;
  const text=readFileSync(new URL(file,dir),'utf8'),a=interpreted(text),b=compiled(text);
  const row={name,baza:b.cycles-base.b.cycles,bazaOutput:b.out};
  if(a){row.mbasic=a.cycles-base.a.cycles;row.mbasicOutput=a.out;row.timesFaster=Number((row.mbasic/row.baza).toFixed(2));}
  rows.push(row);console.log(JSON.stringify(row));
}
