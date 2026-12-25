import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'

// These modules are added only when building the editor companion.
export const extensions = ['breakrt.asm', 'bridge.asm', 'channels.asm', 'chinput.asm', 'filecomp.asm', 'fnbody.asm', 'keyrt.asm', 'lineread.asm', 'watchgen.asm', 'watchrt.asm']

// Keep the receipt's bare compiler names and qualified runtime paths.
export function compilerSource(name) {
  const path = name.includes('/') ? name : 'compiler/' + name
  return new URL('../src/' + path, import.meta.url)
}

const decimal = new Set(['DECSTATE.ASM', 'DECWIDE.ASM', 'DECPARSE.ASM', 'DECF32.ASM'])

export function includePath(name) {
  const file = name.toLowerCase()
  if (decimal.has(name)) return 'runtime/f32/' + file
  return name.endsWith('.INC') ? 'generated/' + file : file
}

// TAS has one flat namespace. Keep each spelling, including the case
// used by the assembly source, for the native harness.
function readSource(name) {
  return readFileSync(compilerSource(name), 'utf8')
}

export function compilerInputs(read = readSource) {
  const includes = {}
  function collect(text) {
    for (const [, name] of text.matchAll(/^%include\s+"([^"]+)"/gim)) {
      assert.match(name, /^[A-Z0-9_]{1,8}\.(ASM|INC)$/)
      if (name in includes) continue
      includes[name] = read(includePath(name))
      collect(includes[name])
    }
  }
  const source = read('bazc.asm')
  collect(source)
  return { source, includes }
}
