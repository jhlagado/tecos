// Lay out measured native programs under the prefix and postfix candidates.
// Inputs are a qualify-native-slice report and a measure-layout report.
// Program extents, runtime extents and relocation words are measured; every
// address and count derived from them here is calculated. Nothing in this
// model runs the compiler or establishes compiler byte cost.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';

const [nativePath,relocPath,out]=process.argv.slice(2);
assert.ok(nativePath&&relocPath&&out,'usage: layout-model.mjs NATIVE_REPORT RELOC_REPORT OUT.json');
const native=JSON.parse(readFileSync(nativePath)),reloc=JSON.parse(readFileSync(relocPath));
const arith=JSON.parse(readFileSync(new URL('../test/arithmetic-binding.json',import.meta.url)));
const numeric=JSON.parse(readFileSync(new URL('../test/numeric-binding.json',import.meta.url)));
const floor=JSON.parse(readFileSync(new URL('../test/floor-binding.json',import.meta.url)));

const words=m=>{const r=reloc.rows.find(x=>x.module===m);return r.ownWords+r.importWords;};
const bytes=m=>reloc.rows.find(x=>x.module===m).bytes;
const group=(set,name)=>set.groups.find(g=>(g.name||g.id)===name).fixups.length;

// Numeric groups keep the fixups the existing binder already applies, in
// both layouts. mathFlags bits follow MLAYOUT: 1 binary, 2 unary, 8 floor.
function numericFixups(row){
 let n=0;
 if(row.numericSelected)n+=group(numeric,'wide')+group(numeric,'formatter');
 if(row.mathFlags){n+=group(arith,'loader');if(row.mathFlags&1)n+=group(arith,'core')+group(arith,'binary');if(row.mathFlags&2)n+=group(arith,'unary');if(row.mathFlags&8)n+=floor.group.fixups.length;}
 return n;
}

const STARTUP=3; // postfix: JP to runtime start at 0100h, a fixed width
const programs=[
 ['hello','PRINT only'],
 ['control-gosub-nested','forward and nested GOSUB'],
 ['control-gosub-backward','backward GOSUB after a forward GOTO'],
 ['numeric-expr-precedence','numeric expression, depth 3'],
 ['numeric-expr-gosub','numeric expression with control'],
 ['numeric-expr-int-gosub','INT with control'],
 ['numeric-expr-int-nested','nested functions, depth 1'],
];

const rows=programs.map(([id,what])=>{
 const r=native.rows.find(x=>x.id===id);assert.ok(r,'native row '+id);
 const transfer=r.controlSelected||r.numericSelected||r.mathFlags>0,control=r.controlSelected;
 const fixed=bytes('console')+(transfer?bytes('transfer'):0)+(control?bytes('control'):0);
 const runtime=r.selectedRuntimeBytes,numericBytes=runtime-fixed,app=r.logicalImageBytes-runtime;
 assert.ok(numericBytes>=0&&app>0,id+' partition');
 const lines=r.source.split(/\r?\n|\r/).filter(l=>l.trim()).length;
 const nfix=numericFixups(r),movable=words('console')+(transfer?words('transfer'):0)+(control?words('control'):0);
 // A late first use of the module set moves a prefix application by the
 // bytes selected after it; postfix moves only the runtime that follows.
 return{id,what,source:r.source,measured:{logicalImageBytes:r.logicalImageBytes,recordBytes:r.recordBytes,selectedRuntimeBytes:runtime,expressionDepth:r.expressionDepth,controlSelected:control,numericSelected:r.numericSelected,mathFlags:r.mathFlags},
  calculated:{applicationBytes:app,fixedTemplateBytes:fixed,numericBytes,sourceLines:lines,
   prefix:{applicationBase:0x100+runtime,runtimeBase:0x100,imageEnd:0x100+r.logicalImageBytes,generatedLogicalBytes:r.logicalImageBytes,relocationWords:nfix,applicationAddressesRebased:lines,applicationBaseMovesIfFirstNumericUseIsLate:numericBytes},
   postfix:{applicationBase:0x100+STARTUP,runtimeBase:0x100+STARTUP+app,imageEnd:0x100+STARTUP+r.logicalImageBytes,generatedLogicalBytes:r.logicalImageBytes+STARTUP,relocationWords:nfix+movable,applicationAddressesRebased:0,applicationBaseMovesIfFirstNumericUseIsLate:0}}};
});

const report={kind:'calculated-prefix-postfix-layout',inputs:{native:{compilerSha256:native.compilerSha256,group:native.group},relocation:{kind:reloc.kind,pins:reloc.pins}},assumptions:['Postfix adds a three-byte JP at 0100h; its runtime start then enters the application at 0103h','Transfer accompanies control and every numeric selection, as NLAYOUT bases numeric output at GOAPP','Prefix keeps console, transfer and control at their inherited fixed addresses','Compiler code size is not modelled'],rows};
writeFileSync(out,JSON.stringify(report,null,2)+'\n');
for(const r of rows){const c=r.calculated;console.log([r.id,c.applicationBytes,c.numericBytes,c.prefix.applicationBase.toString(16),c.postfix.runtimeBase.toString(16),c.prefix.relocationWords,c.postfix.relocationWords,c.prefix.generatedLogicalBytes,c.postfix.generatedLogicalBytes,c.sourceLines].join('\t'));}
