// Build the runtime modules of ON CHANGE, YIELD and KEY for BASEC.RTL.
// Both take their logic from the interpreter's source in src/token/run.
import { readFileSync } from 'node:fs'

const read = (name) => readFileSync(name, 'latin1')
// The addresses that the modules are assembled at, the bases of their
// relocation classes.
export const WATCH = 0x4000, KEY = 0x4400

// RTL has the constants of the library's directory. CONTEXT is the console's.
export async function watchModules({ put, build, bind, rtl, context }) {
  for (const name of ['watchrec', 'watchadd', 'watchcmp', 'keytext', 'keybit']) {
    put(name + '.asm', read('src/token/run/' + name + '.asm'))
  }
  const modules = [], addresses = {}
  async function add(id, what, name, org, groups, entries) {
    const images = []
    // The module, then one variant for itself and each group it calls.
    for (let i = -1; i <= groups.length; i++) {
      const x = await build(
        [
          '  ORG ' + (org + (i === 0 ? 257 : 0)),
          ...groups.map(([n, v], j) => n + ' EQU ' + (v + (i === j + 1 ? 257 : 0))),
          read('src/compiler/' + name + 'rt.asm'),
        ].join('\n'),
      )
      if (i < 0) for (const [k, v] of Object.entries(entries)) addresses[k] = x.s[v] - org
      images.push(x.data)
    }
    const bytes = images.shift()
    modules.push([id, what, bytes, bind(bytes, images)])
  }
  await add('WA', 'ON CHANGE and YIELD', 'watch', WATCH,
    [['RT_CTX', context], ['CT_PSR', rtl.CT_PSR], ['AR_DIM', rtl.CB_ARR + rtl.AR_DIM]],
    { WaOpen: 'WAOPEN', WaAdd: 'WAADD', WaYield: 'WAYIELD' })
  await add('KY', 'KEY', 'key', KEY, [['QHOOK', rtl.CB_QTY]], { WaKeyT: 'KYTEXT', WaKeyN: 'KYNUM' })
  return { modules, addresses }
}

// Rows for ModTab and MclTab: each module, its classes in the order of the
// variants above, and the two classes that are the modules themselves.
export const modRows = `  DW MODWAT      ; ON CHANGE and YIELD
  DB 1
  DW NOUTWAT,RL_WA

; Itself, console, control and arrays.

  DB 4,26,12,14,16
  DW MODWAT      ; KEY
  DB 2
  DW NOUTKEY,RL_KY
  DB 2,27,1      ; itself, quantity
`
export const classRows = `  DW NOUTWAT,${WATCH}\n  DW NOUTKEY,${KEY}\n`
