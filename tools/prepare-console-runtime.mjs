// Native TAS builds the immutable template; host tooling only packages bytes.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
const [root,packet,source,out,report]=process.argv.slice(2),h=await createHarness(root,packet),input=readFileSync(source,'utf8'),a=h.assemble(input,'RTCON');
const marker=Buffer.from(a.bytes).indexOf(Buffer.from('BZRT'));assert.ok(marker>=0);
const words=Array.from({length:5},(_,i)=>a.bytes[marker+4+i*2]|a.bytes[marker+5+i*2]<<8),[app,print,exit,pointer,start]=words;assert.equal(app,0x100+marker);assert.equal(a.bytes[0],0xc3);assert.equal(a.bytes[1]|a.bytes[2]<<8,start);
let text='; Generated from native TAS console.asm; regenerate with prepare-console-runtime.mjs.\n';for(const [name,value]of Object.entries({RT_APP:app,RT_PRINT:print,RT_EXIT:exit,RTPTR:pointer-0x100,RTSTART:start,RTLEN:marker}))text+=`${name} EQU $${value.toString(16)}\n`;
text+='RTDATA:\n';for(let i=0;i<marker;i+=16)text+=' DB '+Array.from(a.bytes.slice(i,Math.min(i+16,marker)),b=>'$'+b.toString(16).padStart(2,'0')).join(',')+'\n';writeFileSync(out,text);writeFileSync(report,JSON.stringify({kind:'native-TAS-console-runtime-template',sourceSha256:sha(Buffer.from(input)),templateSha256:sha(a.bytes.slice(0,marker)),templateBytes:marker,addresses:{app,print,exit,pointer,start},nativeAssemblyCycles:a.cycles,stdout:a.stdout,scope:'Development packaging of native-assembled immutable bytes; delivered BAZA.COM contains the template and needs no host tool.'},null,2)+'\n');console.log(JSON.stringify({templateBytes:marker,appAddress:app}));
