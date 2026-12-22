// The parts of BASE.COM, where they go and what may name what.
export const parts=[
  {name:'core',folder:'core',root:'part.asm',sees:[],com:true},
  {name:'run',folder:'run',root:'part.asm',sees:['core']},
  {name:'maths',folder:'maths',root:'part.asm',sees:['core','run']},
  {name:'edit',folder:'edit',root:'part.asm',sees:['core']},
  {name:'boot',folder:'edit',root:'boot.asm',sees:['core','edit']}
]
// The jumps after the four-byte stamp of the interpreter and of the editor,
// in order. The core reaches a part only through them. The last is the
// editor's alone.
export const jumps=['ioError','ioCall','getRead','getLong','getBreak','partGo','noRun']
// The interpreter's work area and stack, as in runwork.inc.
const RUNWORK=52+768
const records=n=>Math.ceil(n/128)

// The file. A part starts on a card sector, of four records, and lies in
// one extent of 128 records. Both spare the loader time.
export function file(size){
  const sector=n=>Math.ceil(n/512)*512
  const run=sector(size.core),maths=sector(run+size.run),edit=16384
  if(maths+size.maths>edit)throw Error('the interpreter and maths parts pass the first extent')
  if(size.edit>16384)throw Error('the editor part passes the second extent')
  return {core:0,run,maths,edit,boot:edit+size.edit}
}
// Memory. The editor part and the interpreter part share one address. The
// cold start runs in the editor's work area, and the maths functions lie
// above the interpreter's stack.
export function place(size){
  const at=file(size),RunOrg=256+size.core,EditOrg=RunOrg
  const RunWork=RunOrg+size.run,RunFoot=RunWork+RUNWORK,MathsOrg=RunFoot
  return {RunOrg,EditOrg,RunWork,EditWork:EditOrg+size.edit,RunFoot,MathsOrg,
    MathsEnd:MathsOrg+size.maths,MathTop:MathsOrg+128*records(size.maths),
    ...Object.fromEntries(jumps.map((n,i)=>[n,RunOrg+4+3*i])),
    RunRec:at.run/128,RunCnt:records(size.run),MathRec:at.maths/128,MathCnt:records(size.maths),
    EditCnt:records(size.edit),EditMem:256+at.edit,EditLen:size.edit+(size.boot??0)}
}
// The only names one part takes from another without the core. The maths
// part is in memory when the linker has found a use of it in the program.
export const crossings=`
run MF_POW
run MF_FN
`.trim().split('\n')
