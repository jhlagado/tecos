// Exact persisted-expression prefix proof, separate from execution receipts.
import assert from 'node:assert/strict';
import {boundFloor} from './floor-binding-format.mjs';
import {boundArithmeticGroup} from './arithmetic-binding-format.mjs';
// Postfix layout (BZ-25): the groups start at L.numericBase, and the
// startup step that empties the frontier ends them, entered from the
// console before control's boot or the application.
// Bind a canonical manifest group to the given class bases.
export function bindGroup(g,bases,canonical){const out=Buffer.from(g.canonicalBytesHex,'hex');for(const f of g.fixups){assert.ok(Number.isInteger(bases[f.class]),'base for class '+f.class);out.writeUInt16LE((out.readUInt16LE(f.offset)+bases[f.class]-canonical[f.class])&65535,f.offset);}return out;}
export function verifyGeneratedExpression(bytes,L,numeric,arithmetic,{display,mathFlags,depth,arrays=false,strings=false},floor,logic){
 assert.equal(typeof display,'boolean');assert.ok((mathFlags&4)&&!(mathFlags&~255),'expression flags');assert.ok(!(mathFlags&96)||(mathFlags&8),'conversions select floor');assert.ok(Number.isInteger(depth)&&depth>=0&&depth<=128);
 const word=n=>[n&255,n>>8],t={context:L.addresses.context,error:L.addresses.error},a={quantity:L.numericBase};assert.ok(L.transfer,'arithmetic selects transfer');let next=a.quantity;
 const hook=(name,message)=>{a[name]=next;const text=Buffer.from(message,'ascii'),expected=Buffer.from([0x2a,...word(t.context),0x11,...word(next+11),0x06,text.length,0xc3,...word(t.error)]);assert.deepEqual(Buffer.from(bytes.subarray(next-256,next-256+11+text.length)),Buffer.concat([expected,text]),'persisted live-line '+name+' hook');next+=11+text.length;};
 const zeros=(p,n,name)=>assert.deepEqual(Buffer.from(bytes.subarray(p-256,p-256+n)),Buffer.alloc(n),'persisted zero '+name);
 hook('quantity','?ILLEGAL QUANTITY ERROR IN ');
 a.wide=a.formatter=a.formatterWork=0;
 if(display){a.wide=next;next+=147;a.formatter=next;next+=769;a.formatterWork=next;next+=128;const bases={wide:a.wide,formatter:a.formatter,work:a.formatterWork,quantity:a.quantity};for(const g of numeric.groups){const expected=Buffer.from(g.canonicalBytesHex,'hex');for(const f of g.fixups)expected.writeUInt16LE((expected.readUInt16LE(f.offset)+bases[f.class]-numeric.canonicalBindings[f.class])&65535,f.offset);assert.deepEqual(Buffer.from(bytes.subarray(bases[g.name]-256,bases[g.name]-256+g.bytes)),expected,'persisted expression '+g.name);}zeros(a.formatterWork,128,'formatter');}
 a.division=a.overflow=0;if(mathFlags&1){hook('division','?DIVISION BY ZERO ERROR IN ');hook('overflow','?OVERFLOW ERROR IN ');}
 a.loader=next;next+=34;a.unary=0;if(mathFlags&2){a.unary=next;next+=65;}
 a.core=a.binary=a.work=0;if(mathFlags&1){a.core=next;next+=646;a.binary=next;next+=75;a.work=next;next+=24;}
 if(mathFlags&8){assert.ok(floor);a.floor=next;next+=121;assert.deepEqual(Buffer.from(bytes.subarray(a.floor-256,a.floor-256+121)),boundFloor(floor.group,{floor:a.floor,quantity:a.quantity},floor),'persisted selected floor');}
 a.cmp=a.i16=a.log=a.logWork=0;
 if(mathFlags&240)assert.ok(logic,'logic manifest');
 const lg=n=>logic.groups.find(g=>g.name===n);
 if(mathFlags&16){a.cmp=next;next+=lg('cmp').bytes;assert.deepEqual(Buffer.from(bytes.subarray(a.cmp-256,a.cmp-256+lg('cmp').bytes)),bindGroup(lg('cmp'),{cmp:a.cmp,loader:a.loader,quantity:a.quantity},logic.canonicalBindings),'persisted comparison');}
 if(mathFlags&96){a.i16=next;next+=lg('i16').bytes;assert.deepEqual(Buffer.from(bytes.subarray(a.i16-256,a.i16-256+lg('i16').bytes)),bindGroup(lg('i16'),{i16:a.i16,floor:a.floor,quantity:a.quantity},logic.canonicalBindings),'persisted conversions');}
 if(mathFlags&32){a.log=next;next+=lg('log').bytes;a.logWork=next;next+=4;assert.deepEqual(Buffer.from(bytes.subarray(a.log-256,a.log-256+lg('log').bytes)),bindGroup(lg('log'),{log:a.log,i16:a.i16,work:a.logWork,quantity:a.quantity},logic.canonicalBindings),'persisted logic');zeros(a.logWork,4,'Boolean work');}
 a.for=0;if(mathFlags&128){assert.ok(mathFlags&16&&mathFlags&1,'FOR selects comparison and arithmetic');a.for=next;next+=lg('for').bytes;const c={...logic.canonicalBindings,console:0,transfer:0,control:0};assert.deepEqual(Buffer.from(bytes.subarray(a.for-256,a.for-256+lg('for').bytes)),bindGroup(lg('for'),{for:a.for,console:L.consoleDelta,transfer:L.transferDelta,control:L.controlDelta,binary:a.binary,cmp:a.cmp},c),'persisted FOR module');}
 a.arr=0;if(arrays){assert.ok((mathFlags&72)===72,'arrays select conversions and floor');a.arr=next;next+=lg('arr').bytes;const c={...logic.canonicalBindings,console:0,transfer:0,control:0};assert.deepEqual(Buffer.from(bytes.subarray(a.arr-256,a.arr-256+lg('arr').bytes)),bindGroup(lg('arr'),{arr:a.arr,console:L.consoleDelta,transfer:L.transferDelta,control:L.controlDelta,i16:a.i16},c),'persisted array module');}
 a.str=0;if(strings){a.str=next;next+=lg('str').bytes;const c={...logic.canonicalBindings,console:0,transfer:0};assert.deepEqual(Buffer.from(bytes.subarray(a.str-256,a.str-256+lg('str').bytes)),bindGroup(lg('str'),{str:a.str,console:L.consoleDelta,transfer:L.transferDelta},c),'persisted string module');}
 a.arena=next;next+=5*depth;a.app=next;assert.ok(a.app<=bytes.length+256,'prefix within persisted image');
 const selected=['loader',...(mathFlags&2?['unary']:[]),...(mathFlags&1?['core','binary']:[])];for(const name of selected){const g=arithmetic.groups.find(g=>g.name===name);assert.ok(g);assert.deepEqual(Buffer.from(bytes.subarray(a[name]-256,a[name]-256+g.bytes)),boundArithmeticGroup(g,a,arithmetic),'persisted selected arithmetic '+name);}
 if(mathFlags&1)zeros(a.work,24,'arithmetic scratch');zeros(a.arena,5*depth,'tagged evaluation arena');
 a.user=a.app+6;assert.deepEqual(Buffer.from(bytes.subarray(a.app-256,a.user-256)),Buffer.from([0x21,...word(a.arena),0x22,...word(t.context+8)]),'expression startup initializes empty root frontier');if(strings){const s=bytes.subarray(a.user-256,a.user-256+12);assert.deepEqual([s[0],s[3],s[6],s[7],s[8],s[9]],[0x21,0x11,0x01,...word(a.arena),0xcd],'string roots handed to the collector');assert.equal(s[10]|s[11]<<8,a.str+lg('str').exports.ST_INIT);a.user+=12;}a.end=a.user+3;assert.deepEqual(Buffer.from(bytes.subarray(a.user-256,a.end-256)),Buffer.from([0xc3,...word(L.control?L.addresses.controlBoot:0x103)]),'startup continues to control or the application');
 assert.equal(L.entry,a.app,'console enters the arithmetic startup step');
 return{addresses:a,selectedGroups:[...selected,...(mathFlags&8?['floor']:[]),...(mathFlags&16?['cmp']:[]),...(mathFlags&96?['i16']:[]),...(mathFlags&32?['log']:[]),...(mathFlags&128?['for']:[]),...(arrays?['arr']:[]),...(strings?['str']:[])],mathFlags,display,slotCount:depth,moduleCodeAndConstantsBytes:(display?916:0)+selected.reduce((n,name)=>n+arithmetic.groups.find(g=>g.name===name).bytes,0)+(mathFlags&8?121:0)+(mathFlags&16?114:0)+(mathFlags&96?138:0)+(mathFlags&32?78:0)+(mathFlags&128?lg('for').bytes:0)+(arrays?lg('arr').bytes:0)+(strings?lg('str').bytes:0),workspaceBytes:(display?128:0)+(mathFlags&1?24:0)+(mathFlags&32?4:0)+5*depth,compilerPrivateGroupsOmitted:['decimal parser','literal bridge','compiler parser','binder/metadata'],persistedWorkZero:true};
}
