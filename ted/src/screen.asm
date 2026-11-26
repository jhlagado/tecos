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

SCRCODST:

; Select the screen size from the TEC-OS
; console geometry when the probe flag
; is set and the ABI table reports
; nonzero columns, otherwise from the
; configuration block. Each dimension is
; clamped to the supported range.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSelectScreen

SELSCR:
  xor a
  ld (TRMICH),a
  ld (TRMSHA),a  ; direct output until
                 ; the first screen
  ld hl,(CFGCOL)
  ld a,(CFGFLA)
  and CFGPRO
  jr z,SELSCRCL
  push hl
  ld hl,ABIBAS
  ld de,ABITAG
  call COMEXTEQ
  pop hl
  jr nz,SELSCRCL
  ld a,(ABIMAJ)  ; TEC-OS's abi.inc
                 ; names the table's
                 ; bytes
  cp 5

; only ABI 5: no word is read at C008h

  jr nz,SELSCRCL
  push hl
  ld c,TNINFO    ; the service by its
                 ; name in abi.inc
  call ABICALL
  pop de
  jr c,SELSCRH6  ; carry: the service
                 ; failed
  ld a,l
  or a
  jr nz,SELSCRH7

SELSCRH6:
  ex de,hl
  jr SELSCRCL

SELSCRH7:
  ld (TRMICH),a

; EditorSelectScreenClamp

SELSCRCL:
  ld a,l
  ld bc,MINCOL*256+MAXCOL
  call CLASIZ
  ld (COLUMNS),a
  ld a,h
  ld bc,MINROW*256+MAXROW
  call CLASIZ
  dec a
  ld (TEXROWS),a
  ret

; Clamp A to the inclusive range B..C.
;@ROUTINE in A,BC out A,carry,zero clobbers sign,parity,halfCarry
; EditorClampSize

CLASIZ:
  cp b
  jr nc,CLASIZHI
  ld a,b

; EditorClampSizeHigh

CLASIZHI:
  cp c
  ret c
  ld a,c
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorRender

RENDER:
  call LAYRES
  xor a
  ld (DISSTAVA),a
  call TRMON     ; A full repaint
                 ; resets the shown
                 ; screen state.
  jp PRESENT

; PRESENT redraws affected rows after a
; command. Layout reports damage and
; invalidates its cache separately from
; byte output. The presenter writes into
; the shadow screen and TRMFLU sends the
; differences to the terminal.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorPresent

PRESENT:
  call PRESBODY
  jp TRMFLU

; EditorPresentBody

PRESBODY:
  ld a,(DOCPENCH)
  or a
  jr z,PRESNOCH
  xor a
  ld (DISSTAVA),a

; EditorPresentNoDocumentChange

PRESNOCH:
  call LAYPRE
  call SELMRG    ; the selection's rows
  or a
  jp z,DISSTA
  cp 4
  jr c,PRESNOSC
  call TRMMOVE   ; the view moved a
                 ; line: move the
                 ; picture too
  ld a,1
  jr DISPAR

; EditorPresentNoScroll

PRESNOSC:
  cp 3
  jr nz,DISPAR
  ld de,CLEHOM
  call OUTTEX
  xor a
  ld (DISSTAVA),a
  ld b,0
  ld a,3

; EditorDisplayPartial

DISPAR:
  ld c,a
  ld a,b
  ld (DISROW),a
  inc a
  ld d,a
  ld a,c
  cp 1
  ld a,(TEXROWS)
  jr nz,DISENDRE
  ld a,d

; EditorDisplayEndReady

DISENDRE:
  ld (DISENDRO),a
  ld a,c
  cp 2
  call z,RMPRES  ; rows that only moved
                 ; are not rendered

; EditorDisplayRowLoop

DISROWLO:
  ld de,CURPRE
  call OUTTEX
  ld a,(DISROW)
  inc a
  call OUTDEC
  ld a,';'
  call OUTBYT
  ld a,'1'
  call OUTBYT
  ld a,'H'
  call OUTBYT
  ld a,(DISROW)
  call LAYGETRO
  jr c,DISBLARO
  ld (RENPOI),hl
  ld (RENCOL),de
  ld (RENCOLHI),a
  ld hl,0
  ld (RENCOU),hl
  call DISPAILI
  call SELEOL
  ld a,(COLUMNS)
  ld hl,RENCOU
  cp (hl)
  jr z,DISNEXRO

; EditorDisplayBlankRow

DISBLARO:
  ld de,ERALIN
  call OUTTEX

; EditorDisplayNextRow

DISNEXRO:
  ld hl,DISROW
  inc (hl)
  ld a,(DISENDRO)
  cp (hl)
  jr nz,DISROWLO
  call RMBOTR    ; a new bottom row
  jr nc,DISROWLO

; EditorDisplayStatus

DISSTA:
  ld a,(DISSTAVA)
  or a
  jr z,DISREFST
  ld a,(FLAGS)
  and FLADIR
  ld b,a
  ld a,(DISLASFL)
  cp b
  jr nz,DISREFST
  ld a,(STATUS)
  ld b,a
  ld a,(DISLASST)
  cp b
  jr nz,DISREFST
  ld hl,(CURSOR)
  ld de,(DISLASCU)
  or a
  sbc hl,de
  jr nz,DISREFST
  ld de,CURPRE
  call OUTTEX
  jp POSCUR

; EditorDisplayRefreshStatus

DISREFST:
  ld a,(FLAGS)
  and FLADIR
  ld (DISLASFL),a
  ld a,(STATUS)
  ld (DISLASST),a
  ld a,1
  ld (DISSTAVA),a
  jp RENSTA

; Each row starts from a cached
; near-left anchor and stops at its
; known content end or the screen width.
; Hidden suffixes and whole prefixes are
; not read.
; EditorDisplayPaintLine

DISPAILI:
  ld a,(COLUMNS)
  ld hl,RENCOU
  cp (hl)
  ret z
  ld hl,(RENPOI)
  ld de,(LAYROWEN)
  or a
  sbc hl,de
  ret nc
  ld hl,(RENPOI)
  rst $20
  ret c
  cp 9
  jr z,DISTAB
  call SELATT
  call RENCEL
  jr DISADV

; EditorDisplayTab

DISTAB:
  ld hl,(RENCOL)
  call NAVNEXTA
  ld (SCRATCHB),hl

; EditorDisplayTabLoop

DISTABLO:
  ld a,' '
  call SELATT
  call RENCEL
  ld a,(COLUMNS)
  ld hl,RENCOU
  cp (hl)
  ret z
  ld hl,(RENCOL)
  ld de,(SCRATCHB)
  or a
  sbc hl,de
  jr nz,DISTABLO

; EditorDisplayAdvance

DISADV:
  ld hl,(RENPOI)
  inc hl
  ld (RENPOI),hl
  jr DISPAILI

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorEnsureViewport

ENSVIE:

; A valid viewport already records the
; cursor's row. Avoid walking the same
; row boundaries again through repeated
; cache lookups.

  ld hl,(TOP)
  ld de,(LAYORITO)
  or a
  sbc hl,de
  jr nz,ENSDIS

; A cursor at or past the start of the
; line after a full set of cached rows
; is below them: skip the lookup that
; would walk every row to find that out.
; A boundary at the end of the document
; is checked by the lookup, which tests
; whether it forms a separate line.

  ld a,(LAYROWCO)
  ld hl,TEXROWS
  cp (hl)
  jr nz,ENSLOOK
  rst $28
  ld de,(LENGTH)
  or a
  sbc hl,de
  jr nc,ENSLOOK
  add hl,de
  ex de,hl
  ld hl,(CURSOR)
  or a
  sbc hl,de
  jr nc,ENSDIS

; EditorEnsureLookup

ENSLOOK:
  ld hl,(CURSOR)
  call LAYFINLI
  jr c,ENSDIS
  ld b,a
  jr ENSROWRE

; EditorEnsureDiscover

ENSDIS:

; A move of one line past either end of
; the cached rows shifts the cache
; instead; that needs the shadow screen
; to move the picture.

  ld a,(TRMSHA)
  or a
  jr z,ENSDISCO
  call LAYSCRL
  jr nc,ENSROWRE

; EditorEnsureDiscoverCold

ENSDISCO:

; Once outside the cached viewport,
; repeated lookups cannot help the cold
; walk. Rebuild after discovery instead
; of probing each row.

  call LAYRES
  ld hl,(CURSOR)
  call NAVLINST
  ld (SCRATCHA),hl

; EditorEnsureVertical

ENSVER:
  ld de,(TOP)
  or a
  sbc hl,de
  jr nc,ENSCOURO
  ld hl,(SCRATCHA)
  ld (TOP),hl

; EditorEnsureCountRows

ENSCOURO:
  ld hl,(TOP)
  ld b,0

; EditorEnsureRowLoop

ENSROWLO:
  ld de,(SCRATCHA)
  push hl
  or a
  sbc hl,de
  pop hl
  jr z,ENSROWRE
  call NAVNEXLI
  jr c,ENSROWRE
  inc b
  ld a,(TEXROWS)
  dec a
  cp b
  jr nc,ENSROWLO
  ld hl,(TOP)
  call NAVNEXLI
  jr c,ENSROWRE
  ld (TOP),hl
  ld hl,(SCRATCHA)
  jr ENSVER

; EditorEnsureRowReady

ENSROWRE:
  ld a,b
  ld (CURSCRRO),a
  call NAVCURCO
  ld c,a
  ld a,(COLUMNS)
  ld e,a
  ld d,0
  ld a,c
  or a
  jr nz,ENSHOR
  push hl
  sbc hl,de
  pop hl
  jr c,ENSNOHOR

; EditorEnsureHorizontal

ENSHOR:

; Keep the cursor in the final column:
; HOR = column-(width-1).

  dec de
  or a
  sbc hl,de
  ld (HOR),hl
  ld a,c
  sbc a,0
  ld (HORHIG),a
  ex de,hl
  jr ENSCOLRE

; EditorEnsureNoHorizontal

ENSNOHOR:
  xor a
  ld (HORHIG),a
  ld de,0
  ld (HOR),de

; EditorEnsureColumnReady

ENSCOLRE:
  ld a,l
  ld (CURSCRCO),a
  jp LAYTOPUP

; Render one visual cell in A when it
; lies in the horizontal viewport.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorRenderCell

RENCEL:
  ld (SCRATCHC),a
  ld a,(HORHIG)
  ld d,a
  ld a,(RENCOLHI)
  cp d
  jr c,RENCELAD
  jr nz,RENCELVI
  ld hl,(RENCOL)
  ld de,(HOR)
  push hl
  or a
  sbc hl,de
  pop hl
  jr c,RENCELAD

; EditorRenderCellVisible

RENCELVI:
  ld a,(COLUMNS)
  ld d,a
  ld a,(RENCOU)
  cp d
  jr nc,RENCELAD
  ld a,(SCRATCHC)
  call OUTBYT
  ld hl,(RENCOU)
  inc hl
  ld (RENCOU),hl

; EditorRenderCellAdvance

RENCELAD:
  ld hl,(RENCOL)
  inc hl
  ld (RENCOL),hl
  ld a,h
  or l
  ret nz
  ld a,(RENCOLHI)
  inc a
  ld (RENCOLHI),a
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

RENSTA:
  ld hl,(CURSOR)
  ld (DISLASCU),hl

; Measure the message and its separator
; by counting cells only.

  ld hl,$0100
  ld (RENCOU),hl
  call STAMES
  ld a,(RENCOU)
  ld (STAMESCE),a
  ld hl,FCB+1
  ld b,8
  call STACOU
  ld d,c
  ld hl,FCB+9
  ld b,3
  call STACOU
  ld a,c
  or a
  jr z,STAEXTRE
  inc c

; EditorStatusExtensionReady

STAEXTRE:

; D is the base length and C the
; extension with its dot. E is the
; number of base bytes shown, where 255
; shows them all.

  ld e,255
  ld a,(STAMESCE)
  or a
  jr z,STALAYPR
  ld b,a
  ld a,(COLUMNS)
  sub b
  ld b,a
  sub 7
  jr c,STANONAM
  sub c
  jr c,STANONAM
  jr z,STANONAM
  cp d
  jr nc,STALAYPR
  ld e,a

; EditorStatusLayoutPrefix

STALAYPR:
  ld d,1
  jr STALAYRE

; EditorStatusNoName

STANONAM:
  ld e,0
  ld a,b
  cp 6
  sbc a,a
  inc a
  ld d,a

; EditorStatusLayoutReady

STALAYRE:
  ld hl,STAPRE
  ld a,d
  or a
  jr nz,STAPRERE
  ld hl,STAPRE+5

; EditorStatusPrefixReady

STAPRERE:
  push de
  ex de,hl
  call STABEG
  pop de
  ld a,e
  or a
  jr z,STANAMDO
  ld hl,FCB+1
  ld b,8
  ld c,e
  call STANAMPA
  ld a,(FCB+9)
  cp ' '
  jr z,STANAMSP
  ld a,'.'
  rst $10
  ld hl,FCB+9
  ld b,3
  ld c,255
  call STANAMPA

; EditorStatusNameSpace

STANAMSP:
  ld a,' '
  rst $10

; EditorStatusNameDone

STANAMDO:
  ld a,(FLAGS)
  and FLADIR
  ld a,' '
  jr z,STADIRRE
  ld a,'*'

; EditorStatusDirtyReady

STADIRRE:
  rst $10
  ld a,(STAMESCE)
  or a
  jr nz,STAMESSH
  ld a,' '
  rst $10
  ld a,' '
  rst $10
  call STAPOSN
  jr STAHINCH

; EditorStatusMessageShown

STAMESSH:
  call STAMES

; EditorStatusHintsCheck

STAHINCH:

; Key hints appear only when they fit in
; the remaining cells.

  ld a,(COLUMNS)
  ld hl,RENCOU
  sub (hl)
  cp STAHINLE
  ld de,STAHIN
  call nc,STATEX
  jp STAFIL

; Count the non-space bytes among the B
; FCB name bytes at HL into C.
;@ROUTINE in B,HL out A,C,carry,zero clobbers sign,parity,halfCarry,B,HL
; EditorStatusCount

STACOU:
  ld c,0

; EditorStatusCountLoop

STACOULO:
  ld a,(hl)
  cp ' '
  jr z,STACOUSK
  inc c

; EditorStatusCountSkip

STACOUSK:
  inc hl
  djnz STACOULO
  ret

; Output at most C of the B FCB name
; bytes at HL, omitting padding spaces.
;@ROUTINE in B,C,HL out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusNamePart

STANAMPA:
  ld a,(hl)
  cp ' '
  jr z,STANAMSK
  ld a,c
  or a
  jr z,STANAMSK
  dec c
  ld a,(hl)
  push hl
  push bc
  rst $10
  pop bc
  pop hl

; EditorStatusNameSkip

STANAMSK:
  inc hl
  djnz STANAMPA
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

STAPOSN:
  ld a,'L'
  rst $10
  ld hl,(LAYTOPLI)
  ld a,(CURSCRRO)
  ld e,a
  ld d,0
  add hl,de
  inc hl
  xor a
  call STADEC24
  ld a,' '
  rst $10
  ld a,'C'
  rst $10
  ld hl,(LAYCOL)
  inc hl
  ld a,h
  or l
  ld a,(LAYCOL+2)
  jr nz,STAPOSC
  inc a

; EditorStatusPositionColumn

STAPOSC:
  jp STADEC24

; Output an unsigned 24-bit value in
; decimal without leading zeroes. The
; final units place is forced, so zero
; is rendered as "0". SCRATCHA/B hold
; the remaining low word/high byte and
; SCRATCHC+1 is the started flag.
;@ROUTINE in A,HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorStatusDecimal24

STADEC24:
  ld (SCRATCHA),hl
  ld (SCRATCHB),a
  xor a
  ld (SCRATCHC+1),a
  ld c,1
  ld de,34464
  call STADECPL
  ld c,0
  ld de,10000
  call STADECPL
  ld c,0
  ld de,1000
  call STADECPL
  ld c,0
  ld de,100
  call STADECPL
  ld c,0
  ld de,10
  call STADECPL
  ld a,1
  ld (SCRATCHC+1),a
  ld c,0
  ld de,1

; EditorStatusDecimalPlace

STADECPL:
  ld b,0

; EditorStatusDecimalSubtract

STADECLO:
  ld a,(SCRATCHB)
  ld hl,(SCRATCHA)
  or a
  sbc hl,de
  sbc a,c
  jr c,STADECDI
  inc b
  ld (SCRATCHA),hl
  ld (SCRATCHB),a
  jr STADECLO

; EditorStatusDecimalDigit

STADECDI:
  ld a,b
  or a
  jr nz,STADECOU
  ld a,(SCRATCHC+1)
  or a
  ret z

; EditorStatusDecimalOutput

STADECOU:
  ld a,b
  add a,'0'
  rst $10
  ld a,1
  ld (SCRATCHC+1),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusFill

STAFIL:
  ld a,(COLUMNS)
  ld hl,RENCOU
  cp (hl)
  jr z,STAFIL1
  ld a,' '
  rst $10
  jr STAFIL

; EditorStatusFilled

STAFIL1:
  ld de,REVOFF
  call OUTTEX
  jp POSCUR

;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusBegin

STABEG:
  push de
  ld de,CURPRE
  call OUTTEX
  ld a,(TEXROWS)
  inc a
  call OUTDEC
  ld de,STAPOS
  call OUTTEX
  ld hl,0
  ld (RENCOU),hl
  pop de
  jp STATEX

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusMessage

STAMES:
  ld a,(STATUS)
  or a
  ret z
  add a,a
  jr c,STASEAME
  cp STASAV*2
  ld de,STASAVTE
  jr z,STAMESTE
  cp STAFUL*2
  ld de,STAFULTE
  jr z,STAMESTE
  cp STADIS*2
  ld de,STADISTE
  jr z,STAMESTE
  cp STAUNNAM*2
  ld de,STAUNNTE
  jr z,STAMESTE
  cp STAERR*2
  jr z,STAMESE
  cp STASES*2
  ld de,STASEST
  jr z,STAMESTE
  cp STANOS*2
  ld de,STANOST
  jr z,STAMESTE
  cp STACHA*2
  ld de,STACHAT
  jr z,STAMESTE
  cp STAPRJ*2
  ld de,STAPRJT
  jr z,STAMESTE
  cp STASAVCO*2
  jr c,STAMESDO
  ld de,STASAVFA
  call STASEPTE
  ld a,(STATUS)
  or a
  push af
  rrca
  rrca
  rrca
  rrca
  call STAHEXNI
  pop af
  call STAHEXNI

; EditorStatusMessageDone

STAMESDO:
  ret

STAMESE:
  ld de,STASPT
  call STASEPTE
  jp STAERM

; EditorStatusMessageText

STAMESTE:
  jr STASEPTE

; EditorStatusSearchMessage

STASEAME:
  ld e,a
  ld d,0
  ld hl,STAFOUTE
  add hl,de
  ex de,hl

; Two separator cells after the dirty
; marker, then the text at DE.
;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusSeparatedText

STASEPTE:
  push de
  ld a,' '
  rst $10
  ld a,' '
  rst $10
  pop de
  jr STATEX

;@ROUTINE in DE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusText

STATEX:
  ld a,(de)
  or a
  ret z
  inc de
  push de
  rst $10
  pop de
  jr STATEX

; Output one status cell in A. Cells
; beyond the screen width are dropped. A
; nonzero high byte of RenderCount
; counts cells without output.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusByte

; RST 2's slot holds LD C,A and LD
; A,(COLUMNS), then jumps here.

STABYT:
  ld hl,RENCOU
  cp (hl)
  ret z
  inc (hl)
  inc hl
  ld a,(hl)
  or a
  ret nz
  ld a,c
  jp OUTBYT

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorStatusHexNibble

STAHEXNI:
  and $0F
  add a,'0'
  cp '9'+1
  jr c,STAHEXOU
  add a,7

STAHEXOU:
  rst $10
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorPositionCursor

POSCUR:
  ld a,(CURSCRRO)
  inc a
  ld (SCRATCHA),a
  ld a,(CURSCRCO)
  inc a
  ld (SCRATCHA+1),a
  ld a,(SCRATCHA)
  call OUTDEC
  ld a,';'
  call OUTBYT
  ld a,(SCRATCHA+1)
  call OUTDEC
  ld a,'H'
  jr OUTBYT

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorOutputDecimal

OUTDEC:
  ld b,0

; EditorOutputDecimalLoop

OUTDECLO:
  cp 10
  jr c,OUTDECRE
  sub 10
  inc b
  jr OUTDECLO

; EditorOutputDecimalReady

OUTDECRE:
  ld (SCRATCHC),a
  ld a,b
  or a
  jr z,OUTDECON
  add a,'0'
  call OUTBYT

; EditorOutputDecimalOnes

OUTDECON:
  ld a,(SCRATCHC)
  add a,'0'
  jr OUTBYT

;@ROUTINE in A out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorOutputByte

OUTBYT:
  ld e,a
  ld a,(TRMSHA)
  or a
  jp nz,TRMPUT
  ld c,6
  jp CALLBDOS

;@ROUTINE in DE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; EditorOutputText

OUTTEX:
  ld a,(de)
  cp '$'
  ret z
  inc de
  push de
  call OUTBYT
  pop de
  jr OUTTEX

; EditorScreenCodeEnd

SCRCODEN:
