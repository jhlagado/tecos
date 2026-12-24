// Build the runtime modules of ON CHANGE, YIELD and KEY that BASEC.COM holds.
// Both take their logic from the interpreter's source in src/token/run.
import { readFileSync } from 'node:fs'

const read = (name) => readFileSync(name, 'latin1')
const RTL = Object.fromEntries(
  [...read('src/generated/rtl.inc').matchAll(/^(\w+) EQU \$([A-F0-9]+)/gm)]
    .map(([, k, v]) => [k, parseInt(v, 16)]),
)
// The addresses that the modules are assembled at, the bases of their
// relocation classes.
export const WATCH = 0x4000, KEY = 0x4400
const { CB_ARR, CB_QTY, AR_DIM, CT_PSR } = RTL

export async function watchModules({ put, build, bind, table, context }) {
  for (const name of ['watchrec', 'watchadd', 'watchcmp', 'keytext', 'keybit']) {
    put(name + '.asm', read('src/token/run/' + name + '.asm'))
  }
  async function add(name, org, groups, entries) {
    const images = []
    let s
    // The module, then one variant for itself and each group it calls.
    for (let i = -1; i <= groups.length; i++) {
      const x = await build(
        [
          '  ORG ' + (org + (i === 0 ? 257 : 0)),
          ...groups.map(([n, v], j) => n + ' EQU ' + (v + (i === j + 1 ? 257 : 0))),
          read('src/compiler/' + name + 'rt.asm'),
        ].join('\n'),
      )
      s ??= x.s
      images.push(x.data)
    }
    const bytes = images.shift(), fixes = bind(bytes, images)
    console.log(name + ' module', bytes.length, fixes.length)
    const at = name === 'watch' ? 'Wat' : 'Key'
    return Object.entries(entries).map(([k, v]) => k + ' EQU ' + (s[v] - org) + '\n').join('') +
      `Fb${at}:\n${table(bytes)}\nFx${at}:\n${table(fixes)}\nFi${at}:\n  DW Fb${at}-32768,Fx${at},${bytes.length}\n`
  }
  put('watch.inc',
    await add('watch', WATCH,
      [['RT_CTX', context], ['CT_PSR', CT_PSR], ['AR_DIM', CB_ARR + AR_DIM]],
      { WaOpen: 'WAOPEN', WaAdd: 'WAADD', WaYield: 'WAYIELD' }) +
    await add('key', KEY, [['QHOOK', CB_QTY]], { WaKeyT: 'KYTEXT', WaKeyN: 'KYNUM' }))
}

// Rows for ModTab and MclTab: each module, its classes in the order of the
// variants above, and the two classes that are the modules themselves.
export const modRows = `  DW MODWAT      ; ON CHANGE and YIELD
  DB 1
  DW NOUTWAT,FiWat

; Itself, console, control and arrays.

  DB 4,27,12,14,16
  DW MODWAT      ; KEY
  DB 2
  DW NOUTKEY,FiKey
  DB 2,28,1      ; itself, quantity
`
export const classRows = `  DW NOUTWAT,${WATCH}\n  DW NOUTKEY,${KEY}\n`
