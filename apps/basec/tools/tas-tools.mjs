// Put the assembler this build uses in build/: the TAS tools in build/tas and
// build/TAS.COM. Both come from the history of this repository, since the
// tools in apps/tas now read a newer debug file. Run from apps/basec.
// node tools/tas-tools.mjs
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {mkdirSync,rmSync,symlinkSync,writeFileSync} from 'node:fs'
import {dirname,join,resolve} from 'node:path'
const TOOLS='eb36c0f94d5b70778925a8371933b01fb29d3387',COM='91eb96c615a785817d7eb902ff4403362decb584'
const SUM='d9343acb15d7b90e63702386b25e5c301e3f0a210f741b4dc2948a118e575097'
const git=(...args)=>execFileSync('git',args,{maxBuffer:1<<26})
const com=git('show',COM+':dist/TAS.COM')
assert.equal(createHash('sha256').update(com).digest('hex'),SUM,'TAS.COM')
rmSync('build/tas',{recursive:true,force:true})
// --full-tree names files from the top of that commit, not from this folder.
for(const name of git('ls-tree','-r','--full-tree','--name-only',TOOLS,'package.json','tools/').toString().trim().split('\n')){
  if(name.startsWith('tools/test/'))continue
  const path=join('build/tas',name)
  mkdirSync(dirname(path),{recursive:true})
  writeFileSync(path,git('show',TOOLS+':'+name))
}
// The tools look for the emulator in a node_modules of their own.
symlinkSync(resolve('../../node_modules'),'build/tas/node_modules')
writeFileSync('build/TAS.COM',com)
