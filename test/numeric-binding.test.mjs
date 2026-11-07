// Independent boundary/admission cases; these do not execute a native binder.
import assert from 'node:assert/strict';
import {encodeFixups,decodeFixups} from '../tools/numeric-binding-format.mjs';
const valid=[{rows:[],length:0,classes:4},{rows:[{offset:0,kind:0}],length:2,classes:4},{rows:[{offset:0,kind:3},{offset:2,kind:1},{offset:65,kind:2},{offset:129,kind:0}],length:131,classes:4},{rows:[{offset:63,kind:3},{offset:126,kind:3}],length:128,classes:4},{rows:[{offset:4096,kind:2}],length:4098,classes:4},{rows:[{offset:0,kind:127}],length:2,classes:128}];
for(const c of valid)assert.deepEqual(decodeFixups(encodeFixups(c.rows,c.length,c.classes),c.length,c.classes),c.rows);
assert.deepEqual([...encodeFixups([{offset:0,kind:0},{offset:63,kind:3},{offset:127,kind:1}],129,4)],[64,0,0,0,255,64,127,0,1,0]);
const invalid=[[[128,0],10],[[192,0],10],[[64,0],10],[[64,0,0,4,0],10],[[3],10],[[3,0,0],10],[[3,1,0],10],[[3,64,3,0,0,0],10],[[64,9,0,0,0],10],[[64,255,255,0,0],65535]];
for(const [bytes,length]of invalid)assert.throws(()=>decodeFixups(Buffer.from(bytes),length,4));
for(const rows of [[{offset:2,kind:0},{offset:2,kind:1}],[{offset:2,kind:0},{offset:3,kind:1}],[{offset:0,kind:4}],[{offset:9,kind:0}]])assert.throws(()=>encodeFixups(rows,10,4));
assert.throws(()=>encodeFixups([],1,129));
console.log(JSON.stringify({check:'numeric-binding-metadata-admission',validBoundaryCases:valid.length+1,malformedDecodeCases:invalid.length,malformedEncodeCases:5,result:'pass',nativeExecutions:0}));
