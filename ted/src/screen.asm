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

; Select the screen size from the Tecos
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
  jr z,.scrCl
  push hl
  ld hl,ABIBAS
  ld de,AbiTag
  call comExtEq
  pop hl
  jr nz,.scrCl
  ld a,(ABIMAJ)  ; Tecos's abi.inc
                 ; names the table's
                 ; bytes
  cp 5

; only ABI 5: no word is read at C008h

  jr nz,.scrCl
  push hl
  ld c,TNINFO    ; the service by its
                 ; name in abi.inc
  call ABICALL
  pop de
  jr c,.scrh6    ; carry: the service
                 ; failed
  ld a,l
  or a
  jr nz,.scrh7

.scrh6:
  ex de,hl
  jr .scrCl

.scrh7:
  ld (TrmIch),a

; EditorSelectScreenClamp

.scrCl:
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
  jr nc,.sizHi
  ld a,b

; EditorClampSizeHigh

.sizHi:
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
  jr z,.noCh
  xor a
  ld (DisStaVa),a

; EditorPresentNoDocumentChange

.noCh:
  call layPre
  call selMrg    ; the selection's rows
  or a
  jp z,.sta
  cp 4
  jr c,.noSc
  call trmMove   ; the view moved a
                 ; line: move the
                 ; picture too
  ld a,1
  jr .par

; EditorPresentNoScroll

.noSc:
  cp 3
  jr nz,.par
  ld de,CleHom
  call outTex
  xor a
  ld (DisStaVa),a
  ld b,0
  ld a,3

; EditorDisplayPartial

.par:
  ld c,a
  ld a,b
  ld (DisRow),a
  inc a
  ld d,a
  ld a,c
  cp 1
  ld a,(TexRows)
  jr nz,.endRe
  ld a,d

; EditorDisplayEndReady

.endRe:
  ld (DisEndRo),a
  ld a,c
  cp 2
  call z,rmPres  ; rows that only moved
                 ; are not rendered

; EditorDisplayRowLoop

.rowLo:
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
  jr c,.blaRo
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
  jr z,.nexRo

; EditorDisplayBlankRow

.blaRo:
  ld de,EraLin
  call outTex

; EditorDisplayNextRow

.nexRo:
  ld hl,DisRow
  inc (hl)
  ld a,(DisEndRo)
  cp (hl)
  jr nz,.rowLo
  call rmBotr    ; a new bottom row
  jr nc,.rowLo

; EditorDisplayStatus

.sta:
  ld a,(DisStaVa)
  or a
  jr z,.refSt
  ld a,(Flags)
  and FLADIR
  ld b,a
  ld a,(DisLasFl)
  cp b
  jr nz,.refSt
  ld a,(Status)
  ld b,a
  ld a,(DisLasSt)
  cp b
  jr nz,.refSt
  ld hl,(Cursor)
  ld de,(DisLasCu)
  or a
  sbc hl,de
  jr nz,.refSt
  ld de,CurPre
  call outTex
  jp posCur

; EditorDisplayRefreshStatus

.refSt:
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
  jr z,.tab
  call selAtt
  call renCel
  jr .adv

; EditorDisplayTab

.tab:
  ld hl,(RenCol)
  call navNexTa
  ld (ScratchB),hl

; EditorDisplayTabLoop

.tabLo:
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
  jr nz,.tabLo

; EditorDisplayAdvance

.adv:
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
  jr nz,.dis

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
  jr nz,.look
  rst $28
  ld de,(Length)
  or a
  sbc hl,de
  jr nc,.look
  add hl,de
  ex de,hl
  ld hl,(Cursor)
  or a
  sbc hl,de
  jr nc,.dis

; EditorEnsureLookup

.look:
  ld hl,(Cursor)
  call layFinLi
  jr c,.dis
  ld b,a
  jp .rowRe

; EditorEnsureDiscover

.dis:

; A move of one line past either end of
; the cached rows shifts the cache
; instead; that needs the shadow screen
; to move the picture.

  ld a,(TrmSha)
  or a
  jr z,.disco
  call layScrl
  jp nc,.rowRe

; EditorEnsureDiscoverCold

.disco:

; Once outside the cached viewport,
; repeated lookups cannot help the cold
; walk. Rebuild after discovery instead
; of probing each row.

  call layRes
  ld hl,(Cursor)
  call navLinSt
  ld (ScratchA),hl
  ld de,(Top)
  or a
  sbc hl,de
  jr nc,.walk
  ld hl,(ScratchA)
  ld (Top),hl    ; Above Top: its line
  ld b,0         ; is the top row.
  jr .rowRe

; EditorEnsureWalk: one pass from Top to
; the cursor's line, n lines, holding
; the last TexRows-1 line starts in
; LayBou as a ring, ScratchB its end.
; With n at most TexRows-1, Top stands
; and the cursor is on row n. Further,
; the new Top is the line TexRows-1
; before the cursor's, whose start is
; in the slot the next line would take.

.walk:
  ld a,(TexRows)
  dec a
  add a,a
  ld l,a
  ld h,0
  ld de,LayBou
  add hl,de
  ld (ScratchB),hl
  ld hl,(Top)
  ld bc,0        ; The lines walked.

; EditorEnsureWalkLine: HL a line
; start, DE its slot.

.wlk1:
  push de
  ld de,(ScratchA)
  or a
  sbc hl,de
  add hl,de
  pop de
  jr z,.wlk3     ; The cursor's line.
  push hl
  push de
  call navNexLi  ; BC survives.
  pop de
  ex (sp),hl     ; The next line kept.
  jr c,.wlkF     ; A failed read: stop
                 ; there, as before.
  ex de,hl
  ld (hl),e      ; The line's start in
  inc hl         ; its slot, once the
  ld (hl),d      ; step from it is
  inc hl         ; made.
  ld de,(ScratchB)
  or a
  sbc hl,de
  add hl,de
  jr nz,.wlk2
  ld hl,LayBou   ; Past the ring's end:
                 ; its first slot.

.wlk2:
  ex de,hl
  pop hl
  inc bc
  jr .wlk1

.wlkF:
  pop hl

; EditorEnsureWalked: BC lines, DE the
; slot holding the new Top if any.

.wlk3:
  ld a,(TexRows)
  dec a
  ld h,a         ; TexRows-1 for the
  ld a,b         ; row.
  or a
  jr nz,.far
  ld a,h
  cp c
  jr c,.far
  ld b,c         ; Within a screen: Top
  jr .rowRe      ; stands.

; The cache comes to the old Top, then
; past the lines from it to the new
; one, n less TexRows-1: those lines
; are counted once, and the layTopup
; after .rowRe is skipped. LayBou now
; holds the ring, so LayOriTo takes the
; old Top, which the new one never is:
; layPre always rebuilds the rows.

.far:
  push de
  push hl
  push bc
  call layTopup
  pop hl         ; n.
  pop de
  ld e,d
  ld d,0         ; TexRows-1.
  or a
  sbc hl,de
  ld bc,(LayTopLi)
  add hl,bc
  ld (LayTopLi),hl
  ld hl,(Top)
  ld (LayOriTo),hl
  ld b,e         ; Its row.
  pop hl
  ld e,(hl)      ; The slot: the new
  inc hl         ; Top.
  ld d,(hl)
  ld (Top),de
  jr .rowTo

; EditorEnsureRowReady: B the cursor's
; row, Top final. The top-line cache
; follows Top before the column, whose
; scan takes ScratchA.

.rowRe:
  push bc
  call layTopup
  pop bc

.rowTo:
  ld a,b
  ld (CurScrRo),a
  call navCurCo
  ld c,a
  ld a,(Columns)
  ld e,a
  ld d,0
  ld a,c
  or a
  jr nz,.hor
  push hl
  sbc hl,de
  pop hl
  jr c,.noHor

; EditorEnsureHorizontal

.hor:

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
  jr .colRe

; EditorEnsureNoHorizontal

.noHor:
  xor a
  ld (HorHig),a
  ld de,0
  ld (Hor),de

; EditorEnsureColumnReady

.colRe:
  ld a,l
  ld (CurScrCo),a
  ret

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
  jr c,.celAd
  jr nz,.celVi
  ld hl,(RenCol)
  ld de,(Hor)
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,.celAd

; EditorRenderCellVisible

.celVi:
  ld a,(Columns)
  ld d,a
  ld a,(RenCou)
  cp d
  jr nc,.celAd
  ld a,(ScratchC)
  call outByt
  ld hl,(RenCou)
  inc hl
  ld (RenCou),hl

; EditorRenderCellAdvance

.celAd:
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
  jr z,.extRe
  inc c

; EditorStatusExtensionReady

.extRe:

; D is the base length and C the
; extension with its dot. E is the
; number of base bytes shown, where 255
; shows them all.

  ld e,255
  ld a,(StaMesCe)
  or a
  jr z,.layPr
  ld b,a
  ld a,(Columns)
  sub b
  ld b,a
  sub 7
  jr c,.noNam
  sub c
  jr c,.noNam
  jr z,.noNam
  cp d
  jr nc,.layPr
  ld e,a

; EditorStatusLayoutPrefix

.layPr:
  ld d,1
  jr .layRe

; EditorStatusNoName

.noNam:
  ld e,0
  ld a,b
  cp 6
  sbc a,a
  inc a
  ld d,a

; EditorStatusLayoutReady

.layRe:
  ld hl,StaPre
  ld a,d
  or a
  jr nz,.preRe
  ld hl,StaPre+5

; EditorStatusPrefixReady

.preRe:
  push de
  ex de,hl
  call staBeg
  pop de
  ld a,e
  or a
  jr z,.namDo
  ld hl,Fcb+1
  ld b,8
  ld c,e
  call staNamPa
  ld a,(Fcb+9)
  cp ' '
  jr z,.namSp
  ld a,'.'
  rst $10
  ld hl,Fcb+9
  ld b,3
  ld c,255
  call staNamPa

; EditorStatusNameSpace

.namSp:
  ld a,' '
  rst $10

; EditorStatusNameDone

.namDo:
  ld a,(Flags)
  and FLADIR
  ld a,' '
  jr z,.dirRe
  ld a,'*'

; EditorStatusDirtyReady

.dirRe:
  rst $10
  ld a,(StaMesCe)
  or a
  jr nz,.mesSh
  ld a,' '
  rst $10
  ld a,' '
  rst $10
  call staPosN
  jr .hinCh

; EditorStatusMessageShown

.mesSh:
  call staMes

; EditorStatusHintsCheck

.hinCh:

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

.couLo:
  ld a,(hl)
  cp ' '
  jr z,.couSk
  inc c

; EditorStatusCountSkip

.couSk:
  inc hl
  djnz .couLo
  ret

; Output at most C of the B Fcb name
; bytes at HL, omitting padding spaces.
;@ROUTINE in B,C,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusNamePart

staNamPa:
  ld a,(hl)
  cp ' '
  jr z,.namSk
  ld a,c
  or a
  jr z,.namSk
  dec c
  ld a,(hl)
  push hl
  push bc
  rst $10
  pop bc
  pop hl

; EditorStatusNameSkip

.namSk:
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
  jr nz,.posC
  inc a

; EditorStatusPositionColumn

.posC:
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

.declo:
  ld a,(ScratchB)
  ld hl,(ScratchA)
  or a
  sbc hl,de
  sbc a,c
  jr c,.decDi
  inc b
  ld (ScratchA),hl
  ld (ScratchB),a
  jr .declo

; EditorStatusDecimalDigit

.decDi:
  ld a,b
  or a
  jr nz,.decOu
  ld a,(ScratchC+1)
  or a
  ret z

; EditorStatusDecimalOutput

.decOu:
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
  jr z,.fil1
  ld a,' '
  rst $10
  jr staFil

; EditorStatusFilled

.fil1:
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
  jr c,.seaMe
  cp STASAV*2
  ld de,StaSavTe
  jr z,.mesTe
  cp STAFUL*2
  ld de,StaFulTe
  jr z,.mesTe
  cp STADIS*2
  ld de,StaDisTe
  jr z,.mesTe
  cp STAUNNAM*2
  ld de,StaUnnTe
  jr z,.mesTe
  cp STAERR*2
  jr z,.mese
  cp STASES*2
  ld de,StaSest
  jr z,.mesTe
  cp STANOS*2
  ld de,StaNost
  jr z,.mesTe
  cp STACHA*2
  ld de,StaChat
  jr z,.mesTe
  cp STAPRJ*2
  ld de,StaPrjt
  jr z,.mesTe
  cp STASAVCO*2
  jr c,.mesDo
  ld de,StaSavFa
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

.mesDo:
  ret

.mese:
  ld de,StaSpt
  call staSepTe
  jp staErm

; EditorStatusMessageText

.mesTe:
  jr staSepTe

; EditorStatusSearchMessage

.seaMe:
  ld e,a
  ld d,0
  ld hl,StaFouTe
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
  jr c,.hexou
  add a,7

.hexou:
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

.decLo:
  cp 10
  jr c,.decRe
  sub 10
  inc b
  jr .decLo

; EditorOutputDecimalReady

.decRe:
  ld (ScratchC),a
  ld a,b
  or a
  jr z,.decOn
  add a,'0'
  call outByt

; EditorOutputDecimalOnes

.decOn:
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
