// Assemble a private, self-contained variant using the Stage 4 executor.
import {execFileSync} from "node:child_process"
import {readFileSync,writeFileSync} from 'node:fs'
import {join,resolve} from 'node:path'
import assert from 'node:assert/strict'
import {native} from './token-native.mjs'
import {compact} from './compact.mjs'

export function resident() {
  return native((dir,patch)=>{
    const put=(name,text)=>writeFileSync(join(dir,'src/base',name),text)
    const source=name=>readFileSync('src/base/'+name+'.asm','latin1')
    for (const name of ['base','bztoken','editor']) put(name+'.asm',source(name))
    const link=readFileSync('test/tokens/link.asm','utf8').replace('  ORG $0100','')
      .replace('jr z,collect\n  cp 32','jr z,skipRow\n  cp 32')
    assert(link.includes('jr z,skipRow'))
    put('resolve.asm',link.replace(/\b(header|link)\b/g,'lk$1'))
    const quick=source('quick')
    // A continuation that never comes reads as 255, a final byte, so an
    // Escape alone or with another key goes to pEscape.
    const keys=quick.slice(quick.indexOf('edMore:'),quick.indexOf('edArrow:'))
      .replaceAll('edWait','pEscape').replace('jr edArrow','jp edArrow')
      .replace('  djnz edPoll\n  jp edShow','  djnz edPoll\n  dec a\n  ret')
      .replace("  cp 'O'\n  jp nz,edShow","  cp 'O'\n  jp nz,pEscape")
    assert(keys.includes('dec a\n  ret')&&keys.includes('jp nz,pEscape'))
    const screen=['screen','edit','storage','actions']
      .map(n=>readFileSync('src/packed/'+n+'.asm','utf8'))
    put('screen.asm',[...screen,keys].join('\n'))
    for(const name of ['codec','spell']) put(name+'.asm',readFileSync('src/packed/'+name+'.asm','utf8'))
    patch('base',/; Reserve one byte[^]*?Win       EQU/,'Win       EQU')
    patch('base','EdSpaceX  EQU   $5100','EdSpaceX: DS    24')
    patch('base','ImageEnd:',`%include "COMPILE.ASM"
PkOrg:
%include "BIND.INC"
ImageEnd:`)
    patch('base',/  DS \$5000-\$[^]*?FileEnd:/,'FileEnd:')
    patch('base','TextBase  EQU   Record+128',readFileSync('src/packed/space.inc','utf8')+'TextBase  EQU   Record+128')
    patch('bzexec',/lineEnd:\n  inc hl[^]*?nextLine:/,'lineEnd:\nnextLine:')
    // Advance from the header, past both the tokens and spelling.
    // Keep the common one-byte length out of the extended decoder.
    patch('bzexec','  call rowAfter\n  jp runLine',`  ld a,(hl)
  or a
  jr z,longNext
  ld e,a
  ld d,0
  add hl,de
  jp runLine
longNext:
  call rowAfter
  jp runLine`)
    // False IF scans keep the nesting count in B. Slots have one
    // operand and bytes above the DEF keyword have none.
    patch('bzexec','xIfSkip:\n  call tokSkip',`xIfSkip:
  ld a,(hl)
  cp $97
  jr nc,xiOne
  cp 8
  jr nc,xiOther
  inc hl
xiOne:
  inc hl
  jr xIfScan
xiOther:
  call tokSkip`)
    // Inline the same three statement terminators on the integer path.
    patch('bzint','  call atEnd     ; then the end?',`  ld a,(hl)
  or a
  jr z,ivDone
  cp ':'
  jr z,ivDone
  cp $CC
ivDone:`)
    patch('bzint',/  push hl\n  ld l,a +; varCell, inline[^]*?  pop hl\n  or a/,`  ex de,hl       ; source in DE
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl
  ld bc,(VarBase)
  add hl,bc
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl
  or a`)
    // Test frequently read cells before decoding literal payloads.
    patch('bzexpr',/  cp 11\n  jp z,prTiny[^]*?  jp z,prsVar/,`  cp BZVAR
  jp z,prVar
  cp 11
  jp z,prTiny
  cp BZVAR+2
  jp z,prsVar
  cp BZSTR
  jp z,prStr
  cp BZVAR+1
  jp z,priVar
  cp BZINT
  jp z,print16
  cp BZNUM
  jp z,prText
  cp BZF32
  jp z,prF32`)
    // Expand the byte directly into a word slot. A preceding
    // float still selects the normal exact conversion.
    patch('bzexpr',/prTiny:[^]*?byteNum:  DW    0/,`prTiny:
  inc hl
  ld a,(LastTag)
  or a
  jr z,tinyF
  call newWord
  ldi
  xor a
  ld (de),a
  ret
tinyF:
  ld a,(hl)
  inc hl
  push hl
  ld hl,byteNum
  ld (hl),a
  jp privf
byteNum:  DW    0`)
    patch('bzktab',/cvBad:[^]*?MsgSyb    EQU/,'cvBad:\n  jp pkRaw\nMsgSyb    EQU')
    patch('bzktab','tdDone:', 'tdDone:\n  ld a,1\n  ld (PkTypes),a')
    patch('bzktab','tkReg:',`tkReg:
  ld a,(PkPrev)
  cp ','
  jr nz,tkRNo
  ld a,(PkNest)
  or a
  jr nz,tkRNo`)
    patch('bztoken',/; Above the last number[^]*?blFirst:/,'blFirst:')
    patch('bztoken',/  call lReserve[^]*?  ld \(hl\),e +; the line number/,`  ld hl,(PkBody)
  ld (hl),e      ; the line number`)
    patch('bztoken','tkLoop:',`  ld (PkAt),de
tkLoop:
  call pObserve`)
    patch('bztoken',/tkEol:[^]*?tkBlank:/,`tkEol:
  call pkLast
  xor a
  ld (de),a
  inc de
  ld (PkTail),de
  ret
tkBlank:
  jp pkRaw`)
    patch('bztoken',/  cp 3\n  jr nc,tkRef/,'tkRef:')
    patch('bztoken',/tkRem:[^]*?; Quotes protect/,`tkRem:
  ld (de),a
  inc de
pkRem:
  ld a,(hl)
  cp 13
  jp z,tkEol
  ld (de),a
  inc de
  inc hl
  jr pkRem

; Quotes protect`)
    patch('bztoken',/tkRef:\n  ld \(de\),a\n  inc de\n  pop bc[^]*?jp tkLoop/,'  jp tkRef')
    patch('bztoken','  jr c,tkSend    ; ends it','  jp c,pkRaw')
    patch('bztoken','tkDEnd:', 'tkDEnd:\n  bit 0,b\n  jp nz,pkRaw')
    patch('bztoken','tkName:',`tkName:
  ld (PkName),hl`)
    patch('bztoken','tkNMark:',`tkNMark:
  call pkTrim`)
    patch('bztoken','  bit 7,d        ; past 32767?',`  ld a,(PkDest)
  or a
  jp nz,putInt
  bit 7,d        ; past 32767?`)
    patch('bztoken',/tkTDone:[^]*?tkTLen:/,'tkTDone:')
    patch('bztoken',/  ld \(hl\),c +; the length\n  pop hl\n  jp tkLoop/,'  ld (hl),c\n  pop hl\n  ld b,4\n  jp tkBodyB')
    patch('bztoken',/putInt:[^]*?; As written: the value/,'putInt:\n  jp pkInt\n\n; As written: the value')
    // Pass a run of spaces before the next frontier check.
    patch('bztoken','tkSkip:\n  inc hl         ; the next byte',`tkSkip:
  inc hl         ; the next byte
  ld a,(hl)
  cp 32
  jr z,tkSkip`)
    // Look down the keys for the first letter alone, in A with the
    // count in E, then compare the second letter and the kind.
    patch('bztoken',/bzTFind:[^]*?bzTNew:/,`bzTFind:
  ld hl,(Win)
  ld a,(NSlots)
  or a
  jr z,bzTNew
  ld b,a
  ld a,e
  ld e,b
  ld bc,-4
keyScan:
  add hl,bc
  cp (hl)
  jr z,keyMaybe
keyNext:
  dec e
  jr nz,keyScan
  ld e,a
  jr bzTNew
keyMaybe:
  inc hl
  ld a,(hl)
  cp d
  inc hl
  jr nz,keyMiss
  ld a,(FKind)
  xor (hl)
  and 7
  jr nz,keyMiss
  inc hl
  ld a,(hl)
  ret
keyMiss:
  dec hl
  dec hl
  ld a,(hl)
  jr keyNext
bzTNew:`)
    patch('bztoken',/noNumber:[^]*?MsgMem:/,`noNumber:
  jp pkRaw
noMem:
  jp pkFull
MsgMem:`)
    patch('editor',/; TextBase[^]*?edPos:/,`%include "SESSION.ASM"
Clip:     DW    0
edShow:
  jp pBack
edPos:`)
    // Editor output goes through function 6 a byte at a time.
    patch('editor','edMsg:\n  ld c,9\n  jp 5',`edMsg:
  ld a,(de)
  cp '$'
  ret z
  call pOut
  inc de
  jr edMsg`)
    // The row being drawn, which the cursor's row is copied to.
    patch('editor','  ld de,DecBuf\n  ld a,(Row)','  ld de,DecBuf\n  ld a,(Column)')
    // ESC O and a letter is a key, as ESC [ is.
    patch('editor',"  call getRead\n  cp '['","  call getRead\n  cp 'O'\n  jr z,getSeq\n  cp '['")
    patch('editor',/^MsgBad:.*\n/m,'')
    patch('editor',/^ScanPtr:.*\n/m,'')
    patch('editor',/edCheck:[^]*?edReset:/,'edReset:')
    patch('editor',/edFault:[^]*?edDone:/,`edFault:
  ld sp,BzStkTop
  call ioAbort
  call pFault
edDone:`)
    patch('editor','  call ioFinish\n  ld de,Ready','  call pReturn\n  call ioFinish\n  ld de,Ready')
    // Errors and prompts use the title row, cut to the width, and the
    // key that dismisses a message is read whole.
    patch('editor','  push de\n  ld de,Newline\n  call edMsg\n  pop de\n  call edMsg\n  call edKey','  call pNote\n  call pDismiss')
    // Leave a clear screen for the shell's prompt.
    patch('editor','edQuit:\n  call edAsk','edQuit:\n  call edAsk\n  ld de,Clear\n  call edMsg')
    patch('editor','  ld de,Discard\n  call edMsg\n  call edKey','  ld de,Discard\n  call pNote\n  call pDismiss')
    patch('editor','Discard:  DB    13,10,','Discard:  DB    ')
    patch('editor','Header:   DB    " ^R Run ^B ^S ^O ^Q"','Header:   DB    " ^R Run ^B ^S ^O ^Q$"')
    patch('files','edName:\n  call edMsg\n  ld a,14\n  call getLine',`edName:
  call pNote
  ld a,b         ; the room left
  cp 14
  jr c,edRoom
  ld a,14
edRoom:
  call getLine`)
    patch('editor','edPause:\n  call edKey','edPause:\n  call pDismiss')
    patch('files','OpenMsg:  DB    13,10,','OpenMsg:  DB    ')
    patch('files','SaveMsg:  DB    13,10,','SaveMsg:  DB    ')
    patch('editor',/badByte:[^]*?edError:/,`badByte:
  jp pkRaw
edError:
  call pCancel`)
    patch('files',/edLoad:[^]*?edSave:/,`edLoad:
  jp pLoad
edSave:`)
    patch('files',/saveDoc:[^]*?edSaved:/,`saveDoc:
  call ioWrite
  call pSave
edSaved:`)
    patch('files','edSaved:\n  call ioCommit','edSaved:\n  call ioCommit\n  call pSaved')
    patch('boot',/  ld hl,TextBase[^]*?  ld a,\(\$5D\)/,`  call pNew
  ld a,($5D)`)
    patch('boot',/  ld hl,\(TextEnd\)[^]*?  jr bcAt/, '  ld h,b\n  ld l,c\n  call pValid\n  jr bcAt')
    patch('boot',/bcRow:[^]*?bcAt:/,`bcRow:
  call pSeek
bcAt:`)
    patch('boot','  ld (Cursor),hl','  ld (Cursor),hl\n  call pArrive')
    patch('compile',/bcHash:[^]*?bcByte:/,'bcHash:\n  jp pHash\nbcByte:')
    compact(patch,(name,text)=>writeFileSync(join(dir,'src/base',name),text))
    const tas=resolve(process.argv[3])
    execFileSync(process.execPath,[resolve('tools/res-link.mjs'),tas,resolve(process.argv[4])],{cwd:dir,stdio:'inherit'})
    const bytes=readFileSync(join(dir,'out')),s=JSON.parse(readFileSync(join(dir,'map')))
    assert(s.FILEEND<=s.DRAFT)
    assert(s.PKCANON+768<=s.PKTOP&&s.PKLENS===s.PKTOP+2)
    assert(s.PKLENS+47<=s.BZSTKTOP-512)
    assert.equal(bytes.length,s.FILEEND-256)
    return {s,bytes}
  })
}
