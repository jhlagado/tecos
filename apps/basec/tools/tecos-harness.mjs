// External pinned Tecos model and real ROM/BDOS, never a BDOS stub.
import assert from 'node:assert/strict';
import {readFileSync,realpathSync,existsSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
export const pins={tecOS:'962853f499f05faf281f6cdff1deca8959f58c2b',runtime:'3e535de64aad36f6d958d45e4d27c28e33658aac',romSha256:'fa63989b65d1e7e7a07f45e2a2b33e52f785d74216a3fde38af86b2d913f302d',tasSha256:'45c0cf054c089163b18d40d9d009715d01a691ffee1c797a61333c3fb7963bd2'};
// The TAS native builds use, from jhlagado/tas. Kept out of pins, which
// recorded evidence compares whole.
export const buildTasPin={commit:'9f3fa5c1a640fe43a82a2ea75711741f501c4fae',sha256:'570b76704691d59b86bbfc557a568457e3fcba91d03c04bf6b645cba8dc3be0d'};
export const sha=b=>createHash('sha256').update(b).digest('hex');
export function verifyRom(bytes){assert.equal(bytes.length,16384,'ROM length');assert.equal(sha(bytes),pins.romSha256,'qualified ROM identity');}
export async function createHarness(root,packet){
 root=resolve(root);packet=resolve(packet);const hashes=JSON.parse(readFileSync(resolve(packet,'artifact-hashes.json')));for(const [p,h]of Object.entries(hashes))assert.equal(sha(readFileSync(resolve(packet,'artifacts',p))),h,'qualified artifact '+p);
 const inputs=JSON.parse(readFileSync(new URL('../test/native-inputs.json',import.meta.url)));assert.deepEqual(hashes,inputs.qualifiedArtifactHashes,'pinned qualified artifact manifest');
 const runtime=realpathSync(resolve(root,'node_modules/@jhlagado/debug80-runtime'));
 const gitHash=b=>createHash('sha1').update(Buffer.from('blob '+b.length+'\0')).update(b).digest('hex');
 for(const f of inputs.tecHarnessSources)assert.equal(gitHash(readFileSync(resolve(root,f.path))),f.sha,'Tecos source '+f.path);
 for(const f of inputs.runtimeSources)assert.equal(gitHash(readFileSync(resolve(runtime,f.path))),f.sha,'runtime source '+f.path);
 for(const f of inputs.generatedRuntime)assert.equal(sha(readFileSync(resolve(runtime,'dist',f.path))),f.generatedSha256,'generated runtime '+f.path);
 for(const p of ['dist/tecos.rom','dist/tecos.d8.json','dist/starter.img','dist/files/TAS.COM'])assert.equal(sha(readFileSync(resolve(root,p))),hashes[p],'working artifact '+p);
 const rom=readFileSync(resolve(root,'dist/tecos.rom'));verifyRom(rom);assert.equal(sha(readFileSync(resolve(root,'dist/files/TAS.COM'))),pins.tasSha256);
 // Native builds use TAS from jhlagado/tas at buildTasCommit, which
 // setup-native.sh fetches beside the Tecos root; the card's own TAS
 // stays the reviewed packet's.
 const buildTasPath=resolve(root,'../tas/dist/TAS.COM');assert.ok(existsSync(buildTasPath),'TAS '+buildTasPin.commit+' missing: run tools/setup-native.sh');const buildTas=readFileSync(buildTasPath);assert.equal(sha(buildTas),buildTasPin.sha256,'pinned build TAS');
 const load=p=>import(pathToFileURL(resolve(root,p)));const [{Machine,symbolsFromD8},{parseContainer,findVolume,volumePayload,createContainer},{CpmVolume}]=await Promise.all([load('host/machine.mjs'),load('tools/lib/container.mjs'),load('tools/lib/cpmfs.mjs')]);
 const symbols=symbolsFromD8(JSON.parse(readFileSync(resolve(root,'dist/tecos.d8.json'))));
 const volume=(image,drive='A')=>{const info=parseContainer(image),v=findVolume(info,drive);return new CpmVolume(volumePayload(image,v),v.g);};
 const card=(profile='starter')=>profile==='four-g8m'?createContainer(['A','B','C','D'].map(mount=>({geometry:'G8M',label:'BZ2'+mount,mount}))):new Uint8Array(readFileSync(resolve(root,'dist/starter.img')));
 function boot(image,{tms=false,matrix=false}={}){const m=new Machine({rom,symbols,sdImage:image,tms,matrix,clock:new Date('2026-01-01T12:00:00Z')});m.expect(/A>$/,{from:0,maxCycles:80000000});m.runUntil(()=>m.ready(),200000000,'initial CCP prompt');return m;}
 function trace(m){const rows=[],pending=[],step=m.step.bind(m);m.step=()=>{const cpu=m.cpu.cpu;for(let i=pending.length-1;i>=0;i--){const r=pending[i];if(m.pc===r.returnAddress&&cpu.sp===((r.sp+2)&65535)){r.returnA=cpu.a;r.returnCycle=m.cycles;pending.splice(i,1);}}if(m.pc===5){const c=cpu,r={cycle:m.cycles,function:c.c,de:(c.d<<8)|c.e,sp:c.sp,returnAddress:m.read(c.sp)|(m.read((c.sp+1)&65535)<<8)};rows.push(r);pending.push(r);}return step();};return rows;}
 function assemble(source,name='BAZC',includes={},{tas=buildTas}={}){const image=card(),v=volume(image);if(tas){v.erase('TAS.COM');v.write('TAS.COM',tas);}if(v.find(name+'.COM'))v.erase(name+'.COM');v.write(name+'.ASM',Buffer.from(source),{text:true});for(const [file,text]of Object.entries(includes))v.write(file,Buffer.from(text),{text:true});const m=boot(image),calls=trace(m),start=m.cycles,stdout=m.command('TAS '+name,{maxCycles:900000000});assert.ok(!/ERROR|\?/.test(stdout),'native TAS diagnostic: '+stdout);assert.equal(m.violations.length,0);assert.ok(volume(image).find(name+'.COM'),'native TAS produced no output: '+stdout);const bytes=volume(image).read(name+'.COM');return{image,bytes,stdout,cycles:m.cycles-start,calls};}
 return{root,pins,rom,symbols,volume,card,boot,trace,assemble,qualifiedArtifacts:Object.keys(hashes).length};
}
