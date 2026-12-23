import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {validate} from '../tools/check-spec.mjs';
import {price,workloads} from '../tools/model.mjs';
const matrix=JSON.parse(readFileSync(new URL('matrix.json',import.meta.url)));
const cases=JSON.parse(readFileSync(new URL('cases.json',import.meta.url)));
test('inventory valid; omission/duplicate/mislinked evidence/false native pass rejected',()=>{
 assert.deepEqual(validate(matrix,cases),[]);
 assert.ok(validate(matrix.slice(1),cases).length);
 assert.ok(validate([...matrix,matrix[0]],cases).length);
 const broken=structuredClone(cases);broken[0].token='WRONG';assert.ok(validate(matrix,broken).length);
 broken[0]= {...cases[0],status:'passed'};assert.ok(validate(matrix,broken).length);
 const misspelled=structuredClone(matrix);misspelled[0].token='FINISH';assert.ok(validate(misspelled,cases).length);
});
test('streaming liveness avoids dense fixup cost and charges third read',()=>{
 const [a,b,c,p]=price(workloads[2]);
 assert.ok(a.margin<0);assert.ok(c.margin>0);
 assert.equal(c.peak,b.peak);assert.equal(c.sourceReads,b.sourceReads*1.5);
 assert.equal(p.peak-a.peak,Math.ceil(workloads[2].image/8));
});
test('model checks capacity cliff and exact record rounding',()=>{
 const w={name:'boundary',source:129,lines:1,symbols:1,forward:0,image:129};
 const row=price(w,0,0xb6e4)[2];
 assert.equal(row.sourceReads,6);assert.equal(row.outputWrites,2);
 const exact=price(w,0,row.peak+0x100)[2];assert.equal(exact.margin,0);
 assert.equal(price(w,0,row.peak+0xff)[2].margin,-1);
});
