import { compilerSource } from './sources.mjs'
import { channels } from './channels.mjs'
import { classRows, modRows } from './watch.mjs'
// Build in scratch so the standalone compiler stays reproducible.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
const [tas, com] = process.argv.slice(2)
const { assemble } = await import(resolve(tas, 'tools/tas.mjs'))
const receipt = JSON.parse(readFileSync('src/compiler/compiler-build.json'))
// The workspace starts where the image ends, so the first build only finds
// that address and the next ones use it.
let bss = 0x8000
function patch(text, from, to) {
  assert.equal(text.split(from).length, 2, 'one place for ' + from)
  return text.replace(from, () => to)
}
// RST 5 is emitW and RST 2 is rgOp, the two that the code calls most of those
// that had no short call. The routines that held them are called.
function shortCalls(text) {
  const spell = [[/^  rst \$28\b/gm, '  call ldHlw'], [/^  rst \$10\b/gm, '  call wordOut'],
    [/^  call emitW\b/gm, '  rst $28'], [/^  call rgOp\b/gm, '  rst $10']]
  return spell.reduce((all, [from, to]) => all.replace(from, to), text)
}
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
    let text = shortCalls(checked(compilerSource(name), hash))
    if (name === 'data.asm') {
      text = text.replace('Usage: BAZC ', 'Usage: BASEC ')
      text = patch(text, '  DW    wordOut\n', '  DW    rgOp\n')
      text = patch(text, '  DW    ldHlw\n', '  DW    emitW\n')
    }
    if (name === 'generated/keywords.inc') {
      // KEY(, CHANGE and YIELD, as the interpreter has them.
      const lists = text.match(/^  DW \w+$/gm)
      assert.equal(lists.length, 26)
      lists[10] = '  DW KWL_K'
      lists[24] = '  DW KWL_Y'
      let n = 0
      text = patch(text.replace(/^  DW \w+$/gm, () => lists[n++]),
        'KWL_C:\n', 'KWL_C:\n  DB $E1,"HANG",$C5\n') +
        '\nKWL_K:\n  DB $E0,"EY",$A8\n  DB 0\nKWL_Y:\n  DB $E2,"IEL",$C4\n  DB 0\n'
    }
    if (name === 'lex.asm') {
      text = patch(text, '  jr lxPut       ; HL is past the word', '  jp fbCrunch')
    }
    if (name === 'strexpr.asm') {
      text = patch(text, '  DB 7,$C2,$DB,$B8,$B9,$CE,$D1,222', '  DB 8,$C2,$DB,$B8,$B9,$CE,$D1,222,$E0')
    }
    if (name === 'rgtype.asm') {
      text = patch(text, '  DB 2,$B9,$B8', '  DB 3,$B9,$B8,$E0')
    }
    if (name === 'f32elem.asm') {
      // A number is a checked byte, and so is STRING$'s second argument.
      text = patch(text, '  cp $D1         ; STRING$: the first', '  cp $E0         ; KEY\n  jr z,.bak\n  cp $D1')
      text = patch(text, '  ld a,c         ; a number?', '\n.bak:\n  ld a,c')
    }
    if (name === 'fncomp.asm') {
      text = patch(text, '  call nameKs    ; A = the kind\n  cp 2           ; a string name?\n  jp nc,synErr\n',
        '  call fbFnKey\n  jp c,synErr\n')
      // The end of each DEF has a key of its own, so a name can be defined
      // again, as in the interpreter.
      text = patch(text, '  ld (FNKEY),de\n  ld a,4\n  ld (FNKEYNS),a\n  call fCell     ; DE = its cell\n  ld (FNCELL),de\n',
        '  call fCell     ; DE = its cell\n  ld (FNCELL),de\n  ld de,(INSTMT)\n  inc de\n  ld (INSTMT),de\n  call sKey\n')
      text = patch(text, '  push af        ; parser status\n', '  push af        ; parser status\n  call fbLeave\n')
    }
    if (name === 'f32let.asm') {
      // A slot past the 50th is more than 256 bytes into the arena.
      text = patch(text, '  ld l,a         ; 5k + 1\n  add a,a\n  add a,a\n  add a,l\n  inc a\n  ld hl,(NOUTEVL)   ; the arena\n  call rgIdx     ; Tk\n  ex de,hl       ; into DE\n  ret\n', '  jp fbSlot\n')
    }
    if (name === 'exprcomp.asm') {
      text = patch(text, '  call nameKey   ; the function\'s name\n  jr c,xpAFnBad\n  cp 2           ; numeric only\n  jr nc,xpAFnBad\n  ld a,(hl)\n  cp \'(\'         ; its argument\n  jr nz,xpAFnBad\n',
        '  call fbFnKey   ; the function\'s name\n  jr c,xpAFnBad\n')
    }
    if (name === 'stremit.asm') {
      text = patch(text, '  jp nz,slice\n  inc a          ; a string was made\n', '  jp nz,fbTags\n  inc a\n')
      text = patch(text, '  call fsNArg    ; into Tp\n  pop de         ; LD HL,cell\n', '  call fsNArg    ; into Tp\n  call fbCall\n  pop de         ; LD HL,cell\n')
      text = patch(text, '  jp z,fsVar\n', '  jp z,fsVar\n  cp $E0         ; KEY\n  jp z,waKey\n')
    }
    if (name === 'transfer.asm') {
      // What follows GOSUB's line is skipped, but not a YIELD with no colon.
      text = patch(text, '  cp 34          ; a quote\n', '  cp $E2         ; YIELD\n  jp z,synErr\n  cp 34\n')
    }
    if (name === 'iflow.asm') {
      text = patch(text, '  jp z,tryOnErr\n', '  jp z,tryOnErr\n  cp $E1         ; CHANGE\n  jp z,waOnChg\n')
    }
    if (name === 'data.asm') {
      text = patch(text, "  DW 0           ; the table's end\n", modRows + "  DW 0           ; the table's end\n")
      text = patch(text, '  DW NOUTWRD,CB_WRD\n', '  DW NOUTWRD,CB_WRD\n' + classRows)
    }
    if (name === 'scan.asm') {
      text = text.replace(
        'StTab:\n',
        'StTab:\n  DB $9F\n  DW fcOpen\n  DB $A0\n  DW fcClose\n  DB $98\n  DW fcPrint\n  DB $84\n  DW fcInput\n  DB $E2\n  DW waYld\n  DB $E0\n  DW synErr\n  DB $E1\n  DW synErr\n',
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
      // YIELD after a whole statement needs its colon.
      text = patch(text, 'slice:\n', 'slice:\n  cp $E2         ; YIELD\n  jp z,synErr\n')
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
  for (const name of ['watchgen.asm', 'fnbody.asm']) {
    writeFileSync(join(dir, name), readFileSync('src/compiler/' + name))
  }
  const root = 'bazc.asm'
  const entry = shortCalls(checked(compilerSource(root), receipt.sourceSha256))
    .replace('  call cmdLine', '  call bcStart')
    .replace('  call lClose', '  call bcVerify\n  call lClose')
    .replace(
      '%include "DATA.ASM"',
      '%include "CHANNEL.INC"\n%include "FILECOMP.ASM"\n%include "WATCH.INC"\n%include "WATCHGEN.ASM"\n%include "FNBODY.ASM"\n%include "DATA.ASM"',
    )
  const build = async () => {
    writeFileSync(join(dir, root), patch(entry, '$5F00', '$' + bss.toString(16)), 'latin1')
    const result = await assemble({ dir, root, out: 'BASEC.COM', com })
    assert.equal(
      result.code,
      0,
      result.console.replace(/.\x08/g, '').slice(-400),
    )
    const { BSSBASE, STKBASE, COMEND } = Object.fromEntries(symbols(result.dbg))
    return { image: Buffer.from(result.bytes), BSSBASE, STKBASE, COMEND, free: 0xb600 - COMEND }
  }
  bss = 256 + (await build()).image.length
  const { image, ...map } = await build()
  console.log(map)
  const contents = image.toString('latin1')
  for (const value of ['Usage: BASEC ', 'BASEC   RTL', ' BASEC.RTL not', ' BASEC.RTL does']) {
    assert(contents.includes(value), 'missing compiler string ' + value)
  }
  assert(!contents.includes('BAZC.RTL'))
  assert(!contents.includes('BAZC    RTL'))
  assert.equal(createHash('sha256').update(readFileSync('dist/BASEC.RTL')).digest('hex'),
    receipt.librarySha256, 'runtime library does not match the compiler sources')
  assert.equal(image.length + 256, bss)
  assert.deepEqual(await build(), { image, ...map })
  const file = Buffer.alloc(Math.ceil(image.length / 128) * 128)
  file.set(image)
  mkdirSync('build', { recursive: true })
  writeFileSync('build/BASEC.COM', file)
  console.log({ image: image.length, file: file.length })
} finally {
  rmSync(dir, { recursive: true, force: true })
}
