// Inspect qualified native output; no code generation or binary edits.
import fs from 'node:fs';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
const path=process.argv[2]??'../tec-os/programs/CAVBASIC.COM';
const fixture=JSON.parse(fs.readFileSync(process.argv[3]??'../tec-os/test/caverns-basic.json'));
const b=fs.readFileSync(path),sha=x=>crypto.createHash('sha256').update(x).digest('hex');
assert.equal(sha(b),fixture.comSha256,'qualified game identity');
assert.equal(sha(fs.readFileSync(new URL('../oracle/BAZC.COM',import.meta.url))),fixture.compilerSha256,'matching compiler');
const rtl=fs.readFileSync(new URL('../src/generated/rtl.inc',import.meta.url),'utf8');
const eq=n=>parseInt(new RegExp('^'+n+' EQU \\$([0-9A-F]+)','m').exec(rtl)[1],16);
const bias=b.readUInt16LE(1)-eq('RTSTART'),print=eq('RT_PRINT')+bias,end=0x103+bias;
let literal=0,newline=0,numeric=0;
for(let i=3;i<end-256-16;i++){
 if(b[i]===0x21&&b[i+3]===6&&b[i+5]===0xcd&&b.readUInt16LE(i+6)===print&&b[i+8]===0xc3&&b.readUInt16LE(i+1)===i+267&&b.readUInt16LE(i+9)===i+267+b[i+4]){
  literal++;
  if(b[i+4]===2&&b[i+11]===13&&b[i+12]===10)newline++;
 }
 if(b[i]===0x21&&b[i+3]===0xcd&&b[i+6]===0xcd&&b.readUInt16LE(i+7)===print&&b[i+9]===0x36&&b[i+10]===32&&b[i+11]===6&&b[i+12]===1&&b[i+13]===0xcd&&b.readUInt16LE(i+14)===print)numeric++;
}
const footer=b.lastIndexOf(Buffer.from('BZ01')),logical=b.readUInt16LE(footer+4)-256;
const genericSaving=literal*7-12,additionalNewlineSaving=newline*3-9,total=genericSaving+additionalNewlineSaving;
console.log(JSON.stringify({scope:'Native byte-pattern counts; helper sizes and savings are design estimates, not implemented or qualified output',gameSha256:sha(b),fileBytes:b.length,logicalBytes:logical,legacyLiteralPrintSites:literal,legacyNewlineSites:newline,sixteenByteNumericPrintSites:numeric,estimatedGenericHelperBytes:12,estimatedNewlineHelperBytes:9,estimatedGenericOnlyLogicalSaving:genericSaving,estimatedAdditionalNewlineLogicalSaving:additionalNewlineSaving,estimatedCombinedLogicalSaving:total,estimatedCombinedLogicalBytes:logical-total,estimatedCombinedComBytes:Math.ceil((logical-total)/128)*128},null,2));
