// Compare actual native outputs with the published pre-relocation evidence.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createHash} from 'node:crypto';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../../..');
const beforePath=resolve(process.argv[2]??join(root,'experimental/ted-paged/evidence/skip.json'));
const afterPath=resolve(process.argv[3]??join(root,'build/ted-paged/skip-layout.json'));
const out=resolve(process.argv[4]??join(root,'build/ted-paged/layout-compat.json'));
const beforeBytes=readFileSync(beforePath),afterBytes=readFileSync(afterPath);
const before=JSON.parse(beforeBytes),after=JSON.parse(afterBytes),sha=b=>createHash('sha256').update(b).digest('hex');
assert.equal(before.cases,21);assert.equal(after.cases,21);assert.equal(before.binaryBytes,13211);assert.equal(after.binaryBytes,11163);
assert.equal(after.externalHintBytes,2048);assert.equal(before.externalCrcTableBytes,after.externalCrcTableBytes);
assert.equal(before.binaryBytes+(before.externalHintBytes??0),after.binaryBytes+after.externalHintBytes);
for(const[f,h]of Object.entries(after.sources)){
 assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h,f);
 if(f!=='orig.asm')assert.equal(before.sources[f],h,f+' unchanged assembly source');
}
const rows=[];let sourceHashes=0,journalHashes=0;
for(let i=0;i<before.rows.length;i++) {
 const a=before.rows[i],b=after.rows[i];assert.equal(a.case,b.case);
 if(!a.samples)continue;assert.equal(a.samples.length,b.samples.length);
 for(let j=0;j<a.samples.length;j++) {
  const x=a.samples[j],y=b.samples[j];assert.equal(x.sourceSha256,y.sourceSha256);sourceHashes++;
  assert.equal(x.journalSha256,y.journalSha256);if(x.journalSha256)journalHashes++;
  assert.equal(x.sourceRecordWrites,y.sourceRecordWrites);
  rows.push({case:a.case,mask:a.mask,length:a.length,sample:j,sourceSha256:y.sourceSha256,journalSha256:y.journalSha256});
 }
}
assert.equal(sourceHashes,36);assert.equal(journalHashes,34);
mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Host comparison of independently native-verified byte hashes, source-record write counts and equivalent declared hint/code RAM; no latency, hardware or whole-editor compatibility claim',beforeEvidenceSha256:sha(beforeBytes),afterEvidenceSha256:sha(afterBytes),runnerSha256:sha(readFileSync(fileURLToPath(import.meta.url))),beforeBinaryBytes:before.binaryBytes,afterBinaryBytes:after.binaryBytes,relocatedHintBytes:2048,sourceHashes,journalHashes,rows},null,2)+'\n');
console.log(`Layout compatibility: ${sourceHashes} source / ${journalHashes} nonempty journal hashes match published pre-relocation output`);
