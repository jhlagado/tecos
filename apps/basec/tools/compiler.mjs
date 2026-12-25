import { compilerSource } from './sources.mjs'
import { bind, channels } from './channels.mjs'
import { classRows, modRows, watchModules } from './watch.mjs'
import { directory, hex, modules as standard, pack } from './build-rtl.mjs'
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
// Variables that start at zero, by file and size. The standalone sources hold
// them as data. Here they join the cleared workspace, out of the image.
const zero = {
  'numbind.asm': { NmNext: 2, NmKind: 1 },
  'numlit.asm': { NlSp: 2, NlIx: 2, NlValue: 4 },
  'expr.asm': { XpInput: 2, XpLeft: 1, XpWant: 1, XpDepth: 1, XpCount: 2, XpOp: 1, XpPrior: 1, XpRel: 1 },
  'symbols.asm': { SBase: 2, Send: 2, SLimit: 2, Slo: 2, Shi: 2, Smid: 2, Srec: 8 },
  'lex.asm': { KToken: 1 }
}
// The same for the extension files, which have no data for them.
const more = { MODCH: 1, MODWAT: 1, NOUTWAT: 2, NOUTKEY: 2, FcActive: 1, FbOn: 1, BcSum: 2 }
function workspace(from) {
  const sizes = Object.assign({}, ...Object.values(zero), more)
  return Object.entries(sizes).map(([name, size]) => {
    const line = name + ' EQU ' + from + '\n'
    from = name + '+' + size
    return line
  }).join('') + 'STKBASE EQU ' + from
}
function takeZeros(text, sizes) {
  for (const [name, size] of Object.entries(sizes)) {
    const data = size > 2 ? 'DS +' + size : (size === 2 ? 'DW' : 'DB') + ' +0'
    const found = text.match(new RegExp('^' + name + ':\\s+' + data + '\\b.*\\n?', 'm'))
    assert(found, 'the data of ' + name)
    text = patch(text, found[0], '')
  }
  return text
}
// Remove what lies between two places, each of which stays.
function cut(text, from, to) {
  const start = text.indexOf(from), end = text.indexOf(to, start)
  assert(start >= 0 && end > start, 'no part from ' + from + ' to ' + to)
  assert.equal(text.indexOf(from, start + 1), -1, 'one place for ' + from)
  return text.slice(0, start) + text.slice(end)
}
const dir = mkdtempSync(join(tmpdir(), 'basec-'))
function checked(path, hash) {
  const data = readFileSync(path)
  assert.equal(createHash('sha256').update(data).digest('hex'), hash, String(path))
  return data.toString('latin1')
}
try {
  const { symbols } = await import(resolve(tas, 'tools/dbg-sym.mjs'))

  // BASEC.RTL: the modules of the standalone library, which the receipt holds
  // by hash, less the one that nothing selects, then those of files, ON CHANGE
  // and KEY.
  assert.equal(createHash('sha256').update(pack(standard).records).digest('hex'),
    receipt.librarySha256, 'the runtime library does not match the compiler sources')
  const put = (name, text) => writeFileSync(join(dir, name), text, 'latin1')
  const tools = {
    put,
    bind,
    rtl: Object.fromEntries([...checked(compilerSource('generated/rtl.inc'), receipt.includeSourceHashes['generated/rtl.inc'])
      .matchAll(/^(?:; )?(\w+) EQU \$([A-F0-9]+)/gm)].map(([, k, v]) => [k, parseInt(v, 16)])),
    async build(text) {
      put('module.asm', text)
      const result = await assemble({ dir, root: 'module.asm', out: 'MOD.BIN', com })
      assert.equal(result.code, 0, result.console.replace(/.\x08/g, '').slice(-400))
      return { data: Buffer.from(result.bytes), s: Object.fromEntries(symbols(result.dbg)) }
    },
  }
  const files = await channels({ ...tools, standard: Object.fromEntries(standard.map(([id, , ...parts]) => [id, parts])) })
  const watch = await watchModules({ ...tools, context: files.context })
  const library = pack([
    ...standard.filter(([id]) => id !== 'WD').map(([id, what, ...parts]) =>
      [id, what, ...(files.changed[id] ?? parts), ...(files.lists[id] ? [files.lists[id]] : [])]),
    ...files.modules, ...watch.modules,
  ])
  for (const [name, hash] of Object.entries(receipt.includeSourceHashes)) {
    let text = shortCalls(checked(compilerSource(name), hash))
    if (name === 'generated/rtl.inc') {
      // The directory of this library, and the entries of its new modules.
      const id = text.match(/^RL_ID .*$/m)[0], equates = Object.entries({ ...files.entries, ...watch.addresses })
      text = patch(text, id, 'RL_ID     EQU   ' + hex(library.identity))
      text = text.slice(0, text.indexOf('RL_CON:')) + directory(library.dir) +
        equates.map(([label, value]) => label + ' EQU ' + hex(value) + '\n').join('')
    }
    if (zero[name]) text = takeZeros(text, zero[name])
    if (name === 'work.asm') {
      text = patch(text, 'STKBASE   EQU   RGPOOL+32', workspace('RGPOOL+32'))
      text = patch(text, 'MODWORD   EQU   NOUTRND+2\nNOUTWRD   EQU   MODWORD+1\n', '')
      text = patch(text, 'NOUTWRD+2', 'NOUTRND+2')
      text = patch(text, 'ERRQT     EQU   ERRLEN+1\nLASTCR    EQU   ERRQT+1\n', 'LASTCR    EQU   ERRLEN+1\n')
    }
    if (name === 'numbody.asm') text = cut(text, '; Division by zero. Nothing assembled', '; A literal too large for f32.')
    if (name === 'data.asm') {
      // No TED.ERR, and no statement that needs integer values as a module.
      text = cut(text, 'ErpTail:  DB', '; ModTab lists the optional')
      text = cut(text, '  DW MODWORD     ; integer', "  DW 0           ; the table's end")
      text = patch(text, '  DW NOUTWRD,CB_WRD\n', classRows)
      // The reply to the editor is a command line. BcName, the first of the
      // workspace, follows it.
      text = patch(text, '; Ensure the executable fits below', 'BcDrive:  DB    "A:"\nBcBase:   DB    "BASE"\n\n; Ensure the executable fits below')
      text = text.replace('Usage: BAZC ', 'Usage: BASEC ')
      text = patch(text, 'SliceMsg: DB    "Not implemented",13,10,"$"\n', 'LineMsg:  DB    "Bad line number",13,10,"$"\n')
      text = patch(text, 'CsynMsg:  DB    "?SYNTAX"\n', 'SliceMsg: DB    "?NOT IMPLEMENTED"\nSLICELEN  EQU   $-SliceMsg+ERRINLEN\nCsynMsg:  DB    "?SYNTAX"\n')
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
      // NOT and USR may start an item of PRINT with nothing before them.
      text = patch(text, '  DB 5,$A5,$CD,$D3,$D4,$D9\n', '  DB 7,$A5,$CD,$D3,$D4,$D9,$A8,$B7\n')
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
    // Text left over, or a statement that cannot start as written, is SYNTAX as
    // in the interpreter. "Not implemented" is for the commands in stEnd, and
    // for USR, which xpStat reports.
    if (['strcomp.asm', 'pipe.asm', 'binding.asm', 'scan.asm'].includes(name)) {
      if (name === 'scan.asm') {
        text = patch(text, '  jp c,slice     ; none, or too big\n', '  jp c,badLine\n')
        text = cut(text, '  cp $AA         ; below +?\n', 'stEnds:\n')
        text = patch(text, 'stEnds:\n', `  cp ':'         ; an empty statement
  jp z,statemen
  cp $90         ; STOP ends as END
  jr z,stEnds
  cp $80         ; END
  jr z,stEnds
  jp c,synErr
  cp $A3         ; RUN, LIST and others
  jp c,notImpl
  jp synErr

stEnds:
`)
      }
      text = text.replace(/(jp n?z,)slice\b/g, '$1synErr')
      assert(!text.includes(',slice'))
    }
    if (name === 'range.asm') {
      text = patch(text, "  jr c,.flit     ; else its f32 bytes\n", "  jp c,.flit     ; else its f32 bytes\n")
      text = patch(text, '.nop:\n  pop de         ; drop the source\n', '.nop:\n  pop hl\n  ld a,(hl)\n  cp $B7         ; USR\n  jp nz,xpCbsyn\n')
    }
    if (name === 'arrays.asm') {
      // DIM takes arrays only.
      text = cut(text, '  ld b,a         ; kept for vCell\n', "  ld a,(hl)\n  cp '('         ; an array?")
      text = patch(text, '  jr z,dimArr\n', '  jp nz,synErr\n')
      text = cut(text, '  ld a,b         ; the kind\n  call vCell     ; a plain scalar\n', "; Another array's subscripts reset the")
    }
    if (name === 'forloop.asm') {
      text = patch(text, '  ld b,a         ; kept for vCell\n', '  cp 2           ; a string variable\n  jp z,synErr\n  ld b,a\n')
      text = patch(text, '  cp 2           ; a string variable\n  jp z,typErr\n', '  cp 2           ; a string variable\n  jp z,synErr\n')
      text = patch(text, 'jp nz,slice', 'jp nz,notImpl')
    }
    if (name === 'transfer.asm') {
      // Nothing may follow GOSUB's line in its statement.
      text = patch(text, '  call tailCol   ; RETURN resumes here\n', '  call onDest    ; past the line again\n  call spendSt   ; RETURN resumes here\n  jp nz,synErr\n')
      text = text.slice(0, text.indexOf('; Move HL to the end of the statement\n'))
    }
    if (name === 'level2.asm') {
      text = cut(text, 'waitLoop:\n', '; Compile SWAP a,b')
      text = patch(text, '; Compile SWAP a,b', 'waitLoop:\n  jp bkWaits\n\n; Compile SWAP a,b')
    }
    if (name === 'iflow.asm') {
      text = patch(text, '  jr nc,onDFound\n', '  call nc,bkLoop\n  jr nc,onDFound\n')
      text = cut(text, 'tryIf:\n', '; pIf continues here with the false')
      text = patch(text, '  jp z,tryOnErr\n', '  jp z,tryOnErr\n  cp $E1         ; CHANGE\n  jp z,waOnChg\n')
    }
    if (name === 'data.asm') {
      text = patch(text, "  DW 0           ; the table's end\n", modRows + "  DW 0           ; the table's end\n")
    }
    if (name === 'scan.asm') {
      text = text.replace(
        'StTab:\n',
        'StTab:\n  DB $9F\n  DW fcOpen\n  DB $A0\n  DW fcClose\n  DB $98\n  DW fcPrint\n  DB $84\n  DW fcInput\n  DB $E2\n  DW waYld\n  DB $E0\n  DW synErr\n  DB $E1\n  DW synErr\n',
      ).replace('  DW tryGet', '  DW fcGet').replace('  DW tryIf', '  DW pIf').replace(
        'nextStmt:\n',
        'nextStmt:\n  call fcEnd\n',
      )
    }
    if (name === 'libio.asm') {
      text = text.replace('BAZC    RTL', 'BASEC   RTL').replaceAll('BAZC.RTL', 'BASEC.RTL')
      // A program that opens files has changes to some modules.
      text = patch(text, 'libDone:\n', 'libDone:\n  ld a,(MODCH)\n  or a\n  call nz,fcPatch\n')
    }
    if (name === 'emit.asm') {
      text = patch(text, '  call nc,rtCopy\n  ld a,(MODCTRL)\n', '  call nc,rtCopy\n  call fcMods\n  ld a,(MODCTRL)\n')
      // A line starts LD HL,line and RST 1, which looks for Ctrl-C.
      text = patch(text, '  ld a,$22       ; LD (context),HL\n  ld de,RT_CTX\n  call emitRt\n', '  ld a,$CF       ; RST 1\n  rst $08\n')
      text = patch(text, '  call rtCopy    ; console relocated\n', '  push hl\n  push bc\n  call bkHook\n  pop bc\n  pop hl\n  call rtCopy\n')
    }
    if (name === 'errors.asm') {
      text = patch(text, 'slice:\n  ld de,SliceMsg\n', 'badLine:\n  ld de,LineMsg\n')
      text = patch(text, 'underR:\n', 'slice:\nnotImpl:\n  ld hl,SliceMsg\n  ld b,SLICELEN\n  jr cError\n\nunderR:\n')
      text = text.slice(0, text.indexOf('errPre:')) +
        '%include "BRIDGE.ASM"\n'
      text = cut(text, "  ld hl,MemMsg   ; TED.ERR's record,", '  ld de,$FF00    ; failure return code\n  jp finishX')
      text = patch(text, "cError:\n  call errPre    ; TED.ERR's place\n", 'cError:\n')
      text = patch(text, '  ld a,(ERRQT)\n  or a           ; only kept?\n  ld c,2         ; console output\n  call z,5\n',
        '  ld c,2         ; console output\n  call 5\n')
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
  for (const name of ['filecomp.asm', 'watchgen.asm', 'fnbody.asm']) {
    writeFileSync(join(dir, name), readFileSync('src/compiler/' + name))
  }
  const root = 'bazc.asm'
  const entry = shortCalls(checked(compilerSource(root), receipt.sourceSha256))
    .replace('NUMWORK   EQU   BSSBASE\n', 'BcName    EQU   BSSBASE\nNUMWORK   EQU   BcName+26\n')
    .replace('  call cmdLine', '  call bcStart')
    .replace('  call lClose', '  call bcVerify\n  call lClose')
    .replace(
      '%include "DATA.ASM"',
      '%include "FILECOMP.ASM"\n%include "WATCHGEN.ASM"\n%include "FNBODY.ASM"\n%include "DATA.ASM"',
    )
  let names
  const build = async () => {
    writeFileSync(join(dir, root), patch(entry, '$5F00', '$' + bss.toString(16)), 'latin1')
    const result = await assemble({ dir, root, out: 'BASEC.COM', com })
    assert.equal(
      result.code,
      0,
      result.console.replace(/.\x08/g, '').slice(-400),
    )
    names = Object.fromEntries(symbols(result.dbg))
    const { BSSBASE, STKBASE, COMEND } = names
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
  assert.equal(image.length + 256, bss)
  assert.deepEqual(await build(), { image, ...map })
  const file = Buffer.alloc(Math.ceil(image.length / 128) * 128)
  file.set(image)
  mkdirSync('build', { recursive: true })
  writeFileSync('build/BASEC.COM', file)
  writeFileSync('build/BASEC.RTL', library.records)
  writeFileSync('build/basec.json', JSON.stringify(names))
  console.log({ image: image.length, file: file.length, library: library.logicalBytes, libraryFile: library.records.length })
  console.log(library.dir.map(d => d.id + ' ' + d.bytes + '+' + (d.total - d.bytes)).join(', '))
} finally {
  rmSync(dir, { recursive: true, force: true })
}
