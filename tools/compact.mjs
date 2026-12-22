// Size patches for the resident build. The released sources stay as
// they are, because they still build the baseline editor.
import {readFileSync} from 'node:fs'

export function compact(patch,put) {
  // Run links and never renumbers.
  patch('resolve','  xor a\n  ld (pageNo),a\n  ld (renMode),a','  xor a\n  ld (pageNo),a')
  patch('resolve','  ld a,(renMode)\n  or a\n  jp nz,copyNo\n\n','')
  patch('resolve','  ld a,(renMode)\n  or a\n  ret nz\n','')
  patch('resolve',/; Commit only after successful linking[^]*?newNo:[^]*?renMode:.*\n/,'')

  // The linker reports a missing label before a program runs.
  patch('bzexec',/unDefErr:[^]*?synErr:/,'synErr:')
  patch('bzexec',/          DB    8\nMsgUndef:[^]*?MSGUNDLN.*\n/,'')

  // READ starts at the first line, so no first DATA is kept.
  patch('bzdata',/  ld hl,\(FirstD\)[^]*?dtRsAll:/,'  ld hl,(ProgBase)')
  patch('bztoken',/  ld hl,\(FirstD\)[^]*?haveData:\n  pop hl\n  push hl\n/,'')

  // The input module's entries need no fixed offsets here.
  patch('bzdata',/IN_START:\n  jp I_START[^]*?I_START:/,'IN_START:')
  for(const name of ['ITEM','END','GET']) patch('bzdata','\nI_'+name+':','\nIN_'+name+':')

  // The scanner lets only a label follow RESUME.
  patch('bzmisc',/; RESUME requires a line[^]*?prErr:/,'prErr:')
  patch('bzexec','  jp z,xResume','  jp z,xGoto')

  // Nothing reads the last line number.
  patch('bztoken',/  push hl +; the body\n+blFirst:\n  pop hl +; the body\n  push hl\n  ld \(LastNo\),de\n/,'  push hl        ; the body\nblFirst:\n')

  // Load and typing admit only a tab and the
  // CR below a space. All failures keep the
  // row as typed.
  patch('bztoken',/blNumber:\n[^]*?blHasNum:/,'blNumber:\n  cp 32          ; no text\n  jp c,pkRaw\n')
  patch('bztoken',/  cp 13 +; CR\n  jr z,tkEol\n  cp 26[^]*?badCtrl:\n  jp badByte\n/,'')
  patch('bztoken',/tkBlank:\n  jp pkRaw\n[^]*?  inc hl\n  ret\n/,'')
  patch('bztoken',/noNumber:\n  jp pkRaw\nnoMem:\n  jp pkFull\n/,'')
  patch('bztoken',/putInt:\n  jp pkInt\n/,'')
  patch('bzktab',/cvBad:\n  jp pkRaw\n/,'')
  patch('editor',/badByte:\n  jp pkRaw\n/,'')
  const target={cvBad:'pkRaw',badByte:'pkRaw',noNumber:'pkRaw',noMem:'pkFull',putInt:'pkInt'}
  for(const name of ['bztoken','bzktab','editor'])
    patch(name,/\b(jp (?:\w+,)?)(cvBad|badByte|noNumber|noMem|putInt)\b/g,(_,jump,label)=>jump+target[label])

  // Maths steps take two bytes and follow the call that runs them.
  put('maths.asm',readFileSync('src/packed/maths.asm','utf8'))
  patch('base',/; Function A updates the f32 at HL\.[^]*?(?=; The cells: eight work values)/,'%include "MATHS.ASM"\n')
  patch('base',/MROOT     EQU   Work\+115[^]*?MQSUM     EQU   Work\+136/,`MREM      EQU   Work+115
MROOT     EQU   Work+119
MT        EQU   Work+122
MSQEX     EQU   Work+126
MN        EQU   Work+127
MFDST     EQU   Work+129
MSIGN     EQU   Work+131
MQSUM     EQU   Work+132
MPASS     EQU   Work+133`)
  patch('base','BzStack   EQU   Work+137','BzStack   EQU   Work+134')

  // BuildErr is zero in the file.
  patch('boot','edMain:\n  xor a\n  ld (BuildErr),a','edMain:')
}
