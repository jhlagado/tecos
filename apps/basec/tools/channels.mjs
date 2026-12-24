// Build channel-aware variants of the existing runtime entry points.
// The standalone compiler and library remain byte-for-byte unchanged.
import { readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import assert from 'node:assert/strict'
import { encodeFixups } from './numeric-binding-format.mjs'
import { watchModules } from './watch.mjs'

const read = (name) => readFileSync(name, 'latin1')
const put = (dir, name, text) => writeFileSync(join(dir, name), text, 'latin1')
const table = (bytes) =>
  Array.from(
    { length: Math.ceil(bytes.length / 12) },
    (_, n) => '  DB ' + [...bytes.subarray(n * 12, n * 12 + 12)].join(','),
  ).join('\n')

// Moving an origin by 0101h changes both bytes of every absolute
// reference. Each word must belong to exactly one relocation class.
function bind(data, variants) {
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

export async function channels(dir, assemble, com, symbols) {
  for (
    const name of [
      'chars',
      'upper',
      'filename',
      'records',
      'abort',
      'routing',
      'resetio',
      'readline',
    ]
  ) {
    put(dir, name + '.asm', read('src/base/' + name + '.asm'))
  }
  put(dir, 'channels.asm', read('src/compiler/channels.asm'))
  put(dir, 'filecomp.asm', read('src/compiler/filecomp.asm'))
  async function build(text) {
    put(dir, 'module.asm', text)
    const result = await assemble({
      dir,
      root: 'module.asm',
      out: 'MOD.BIN',
      com,
    })
    assert.equal(
      result.code,
      0,
      result.console.replace(/.\x08/g, '').slice(-400),
    )
    return {
      data: Buffer.from(result.bytes),
      s: Object.fromEntries(symbols(result.dbg)),
    }
  }
  const consoleSource = read('src/runtime/console.asm').split('APPSTART:')[0]
    .replace(/PRBYTES:[^]*?PRLOOP:/, 'PRBYTES:\n  jp chPrint\nPRLOOP:')
    .replace('REXIT:\n  call RSTSWAP', 'REXIT:\n  call chExit')
    .replace('FAIL:\n  call RSTSWAP', 'FAIL:\n  call chFail')
  const transfer = read('src/runtime/goto.asm').split('GOEND:')[0]
    .replace(
      /RGERROR:[^]*?  ld a,h/,
      'RGERROR:\n  jp chRaise\n  nop\nrgCheck:\n  ld a,h',
    )
  async function core(delta) {
    return build(
      consoleSource.replace('ORG $0100', 'ORG ' + (256 + delta)) +
        '\nAPPSTART:\nRT_COL EQU COLUMN\nRT_CTX EQU CONTEXT\nRT_PRINT EQU PRBYTES\nRT_FAIL EQU FAIL\n' +
        transfer + '\n%include "CHANNELS.ASM"\n',
    )
  }
  const { data, s } = await core(0), moved = await core(257)
  assert.equal(s.RGERROR, 0x2d6)
  assert.equal(s.GOTRAP, 0x425)
  assert.equal(s.CONTEXT, 0x2ba)
  const cut = s.RGERROR - 256
  const modules = []
  function add(label, bytes, variants) {
    const fx = bind(bytes, variants)
    modules.push([label, bytes, fx])
  }
  add('CON', data.subarray(3, cut), [moved.data.subarray(3, cut)])
  add('GO', data.subarray(cut), [moved.data.subarray(cut)])
  const rtl = read('src/generated/rtl.inc')
  const abi = Object.fromEntries(
    [...rtl.matchAll(/^(\w+) EQU \$([A-F0-9]+)/gm)].map((
      [, k, v],
    ) => [k, parseInt(v, 16)]),
  )
  assert.match(rtl, /RL_CON:\n  DW [^\n]+\nRL_GO:/)
  assert.match(rtl, /RL_IN:\n  DW [^\n]+\nRL_IS:/)
  const source = read('src/runtime/input.asm')
    .replace('  ld hl,INXTRA', '  call ioReset\n  ld hl,INXTRA')
    .replace('INREAD:\n', 'INREAD:\n  ld a,(Route)\n  or a\n  jp nz,ioLine\n')
    .replace('  ld hl,INBUF+1', 'inBuffer:\n  ld hl,INBUF+1')
    .replace('INREDO:\n', 'INREDO:\n  ld a,(Route)\n  or a\n  jp nz,ioError\n')
    .replace(
      '  ld e,$FF       ; a key',
      '  ld a,(Route)\n  or a\n  jr z,inLocal\n  call ioByte\n  ld b,a\n  ld a,(Route)\n  cp 2\n  ld a,b\n  jr z,inSave\n  cp 26\n  jp z,ioError\n  jr inSave\ninLocal:\n  ld e,$FF       ; a key',
    )
    .replace('  ld (INKEY),a', 'inSave:\n  ld (INKEY),a')
    .replace(
      '  jr nz,INGSTR',
      '  jr nz,INGSTR\n  ld a,(Route)\n  or a\n  jr nz,INGSTR',
    )
  for (const nums of [1, 0]) {
    const groups = [{}, {
      RT_PRINT: s.PRBYTES,
      RT_CTX: s.CONTEXT,
    }, {
      GORAIS: s.RGERROR,
      RT_BDS: s.CHLINE,
      ioReset: s.IORESET,
      Route: s.ROUTE,
      ioByte: s.IOBYTE,
      ioError: s.IOERROR,
    }, { ST_MAKE: abi.CB_STR + abi.SR_MAKE, ST_BYTE: abi.CB_STR + abi.SR_BYT }]
    if (nums) groups.push({ F32DEC: abi.CB_DEC + abi.DV_DEC })
    const images = []
    for (let i = -1; i < groups.length; i++) {
      const defs = groups.flatMap((g, j) =>
        Object.entries(g).map(([n, v]) =>
          n + ' EQU ' + (v + (i === j ? 257 : 0))
        )
      )
      const x = await build(
        [
          '  ORG ' + (abi.CB_IN + (i === 0 ? 257 : 0)),
          'INNUMS EQU ' + nums,
          ...defs,
          source,
          '%include "READLINE.ASM"',
        ].join('\n'),
      )
      assert.deepEqual(
        ['IN_START', 'IN_ITEM', 'IN_END', 'IN_GET'].map((k) =>
          x.s[k] - x.s.IN_START
        ),
        [0, 3, 6, 9],
      )
      images.push(x.data)
    }
    add(nums ? 'IN' : 'IS', images.shift(), images)
  }
  const entries = [
    'chOpen',
    'chFile',
    'chMode',
    'chTty',
    'chClose',
    'chInput',
    'chWrite',
    'ioReset',
  ]
  let text =
    entries.map((n) => 'F' + n + ' EQU ' + s[n.toUpperCase()]).join('\n') + '\n'
  for (const [name, bytes, fx] of modules) {
    text += 'Fb' + name + ':\n' + table(bytes) + '\nFx' + name + ':\n' +
      table(fx) + '\n'
  }
  // Same two adjacent directory pairs as RL_CON/GO and RL_IN/IS.
  for (const [name, bytes] of modules) {
    text += 'Fi' + name + ':\n  DW Fb' + name + '-32768,Fx' + name + ',' +
      bytes.length + '\n'
  }
  put(dir, 'channel.inc', text)
  await watchModules({
    put: (name, text) => put(dir, name, text),
    build,
    bind,
    table,
    context: s.CONTEXT,
  })
  console.log(
    'channel modules',
    modules.map(([n, b, f]) => [n, b.length, f.length]),
  )
}
