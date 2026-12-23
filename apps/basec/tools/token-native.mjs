// Assemble a private interpreter from the released sources. The editor
// drives it at edRun. The scanner runs separately during line entry.
import assert from 'node:assert/strict'
import {cpSync,mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'

export function native(configure) {
  const dir=mkdtempSync(join(tmpdir(),'packed-'))
  const read=p=>readFileSync(join(dir,p))
  try {
    for(const folder of ['src/base','tools']) cpSync(folder,join(dir,folder),{recursive:true})
    const patch=(name,from,to)=>{
      const path='src/base/'+name+(name==='bazrt'?'.inc':'.asm')
      const before=read(path).toString('latin1'), after=before.replace(from,typeof to==='function'?to:()=>to)
      assert.notEqual(before,after,String(from))
      writeFileSync(join(dir,path),after,'latin1')
    }
    patch('base',/; Reserve one byte[^]*?%include "LEX.ASM"/,`Win       EQU   LoadTop+2
LoadBase:
  DS 679         ; link and page
LoadEnd:
%include "BZTOKEN.ASM"
MsgSyb    EQU   MsgSynt
MSGSYBN   EQU   MSGSYNLN
MsgSyn    EQU   LoadTop
tdSpace:
  ld a,(hl)
  cp 32
  jr z,tdspc
  cp 9
  ret nz
tdspc:
  inc hl
  jr tdSpace
%include "LEX.ASM"`)
    patch('base','LoadEnd:\n\n\nTailBase:', 'TailBase:')
    patch('base','ImageEnd:',`UsedEnd:
  DS $4E07-$     ; baseline map
ImageEnd:`)
    patch('bztoken',/bzLine:[^]*?nNum      EQU/,'nNum      EQU')
    patch('editor',/edCheck:[^]*?edReset:/,`edCheck:
  jp edShow
edRun:
  ld sp,BzStkTop
  call edReset
  ld hl,(DocFirst)
  ld (ProgBase),hl
  ld hl,(PkEnd)
  ld (PEnd),hl
  ld hl,(DocNames)
  ld (nNum),hl
  jp edReady
DocFirst: DW    0
PkEnd:   DW    0
DocNames: DW    0
edReset:`)
    patch('editor',/  call ioAbort\n  ld hl,TextBase[^]*?edReadNo:/,`  call ioAbort
  jp edDone
edReadNo:`)
    patch('editor',/edMatch:[^]*?edDone:/,'edDone:')
    patch('bzexec',/  ld e,\(hl\) +; its length[^]*?  ld \(RT_CTX\),de/,`  ld a,(hl)
  inc hl
  or a
  jr nz,shortRow
  ld a,(hl)
  or a
  jp z,RT_EXIT
  inc hl
  inc hl
shortRow:
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  inc a
  jp z,nextLine  ; blank raw row
  ld (RT_CTX),de`)
    patch('bzexec','  jp c,notImpl', '  jp c,lowStmt')
    patch('bzexec',/nextLine:[^]*?; At the end of a statement/,`nextLine:
  ld hl,(CurLine)
  call rowAfter
  jp runLine

; Return HL at next header.
rowAfter:
  ld e,(hl)
  ld d,0
  ld a,e
  or a
  jr nz,rowAdd
  inc hl
  ld d,(hl)
  inc hl
  ld e,(hl)
rowAdd:
  add hl,de
  ret

; At the end of a statement`)
    patch('bzexec',/; GOTO and its line[^]*?; PRINT: expressions/,`  jp xGoto
lowStmt:
  cp 16
  jr z,goSymbol
  cp 17
  jr z,subSym
  cp 18          ; type directive
  jp nz,notImpl
  call tsLen
  rst $28

subSym:
  dec hl
  jp xGosub
xGoto:
  inc hl
goSymbol:
  inc hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  jp runLine

; HL points to a packed reference.
lineRef:
  inc hl
  inc hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret

; PRINT: expressions`)
    patch('bzexec',/  cp \$89 +; GOTO\n  jr z,xIfGoto/,'  cp 16\n  jp z,xGoto')
    patch('bzexec',/  cp BZINT +; a line number\?[^]*?; False: the ELSE/,`  cp BZLADDR
  jp z,xGoto
  jp runStmt

; False: the ELSE`)
    patch('bzexec',/  inc hl +; past the keyword\n  cp \$89[^]*?  jp nz,synErr/,`  cp 16
  jr z,onGoto
  cp 17
  jp nz,synErr`)
    patch('bzexec',/  cp BZINT +; a line number\n[^]*?onPRef:/,`  cp BZLADDR
  jr z,onPRef
  cp 16
  jr z,onPRef
  cp 17
  jp nz,synErr
onPRef:`)
    // Bare NEXT at the end of a row needs only the top frame.
    // Check for an empty stack or a GOSUB before touching the cell.
    patch('bzexec','xNext:',`xNext:
  ld a,(hl)
  or a
  jr nz,xnOther
  ld (NxPtr),hl
  ld hl,(head)
  ld de,(fEnd)
  sbc hl,de
  jp z,xnFail
  add hl,de
  ld a,(hl)
  or a
  jp z,xnFail
  ld ix,(head)
  jp xnTop
xnOther:`)
    patch('frames','  ld de,nxtErr','xnFail:\n  ld de,nxtErr')
    patch('frames','gotLoop:\n  ld (head),ix','gotLoop:\n  ld (head),ix\nxnTop:')
    patch('bzrst','xReturn,notImpl','xReturn,nextLine')
    patch('bzrst',/  cp 9 +; a register[^]*?tsLen:/,`  cp 10
  jr z,tsLen
  cp 18
  jr z,tsLen
  cp 8
  jr z,tsTwo
  cp 12
  jr c,tsOne
  cp 13
  jr z,tsRef
  cp 16
  jr nc,tsRef
  call tsLen
tsRef:
  inc hl
  jr tsThree
tsLen:`)
    patch('bzrst',/  jr z,tsThree\n  cp \$96/,`  jr z,tsLen
  cp $8F
  jr nz,tsCheck
tsRem:
  ld a,(hl)
  inc hl
  or a
  jr nz,tsRem
  dec hl
  ret
tsCheck:
  cp $96`)
    patch('bzrst',/; A line number above[^]*?mulDigit:/,'mulDigit:')
    patch('frames',/  ld \(CurLine\),hl\n  inc hl\n  inc hl/,`  ld (CurLine),hl
  ld a,(hl)
  inc hl
  or a
  jr nz,frameNo
  inc hl
  inc hl
frameNo:`)
    patch('bzint','  cp $89         ; or GOTO?', '  cp 16          ; fused GOTO')
    patch('bzint','  cp BZINT       ; a whole number?',`  cp 11
  jr z,iopByte
  cp BZINT`)
    patch('bzint','iopNum:',`iopByte:
  inc hl
  ld e,(hl)
  inc hl
  ld d,0
  ret            ; equality clears C
iopNum:`)
    patch('bzcall',/clNum:[^]*?clArgW:/,`clNum:
  ld a,(hl)
  cp 11
  jp nz,synErr
  inc hl
  ld a,(hl)
  inc hl
  ret
clArgW:`)
    patch('bzmisc',/  ld a,\$89 +; GOTO[^]*?armDone:/,`  ld a,(hl)
  cp 16
  jr z,armLine
  cp $89
  jp nz,synErr
  inc hl
  push hl
  ld hl,0        ; disarm
  jr armDone
armLine:
  push hl
  call lineRef
armDone:`)
    patch('bzexpr','  cp BZINT       ; a whole number',`  cp 11
  jp z,prTiny
  cp BZINT`)
    patch('bzexpr','print16:',`prTiny:
  inc hl
  ld a,(hl)
  inc hl
  push hl
  ld hl,byteNum
  ld (hl),a
  jp readInt
byteNum:  DW    0
print16:`)
    patch('bzexpr',/  pop hl +; HL = the value\n  pop bc[^]*?; A string in the program/,`  pop de         ; slot
  pop bc
  pop hl         ; text
  dec hl
  dec hl
  ld (hl),BZF32
  inc hl
  inc hl
  ld c,b
  ld b,0
  add hl,bc      ; cache
  ex de,hl
  ld bc,4
  ldir
  ex de,hl
  ret

prF32:
  inc hl
  ld c,(hl)
  ld b,0
  inc hl
  add hl,bc
  call newNum
  ldi
  ldi
  ldi
  ldi
  ret

; A string in the program`)
    patch('bzexpr',/  cp 3\n  jr nc,prLong[^]*?prLong:\n  ldi\n  ldi\n  ret/,`  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
  ex de,hl
litEnd:
  ld c,a
  ld b,0
  add hl,bc
  ret`)
    patch('bzdata',/xData:[^]*?; RESTORE:/,`xData:
  call tsLen
  rst $28

; RESTORE:`)
    patch('bzdata',/dfLine:[^]*?dfHit:/,`dfLine:
  ld hl,(DtNextL)
  ld a,(hl)
  or a
  jr nz,dfShort
  inc hl
  ld a,(hl)
  or a
  jr z,dfOut
  inc hl
dfShort:
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld (DtCurN),bc
  push hl
  ld hl,(DtNextL)
  call rowAfter
  ld (DtNextL),hl
  pop hl
  ld a,b
  inc a
  jr z,dfLine
  jr dfLoop

dfHit:`)
    patch('bzdata',/litText:[^]*?; INPUT, with/,`litText:
  inc hl
  ld a,(hl)
  ld b,a
refAddr:
  inc hl
  ld d,h
  ld e,l
  push bc
  call litEnd
  pop bc
  ret

; INPUT, with`)
    if (configure) return configure(dir,patch)
    execFileSync(process.execPath,['tools/build.mjs',...process.argv.slice(3,5).map(p=>resolve(p))],{cwd:dir})
    return {s:JSON.parse(read('build/symbols.json')),bytes:read('build/BASE.COM')}
  } finally {rmSync(dir,{recursive:true,force:true})}
}
