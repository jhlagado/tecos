// Build the file runtime of a compiled program: two modules of BASEC.RTL and,
// for each standard module that calls them, a list of words to change. The
// standard modules themselves are not copied.
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
import { encodeFixups } from './numeric-binding-format.mjs'

const read = (name) => readFileSync(name, 'latin1')
// The bytes that SRCLINE and SRCSTMT take in the console.
const SOURCE = 31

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

// STANDARD maps the names of the library's modules to their bytes and fixups.
// Return the new modules, the standard modules that change for Ctrl-C, the
// lists by module name and the addresses the compiler calls.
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
  put('breakrt.asm', read('src/compiler/breakrt.asm'))
  const plain = read('src/runtime/console.asm').split('APPSTART:')[0]
  // The inline source records are not used. Their place holds the store of the
  // line, for a program without the transfer module, and what Ctrl-C needs.
  const first = plain.indexOf('SRCLINE:\n'), last = plain.indexOf('; Send byte E, FFh, through function 2.')
  assert(first > 0 && last > first)
  const console = plain.slice(0, first) + `SRCLINE:
  ld (CONTEXT),hl
  ret
BkCount:  DB    16
BkCon:    DB    $FF
BkHeld:   DB    0
BkKeys:   DS    8
BkText:   DB    "Break in "
BKTEXTN   EQU   $-BkText
SRCSTMT:
  DS SRCLINE+${SOURCE}-$
` + plain.slice(last)
  const transfer = read('src/runtime/goto.asm').split('GOEND:')[0]
  const core = (delta, console) =>
    build(
      console.replace('ORG $0100', 'ORG ' + (256 + delta)) +
        '\nAPPSTART:\nGOBASE EQU $\nRT_COL EQU COLUMN\nRT_CTX EQU CONTEXT\nRT_PRINT EQU PRBYTES\nRT_FAIL EQU FAIL\n' +
        transfer +
        '\nrgCheck EQU RGERROR+4\nBREAKS:\n' + (console === plain ? 'BKKEY EQU 0\n' : '%include "BREAKRT.ASM"\n') + 'CHFILES:\n%include "CHANNELS.ASM"\nCHINPUTS:\n%include "CHINPUT.ASM"\n',
    )
  const { data, s } = await core(0, console), moved = await core(257, console)
  const was = await core(0, plain)
  assert.equal(was.s.BDOS2 - was.s.SRCLINE, SOURCE)
  assert.deepEqual(was.data.subarray(3, s.RGERROR - 256), standard.CON[0])
  assert.deepEqual(data.subarray(s.RGERROR - 256, s.BREAKS - 256), standard.GO[0])
  for (const name of ['CONTEXT', 'BSAFE', 'RSTVEC', 'RGERROR']) assert.equal(s[name], was.s[name], name)
  const part = (from, to) => {
    const bytes = data.subarray(from - 256, to && to - 256)
    return [bytes, bind(bytes, [moved.data.subarray(from - 256, to && to - 256)])]
  }
  const modules = [
    ['BK', 'Ctrl-C', ...part(s.BREAKS, s.CHFILES)],
    ['CH', 'files and the serial channel', ...part(s.CHFILES, s.CHINPUTS)],
    ['CI', 'INPUT and GET with files', ...part(s.CHINPUTS)],
  ]

  // Both variants of the INPUT module, with a label at each place to change.
  const mark = (text, from, to) => {
    assert.equal(text.split(from).length, 2, from)
    return text.replace(from, to)
  }
  const marked = [
    ['INREAD:\n', 'INREAD:\nAT_MARK:\n'],
    ['  ld b,1         ; LF\n', '  ld b,1\nAT_LF:\n'],
    ['  ld b,INREDON\n', '  ld b,INREDON\nAT_REDO:\n'],
    ['  ld b,INXTRAN\n', '  ld b,INXTRAN\nAT_EXTRA:\n'],
    ['  call 5\n', 'AT_GET:\n  call 5\n'],
    ['  ld b,1         ; one byte\n  jr nz,INGSTR\n', 'AT_LEN:\n  ld b,1\n  jr nz,INGSTR\n'],
  ].reduce((text, [from, to]) => mark(text, from, to), read('src/runtime/input.asm'))

  // A standard module at ORG, with the imports of each of its classes, first as
  // the library has it and then with EDITS for Ctrl-C.
  const con = { RT_PRINT: s.PRBYTES, RT_CTX: s.CONTEXT, RT_BDS: s.BSAFE, BCALL: s.BCALL, BkKey: s.BKKEY, BkPoll: s.BKPOLL, BkCount: s.BKCOUNT }
  const go = { GORAIS: s.RGERROR }
  const changed = {}, labels = {}
  async function edit(name, org, classes, source, edits) {
    const make = async (text) => {
      const images = []
      for (let i = -1; i <= classes.length; i++) {
        const x = await build(['  ORG ' + (org + (i === 0 ? 257 : 0)),
          ...classes.flatMap((c, j) => Object.entries(c).map(([n, v]) => n + ' EQU ' + (v + (i === j + 1 ? 257 : 0)))),
          text].join('\n'))
        if (i < 0) labels[name] = x.s
        images.push(x.data)
      }
      const bytes = images.shift()
      return [bytes, bind(bytes, images)]
    }
    assert.deepEqual(await make(source), standard[name], 'the library has another ' + name)
    changed[name] = await make(edits.reduce((text, [from, to]) => mark(text, from, to), source))
  }
  const count = '  ld (RT_CTX),de\n', poll = '  ld a,(BkCount)\n  dec a\n  ld (BkCount),a\n  call z,BkPoll\n'
  await edit('FR', rtl.CB_FOR, [con, go, { CT_NEXT: rtl.CT_NEXT }, { F32BIN: rtl.CB_BIN }, { F32CMP: rtl.CB_CMP },
    { F32I16: rtl.CB_I16 + rtl.I6_TOI, I16F32: rtl.CB_I16 + rtl.I6_TOF }], read('src/runtime/fornext.asm'), [
    [count + '  dec hl         ; +6\n', count + poll + '  dec hl\n'],
    [count + '  dec hl\n  dec hl         ; the body, +6\n', count + poll + '  dec hl\n  dec hl\n'],
  ])
  await edit('SR', rtl.CB_STR, [con, go], read('src/runtime/strings.asm'), [['  call 5         ; A = the key or 0', '  call BkKey']])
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
  const text = { ST_MAKE: rtl.CB_STR + rtl.SR_MAKE, ST_BYTE: rtl.CB_STR + rtl.SR_BYT }
  for (const [name, nums] of [['IN', 1], ['IS', 0]]) {
    await edit(name, rtl.CB_IN, [con, go, text, ...(nums ? [{ F32DEC: rtl.CB_DEC + rtl.DV_DEC }] : [])],
      'INNUMS EQU ' + nums + '\n' + (nums ? '' : 'F32DEC EQU 0\n') + marked, [
      ['  call 5\n', '  call BkKey\n'],
      // The line comes from the keys, as in the interpreter, and not from
      // BDOS function 10.
      ['  ld a,80        ; the longest line\n  ld (INBUF),a\n  ld de,INBUF\n  ld c,10        ; read a console line\n  call RT_BDS    ; ^C, with RST 1-5 back\n', '  call lnRead\n'],
      // A line that is too long comes here from inside INASK, so the stack goes
      // back first, or each such line in a row would keep some of it.
      ["  call INASK     ; ask again\n  ld sp,(INSP)   ; the caller's stack\n", '  ld sp,(INSP)\n  call INASK\n'],
      ['INQ:      DB ', read('src/compiler/lineread.asm') + '\nINQ:      DB '],
    ])
    const at = labels[name]
    const word = (label, hook, more) => ({ at: at[label] + 1 - rtl.CB_IN, value: s[hook], ...more })
    lists[name] = changes([
      word('AT_MARK', 'CHMARK'),
      word('AT_LINE', 'CHLINE'),
      word('AT_LF', 'CHMARK'),
      word('AT_REDO', 'CHREDO'),
      word('AT_EXTRA', 'CHEXTRA'),
      word('AT_GET', 'CHGET'),
      // LD B,1, JR NZ and LD B,0: now CALL chLen, LD A,6 and NOP.
      { at: at.AT_LEN - rtl.CB_IN, value: 0xcd },
      { at: at.AT_LEN + 2 - rtl.CB_IN, value: 0x3e00 },
      word('AT_LEN', 'CHLEN', { moved: true }),
    ])
  }
  const entries = Object.fromEntries(
    ['bkLine', 'bkWait', 'chOpen', 'chFile', 'chMode', 'chTty', 'chClose', 'chInput', 'chWrite', 'ioReset']
      .map((n) => [n[0] === 'b' ? 'B' + n.slice(1) : 'F' + n, s[n.toUpperCase()]]),
  )
  // The word of RST 1's JP, from the console's first byte in the library.
  entries.RstWord = s.RSTVEC + 1 - 0x103
  changed.CON = part(0x103, s.RGERROR)
  return { modules, changed, lists, entries, context: s.CONTEXT }
}
