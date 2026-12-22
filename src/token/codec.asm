Respelt   EQU   CtA+18
Unswept   EQU   CtA+78
current   EQU   CtA+82
after     EQU   CtA+84
pending   EQU   CtA+86
pageNo    EQU   CtA+88
nextPage  EQU   CtA+89
NavKey    EQU   CtA+90
RowOn     EQU   CtA+91
Stale     EQU   CtA+92
Some      EQU   CtA+93
From      EQU   CtA+94
KeyArg    EQU   CtA+95
Low       EQU   CtA+96
High      EQU   CtA+98
Anchor    EQU   CtA+100
Target    EQU   CtA+102
Len       EQU   CtA+104
GoCol     EQU   CtA+105
Changed   EQU   CtA+106
LowBack   EQU   CtA+107
Near      EQU   CtA+109
Rebind    EQU   CtA+111
Staging   EQU   CtA+112
RetSP     EQU   CtA+113
RetPC     EQU   CtA+115
Loading   EQU   CtA+117
WriteOut  EQU   CtA+118
WasCR     EQU   CtA+119
Sum       EQU   CtA+120
NewTail   EQU   CtA+122
ClipAt    EQU   CtA+124
Replace   EQU   CtA+126
FindLen   EQU   CtA+127
HitRow    EQU   CtA+128
HitAt     EQU   CtA+130
FromCol   EQU   CtA+131
Wrapped   EQU   CtA+132

; Scratch is live only in the editor.
; The scanner owns one bounded row.
; Input at PkLine ends in CR. Output
; at PkStart includes spelling edits.


; The last letter dropped from a name in
; the row being scanned. The high byte
; is 0 if the row kept its spelling.

pkInit:
  ld hl,LoadTop
  ld b,57
  call edZero
  ld hl,(Clip)
  ld (Win),hl
  ld (MemTop),hl
  ld hl,(TextEnd)
  inc hl
  inc hl
  ld (LResv),hl
  ret

pkScan:
  ld hl,(TextEnd)
  inc hl
  inc hl
pkStage:
  inc hl
  inc hl
  inc hl
  ld (PkBody),hl
  xor a
  ld (PkIndexV),a
  ld (Respelt+1),a
  ld (PkSP),sp
  ld hl,LoadTop
  ld de,PkSave
  call pState
  ld hl,PkLine
  ld de,PkSrc
  ld bc,256
  ld a,13

; LDI keeps the zero flag.
pkInput:
  cp (hl)
  ldi
  jr nz,pkInput
  ld (PkEndIn),de
  ; Even the raw form must fit.
  ld hl,PkSrc
  ex de,hl
  or a
  sbc hl,de
  ld de,(PkBody)
  add hl,de
  inc hl
  call pkBound
  xor a
  ld (PkPrev),a
  ld (PkBack),a
  ld (PkDest),a
  ld (PkNest),a
  ld (CallNm),a
  ld hl,PkSrc
  call bzLine
  ld hl,(PkBody)
  call pkPrint
  call pkDiff
  jr pkSize

; Reject a failed scan atomically.
; Raw rows retain the entire draft.

pkUndo:
  ld hl,PkSave
  ld de,LoadTop
  jp pState
pkFull:
  ld sp,(PkSP)
  call pkUndo
  scf
  ret
pkRaw:
  ld sp,(PkSP)
  call pkUndo
  ld hl,PkLine
  ld de,(PkBody)
  ld a,$FF
  ld (de),a
  inc de
  ld (de),a
  inc de
  inc a
  ld (Respelt+1),a
pkRawC:
  ld a,(hl)
  cp 13
  jr z,pkSize
  ldi
  jr pkRawC

; Length counts from the last header
; byte, as in rowAfter and lkheader.
pkSize:
  ld (PkTail),de
  ex de,hl
  ld de,(PkBody)
  dec de
  or a
  sbc hl,de
  ex de,hl
  ld a,d
  or a
  jr z,pkShort
  ld (hl),e
  dec hl
  ld (hl),d
  dec hl
  ld e,0
pkShort:
  ld (hl),e
  ld (PkStart),hl
  ld hl,(PkSave+53)
  ld (LResv),hl
  or a
  ret

; Observe only completed emissions.
; A comma extends a list of targets.
; Before an emission reserve up to
; the remaining text plus six bytes
; for a decimal token, or 19 for DEF.
; New keys check this same frontier.
; It is under 517 bytes past DE, so with
; three pages clear DE will do for it.
pObserve:
  push hl
  ld (LResv),de
  ld a,(MemTop+1)
  sub d
  jr c,pkTight
  cp 3
  jr nc,pkRoomy

pkTight:
  push de
  ex de,hl
  ld hl,(PkEndIn)
  or a
  sbc hl,de
  ld de,5
  add hl,de
  ld a,h
  or a
  jr nz,pkWide
  ld a,l
  cp 19
  jr nc,pkWide
  ld l,19

pkWide:
  pop de
  add hl,de
  ld (LResv),hl
  call pkBound

pkRoomy:
  ld hl,(PkAt)
  or a
  sbc hl,de
  jr z,pkObsEnd
  add hl,de
  ld (PkAt),de
  ld b,(hl)
  ld hl,PkPrev
  ld a,(hl)
  ld c,a
  cp $89         ; the first to check
  call nc,pkCheck
  ld (hl),b
  inc hl         ; PkDest
  ld (hl),0
  inc hl         ; PkNest
  inc hl         ; PkBack
  ld (hl),c
  dec hl
  ld a,b
  cp '('
  jr c,pkObsEnd  ; a name or literal
  jr nz,pkRight
  inc (hl)

pkRight:
  cp ')'
  jr nz,pkTest
  dec (hl)

pkTest:
  dec hl
  cp ','
  jr z,pkComma
  cp $89
  jr c,pkObsEnd
  jr z,pkTarget
  cp $8D
  jr z,pkTarget
  cp $D5
  jr z,pkTarget
  cp $A7
  jr z,pkTarget
  cp $CC
  jr z,pkTarget
  cp $A4
  jr nz,pkObsEnd
  ld a,c
  cp $CB
  jr z,pkTarget
  jr pkObsEnd

pkComma:
  ld a,c
  cp 13
  jr z,pkTarget
  cp 16
  jr z,pkTarget
  cp 17
  jr nz,pkObsEnd

pkTarget:
  inc (hl)

pkObsEnd:
  pop hl
  ret

; Keep the unsigned label and reserve
; two disposable bytes for each link.
pkInt:
  push hl
  ld hl,(CvOut)
  ld a,(PkDest)
  or a
  jr z,pkValue
  ld a,d
  cp $FA
  jp nc,pkRaw
  ld a,(PkPrev)
  cp $8D
  jr z,pkSub
  cp $89
  ld a,13
  jr nz,pkRef
  ld a,(PkBack)
  cp $B0
  jr nz,pkJump
  ld a,d
  or e
  jr z,pkValue
pkJump:
  ld a,16
  jr pkFuse
pkSub:
  ld a,17
pkFuse:
  dec hl
  ld (PkAt),hl
pkRef:
  ld (hl),a
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  xor a
  ld (hl),a
  inc hl
  ld (hl),a
  jr pkNext
pkValue:
  ld a,d
  or a
  jr nz,pkWord
  ld (hl),11
  inc hl
  ld (hl),e
  jr pkNext
pkWord:
  ld (hl),8
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
pkNext:
  inc hl
  ex de,hl
  pop hl
  jp tkLoop

; HL at slot, A kind and B slot.
; The scanner has excluded registers.
; Mark excess letters in the spelling
; copy only. CALL names stay intact.
pkTrim:
  push af
  ld a,(FKind)
  cp 7
  jr z,pkKept
  push bc
  push hl
  ; Recover the scanner's source
  ; from below the saved registers.
  ld hl,8
  add hl,sp
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(PkName)
  ld b,2
pkLetter:
  ld a,h
  cp d
  jr nz,pkRead
  ld a,l
  cp e
  jr z,pTrimEnd
pkRead:
  ld a,(hl)
  cp '0'
  jr c,pkSpace
  ld a,b
  or a
  jr z,pkErase
  dec b
  jr pkSpace
pkErase:
  ld (hl),1
  ld (Respelt),hl
pkSpace:
  inc hl
  jr pkLetter
pTrimEnd:
  call pkJoin
  pop hl
  pop bc
pkKept:
  pop af
  ret

; Do not allow the interpreter to take
; a branch without its two cache bytes.
pkLast:
  ld b,0
pkCheck:
  ld a,(PkPrev)
  cp $89
  jr z,pkMust
  cp $8D
  jr z,pkMust
  cp $D5
  jr z,pkMust
  cp $A4
  ret nz
  ld a,(PkBack)
  cp $CB
  ret nz
pkMust:
  ld a,b
  cp 16
  ret z
  cp 17
  ret z
  cp 13
  ret z
  cp 11
  jp nz,pkRaw
  ld a,(PkBack)
  cp $B0
  ret z
  jp pkRaw

; Reclaim deleted names. The map holds
; separate numeric and string pages.
; First mark live slots, then compact
; keys in allocation order and update
; the operands. No program copy.
pkSweep:
  ld hl,PkCanon
  ld de,PkCanon+1
  ld bc,511
  ld (hl),0
  ldir
  ld (PkPass),bc    ; and Unswept
  call pkWalk
  ld a,(NSlots)
  ld b,a
  ld a,(PkTypes)
  push af
  push bc
  call pkInit
  pop bc
  pop af
  ld (PkTypes),a
  ld a,b
  or a
  ret z
  ld hl,(Win)
pkEntryK:
  push bc
  dec hl
  ld c,(hl)
  dec hl
  ld (PkName),hl ; bit 5 its case
  ld b,(hl)
  dec hl
  ld d,(hl)
  dec hl
  ld e,(hl)
  push hl
  push de
  ld a,b
  and 7
  ld (FKind),a
  inc a
  call pkMap
  pop de
  ld a,(hl)
  or a
  jr z,pkDead
  push hl
  call bzTFind
  pop hl
  ld (hl),a
pkDead:
  pop hl
  pop bc
  djnz pkEntryK
  ld a,1
  ld (PkPass),a
pkWalk:
  ld hl,TextBase
pkRow:
  call lkheader
  ret z
  inc d
  jr z,pkAfter
pkToken:
  ld a,(hl)
  or a
  jr z,pkAfter
  cp 8
  jr nc,pkStep
  push hl
  inc hl
  ld c,(hl)
  push hl
  call pkMap
  ld a,(PkPass)
  or a
  jr nz,pkMove
  ld (hl),1
pkMove:
  ld a,(hl)
  pop hl
  jr z,pkMarked
  ld (hl),a
pkMarked:
  pop hl
pkStep:
  call tokSkip
  jr pkToken
pkAfter:
  ld hl,(after)
  jr pkRow
pkMap:
  ld hl,PkCanon
  cp 3
  jr nz,pkIndex
  inc h
pkIndex:
  ld b,0
  add hl,bc
  ret

; If removing the tail joins a name
; to a keyword, check both possible
; starts against the real keyword list.
pkJoin:
  ld a,(hl)
  call upper
  cp 'A'
  ret c
  cp 'Z'+1
  ret nc
  dec hl
  ld a,(hl)
  cp 1
  ret nz
  push hl
  inc hl
  ld de,PkCanon+2
  ld bc,10
  ldir
  pop hl
  push hl
  ld de,PkCanon+1
pkPrior:
  dec hl
  ld a,(hl)
  cp 1
  jr z,pkPrior
  ld (de),a
  dec hl
  ld a,(hl)
  dec de
  ld (de),a
  ld hl,PkCanon
  call pkWordQ
  jr nc,pkGap
  ld hl,PkCanon+1
  call pkWordQ
  pop hl
  ret c
  push hl
pkGap:
  pop hl
  ld (hl),32
  ret
pkWordQ:
  ld a,(hl)
  call upper
  cp 'A'
  ret c
  jp kWord

; HL is the exclusive end. Do not
; let an unfinished row touch a key.
pkBound:
  push de
  ld de,(MemTop)
  or a
  sbc hl,de
  pop de
  ret c
  ret z
  jp pkFull
