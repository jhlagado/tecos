; Presentation for the selected screen
; size. Every row except the last shows
; text; the last row is the status row.

; EditorAbiBase

ABIBAS    EQU   $C003

; EditorAbiGeometry

; the fixtures' name only: calls go
; through ABICALL

ABIGEO    EQU   $C008

; EditorScreenCodeStart

scrCodSt:

; Select the screen size from the TEC-OS
; console geometry when the probe flag
; is set and the ABI table reports
; nonzero columns, otherwise from the
; configuration block. Each dimension is
; clamped to the supported range.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSelectScreen

selScr:
  xor a
  ld (TrmIch),a
  ld (TrmSha),a  ; direct output until
                 ; the first screen
  ld hl,(CfgCol)
  ld a,(CfgFla)
  and CFGPRO
  jr z,selScrCl
  push hl
  ld hl,ABIBAS
  ld de,AbiTag
  call comExtEq
  pop hl
  jr nz,selScrCl
  ld a,(ABIMAJ)  ; TEC-OS's abi.inc
                 ; names the table's
                 ; bytes
  cp 5

; only ABI 5: no word is read at C008h

  jr nz,selScrCl
  push hl
  ld c,TNINFO    ; the service by its
                 ; name in abi.inc
  call ABICALL
  pop de
  jr c,selScrh6  ; carry: the service
                 ; failed
  ld a,l
  or a
  jr nz,selScrh7

selScrh6:
  ex de,hl
  jr selScrCl

selScrh7:
  ld (TrmIch),a

; EditorSelectScreenClamp

selScrCl:
  ld a,l
  ld bc,MINCOL*256+MAXCOL
  call claSiz
  ld (Columns),a
  ld a,h
  ld bc,MINROW*256+MAXROW
  call claSiz
  dec a
  ld (TexRows),a
  ret

; Clamp A to the inclusive range B..C.
;@ROUTINE in A,BC out A,carry,zero clobbers sign,parity,halfCarry
; EditorClampSize

claSiz:
  cp b
  jr nc,claSizHi
  ld a,b

; EditorClampSizeHigh

claSizHi:
  cp c
  ret c
  ld a,c
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorRender

render:
  call layRes
  xor a
  ld (DisStaVa),a
  call trmOn     ; A full repaint
                 ; resets the shown
                 ; screen state.
  jp present

; present redraws affected rows after a
; command. Layout reports damage and
; invalidates its cache separately from
; byte output. The presenter writes into
; the shadow screen and trmFlu sends the
; differences to the terminal.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorPresent

present:
  call presBody
  jp trmFlu

; EditorPresentBody

presBody:
  ld a,(DocPenCh)
  or a
  jr z,presNoCh
  xor a
  ld (DisStaVa),a

; EditorPresentNoDocumentChange

presNoCh:
  call layPre
  call selMrg    ; the selection's rows
  or a
  jp z,disSta
  cp 4
  jr c,presNoSc
  call trmMove   ; the view moved a
                 ; line: move the
                 ; picture too
  ld a,1
  jr disPar

; EditorPresentNoScroll

presNoSc:
  cp 3
  jr nz,disPar
  ld de,CleHom
  call outTex
  xor a
  ld (DisStaVa),a
  ld b,0
  ld a,3

; EditorDisplayPartial

disPar:
  ld c,a
  ld a,b
  ld (DisRow),a
  inc a
  ld d,a
  ld a,c
  cp 1
  ld a,(TexRows)
  jr nz,disEndRe
  ld a,d

; EditorDisplayEndReady

disEndRe:
  ld (DisEndRo),a
  ld a,c
  cp 2
  call z,rmPres  ; rows that only moved
                 ; are not rendered

; EditorDisplayRowLoop

disRowLo:
  ld de,CurPre
  call outTex
  ld a,(DisRow)
  inc a
  call outDec
  ld a,';'
  call outByt
  ld a,'1'
  call outByt
  ld a,'H'
  call outByt
  ld a,(DisRow)
  call layGetRo
  jr c,disBlaRo
  ld (RenPoi),hl
  ld (RenCol),de
  ld (RenColHi),a
  ld hl,0
  ld (RenCou),hl
  call disPaiLi
  call selEol
  ld a,(Columns)
  ld hl,RenCou
  cp (hl)
  jr z,disNexRo

; EditorDisplayBlankRow

disBlaRo:
  ld de,EraLin
  call outTex

; EditorDisplayNextRow

disNexRo:
  ld hl,DisRow
  inc (hl)
  ld a,(DisEndRo)
  cp (hl)
  jr nz,disRowLo
  call rmBotr    ; a new bottom row
  jr nc,disRowLo

; EditorDisplayStatus

disSta:
  ld a,(DisStaVa)
  or a
  jr z,disRefSt
  ld a,(Flags)
  and FLADIR
  ld b,a
  ld a,(DisLasFl)
  cp b
  jr nz,disRefSt
  ld a,(Status)
  ld b,a
  ld a,(DisLasSt)
  cp b
  jr nz,disRefSt
  ld hl,(Cursor)
  ld de,(DisLasCu)
  or a
  sbc hl,de
  jr nz,disRefSt
  ld de,CurPre
  call outTex
  jp posCur

; EditorDisplayRefreshStatus

disRefSt:
  ld a,(Flags)
  and FLADIR
  ld (DisLasFl),a
  ld a,(Status)
  ld (DisLasSt),a
  ld a,1
  ld (DisStaVa),a
  jp renSta

; Each row starts from a cached
; near-left anchor and stops at its
; known content end or the screen width.
; Hidden suffixes and whole prefixes are
; not read.
; EditorDisplayPaintLine

disPaiLi:
  ld a,(Columns)
  ld hl,RenCou
  cp (hl)
  ret z
  ld hl,(RenPoi)
  ld de,(LayRowEn)
  or a
  sbc hl,de
  ret nc
  ld hl,(RenPoi)
  rst $20
  ret c
  cp 9
  jr z,disTab
  call selAtt
  call renCel
  jr disAdv

; EditorDisplayTab

disTab:
  ld hl,(RenCol)
  call navNexTa
  ld (ScratchB),hl

; EditorDisplayTabLoop

disTabLo:
  ld a,' '
  call selAtt
  call renCel
  ld a,(Columns)
  ld hl,RenCou
  cp (hl)
  ret z
  ld hl,(RenCol)
  ld de,(ScratchB)
  or a
  sbc hl,de
  jr nz,disTabLo

; EditorDisplayAdvance

disAdv:
  ld hl,(RenPoi)
  inc hl
  ld (RenPoi),hl
  jr disPaiLi

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorEnsureViewport

ensVie:

; A valid viewport already records the
; cursor's row. Avoid walking the same
; row boundaries again through repeated
; cache lookups.

  ld hl,(Top)
  ld de,(LayOriTo)
  or a
  sbc hl,de
  jr nz,ensDis

; A cursor at or past the start of the
; line after a full set of cached rows
; is below them: skip the lookup that
; would walk every row to find that out.
; A boundary at the end of the document
; is checked by the lookup, which tests
; whether it forms a separate line.

  ld a,(LayRowCo)
  ld hl,TexRows
  cp (hl)
  jr nz,ensLook
  rst $28
  ld de,(Length)
  or a
  sbc hl,de
  jr nc,ensLook
  add hl,de
  ex de,hl
  ld hl,(Cursor)
  or a
  sbc hl,de
  jr nc,ensDis

; EditorEnsureLookup

ensLook:
  ld hl,(Cursor)
  call layFinLi
  jr c,ensDis
  ld b,a
  jr ensRowRe

; EditorEnsureDiscover

ensDis:

; A move of one line past either end of
; the cached rows shifts the cache
; instead; that needs the shadow screen
; to move the picture.

  ld a,(TrmSha)
  or a
  jr z,ensDisco
  call layScrl
  jr nc,ensRowRe

; EditorEnsureDiscoverCold

ensDisco:

; Once outside the cached viewport,
; repeated lookups cannot help the cold
; walk. Rebuild after discovery instead
; of probing each row.

  call layRes
  ld hl,(Cursor)
  call navLinSt
  ld (ScratchA),hl

; EditorEnsureVertical

ensVer:
  ld de,(Top)
  or a
  sbc hl,de
  jr nc,ensCouRo
  ld hl,(ScratchA)
  ld (Top),hl

; EditorEnsureCountRows

ensCouRo:
  ld hl,(Top)
  ld b,0

; EditorEnsureRowLoop

ensRowLo:
  ld de,(ScratchA)
  push hl
  or a
  sbc hl,de
  pop hl
  jr z,ensRowRe
  call navNexLi
  jr c,ensRowRe
  inc b
  ld a,(TexRows)
  dec a
  cp b
  jr nc,ensRowLo
  ld hl,(Top)
  call navNexLi
  jr c,ensRowRe
  ld (Top),hl
  ld hl,(ScratchA)
  jr ensVer

; EditorEnsureRowReady

ensRowRe:
  ld a,b
  ld (CurScrRo),a
  call navCurCo
  ld c,a
  ld a,(Columns)
  ld e,a
  ld d,0
  ld a,c
  or a
  jr nz,ensHor
  push hl
  sbc hl,de
  pop hl
  jr c,ensNoHor

; EditorEnsureHorizontal

ensHor:

; Keep the cursor in the final column:
; Hor = column-(width-1).

  dec de
  or a
  sbc hl,de
  ld (Hor),hl
  ld a,c
  sbc a,0
  ld (HorHig),a
  ex de,hl
  jr ensColRe

; EditorEnsureNoHorizontal

ensNoHor:
  xor a
  ld (HorHig),a
  ld de,0
  ld (Hor),de

; EditorEnsureColumnReady

ensColRe:
  ld a,l
  ld (CurScrCo),a
  jp layTopup

; Render one visual cell in A when it
; lies in the horizontal viewport.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorRenderCell

renCel:
  ld (ScratchC),a
  ld a,(HorHig)
  ld d,a
  ld a,(RenColHi)
  cp d
  jr c,renCelAd
  jr nz,renCelVi
  ld hl,(RenCol)
  ld de,(Hor)
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,renCelAd

; EditorRenderCellVisible

renCelVi:
  ld a,(Columns)
  ld d,a
  ld a,(RenCou)
  cp d
  jr nc,renCelAd
  ld a,(ScratchC)
  call outByt
  ld hl,(RenCou)
  inc hl
  ld (RenCou),hl

; EditorRenderCellAdvance

renCelAd:
  ld hl,(RenCol)
  inc hl
  ld (RenCol),hl
  ld a,h
  or l
  ret nz
  ld a,(RenColHi)
  inc a
  ld (RenColHi),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorRenderStatus
; The row contains TED, the unpadded
; filename, the dirty marker and either
; the position or a pending message,
; which takes the position's place. A
; message is always shown whole: the
; base name is cut first, keeping the
; extension, then the filename is
; dropped, then the TED prefix.

renSta:
  ld hl,(Cursor)
  ld (DisLasCu),hl

; Measure the message and its separator
; by counting cells only.

  ld hl,$0100
  ld (RenCou),hl
  call staMes
  ld a,(RenCou)
  ld (StaMesCe),a
  ld hl,Fcb+1
  ld b,8
  call staCou
  ld d,c
  ld hl,Fcb+9
  ld b,3
  call staCou
  ld a,c
  or a
  jr z,staExtRe
  inc c

; EditorStatusExtensionReady

staExtRe:

; D is the base length and C the
; extension with its dot. E is the
; number of base bytes shown, where 255
; shows them all.

  ld e,255
  ld a,(StaMesCe)
  or a
  jr z,staLayPr
  ld b,a
  ld a,(Columns)
  sub b
  ld b,a
  sub 7
  jr c,staNoNam
  sub c
  jr c,staNoNam
  jr z,staNoNam
  cp d
  jr nc,staLayPr
  ld e,a

; EditorStatusLayoutPrefix

staLayPr:
  ld d,1
  jr staLayRe

; EditorStatusNoName

staNoNam:
  ld e,0
  ld a,b
  cp 6
  sbc a,a
  inc a
  ld d,a

; EditorStatusLayoutReady

staLayRe:
  ld hl,StaPre
  ld a,d
  or a
  jr nz,staPreRe
  ld hl,StaPre+5

; EditorStatusPrefixReady

staPreRe:
  push de
  ex de,hl
  call staBeg
  pop de
  ld a,e
  or a
  jr z,staNamDo
  ld hl,Fcb+1
  ld b,8
  ld c,e
  call staNamPa
  ld a,(Fcb+9)
  cp ' '
  jr z,staNamSp
  ld a,'.'
  rst $10
  ld hl,Fcb+9
  ld b,3
  ld c,255
  call staNamPa

; EditorStatusNameSpace

staNamSp:
  ld a,' '
  rst $10

; EditorStatusNameDone

staNamDo:
  ld a,(Flags)
  and FLADIR
  ld a,' '
  jr z,staDirRe
  ld a,'*'

; EditorStatusDirtyReady

staDirRe:
  rst $10
  ld a,(StaMesCe)
  or a
  jr nz,staMesSh
  ld a,' '
  rst $10
  ld a,' '
  rst $10
  call staPosN
  jr staHinCh

; EditorStatusMessageShown

staMesSh:
  call staMes

; EditorStatusHintsCheck

staHinCh:

; Key hints appear only when they fit in
; the remaining cells.

  ld a,(Columns)
  ld hl,RenCou
  sub (hl)
  cp STAHINLE
  ld de,StaHin
  call nc,staTex
  jp staFil

; Count the non-space bytes among the B
; Fcb name bytes at HL into C.
;@ROUTINE in B,HL out A,C,carry,zero clobbers sign,parity,halfCarry,B,HL
; EditorStatusCount

staCou:
  ld c,0

; EditorStatusCountLoop

staCouLo:
  ld a,(hl)
  cp ' '
  jr z,staCouSk
  inc c

; EditorStatusCountSkip

staCouSk:
  inc hl
  djnz staCouLo
  ret

; Output at most C of the B Fcb name
; bytes at HL, omitting padding spaces.
;@ROUTINE in B,C,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusNamePart

staNamPa:
  ld a,(hl)
  cp ' '
  jr z,staNamSk
  ld a,c
  or a
  jr z,staNamSk
  dec c
  ld a,(hl)
  push hl
  push bc
  rst $10
  pop bc
  pop hl

; EditorStatusNameSkip

staNamSk:
  inc hl
  djnz staNamPa
  ret

; Compact absolute source position. Line
; and column are one-based; column is
; the visual column after tab expansion,
; matching the existing layout model.
; The status row is the only
; presentation surface; no position
; is persisted.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusPositionNumber

staPosN:
  ld a,'L'
  rst $10
  ld hl,(LayTopLi)
  ld a,(CurScrRo)
  ld e,a
  ld d,0
  add hl,de
  inc hl
  xor a
  call staDec24
  ld a,' '
  rst $10
  ld a,'C'
  rst $10
  ld hl,(LayCol)
  inc hl
  ld a,h
  or l
  ld a,(LayCol+2)
  jr nz,staPosC
  inc a

; EditorStatusPositionColumn

staPosC:
  jp staDec24

; Output an unsigned 24-bit value in
; decimal without leading zeroes. The
; final units place is forced, so zero
; is rendered as "0". ScratchA/B hold
; the remaining low word/high byte and
; ScratchC+1 is the started flag.
;@ROUTINE in A,HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorStatusDecimal24

staDec24:
  ld (ScratchA),hl
  ld (ScratchB),a
  xor a
  ld (ScratchC+1),a
  ld c,1
  ld de,34464
  call staDecPl
  ld c,0
  ld de,10000
  call staDecPl
  ld c,0
  ld de,1000
  call staDecPl
  ld c,0
  ld de,100
  call staDecPl
  ld c,0
  ld de,10
  call staDecPl
  ld a,1
  ld (ScratchC+1),a
  ld c,0
  ld de,1

; EditorStatusDecimalPlace

staDecPl:
  ld b,0

; EditorStatusDecimalSubtract

staDeclo:
  ld a,(ScratchB)
  ld hl,(ScratchA)
  or a
  sbc hl,de
  sbc a,c
  jr c,staDecDi
  inc b
  ld (ScratchA),hl
  ld (ScratchB),a
  jr staDeclo

; EditorStatusDecimalDigit

staDecDi:
  ld a,b
  or a
  jr nz,staDecOu
  ld a,(ScratchC+1)
  or a
  ret z

; EditorStatusDecimalOutput

staDecOu:
  ld a,b
  add a,'0'
  rst $10
  ld a,1
  ld (ScratchC+1),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusFill

staFil:
  ld a,(Columns)
  ld hl,RenCou
  cp (hl)
  jr z,staFil1
  ld a,' '
  rst $10
  jr staFil

; EditorStatusFilled

staFil1:
  ld de,RevOff
  call outTex
  jp posCur

;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusBegin

staBeg:
  push de
  ld de,CurPre
  call outTex
  ld a,(TexRows)
  inc a
  call outDec
  ld de,StaPos
  call outTex
  ld hl,0
  ld (RenCou),hl
  pop de
  jp staTex

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusMessage

staMes:
  ld a,(Status)
  or a
  ret z
  add a,a
  jr c,staSeaMe
  cp STASAV*2
  ld de,staSavTe
  jr z,staMesTe
  cp STAFUL*2
  ld de,staFulTe
  jr z,staMesTe
  cp STADIS*2
  ld de,staDisTe
  jr z,staMesTe
  cp STAUNNAM*2
  ld de,staUnnTe
  jr z,staMesTe
  cp STAERR*2
  jr z,staMese
  cp STASES*2
  ld de,staSest
  jr z,staMesTe
  cp STANOS*2
  ld de,staNost
  jr z,staMesTe
  cp STACHA*2
  ld de,staChat
  jr z,staMesTe
  cp STAPRJ*2
  ld de,staPrjt
  jr z,staMesTe
  cp STASAVCO*2
  jr c,staMesDo
  ld de,staSavFa
  call staSepTe
  ld a,(Status)
  or a
  push af
  rrca
  rrca
  rrca
  rrca
  call staHexNi
  pop af
  call staHexNi

; EditorStatusMessageDone

staMesDo:
  ret

staMese:
  ld de,StaSpt
  call staSepTe
  jp staErm

; EditorStatusMessageText

staMesTe:
  jr staSepTe

; EditorStatusSearchMessage

staSeaMe:
  ld e,a
  ld d,0
  ld hl,staFouTe
  add hl,de
  ex de,hl

; Two separator cells after the dirty
; marker, then the text at DE.
;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusSeparatedText

staSepTe:
  push de
  ld a,' '
  rst $10
  ld a,' '
  rst $10
  pop de
  jr staTex

;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusText

staTex:
  ld a,(de)
  or a
  ret z
  inc de
  push de
  rst $10
  pop de
  jr staTex

; Output one status cell in A. Cells
; beyond the screen width are dropped. A
; nonzero high byte of RenderCount
; counts cells without output.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusByte

; RST 2's slot holds LD C,A and LD
; A,(Columns), then jumps here.

staByt:
  ld hl,RenCou
  cp (hl)
  ret z
  inc (hl)
  inc hl
  ld a,(hl)
  or a
  ret nz
  ld a,c
  jp outByt

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusHexNibble

staHexNi:
  and $0F
  add a,'0'
  cp '9'+1
  jr c,staHexou
  add a,7

staHexou:
  rst $10
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorPositionCursor

posCur:
  ld a,(CurScrRo)
  inc a
  ld (ScratchA),a
  ld a,(CurScrCo)
  inc a
  ld (ScratchA+1),a
  ld a,(ScratchA)
  call outDec
  ld a,';'
  call outByt
  ld a,(ScratchA+1)
  call outDec
  ld a,'H'
  jr outByt

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorOutputDecimal

outDec:
  ld b,0

; EditorOutputDecimalLoop

outDecLo:
  cp 10
  jr c,outDecRe
  sub 10
  inc b
  jr outDecLo

; EditorOutputDecimalReady

outDecRe:
  ld (ScratchC),a
  ld a,b
  or a
  jr z,outDecOn
  add a,'0'
  call outByt

; EditorOutputDecimalOnes

outDecOn:
  ld a,(ScratchC)
  add a,'0'
  jr outByt

;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorOutputByte

outByt:
  ld e,a
  ld a,(TrmSha)
  or a
  jp nz,trmPut
  ld c,6
  jp callBdos

;@ROUTINE in DE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorOutputText

outTex:
  ld a,(de)
  cp '$'
  ret z
  inc de
  push de
  call outByt
  pop de
  jr outTex

; EditorScreenCodeEnd

scrCodEn:
