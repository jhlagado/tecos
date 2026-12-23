// Measure native print call sites against the exact runtime of each build.
// Usage: OLD.COM OLD-BUILD.json NEW.COM NEW-BUILD.json [OLD-CONSOLE.json]
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const sha=b=>createHash('sha256').update(b).digest('hex');
function measure(file,report){
 const bytes=readFileSync(file),build=JSON.parse(readFileSync(report));
 const footer=bytes.lastIndexOf(Buffer.from('BZ01'));
 assert.ok(footer>=0);const logical=bytes.readUInt16LE(footer+4)-256;
 const start=bytes.readUInt16LE(footer+8);
 return {bytes,build,logical,footer,start,file,sha256:sha(bytes)};
}
const [oldFile,oldReport,newFile,newReport,oldConsole]=process.argv.slice(2);
assert.ok(newReport,'usage: OLD.COM OLD-BUILD.json NEW.COM NEW-BUILD.json [OLD-CONSOLE.json]');
// The runtime is the copied core, whose START position is recorded explicitly.
function counts(m){
 const core=m.build.templateAddresses;
 assert.ok(core.start,'compiler build report must include canonical START');
 const shift=m.start-core.start,appEnd=0x103+shift;
 const target=n=>core[n]===undefined?null:core[n]+shift;
 let legacy=0,inline=0,newlines=0;
 for(let i=3;i<appEnd-256;i++){
  if(i+11<=appEnd-256&&m.bytes[i]===0x21&&m.bytes[i+3]===6&&m.bytes[i+5]===0xcd&&m.bytes.readUInt16LE(i+6)===target('print')&&m.bytes[i+8]===0xc3&&m.bytes.readUInt16LE(i+1)===i+267&&m.bytes.readUInt16LE(i+9)===i+267+m.bytes[i+4]){legacy++;i+=10+m.bytes[i+4];continue;}
  if(i+3<=appEnd-256&&m.bytes[i]===0xcd){const p=m.bytes.readUInt16LE(i+1);if(p===target('printNewline')){newlines++;i+=2;}else if(p===target('printInline')){assert.ok(i+4+m.bytes[i+3]<=appEnd-256);inline++;i+=3+m.bytes[i+3];}}
 }
 return {file:m.file,sha256:m.sha256,fileBytes:m.bytes.length,logicalBytes:m.logical,legacyLiteralSites:legacy,inlineLiteralSites:inline,newlineCalls:newlines,coreBytes:m.build.templates.console};
}
const old=measure(oldFile,oldReport);
if(oldConsole){const c=JSON.parse(readFileSync(oldConsole)).addresses;Object.assign(old.build.templateAddresses,{start:c.start,print:c.print});}
const before=counts(old),after=counts(measure(newFile,newReport));
console.log(JSON.stringify({scope:'Native compiled output and exact matching compiler build coordinates',before,after,logicalSaving:before.logicalBytes-after.logicalBytes,fileSaving:before.fileBytes-after.fileBytes},null,2));
