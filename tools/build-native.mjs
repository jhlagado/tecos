// Bootstrap by executing native TAS.COM under real Tecos, not host assembly.
// BZ4c: the runtime is in BAZC.RTL, built from natively assembled templates
// and native binding manifests by build-rtl.mjs and written beside the
// compiler. The compiler carries only the library directory, rtl.inc, which
// must match the library built here.
import {verifyFloorMetadata,floorSources} from './floor-binding-format.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {verifyArithmeticMetadata,arithmeticSources} from './arithmetic-binding-format.mjs';
import {keywordTable} from './keyword-table.mjs';
import {verifyNumericMetadata} from './numeric-provenance.mjs';
import {verifyTemplates,verifyControlTemplate} from './template-provenance.mjs';
import {verifyLogicSources} from './logic-provenance.mjs';
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdtempSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {createHarness,sha} from './tecos-harness.mjs';
import {packCompiler,unpackFile} from './pack-com.mjs';
import {intPrinter,intPrinterAt} from './postfix-image.mjs';

const [root,packet,out,report]=process.argv.slice(2);
assert.ok(out.endsWith('.COM'),'compiler output path ends in .COM');
const libraryOut=out.slice(0,-4)+'.RTL';
await checkAssemblyStyle(root);
const h=await createHarness(root,packet);
const src=p=>readFileSync(new URL('../src/'+p,import.meta.url),'utf8');
const source=src('bazc.asm'),includes={},sourceHashes={};
const f32=['DECSTATE.ASM','DECWIDE.ASM','DECPARSE.ASM','DECF32.ASM'];
function collect(text){for(const m of text.matchAll(/^%include\s+"([^"]+)"/gim)){const name=m[1];assert.match(name,/^[A-Z0-9_]{1,8}\.(ASM|INC)$/);if(includes[name]!==undefined)continue;const path=f32.includes(name)?'runtime/f32/'+name.toLowerCase():name.endsWith('.INC')?'generated/'+name.toLowerCase():name.toLowerCase();const body=src(path);includes[name]=body;sourceHashes[path]=sha(Buffer.from(body));collect(body);}}
collect(source);
assert.equal(includes['KEYWORDS.INC'],keywordTable(readFileSync(new URL('../test/token-spellings.json',import.meta.url),'utf8')),'exact approved native vocabulary');

// The library's inputs keep their native provenance checks.
const gen=f=>src('generated/'+f),f32src=n=>Buffer.from(src('runtime/f32/'+n));
verifyTemplates(gen('runtime.inc'),gen('goto.inc'),readFileSync(new URL('../src/runtime/console.asm',import.meta.url)),readFileSync(new URL('../src/runtime/goto.asm',import.meta.url)));
verifyControlTemplate(gen('control.inc'),gen('runtime.inc'),gen('goto.inc'),readFileSync(new URL('../src/runtime/ctrlboot.asm',import.meta.url)),readFileSync(new URL('../src/runtime/control.asm',import.meta.url)));
const manifest=f=>JSON.parse(readFileSync(new URL('../test/'+f,import.meta.url)));
const numericManifest=manifest('numeric-binding.json'),arithmeticManifest=manifest('arithmetic-binding.json'),floorManifest=manifest('floor-binding.json');
verifyNumericMetadata(gen('numfix.inc'),Object.fromEntries(['decwide','fmtstate','f32fmt'].map(n=>['src/runtime/f32/'+n+'.asm',f32src(n+'.asm')])),numericManifest,h.pins);
verifyArithmeticMetadata(gen('arfix.inc'),Object.fromEntries(arithmeticSources.map(p=>[p,Buffer.from(readFileSync(new URL('../'+p,import.meta.url)))])),arithmeticManifest,h.pins,manifest('f32-source.json'));
verifyLogicSources(manifest('logic-binding.json'),p=>readFileSync(new URL('../'+p,import.meta.url)));
verifyFloorMetadata(gen('ifbase.inc'),Object.fromEntries(floorSources.map(p=>[p,Buffer.from(readFileSync(new URL('../'+p,import.meta.url)))])),floorManifest,h.pins);

// The relocation tables must be the ones the current templates give.
const fixupScratch=mkdtempSync(join(tmpdir(),'bazafix-'));
execFileSync(process.execPath,[new URL('./prepare-template-fixups.mjs',import.meta.url).pathname,root,packet,join(fixupScratch,'rtfix.inc'),join(fixupScratch,'rtfix.json')]);
assert.equal(readFileSync(join(fixupScratch,'rtfix.inc'),'utf8'),gen('rtfix.inc'),'src/generated/rtfix.inc is current: run tools/prepare-template-fixups.mjs');

// Package the library and require the committed directory to match it.
const scratch=mkdtempSync(join(tmpdir(),'bazartl-')),freshInc=join(scratch,'rtl.inc');
execFileSync(process.execPath,[new URL('./build-rtl.mjs',import.meta.url).pathname,libraryOut,freshInc]);
assert.equal(readFileSync(freshInc,'utf8'),includes['RTL.INC'],'src/generated/rtl.inc is current: run tools/build-rtl.mjs');
const library=readFileSync(libraryOut);

const equ=name=>{const match=includes['RTL.INC'].match(new RegExp('^(?:; )?'+name+' EQU \\$([0-9A-F]+)$','m'));assert.ok(match,'library constant '+name);return parseInt(match[1],16);};
const templates={console:equ('RTLEN'),goto:equ('GOLEN'),control:equ('CTLEN')},templateAddresses={start:equ('RTSTART'),app:equ('RT_APP'),print:equ('RT_PRINT'),extendedApp:equ('GOAPP'),error:equ('GORAIS'),entryPointerOffset:equ('RTENTRY'),context:equ('RT_CTX'),setSource:equ('RT_SRC'),setStatement:equ('RT_SRS'),printInline:equ('RT_LIT'),printNewline:equ('RT_EOL'),controlBoot:equ('CT_BOOT'),controlApp:equ('CT_APP'),controlNext:equ('CT_NEXT')};

const result=h.assemble(source,'BAZC',includes),repeat=h.assemble(source,'BAZC',includes);
assert.deepEqual(result.bytes,repeat.bytes,'two clean native compiler builds');
if(process.env.BAZC_TBG)writeFileSync(process.env.BAZC_TBG,h.volume(result.image).read('BAZC.TBG'));
// BAZC.COM ships without the build receipt. A probe assembly with RECEIPTS
// set appends it after the last data; up to there both are byte-identical,
// so its addresses are the shipped compiler's.
const probe=h.assemble(source.replace(/^RECEIPTS  EQU   0$/m,'RECEIPTS  EQU   1'),'BAZC',includes),pb=Buffer.from(probe.bytes);
const word=(at,i)=>pb[at+4+i*2]|pb[at+5+i*2]<<8;
const tag=pb.indexOf(Buffer.from('BZCM'));assert.ok(tag>=0);
assert.equal(Buffer.from(result.bytes).indexOf(Buffer.from('BZCM')),-1,'no receipt in BAZC.COM');
assert.ok(result.bytes.length>=tag&&result.bytes.length<tag+128,'BAZC.COM ends at the receipt');
assert.deepEqual(Buffer.from(result.bytes.subarray(0,tag)),pb.subarray(0,tag),'probe and BAZC.COM agree up to the receipt');
const names=['imageEnd','stackBase','stackTop','runtimeTemplate','entry','lineBuffer','outputBuffer','sourceBuffer','codeEnd','workBase','normalizationPhase','normalizationIndexEnd','symbolBaseWord','symbolEndWord','symbolLimitWord'];
const addresses=Object.fromEntries(names.map((n,i)=>[n,word(tag,i)]));
// The workspace follows the file at BSSBASE, so the compiler's memory image
// (imageEnd) reaches past the last byte stored in BAZC.COM.
assert.ok(addresses.imageEnd>0x100+result.bytes.length,'workspace lies beyond the file');assert.equal(addresses.stackTop,addresses.imageEnd);
const ntag=tag+34;assert.equal(pb.subarray(ntag,ntag+4).toString(),'BNUM','numeric build receipt');
const nnames=['bodyStart','bodyEnd','work','wide','decimal','formatter','binder','binderEnd','binderStateEnd','literal','literalValue','byteCallback','selectionWord','outputFormatterWord','outputWorkWord','outputAppWord'],numericAddresses=Object.fromEntries(nnames.map((n,i)=>[n,word(ntag,i)]));
const atag=tag+70;assert.equal(pb.subarray(atag,atag+4).toString(),'BARI','arithmetic build receipt');
const anames=['core','loader','binary','unary','metadata','end','parser','parserStateStart','parserStateEnd','selectionWord','depthWord','outputLoaderWord','outputCoreWord','outputBinaryWord','outputUnaryWord','outputDivisionWord','outputOverflowWord','outputWorkWord','outputArenaWord','atomCallback','reduceCallback'],arithmeticAddresses=Object.fromEntries(anames.map((n,i)=>[n,word(atag,i)]));
const itag=tag+116;assert.equal(pb.subarray(itag,itag+4).toString(),'BINT','integer build receipt');
const integerAddresses=Object.fromEntries(['floor','arraySelection','valSelection','stringSelection','outputFloorWord','dataSelection','inputSelection','fnSelection','fnSlotWord','mfSelection','rndSelection','wordSelection'].map((n,i)=>[n,word(itag,i)]));
// No runtime arithmetic or formatter remains in the compiler image.
for(const n of ['core','loader','binary','unary','metadata','end'])assert.equal(arithmeticAddresses[n],0,'no resident arithmetic '+n);
assert.equal(numericAddresses.formatter,0,'no resident formatter');
assert.equal(integerAddresses.floor,0,'no resident floor');

// The wide helpers stay resident for compile-time decimal conversion and
// are copied from there; they have no fixups, so they match canonically.
const wide=numericManifest.groups.find(g=>g.name==='wide');assert.equal(wide.fixups.length,0);
assert.deepEqual(Buffer.from(result.bytes.subarray(numericAddresses.wide-256,numericAddresses.wide-256+wide.bytes)),Buffer.from(wide.canonicalBytesHex,'hex'),'resident wide helpers');
assert.equal(numericAddresses.bodyEnd,addresses.entry);
// The integer printer is copied from the compiler with its one fixup
// moved, so the decoder's copy must be the compiler's own.
{const body=intPrinter.subarray(7),at=Buffer.from(result.bytes).indexOf(body)-7;assert.ok(at>=0&&Buffer.from(result.bytes).indexOf(body,at+8)<0,'one resident integer printer');assert.deepEqual(Buffer.from(result.bytes.subarray(at,at+intPrinter.length)),intPrinterAt(at+0x100),'resident integer printer');}

const receiptEnd=pb.lastIndexOf(Buffer.from('BINT'))+4+Object.keys(integerAddresses).length*2,bssBase=numericAddresses.work;
const allocation={fileBytes:result.bytes.length,codeAndDataBytes:tag,receiptBytes:receiptEnd-tag,workspaceBase:bssBase,workspaceBytes:addresses.stackBase-bssBase,reservedStack:addresses.stackTop-addresses.stackBase,memoryImageBytes:addresses.imageEnd-0x100,gapBeforeWorkspace:bssBase-(0x100+tag)};
// BAZC.COM ships packed: a loader, the packed image and its decoder, all
// natively assembled. Booted under Tecos it must rebuild the image above
// exactly and reach START with it, entering 0100h only once.
const packed=packCompiler(h,result.bytes,{stackTop:addresses.stackTop,stackBase:addresses.stackBase}),shipped=packed.file;
assert.deepEqual(Buffer.from(unpackFile(shipped)),Buffer.from(result.bytes),'the packed file holds the image');
{const card=h.card(),v=h.volume(card);v.write('BAZC.COM',shipped);const m=h.boot(card),step=m.step.bind(m);let entries=0,rebuilt=null;m.step=()=>{if(m.pc===0x100)entries++;if(m.pc===addresses.entry&&!rebuilt)rebuilt=Buffer.from(Uint8Array.from({length:result.bytes.length},(_,i)=>m.read(0x100+i)));return step();};m.command('BAZC',{maxCycles:60000000});assert.equal(entries,1,'0100h entered once');assert.deepEqual(rebuilt,Buffer.from(result.bytes),'the rebuilt image at START');assert.equal(m.violations.length,0);}
allocation.imageFileBytes=result.bytes.length;allocation.fileBytes=shipped.length;
writeFileSync(out,shipped);
writeFileSync(report,JSON.stringify({kind:'native-TECOS-TAS-Baza-build',sourceSha256:sha(Buffer.from(source)),includeSourceHashes:sourceHashes,compilerSha256:sha(shipped),compilerFileBytes:shipped.length,imageSha256:sha(result.bytes),imageFileBytes:result.bytes.length,packing:packed.layout,librarySha256:sha(library),libraryFileBytes:library.length,addresses,numericAddresses,arithmeticAddresses,integerAddresses,allocation,templates,templateAddresses,cycles:result.cycles,repeatCycles:repeat.cycles,reproducibleCompilerBuilds:true,stdout:result.stdout,pins:h.pins},null,2)+'\n');
console.log(JSON.stringify({compilerFileBytes:shipped.length,compilerSha256:sha(shipped),imageFileBytes:result.bytes.length,libraryFileBytes:library.length,librarySha256:sha(library)}));
