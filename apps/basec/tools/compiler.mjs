import { compilerSource } from './sources.mjs'
import { channels } from './channels.mjs'
// Build in scratch so the standalone compiler stays reproducible.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
const [tas, com] = process.argv.slice(2)
const { assemble } = await import(resolve(tas, 'tools/tas.mjs'))
const receipt = JSON.parse(readFileSync('src/compiler/compiler-build.json'))
const dir = mkdtempSync(join(tmpdir(), 'basec-'))
function checked(path, hash) {
  const data = readFileSync(path)
  assert.equal(createHash('sha256').update(data).digest('hex'), hash, String(path))
  return data.toString('latin1')
}
try {
  const { symbols } = await import(resolve(tas, 'tools/dbg-sym.mjs'))
  await channels(dir, assemble, com, symbols)
  for (const [name, hash] of Object.entries(receipt.includeSourceHashes)) {
    let text = checked(compilerSource(name), hash)
    if (name === 'data.asm') {
      text = text.replace('Usage: BAZC ', 'Usage: BASEC ')
    }
    if (name === 'generated/keywords.inc') {
      // BASE has ON CHANGE, KEY and YIELD and the compiler does not yet. As
      // names the first two would compile to another program, so they share
      // SWAP's token, which is refused. YIELD alone is refused as a name.
      const lists = text.match(/^  DW \w+$/gm)
      assert.equal(lists.length, 26)
      lists[10] = '  DW KWL_K'
      let n = 0
      text = text.replace(/^  DW \w+$/gm, () => lists[n++])
        .replace('KWL_C:\n', 'KWL_C:\n  DB $DF,"HANG",$C5\n') +
        '\nKWL_K:\n  DB $DF,"EY",$A8\n  DB 0\n'
    }
    if (name === 'scan.asm') {
      text = text.replace(
        'StTab:\n',
        'StTab:\n  DB $9F\n  DW fcOpen\n  DB $A0\n  DW fcClose\n  DB $98\n  DW fcPrint\n  DB $84\n  DW fcInput\n',
      ).replace('  DW tryGet', '  DW fcGet').replace(
        'nextStmt:\n',
        'nextStmt:\n  call fcEnd\n',
      )
    }
    if (name === 'libio.asm') {
      text = text.replace('BAZC    RTL', 'BASEC   RTL').replaceAll('BAZC.RTL', 'BASEC.RTL')
      text = text.replace(
        '  ld (LIBPOS),de',
        '  bit 7,d\n  jp nz,fcImage\n  ld (LIBPOS),de',
      )
    }
    if (name === 'errors.asm') {
      text = text.slice(0, text.indexOf('errPre:')) +
        'errPre:\n  ret\ntedrec:\n  ret\n%include "BRIDGE.ASM"\n'
      text = text.replace('error:\n  call errPre', 'error:\n  call bcWhy')
        .replace('  call tedDo', '  ; no session file').replace(
          '  jp 0\n',
          '  jp bcReply\n',
        )
    }
    writeFileSync(join(dir, name.split('/').pop()), text, 'latin1')
  }
  writeFileSync(
    join(dir, 'bridge.asm'),
    readFileSync('src/compiler/bridge.asm'),
  )
  const root = 'bazc.asm'
  const entry = checked(compilerSource(root), receipt.sourceSha256)
    .replace('$5F00', '$7100').replace('  call cmdLine', '  call bcStart')
    .replace('  call lClose', '  call bcVerify\n  call lClose')
  writeFileSync(
    join(dir, root),
    entry.replace(
      '%include "DATA.ASM"',
      '%include "CHANNEL.INC"\n%include "FILECOMP.ASM"\n%include "DATA.ASM"',
    ),
    'latin1',
  )
  const build = async () => {
    const result = await assemble({ dir, root, out: 'BASEC.COM', com })
    assert.equal(
      result.code,
      0,
      result.console.replace(/.\x08/g, '').slice(-400),
    )
    const { BSSBASE, STKBASE, COMEND } = Object.fromEntries(symbols(result.dbg))
    console.log({ BSSBASE, STKBASE, COMEND, free: 0xb600 - COMEND })
    return result.bytes
  }
  const image = await build()
  const contents = Buffer.from(image).toString('latin1')
  for (const value of ['Usage: BASEC ', 'BASEC   RTL', ' BASEC.RTL not', ' BASEC.RTL does']) {
    assert(contents.includes(value), 'missing compiler string ' + value)
  }
  assert(!contents.includes('BAZC.RTL'))
  assert(!contents.includes('BAZC    RTL'))
  assert.equal(createHash('sha256').update(readFileSync('dist/BASEC.RTL')).digest('hex'),
    receipt.librarySha256, 'runtime library does not match the compiler sources')
  assert(image.length + 256 <= 0x7100)
  assert.deepEqual(await build(), image)
  const file = Buffer.alloc(Math.ceil(image.length / 128) * 128)
  file.set(image)
  mkdirSync('build', { recursive: true })
  writeFileSync('build/BASEC.COM', file)
  console.log({ image: image.length, file: file.length })
} finally {
  rmSync(dir, { recursive: true, force: true })
}
