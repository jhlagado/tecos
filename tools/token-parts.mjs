// The parts of BASE.COM, where they go and what may name what.
export const parts=[
  {name:'core',folder:'core',root:'part.asm',sees:[],com:true},
  {name:'run',folder:'run',root:'part.asm',sees:['core']},
  {name:'maths',folder:'maths',root:'part.asm',sees:['core','run']},
  {name:'edit',folder:'edit',root:'part.asm',sees:['core']},
  {name:'boot',folder:'edit',root:'boot.asm',sees:['core','edit']}
]
// Every part is resident. Boot overlaps the work area.
export function place(size){
  const RunOrg=256+size.core,MathsOrg=RunOrg+size.run,EditOrg=MathsOrg+size.maths
  return {RunOrg,MathsOrg,EditOrg,ImageEnd:EditOrg+size.edit}
}
// Names used across parts that do not share memory. The switch between
// phases replaces each of them.
export const crossings=`
core EDMAIN
core GETPOLL
core MSGLONG
core EDERROR
core INREDO
core EDSHOW
core BRSTOP
core RT_RSW
core RTMSG
run EDDONE
run EDFAULT
run WDEC
run MF_POW
run MF_FN
edit CTA
edit RUNSTART
edit BCSTALE
boot CTA
`.trim().split('\n').filter(Boolean)
