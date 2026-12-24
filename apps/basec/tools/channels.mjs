// Build the file runtime of a compiled program: two modules of BASEC.RTL and,
// for each standard module that calls them, a list of words to change. The
// standard modules themselves are not copied.
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
import { encodeFixups } from './numeric-binding-format.mjs'

const read = (name) => readFileSync(name, 'latin1')

// Moving an origin by 0101h changes both bytes of every absolute
// reference. Each word must belong to exactly one relocation class.
export function bind(data, variants) {
  const fixes = []
  for (const [kind, bytes] of variants.entries()) {
    assert.equal(bytes.length, data.length)
    for (let i = 0; i < data.length; i++) {
      if (data[i] === bytes[i]) continue
      assert.equal(bytes.readUInt16LE(i), data.readUInt16LE(i) + 257)
      fixes.push({ offset: i++, kind })
    }
  }
  return encodeFixups(
    fixes.sort((a, b) => a.offset - b.offset),
    data.length,
    variants.length,
  )
}

// A list of changes to a module, for fcPatch in FILECOMP.ASM, which reads it
// from the end: the count, then the offset and value of each, first to last.
// Bit 15 of an offset asks for the console's delta to be added. A word that has
// a fixup gets that delta when the module is copied.
function changes(list) {
  const bytes = list.toReversed().flatMap(({ at, value, moved }) => {
    const to = at + (moved ? 0x8000 : 0)
    return [value & 255, value >> 8, to & 255, to >> 8]
  })
  return Buffer.from([...bytes, list.length])
}

// STANDARD maps the names of the library's modules to their bytes. Return the
// new modules, the lists by module name and the addresses the compiler calls.
export async function channels({ put, build, bind, standard, rtl }) {
  for (
    const name of [
      'chars',
      'upper',
      'filename',
      'records',
      'abort',
      'routing',
      'resetio',
    ]
  ) {
    put(name + '.asm', read('src/base/' + name + '.asm'))
  }
  // The line's place is on the stack, and its count is stored by way of it.
  put('readline.asm', [
    ['  ld hl,INBUF+2\n  ld b,0\n', ''],
    ['  ld a,b\n  ld (INBUF+1),a\n  jp inBuffer\n', '  pop hl\n  ld (hl),b\n  ret\n'],
  ].reduce((text, [from, to]) => {
    assert.equal(text.split(from).length, 2, from)
    return text.replace(from, to)
  }, read('src/base/readline.asm')))
  put('channels.asm', read('src/compiler/channels.asm'))
  put('chinput.asm', read('src/compiler/chinput.asm'))
  const console = read('src/runtime/console.asm').split('APPSTART:')[0]
  const transfer = read('src/runtime/goto.asm').split('GOEND:')[0]
  const core = (delta) =>
    build(
      console.replace('ORG $0100', 'ORG ' + (256 + delta)) +
        '\nAPPSTART:\nGOBASE EQU $\nRT_COL EQU COLUMN\nRT_CTX EQU CONTEXT\nRT_PRINT EQU PRBYTES\nRT_FAIL EQU FAIL\n' +
        transfer +
        '\nrgCheck EQU RGERROR+4\nCHFILES:\n%include "CHANNELS.ASM"\nCHINPUTS:\n%include "CHINPUT.ASM"\n',
    )
  const { data, s } = await core(0), moved = await core(257)
  assert.deepEqual(data.subarray(3, s.RGERROR - 256), standard.CON)
  assert.deepEqual(data.subarray(s.RGERROR - 256, s.CHFILES - 256), standard.GO)
  const part = (from, to) => {
    const bytes = data.subarray(from - 256, to && to - 256)
    return [bytes, bind(bytes, [moved.data.subarray(from - 256, to && to - 256)])]
  }
  const modules = [
    ['CH', 'files and the serial channel', ...part(s.CHFILES, s.CHINPUTS)],
    ['CI', 'INPUT and GET with files', ...part(s.CHINPUTS)],
  ]

  // Both variants of the INPUT module, with a label at each place to change.
  const mark = (text, from, to) => {
    assert.equal(text.split(from).length, 2, from)
    return text.replace(from, to)
  }
  const input = [
    ['INREAD:\n', 'INREAD:\nAT_MARK:\n'],
    ['  call RT_BDS ', 'AT_LINE:\n  call RT_BDS '],
    ['  ld b,1         ; LF\n', '  ld b,1\nAT_LF:\n'],
    ['  ld b,INREDON\n', '  ld b,INREDON\nAT_REDO:\n'],
    ['  ld b,INXTRAN\n', '  ld b,INXTRAN\nAT_EXTRA:\n'],
    ['  call 5\n', 'AT_GET:\n  call 5\n'],
    ['  ld b,1         ; one byte\n  jr nz,INGSTR\n', 'AT_LEN:\n  ld b,1\n  jr nz,INGSTR\n'],
  ].reduce((text, [from, to]) => mark(text, from, to), read('src/runtime/input.asm'))
  const words = {
    RT_PRINT: s.PRBYTES,
    RT_CTX: s.CONTEXT,
    GORAIS: s.RGERROR,
    RT_BDS: s.BSAFE,
    ST_MAKE: rtl.CB_STR + rtl.SR_MAKE,
    ST_BYTE: rtl.CB_STR + rtl.SR_BYT,
    F32DEC: rtl.CB_DEC + rtl.DV_DEC,
  }
  const lists = {
    // PRBYTES starts LD A,B, OR A and RET Z: now JP chPrint. The words of the
    // two CALLs of RSTSWAP have fixups.
    CON: changes([
      { at: s.PRBYTES - 0x103, value: 0xc3 },
      { at: s.PRBYTES - 0x102, value: s.CHPRINT, moved: true },
      { at: s.REXIT - 0x102, value: s.CHEXIT },
      { at: s.FAIL - 0x102, value: s.CHFAIL },
    ]),
    // RGERROR starts PUSH HL and LD HL,(GOTRAP): now NOP and JP chRaise, with
    // the fixup's word where it was.
    GO: changes([{ at: 0, value: 0xc300 }, { at: 2, value: s.CHRAISE }]),
  }
  for (const [name, nums] of [['IN', 1], ['IS', 0]]) {
    const { data: bytes, s: at } = await build(
      ['  ORG ' + rtl.CB_IN, 'INNUMS EQU ' + nums,
        ...Object.entries(words).map(([n, v]) => n + ' EQU ' + v), input].join('\n'),
    )
    assert.deepEqual(bytes, standard[name])
    const word = (label, hook, more) => ({ at: at[label] + 1 - rtl.CB_IN, value: s[hook], ...more })
    lists[name] = changes([
      word('AT_MARK', 'CHMARK'),
      word('AT_LINE', 'CHLINE'),
      word('AT_LF', 'CHMARK'),
      word('AT_REDO', 'CHREDO'),
      word('AT_EXTRA', 'CHEXTRA'),
      word('AT_GET', 'CHGET', { moved: true }),
      // LD B,1, JR NZ and LD B,0: now CALL chLen, LD A,6 and NOP.
      { at: at.AT_LEN - rtl.CB_IN, value: 0xcd },
      { at: at.AT_LEN + 2 - rtl.CB_IN, value: 0x3e00 },
      word('AT_LEN', 'CHLEN', { moved: true }),
    ])
  }
  const entries = Object.fromEntries(
    ['chOpen', 'chFile', 'chMode', 'chTty', 'chClose', 'chInput', 'chWrite', 'ioReset']
      .map((n) => ['F' + n, s[n.toUpperCase()]]),
  )
  return { modules, lists, entries, context: s.CONTEXT }
}
