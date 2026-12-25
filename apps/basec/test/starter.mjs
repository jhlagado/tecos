// The starter card of a Tecos checkout, built again from its recipe with
// BASE.COM, BASEC.COM and BASEC.RTL in the place of its own or the older
// tools. Every other file must come out as it was.
// starter(TECOS, BASE.COM, PINS) returns the card and what the tests share.
// PINS holds the hashes and the recipe's revision, for a test that needs one.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createHash } from 'node:crypto'

export const sha = bytes => createHash('sha256').update(bytes).digest('hex')
export async function starter(tecos,binary,pins) {
  const root = resolve(tecos)
  const { buildRecipe, fileFetcher } = await import(root+'/tools/tecvol.mjs')
  const { parseContainer, findVolume, volumePayload } = await import(root+'/tools/lib/container.mjs')
  const { CpmVolume } = await import(root+'/tools/lib/cpmfs.mjs')
  const read = name => readFileSync(root+'/dist/'+name)
  const local = name => readFileSync(new URL(name,import.meta.url))
  const rom = read('tecos.rom')
  const starter = read('starter.img')
  const recipe = JSON.parse(read('starter.recipe.json'))
  if(pins)assert.deepEqual({rom:sha(rom),image:sha(starter),revision:recipe.revision},pins)

  function volume(card,label) {
    const v = findVolume(parseContainer(card),label)
    return new CpmVolume(volumePayload(card,v),v.g)
  }

  // Replace the three tools in the starter recipe.
  const tools = ['BAZ.COM','BAZC.COM','BAZC.RTL','BASE.COM','BASEC.COM','BASEC.RTL']
  const library = local('../dist/BASEC.RTL')
  assert.deepEqual(library,local('../build/BASEC.RTL'))
  assert.equal(sha(library),'f731d277e7b00f55ef35449e5c08546ae9d6443bb2f03c9b9a11aa35557f1a24')
  const compiler = local('../dist/BASEC.COM')
  assert.deepEqual(compiler,local('../build/BASEC.COM'))
  assert.equal(sha(compiler),'c11db24faa6713d20333292e491d7dcb6781c2ab7fd6dcb7add94b53cd466715')
  recipe.components = recipe.components.filter(c => !tools.includes(c.name))
  const expected = new Uint8Array(starter)
  for (const {name} of volume(expected,'BASIC').list())
    if (tools.includes(name)) volume(expected,'BASIC').erase(name)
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
  return {root,read,rom,volume,card,initial}
}
