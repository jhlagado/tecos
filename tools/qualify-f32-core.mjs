// Native TAS source parity; this is not native BASIC numerical acceptance.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {basename,resolve} from 'node:path';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {parseLibrary,linkStudy} from './f32-artifact.mjs';
const [root,packet,libraryPath,veaRoot,out]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet);
const manifest=JSON.parse(readFileSync(new URL('../test/f32-source.json',import.meta.url)));
const upstreamSourceHashes={};
for(const [path,expected] of Object.entries(manifest.sources)){
 assert.match(expected,/^[0-9a-f]{64}$/,'complete upstream SHA256');
 const actual=sha(readFileSync(resolve(veaRoot,path)));
 assert.equal(actual,expected,'pinned upstream source '+path);
 upstreamSourceHashes[path]=actual;
}
assert.match(manifest.librarySha256,/^[0-9a-f]{64}$/);
const lib=parseLibrary(libraryPath);
assert.equal(lib.sha256,manifest.librarySha256);
const image=linkStudy(lib,[0x3a,0x3b,0x3c,0x3d,0x3e,0x3f,0x40,0x41,0x42],new Map([[11,0x200],[12,0x210],[13,0x220]]));
assert.deepEqual([...image.needed].sort((a,b)=>a-b),manifest.modules.map(m=>m.ordinal));
const includes={},sourceHashes={};
let source='  ORG $0100\n  jp $0000\n  DS $1000-$0103\nTRAP_NAR EQU $0200\nTRAP_DIV EQU $0210\nTRAP_FOV EQU $0220\n';
for(const module of manifest.modules){
 const name=basename(module.path).toUpperCase();
 includes[name]=readFileSync(new URL('../'+module.path,import.meta.url),'utf8');
 sourceHashes[module.path]=sha(Buffer.from(includes[name]));
 source+=`%include "${name}"\n`;
}
source+='  DB "FPAR"\n';
for(const module of manifest.modules)source+=`  DW ${module.name}\n`;
const result=h.assemble(source,'F32CORE',includes),repeat=h.assemble(source,'F32CORE',includes);
assert.deepEqual(result.bytes,repeat.bytes,'two clean native source builds');
const base=0x1000-0x100,actual=Buffer.from(result.bytes).subarray(base,base+image.allocationBytes);
assert.deepEqual(actual,Buffer.from(image.memory).subarray(0x1000,0x1000+image.allocationBytes),'native source must match pinned released closure bytes');
const receipt=base+image.allocationBytes;
assert.equal(Buffer.from(result.bytes).subarray(receipt,receipt+4).toString(),'FPAR');
for(const [i,module] of manifest.modules.entries()){
 const address=result.bytes[receipt+4+2*i]|result.bytes[receipt+5+2*i]<<8;
 assert.equal(address,image.address(module.ordinal),'matching native module address');
 assert.equal(module.bytes,lib.blobs.get(module.ordinal).size);
}
const changed={...includes};
const addModule=manifest.modules.find(m=>m.name==='FADD'),addName=basename(addModule.path).toUpperCase();
changed[addName]=changed[addName].replace(/^  call FP_UNPK(?= )/m,'  call FP_PACK');
assert.notEqual(changed[addName],includes[addName],'mutation must change source');
const mutant=h.assemble(source,'F32BAD',changed);
assert.equal(mutant.bytes.length,result.bytes.length,'same-size native source mutation');
assert.notDeepEqual(Buffer.from(mutant.bytes).subarray(base,base+image.allocationBytes),actual,'native source mutation must fail parity');
assert.equal(image.codeBytes,manifest.codeBytes);assert.equal(image.bssBytes,manifest.scratchBytes);
writeFileSync(out,JSON.stringify({pins:h.pins,manifestSha256:sha(readFileSync(new URL('../test/f32-source.json',import.meta.url))),sourceHashes,upstreamSourceHashes,veaCommit:manifest.veaCommit,librarySha256:lib.sha256,closureCodeBytes:image.codeBytes,scratchBytes:image.bssBytes,allocationBytes:image.allocationBytes,closureSha256:sha(actual),nativeAssemblerBuilds:2,nativeSourceMutantsRejected:1,mutation:"same-size CALL FP_UNPK to CALL FP_PACK",identical:true,cycles:result.cycles,scope:'Native TAS private-core source-to-released-closure parity only; no public Baza adapter or native BASIC numerical acceptance'},null,2)+'\n');
console.log(JSON.stringify({code:image.codeBytes,scratch:image.bssBytes,identical:true}));
