// Assemble a private, self-contained variant using the Stage 4 executor.
import {execFileSync} from "node:child_process"
import {readFileSync,writeFileSync} from 'node:fs'
import {join,resolve} from 'node:path'
import assert from 'node:assert/strict'
import {native} from './token-native.mjs'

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
    const keys=quick.slice(quick.indexOf('edMore:'),quick.indexOf('edArrow:'))
      .replaceAll('edWait','pWait').replace('jr edArrow','jp edArrow')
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
    patch('bztoken',/noNumber:[^]*?MsgMem:/,`noNumber:
  jp pkRaw
noMem:
  jp pkFull
MsgMem:`)
    patch('editor',/; TextBase[^]*?edPos:/,`%include "SESSION.ASM"
Clip:     DW    0
edShow:
  jp pShow
edPos:`)
    patch('editor',/^MsgBad:.*\n/m,'')
    patch('editor',/^ScanPtr:.*\n/m,'')
    patch('editor',/edCheck:[^]*?edReset:/,'edReset:')
    patch('editor',/edFault:[^]*?edDone:/,`edFault:
  ld sp,BzStkTop
  call ioAbort
  call pFault
edDone:`)
    patch('editor','  call ioFinish\n  ld de,Ready','  call pReturn\n  call ioFinish\n  ld de,Ready')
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
    const tas=resolve(process.argv[3])
    execFileSync(process.execPath,[resolve('tools/res-link.mjs'),tas,resolve(process.argv[4])],{cwd:dir,stdio:'inherit'})
    const bytes=readFileSync(join(dir,'out')),s=JSON.parse(readFileSync(join(dir,'map')))
    assert(s.FILEEND<=s.DRAFT)
    assert(s.PKCANON+768<=s.BZSTKTOP-512)
    assert.equal(bytes.length,s.FILEEND-256)
    return {s,bytes}
  })
}
