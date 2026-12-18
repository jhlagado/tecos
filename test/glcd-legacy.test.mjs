import {test} from "node:test";
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {readFileSync} from "node:fs";
import {boot,fcbType,standardCard,volume} from "./lib/fixtures.mjs";
import {SHELL_COM} from "./lib/transient.mjs";

const fixture=new URL("./fixtures/glcd-abi51/",import.meta.url);
const legacy=readFileSync(new URL("GLCD.SVC",fixture));
const provenance=JSON.parse(readFileSync(new URL("provenance.json",fixture)));
const word=(m,at)=>m.read(at)|(m.read(at+1)<<8);

function installedState(m){
 return {
  entry:word(m,6),ceiling:word(m,m.sym("PZTOP")),
  owner:m.read(m.sym("SVCHEAD")),generation:m.read(m.sym("SVCGEN")),
  registry:word(m,m.sym("REGHEAD")),shell:word(m,m.sym("SHOWN")),
  glcd:word(m,m.sym("GLVEC")),glcdPresent:m.read(m.sym("CONDEV"))&4,
  ioByte:m.read(3),mode:m.read(m.sym("CONMOD")),
  geometry:word(m,m.sym("VWID")),claim:m.read(m.sym("VCLAIM")),
    vectors:Array.from({length:14},(_,i)=>m.read(m.sym("VPUTV")+i)),
    bios:Array.from({length:m.sym("BIOSLEN")},(_,i)=>m.read(m.sym("RAMBIOS")+i)),
 };
}

test("FL-24 older GLCD fixture is the pinned ABI 5.1 distribution artifact",()=>{
 assert.equal(legacy.length,836);
 const hash=createHash("sha256").update(legacy).digest("hex");
 assert.equal(hash,"ac040f75f8d91226fd80ff9be1764673dec0ec5cde606769425bd815fb75e736");
 assert.equal(provenance.artifact.bytes,legacy.length);
 assert.equal(provenance.artifact.sha256,hash);
});

// Preserve the console already selected
// on each board: the ROM's LCD console,
// UC1:, with or without a VDP, the GLCD
// fitted. The ABI 5.1 GLCD.SVC calls the
// retired ROM entry, so an old card's copy
// is refused whole; the current GLCD.SVC
// is another build. No new driver is
// loaded by the startup file.
for(const tms of[true,false]){
 test(`FL-24 ABI 5.1 GLCD rejection preserves pages, hooks and console with VDP ${tms?"present":"absent"}`,()=>{
  const image=standardCard(),a=volume(image,"A");
  a.write("GLCD.SVC",legacy);
  a.write("STARTUP.CMD",Buffer.from([0x1a]));
  a.write("CANARY.TXT",Buffer.from("CONSOLE STILL WORKS\r\n\x1a","latin1"));
  a.write("SHELL.COM",SHELL_COM); // its DIR, run by name, lists from the bare prompt
  const m=boot(image,{tms,matrix:true,width:40,glcd:true});
  assert.equal(m.read(0xc006),6,"the target ROM is ABI 6");
  assert.equal(word(m,m.sym("GLVEC")),0,"no GLCD table before the attempt");
  assert.deepEqual([m.read(3)&3,m.read(m.sym("CONMOD")),m.consoleDisplay()],[3,3,"lcd"],"the ROM's LCD console, UC1:");
  const before=installedState(m),calls=[];
  const step=m.step.bind(m);
  m.step=()=>{
   if(m.pc===m.sym("SVCDSP")&&m.read(m.sym("SVCBSY"))===0x80)calls.push(m.cpu.cpu.c);
   return step();
  };
  for(let attempt=0;attempt<2;attempt++){
   const start=calls.length;
   assert.match(m.command("GLCD.SVC",{maxCycles:80_000_000}),/GLCD\.SVC\?/);
   assert.equal(fcbType(m),"SVC","the command reached the service loader");
   // Since ABI 6 the ABI 5 ROM entry refuses every call (abi.asm's oldSvc),
   // so INIT's first call, TN_FONT, gets TN_EBAD without reaching SVCDSP.
   assert.deepEqual(calls.slice(start),[],"INIT stops at the retired ROM entry before publishing a hook");
   assert.equal(m.read(m.sym("SVCRC")),1,"failed INIT released its pages");
   assert.equal(m.read(m.sym("SVCRA")),1,"INIT returned TN_EBAD from the retired entry");
   assert.equal(m.read(m.sym("SVCBSY")),0,"the callback window is closed");
   assert.deepEqual(installedState(m),before,"no allocation, registry or console change");
   assert.match(m.command("ECHO CONSOLE STILL WORKS"),/\r\nCONSOLE STILL WORKS\r\n/);
   assert.match(m.command("A:SHELL.COM DIR /W CANARY.*"),/\r\n\r\nCANARY\.TXT\r\n/);
   assert.deepEqual(installedState(m),before,"the prompt remains usable without retaining pages");
  }
  assert.deepEqual(m.violations,[]);
 });
}
