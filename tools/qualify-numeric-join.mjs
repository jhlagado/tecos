// Assembly coexistence only; component execution is qualified separately.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {basename} from 'node:path';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),manifest=JSON.parse(readFileSync(new URL('../test/f32-source.json',import.meta.url))),includes={},sourceHashes={};
const paths=[...manifest.modules.map(m=>m.path),...['f32bin','f32oper','f32load','f32una','decstate','decwide','decparse','decf32','fmtstate','f32fmt','f32int'].map(n=>'src/runtime/f32/'+n+'.asm')];
for(const path of paths){const s=readFileSync(new URL('../'+path,import.meta.url),'utf8');includes[basename(path).toUpperCase()]=s;sourceHashes[path]=sha(Buffer.from(s));}
includes['FPCORE.INC']=manifest.modules.map(m=>`%include "${basename(m.path).toUpperCase()}"\n`).join('');
const source=readFileSync(new URL('../test/programs/numjoin.asm',import.meta.url),'utf8'),a=h.assemble(source,'NUMJOIN',includes),b=h.assemble(source,'NUMJOIN',includes);assert.deepEqual(a.bytes,b.bytes);
const bytes=Buffer.from(a.bytes),tag=bytes.lastIndexOf('NJON');assert.ok(tag>=0);const names=['end','scratch','work','binary','decimal','formatter','table','formatterEnd'],addr=Object.fromEntries(names.map((n,i)=>[n,bytes.readUInt16LE(tag+4+i*2)]));
assert.equal(addr.end-259,851+24+109+65+1149+748+21+259);assert.equal(addr.work,0x6000);assert.ok(addr.end<addr.work);assert.equal(addr.formatterEnd-addr.formatter,769);
writeFileSync(out,JSON.stringify({pins:h.pins,sourceHashes,fixtureSourceSha256:sha(Buffer.from(source)),fixtureSha256:sha(bytes),nativeBuildsIdentical:true,addresses:addr,combinedCodeAndConstantsBytes:3202,coreStaticScratchBytes:24,callerSharedWorkspaceBytes:400,formatterWorkspaceBytes:128,includedFileBytes:bytes.length,scope:'Two native TAS builds of all numeric components together; namespace/size checks only, no calls or BASIC integration'},null,2)+'\n');console.log(JSON.stringify({result:'pass',combinedCodeAndConstantsBytes:3202,coreStaticScratchBytes:24,callerSharedWorkspaceBytes:400}));
