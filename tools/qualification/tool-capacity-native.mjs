// Integration probes on the supplied current TEC-OS ROM. This does not replace Baza pinned qualification.
// Usage: node tools/qualification/tool-capacity-native.mjs [TECOS] [BAZA] [REPORT]
import assert from'node:assert/strict';import{existsSync,readFileSync,readdirSync,writeFileSync,mkdirSync}from'node:fs';import{createHash}from'node:crypto';
import{resolve,dirname}from'node:path';import{fileURLToPath,pathToFileURL}from'node:url';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../..');
const tecos=resolve(process.argv[2]??['../tecos','../tec-os'].map(d=>resolve(root,d)).find(d=>existsSync(d))??resolve(root,'../tecos'));
const baza=resolve(process.argv[3]??resolve(root,'../baza'));
const report=resolve(process.argv[4]??resolve(root,'build/tool-capacity-native.json'));
mkdirSync(dirname(report),{recursive:true});
const{boot,standardCard,volume,withShell}=await import(pathToFileURL(resolve(tecos,'test/lib/fixtures.mjs')));
const sha=b=>createHash('sha256').update(b).digest('hex'),read=p=>{const [name,...parts]=p.split('/');return readFileSync(resolve({'tec-os':tecos,baza,thorium:root}[name],...parts));};const rows=[];
const provenance={tecOSRom:sha(read('tec-os/build/tecos/tecos.rom')),tas:sha(read('thorium/dist/TAS.COM')),compiler:sha(read('baza/dist/BAZA.COM')),library:sha(read('baza/dist/BAZA.RTL'))};
function fresh(shell=false){const image=standardCard();if(shell)withShell(image);return{image,a:volume(image,'A')};}
function rowRun(name,source,{shell=false,run=null,maxCycles=2_000_000_000}={}){
 const{image,a}=fresh(shell);a.write('BAZA.COM',read('baza/dist/BAZA.COM'));a.write('BAZA.RTL',read('baza/dist/BAZA.RTL'));a.write('T.BAS',Buffer.from(source,'latin1'),{text:true});const m=boot(image);const entry=m.read(6)|(m.read(7)<<8);const t=performance.now(),cycles=m.cycles;const stdout=m.command('BAZA T',{maxCycles});assert.match(stdout,/COM written/);const b=volume(image,'A').find('T.COM')?volume(image,'A').read('T.COM'):null;
 const row={name,shell,bdosEntry:entry,tpaBytes:entry-256,sourceBytes:Buffer.byteLength(source,'latin1'),lines:source.split('\n').length-1,compiled:/COM written/.test(stdout),recordBytes:b?.length??null,sha256:b?sha(b):null,cycles:m.cycles-cycles,hostSeconds:(performance.now()-t)/1000,stdout:stdout.replace(/[|/\\-]\x08| \x08/g,'')};
 if(b){const footer=Buffer.from(b).lastIndexOf(Buffer.from('BZ01'));assert.ok(footer>=0);const end=Buffer.from(b).readUInt16LE(footer+4);assert.equal(end,footer+266);row.logicalBytes=end-256;row.dynamicBudget=entry-end-768;}
 if(run&&row.compiled)row.run=m.command('T',{maxCycles:400_000_000});
 if(name==='Caverns with shell'&&row.compiled){row.play=[m.command('T',{prompt:/\? $/,maxCycles:400_000_000}),m.command('LOOK',{prompt:/\? $/}),m.command('QUIT',{prompt:/\? $/}),m.command('N')];assert.match(row.play[2],/Another adventure/);assert.match(row.play[3],/A:SYSTEM>$/);}
 row.violations=m.violations;assert.deepEqual(row.violations,[]);rows.push(row);writeFileSync(report,JSON.stringify({...provenance,rows},null,2));return row;
}
rowRun('HELLO',read('baza/examples/HELLO.BAS').toString(),{shell:true,run:true});
rowRun('large source, 2048 REM lines',Array.from({length:2048},(_,i)=>`${i+1} REM ${'x'.repeat(100)}\n`).join('')+'3000 PRINT "LARGE SOURCE OK"\n3010 END\n',{run:true});
rowRun('Caverns with shell',read('tec-os/programs/CAVBASIC.BAS').toString(),{shell:true});
// TAS self-assembly through the actual current ROM and filesystem.
{const{image,a}=fresh();a.write('TAS.COM',read('thorium/dist/TAS.COM'));let total=0;for(const f of readdirSync(resolve(root,'tas/src')).filter(f=>f.endsWith('.asm'))){const b=read('thorium/tas/src/'+f);a.write(f.toUpperCase(),b,{text:true});total+=b.length;}const m=boot(image);const start=m.cycles;const stdout=m.command('TAS TAS OUT.COM',{maxCycles:2_000_000_000});const bytes=volume(image,'A').read('OUT.COM');const original=read('thorium/dist/TAS.COM');assert.deepEqual(Buffer.from(bytes.subarray(0,original.length)),original);assert.match(stdout,/OUT.COM written/);assert.ok([...bytes.subarray(original.length)].every(x=>x===0));assert.deepEqual(m.violations,[]);rows.push({name:'TAS native self assembly',sourceBytes:total,files:23,outputBytes:original.length,recordBytes:bytes.length,cycles:m.cycles-start,stdout:stdout.replace(/[|/\\-]\x08| \x08/g,''),violations:m.violations});writeFileSync(report,JSON.stringify({...provenance,rows},null,2));}
