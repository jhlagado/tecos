import {test} from "node:test";
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {mkdtempSync,mkdirSync,readFileSync,rmSync,writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {adaptBounce,bounceSource} from "../tools/lib/bounce-source.mjs";
import {pinnedBytes} from "../tools/lib/pins.mjs";

const root=new URL("../",import.meta.url).pathname;
const raw=pinnedBytes(root,"BOUNCE.BAS");
const sha=b=>createHash("sha256").update(b).digest("hex");
const lines=raw.toString("latin1").split("\n");

test("starter BOUNCE adapts its font and tone calls and retains separate source and CP/M pins",()=>{
 const before=Buffer.from(raw),derived=bounceSource(root);
 assert.equal(sha(raw),"ac49f1f66043bde3ee4fe72d87c33c53476db3548ee7bf427506b2731def9e01");
 assert.equal(derived.length,5488);
 assert.equal(sha(derived),"27279171ab4b4dfe022787db6fccae0d83a104d04cadc40e84cde37b4d2dff0b");
 const withTone=derived.toString("latin1").split("\n");
 assert.deepEqual(withTone.filter(line=>/^5[1-5] /.test(line)).map(line=>line.slice(0,2)),["51","52","53","54","55"]);
 const after=withTone.filter(line=>!/^5[1-5] /.test(line));
 assert.equal(after.length,lines.length);
 assert.deepEqual(lines.filter((line,i)=>line!==after[i]).map(line=>Number(line.split(" ")[0])),[40,50,170]);
 const cpm=Buffer.from(derived.toString("latin1").replace(/\n/g,"\r\n")+"\x1a","latin1");
 assert.equal(cpm.length,5609);
 assert.equal(sha(cpm),"6e54ca0664711d4eb48043ef3fb9ad42ff3296fe8c699df747842c95b093525a");
 assert.deepEqual(raw,before,"the upstream bytes stay intact");
});

test("BOUNCE adaptation rejects missing, changed and duplicated complete lines before producing output",()=>{
 for(const number of[40,50,170]){
  const line=lines.find(s=>s.startsWith(number+" "));
  for(const change of["",line+" ",line+"\n"+line]){
   const bytes=Buffer.from(raw.toString("latin1").replace(line,change),"latin1"),before=Buffer.from(bytes);
   assert.throws(()=>adaptBounce(bytes),new RegExp("exactly one complete line "+number));
   assert.deepEqual(bytes,before,"rejected input stays intact");
  }
 }
 for(const bytes of[Buffer.from(raw.toString("latin1").replace(/\n/g,"\r\n"),"latin1"),Buffer.concat([raw,Buffer.from([0x1a])])]){
  assert.throws(()=>adaptBounce(bytes),/LF text without a CP\/M terminator/);
 }
});

test("starter BOUNCE checks the whole upstream input before adapting matching font lines",()=>{
 const dir=mkdtempSync(join(tmpdir(),"bounce-source-"));
 const selected=process.env.BOUNCE_BAS;
 try{
  delete process.env.BOUNCE_BAS;
  mkdirSync(join(dir,"test"));mkdirSync(join(dir,".inputs"));
  const entry=JSON.parse(readFileSync(new URL("../test/inputs.json",import.meta.url))).inputs["BOUNCE.BAS"];
  writeFileSync(join(dir,"test/inputs.json"),JSON.stringify({inputs:{"BOUNCE.BAS":entry}}));
  const changed=Buffer.from(raw);changed[0]^=1;
  writeFileSync(join(dir,".inputs/BOUNCE.BAS"),changed);
  assert.throws(()=>bounceSource(dir),/has sha256/);
  assert.deepEqual(readFileSync(join(dir,".inputs/BOUNCE.BAS")),changed);
 }finally{
  if(selected===undefined)delete process.env.BOUNCE_BAS;else process.env.BOUNCE_BAS=selected;
  rmSync(dir,{recursive:true,force:true});
 }
});
