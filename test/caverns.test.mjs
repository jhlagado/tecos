// Actual Tecos ROM, starter card and matrix input; no state shortcuts in
// either completion route. The BASIC symbol fixture comes from native BASEC.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {resolve} from 'node:path';
import { ROOT, starterOn, volume } from './lib/fixtures.mjs';
import {parseContainer} from '../tools/lib/container.mjs';
const read=p=>readFileSync(resolve(ROOT,p));
const json=p=>JSON.parse(read(p));
// The BASIC volume holds the source, BASEC and its runtime: on A:, as CD A:BASIC leaves it.
const card=()=>starterOn('BASIC');
const map=json('test/caverns-map.json');

test('revised map and the BASIC volume\'s source match the author-approved release, and no volume holds a compiled CAVERNS.COM',()=>{
 const source=read('programs/CAVERNS.BAS').toString(),revised=json('test/caverns-refined-map.json');
 const labels=json('programs/caverns/source-map.json').labels;
 const exits=source.split('\n').filter(l=>Number(l.split(' ')[0])>=labels.EXIT_DATA&&Number(l.split(' ')[0])<labels.OBJECT_DATA).flatMap(l=>l.split('DATA ')[1].split(',').map(Number));
 assert.deepEqual(exits,revised.exits);assert.equal(exits.length,216);
 const files=volume(card(),'A').list().map(x=>x.name);
 assert.ok(!files.includes('CAVERNS.COM'));
 assert.ok(files.includes('CAVERNS.BAS'));
 // compileBasic checks what BASEC compiles from it against the release.
 const image=card();
 for(const v of parseContainer(image).volumes)assert.ok(!volume(image,v.label).list().some(x=>x.name==='CAVERNS.COM'),`no CAVERNS.COM on ${v.label}`);
 const gates={'-1':11,'-2':19,'-3':38,'-4':43,'-5':39,'-6':49};
 const open=revised.exits.map(d=>gates[d]??d),unpaired=[];
 for(let r=1;r<=54;r++)for(let i=0;i<4;i++){
  const d=open[(r-1)*4+i];if(d>0&&d<55&&open[(d-1)*4+(i^1)]!==r)unpaired.push([r,i,d]);
 }
 assert.deepEqual(unpaired,[[1,0,2]],'only the explicitly self-locking hut door lacks an ordinary reverse exit');

});

test('historical recovered drainage exits reach the hut with an intact bridge, but retain the original return-path gap after collapse',()=>{
 const original=json('test/caverns-original.json');
 function reachable(collapsed){
  const state={H:collapsed?128:11,T:19,E:38,W:43,G:39,D:49};
  const ex=original.originalExits.map(x=>Object.hasOwn(state,x)?state[x]:Number(x));
  const graph=Array.from({length:55},()=>[]);
  for(let r=1;r<=54;r++){graph[r].push(16);for(const d of ex.slice((r-1)*4,r*4))if(d>=1&&d<=54)graph[r].push(d);}
  for(const [a,b]of [[2,1],[35,37],[28,35]])graph[a].push(b);
  const reached=new Set([54]),queue=[54];while(queue.length)for(const d of graph[queue.shift()])if(!reached.has(d)){reached.add(d);queue.push(d);}
  return reached;
 }
 assert.ok(reachable(false).has(1));assert.ok(!reachable(true).has(1));
 for(let room=1;room<=10;room++)assert.ok(!reachable(true).has(room));
 assert.equal(original.hutDoor.outside,2);assert.equal(original.initialKeyRoom,34);
});
