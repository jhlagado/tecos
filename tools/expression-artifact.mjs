// Exact persisted-expression prefix proof, separate from execution receipts.
import assert from 'node:assert/strict';
import {boundFloor} from './floor-binding-format.mjs';
import {boundArithmeticGroup} from './arithmetic-binding-format.mjs';
// Postfix layout (BZ-25): the groups start at L.numericBase, and the
// startup step that empties the frontier ends them, entered from the
// console before control's boot or the application.
export function verifyGeneratedExpression(bytes,L,numeric,arithmetic,{display,mathFlags,depth},floor){
 assert.equal(typeof display,'boolean');assert.ok([4,5,6,7,12,13,14,15].includes(mathFlags));assert.ok(Number.isInteger(depth)&&depth>=0&&depth<=128);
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
 a.arena=next;next+=5*depth;a.app=next;assert.ok(a.app<=bytes.length+256,'prefix within persisted image');
 const selected=['loader',...(mathFlags&2?['unary']:[]),...(mathFlags&1?['core','binary']:[])];for(const name of selected){const g=arithmetic.groups.find(g=>g.name===name);assert.ok(g);assert.deepEqual(Buffer.from(bytes.subarray(a[name]-256,a[name]-256+g.bytes)),boundArithmeticGroup(g,a,arithmetic),'persisted selected arithmetic '+name);}
 if(mathFlags&1)zeros(a.work,24,'arithmetic scratch');zeros(a.arena,5*depth,'tagged evaluation arena');
 a.user=a.app+6;assert.deepEqual(Buffer.from(bytes.subarray(a.app-256,a.user-256)),Buffer.from([0x21,...word(a.arena),0x22,...word(t.context+8)]),'expression startup initializes empty root frontier');a.end=a.user+3;assert.deepEqual(Buffer.from(bytes.subarray(a.user-256,a.end-256)),Buffer.from([0xc3,...word(L.control?L.addresses.controlBoot:0x103)]),'startup continues to control or the application');
 assert.equal(L.entry,a.app,'console enters the arithmetic startup step');
 return{addresses:a,selectedGroups:[...selected,...(mathFlags&8?['floor']:[])],mathFlags,display,slotCount:depth,moduleCodeAndConstantsBytes:(display?916:0)+selected.reduce((n,name)=>n+arithmetic.groups.find(g=>g.name===name).bytes,0)+(mathFlags&8?121:0),workspaceBytes:(display?128:0)+(mathFlags&1?24:0)+5*depth,compilerPrivateGroupsOmitted:['decimal parser','literal bridge','compiler parser','binder/metadata'],persistedWorkZero:true};
}
