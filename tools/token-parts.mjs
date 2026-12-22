// The parts of BASE.COM, where they go and what may name what.
export const parts=[
  {name:'core',folder:'core',root:'part.asm',sees:[],com:true},
  {name:'run',folder:'run',root:'part.asm',sees:['core']},
  {name:'edit',folder:'edit',root:'part.asm',sees:['core']},
  {name:'boot',folder:'edit',root:'boot.asm',sees:['core','edit']}
]
// The jumps after the four-byte stamp of the interpreter and of the editor,
// in order. The core reaches a part only through them. The last is the
// editor's alone.
export const jumps=['ioCall','getRead','getLong','getBreak','partGo','noRun']
// The interpreter's work area and stack, as in runwork.inc and runvars.asm:
// a record, the variables, the value stack, the maths scratch, the control
// block, more scratch and the stack.
const VARS=133,RUNWORK=128+VARS+160+73+36+52+768
const records=n=>Math.ceil(n/128)

// The file. A part starts on a card sector, of four records, which spares the
// loader time. The editor part goes on from the first extent of 128 records
// into the second, and sequential reads follow it. In an extent of its own it
// would take the file to a seventh block of 4 KB.
export function file(size){
  const sector=n=>Math.ceil(n/512)*512
  const run=sector(size.core),edit=sector(run+size.run)
  if(edit>=16384)throw Error('the interpreter part passes the first extent')
  return {core:0,run,edit,boot:edit+size.edit}
}
// The labels that both the editor and the interpreter have: those of the file
// code in src/token/files, which is assembled in each, and its error exit.
export const twice=['ioError']
// Memory. The editor part and the interpreter part share one address. The
// cold start runs in the editor's work area. While there is room, the part
// that is not in use waits above the interpreter's stack, from KeepAt, and the
// clipboard starts at KeepTop.
export function place(size){
  const at=file(size),RunOrg=256+size.core,EditOrg=RunOrg
  const RunWork=RunOrg+size.run,RunFoot=RunWork+RUNWORK,KeepAt=RunFoot
  if(size.run<size.edit)throw Error('the editor part is longer than the interpreter part')
  return {RunOrg,EditOrg,RunWork,RunVars:RunWork+128,VarsLen:VARS,RunIdle:RunWork+128+VARS,EditWork:EditOrg+size.edit,RunFoot,KeepAt,KeepTop:KeepAt+size.run,
    ...Object.fromEntries(jumps.map((n,i)=>[n,RunOrg+4+3*i])),
    RunRec:at.run/128,RunCnt:records(size.run),EditRec:at.edit/128,
    EditCnt:records(size.edit),EditMem:256+at.edit,EditLen:size.edit+(size.boot??0),
    RunMem:256+at.run,RunLen:size.run,
    SwapLen:size.edit,RestLen:size.run-size.edit}
}
// The only names one part takes from another without the core.
// The editor sets the variables of a run. They lie past the end of either part.
export const crossings=`
edit BRCOUNT
edit VARBASE
edit STRBASE
edit VAREND
edit CELLLEN
edit STRLEN
edit VSTK
edit RT_CTX
`.trim().split('\n')
