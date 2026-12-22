import { pressEnd } from './keys.mjs'
import { checkChannels } from './channel-test.mjs'
import { checkBuild } from './return.mjs'
// Build a card with the baseline editor and exercise it through the Tecos shell.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createHash } from 'node:crypto'

const [tecos, output] = process.argv.slice(2)
assert(tecos, 'supply the Tecos checkout and optionally a new image path')
const root = resolve(tecos)
const { Machine, symbolsFromD8 } = await import(root+'/host/machine.mjs')
const { buildRecipe, fileFetcher } = await import(root+'/tools/tecvol.mjs')
const { parseContainer, findVolume, volumePayload } = await import(root+'/tools/lib/container.mjs')
const { CpmVolume } = await import(root+'/tools/lib/cpmfs.mjs')
const read = name => readFileSync(root+'/dist/'+name)
const local = name => readFileSync(new URL(name,import.meta.url))
const sha = bytes => createHash('sha256').update(bytes).digest('hex')
const rom = read('tecos.rom')
const starter = read('starter.img')
const recipe = JSON.parse(read('starter.recipe.json'))
const binary = local('baseline/BASE.COM')
assert.equal(sha(rom),'f54f1296f7ea70463170115326736596ceb2126d7933adc5d035fe435a190661')
assert.equal(sha(starter),'8915886d417409474c8e64a0bd5ee4b5ca94a7cf0d9419210a73ea510435c734')
assert.equal(recipe.revision,'48')
assert.equal(binary.length,20480)
assert.equal(sha(binary),'899f467885f2913fea1186313f545a9851d2f8cf71a4dcfcbbc426607a79ef65')
assert.deepEqual(binary,local('../build/BASE.COM'))

function volume(card,label) {
  const v = findVolume(parseContainer(card),label)
  return new CpmVolume(volumePayload(card,v),v.g)
}

// Replace the three tools in the pinned starter recipe.
const legacy = ['BAZ.COM','BAZC.COM','BAZC.RTL']
const library = local('../dist/BASEC.RTL')
assert.deepEqual(library,local('../build/BASEC.RTL'))
assert.equal(sha(library),'7de32f7bad4d15c3f1a732d100a47c164dc7fdd4c2d9e190c953d92a42c3aa2b')
const compiler = local('../dist/BASEC.COM')
assert.deepEqual(compiler,local('../build/BASEC.COM'))
assert.equal(sha(compiler),'7cbe6066f9370892d062e6ea4bd4f618dae9a16b0654b4fbdf9bb8714452c8d7')
recipe.components = recipe.components.filter(c => !legacy.includes(c.name))
const expected = new Uint8Array(starter)
for (const name of legacy) volume(expected,'BASIC').erase(name)
const additions = new Map()
for(const [name,data,description] of [
  ['BASE.COM',binary,'BASEC editor and interpreter. Ctrl-R runs and Ctrl-B builds.'],
  ['BASEC.COM',compiler,'Native compiler called by BASE. Requires BASEC.RTL.'],
  ['BASEC.RTL',library,'Runtime modules for native compilation.']
]){
  const file = {name,drive:'BASIC',url:'files/'+name,bytes:data.length,sha256:sha(data)}
  recipe.components.push({id:'basic-'+name.toLowerCase().replace('.','-'),name,description,files:[file]})
  additions.set(file.url,data)
  volume(expected,'BASIC').write(name,data)
}
const fetch = fileFetcher(root+'/dist')
const card = await buildRecipe(recipe,url=>additions.get(url) ?? fetch(url))
const initial = sha(card)
for (const {label} of recipe.volumes) {
  const disk = volume(card,label)
  assert.deepEqual(disk.verify(),[])
  const before = volume(expected,label)
  const names = v => v.list().map(f=>f.name).sort()
  assert.deepEqual(names(disk),names(before))
  for (const name of names(before)) assert.deepEqual(disk.read(name),before.read(name),name)
  console.log(label,disk.list().length,disk.freeBytes())
}
console.log('Card',sha(card))

const symbols = symbolsFromD8(JSON.parse(read('tecos.d8.json')))
const s = JSON.parse(local('../build/symbols.json'))
function boot(sdImage) {
  const m = new Machine({rom,symbols,sdImage,tms:true,matrix:true,
    clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'shell')
  const prompt = m.command('CD A:BASIC')
  assert.match(prompt,/A:BASIC>$/)
  return m
}
function edit(m,keys) {
  m.type(keys)
  m.runUntil(()=>{
    if (m.pc!==s.EDKEY) return false
    const sp = m.cpu.cpu.sp
    return m.read(sp)+256*m.read(sp+1)===s.EDWAIT+3
  },80e6,'editor ready')
}
function run(m,expected,input='') {
  const from = m.output.length
  m.type('\x12'+input)
  m.expect(/\[Edit\]$/, {from,maxCycles:150e6})
  assert.match(m.text(from),expected)
  edit(m,' ')
}
function quit(m) {
  m.type('\x11')
  m.runUntil(()=>m.ready(),40e6,'return to shell')
}

// Both COMs occupy the same addresses. Distinguish the editor's
// key wait from a compiler instruction at that address.
function editorKey(m) {
  return m.pc === s.EDKEY && m.cpu.cpu.sp <= s.BZSTKTOP && m.cpu.cpu.sp >= s.BZSTACK
}
checkChannels({card,boot,edit,quit,volume,sha,editorKey})
if (process.argv.includes('--channels')) process.exit(0)
checkBuild({card,boot,edit,quit,volume,sha,s,run,editorKey})
if (process.argv.includes('--return')) process.exit(0)

const work = card.slice()
let m = boot(work)
edit(m,'BASE\r')
edit(m,'10 PRINT "ANSWER";42\r20 PRINT 1/0')
run(m,/DIVISION BY ZERO ERROR IN 20/)
pressEnd(m, s)
edit(m, '\x082')
run(m,/ANSWER +42[\s\S]*\.5/)
edit(m,'\x13B:ANSWER.BAS\r')
quit(m)
const saved = work.slice()
const source = volume(saved,'WORK').read('ANSWER.BAS')
assert(source.includes(26))
assert.equal(Buffer.from(source.subarray(0,source.indexOf(26))).toString('latin1'),'10 PRINT "ANSWER";42\r\n20 PRINT 1/2')
m = boot(saved)
edit(m,'BASE B:ANSWER.BAS\r')
run(m,/ANSWER +42[\s\S]*\.5/)
console.log('Cold reopen passed')
// Replace an existing file, then force a write failure on an isolated
// copy with no free blocks. The last good version must survive reboot.
pressEnd(m, s)
edit(m, '\x083')
edit(m,'\x13B:ANSWER.BAS\r')
quit(m)
const replaced = volume(saved,'WORK').read('ANSWER.BAS')
const answer = Buffer.alloc(128,26)
answer.write('10 PRINT "ANSWER";43\r\n20 PRINT 1/2')
assert.deepEqual(Buffer.from(replaced),answer)
assert.deepEqual(volume(saved,'WORK').list().map(f=>f.name),['ANSWER.BAS'])

const full = saved.slice()
const disk = volume(full,'WORK')
disk.write('FILL.DAT',new Uint8Array(disk.freeBytes()))
assert.equal(disk.freeBytes(),0)
const retry = boot(full)
edit(retry,'BASE B:ANSWER.BAS\r')
pressEnd(retry, s)
edit(retry, '\x084')
const attempt = retry.output.length
retry.type('\x13B:ANSWER.BAS\r')
retry.expect(/FILE I\/O/, {from:attempt,maxCycles:80e6})
edit(retry,' ')
assert.match(retry.screen()[0],/^\*B:ANSWER.BAS/)
run(retry,/ANSWER +44/)
edit(retry,'\x13RETRY.BAS\r')
quit(retry)
const recovered = full.slice()
assert.deepEqual(volume(recovered,'WORK').verify(),[])
assert.deepEqual(Buffer.from(volume(recovered,'WORK').read('ANSWER.BAS')),answer)
assert.deepEqual(volume(recovered,'WORK').list().map(f=>f.name).sort(),['ANSWER.BAS','FILL.DAT'])
const after = boot(recovered)
for (const [name,result] of [['B:ANSWER.BAS',/ANSWER +43/],['RETRY.BAS',/ANSWER +44/]]) {
  edit(after,'BASE '+name+'\r')
  run(after,result)
  quit(after)
}
console.log('Overwrite, disk full and retry passed')


// Run the installed examples directly, with no substitute source files.
edit(m,'BASE TIMES\r')
run(m,/THEY ADD UP TO +234[\s\S]*GOODBYE, PAT!/, 'PAT\r3\r')
const from = m.output.length
m.type('\x0fCAVERNS.BAS\r')
m.expect(/FILE I\/O/,{from,maxCycles:100e6})
edit(m,' ')
assert.match(m.screen()[0],/TIMES.BAS/)
run(m,/GOODBYE, PAT!/, 'PAT\r3\r')
edit(m,'\x13TRIAL.BAS\r')
quit(m)

// Compile the text just saved by BASE from the shell.
function times(command) {
  const mark = m.output.length
  m.type(command+'\r')
  m.expect(/WHAT IS YOUR NAME\? *$/, {from:mark,maxCycles:100e6})
  m.type('PAT\r3\r')
  m.runUntil(()=>m.ready(),100e6,command)
  assert.match(m.text(mark),/THEY ADD UP TO +234[\s\S]*GOODBYE, PAT!/)
}
assert.match(m.command('BASEC BASE'),/read-only/i)
assert.match(m.command('BASEC TRIAL.COM'),/Usage: BASEC/)
assert.match(m.command('BASEC TRIAL.BAS /INVALID'),/Usage: BASEC/)
// Use the same TIMES.COM reference as Tecos test/lib/inputs.mjs.
assert.match(m.command('BASEC TRIAL'),/COM written/)
assert.equal(sha(volume(saved,'BASIC').read('TRIAL.COM')),
  'a03a1bee5767f42281dc3636245b377c12265c22c4ed140f9f823ac2b1b5e61d')
times('TRIAL')
console.log('BASEC shell round trip passed')

for (const [name,key,message] of [
  ['BOUNCE','d',/THANKS FOR PLAYING/],
  ['LIFE','r',/GENERATIONS/]
]) {
  edit(m,'BASE '+name+'\r')
  const mark = m.output.length
  m.type('\x12')
  m.runUntil(()=>m.pc===s.GETPOLL,100e6,name+' input')
  assert(m.read(m.sym('VCLAIM')) & 16)
  m.type(key)
  m.runUntil(()=>m.pc===s.GETPOLL,100e6,name+' next frame')
  m.type('q')
  m.expect(/\[Edit\]$/, {from:mark,maxCycles:50e6})
  assert.match(m.text(mark),message)
  edit(m,' ')
  assert.equal(m.read(m.sym('VCLAIM')) & 16,0)
  assert(m.screen()[0].includes(name+'.BAS'))
  quit(m)
  console.log(name,'passed')
}

// The large adventure needs the compiler on this starter.
assert.match(m.command('BASEC CAVERNS',{maxCycles:1500e6}),/COM written/)
const title = m.output.length
m.type('CAVERNS\r')
m.expect(/DREAMCARDS presents/, {from:title,maxCycles:150e6})
console.log('CAVERNS title reached')

assert.equal(sha(card),initial,'tests changed the distribution image')
if (output) writeFileSync(output,card,{flag:'wx'})
