; Logical-character movement and
; visual-column mapping.

; EditorNavigationCodeStart

NAVCODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorMoveLeft

MOVELEFT:

  ld hl,(CURSOR)
  ld a,h
  or l
  jr z,BUFBOU
  dec hl
  push hl
  call BUFBYTAT
  pop hl
  cp 10
  jr nz,MOVLEFST
  ld a,h
  or l
  jr z,MOVLEFST
  dec hl
  push hl
  call BUFBYTAT
  pop hl
  cp 13
  jr z,MOVLEFST
  inc hl

; EditorMoveLeftStore

MOVLEFST:

  ld (CURSOR),hl
  jr NAVHORDO

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,DE,HL
; EditorMoveRight

MOVRIG:

  ld hl,(CURSOR)
  push hl
  call BUFBYTAT
  pop hl
  jr c,BUFBOU
  inc hl
  cp 13
  jr nz,MOVRIGST
  inc hl

; EditorMoveRightStore

MOVRIGST:

  ld (CURSOR),hl

; EditorNavigationHorizontalDone

NAVHORDO:

  ld a,(FLAGS)
  and $F9
  ld (FLAGS),a
  xor a
  ld (STATUS),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMoveUp

MOVEUP:

  call NAVPREVE
  ld hl,(CURSOR)
  call NAVLINST
  ld a,h
  or l
  jr z,BUFBOU
  dec hl
  call NAVLINST
  ld de,(DESCOL)
  ld a,(DESCOLHI)
  call NAVOFFFO
  ld (CURSOR),hl
  xor a
  ld (STATUS),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorMoveDown

MOVEDOWN:

  call NAVPREVE
  ld hl,(CURSOR)
  call NAVLINST
  call NAVNEXLI
  jp c,BUFBOU
  ld de,(DESCOL)
  ld a,(DESCOLHI)
  call NAVOFFFO
  ld (CURSOR),hl
  xor a
  ld (STATUS),a
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorNavigationPrepareVertical

NAVPREVE:

  ld a,(FLAGS)
  and FLADESVA
  jr nz,NAVVERRE
  call NAVCURCO
  ld (DESCOL),hl
  ld (DESCOLHI),a
  ld a,(FLAGS)
  or FLADESVA
  ld (FLAGS),a

; EditorNavigationVerticalReady

NAVVERRE:

  ld a,(FLAGS)
  and $FD
  ld (FLAGS),a
  ret

;@ROUTINE in HL out HL,carry,zero clobbers sign,parity,halfCarry,A,DE
; EditorNavigationLineStart

NAVLINST:

  call LAYFINLI
  ret nc
  ld a,h
  or l
  ret z

; EditorNavigationLineStartLoop

NAVLINS2:

  dec hl
  push hl
  call BUFBYTAT
  pop hl
  cp 10
  jr nz,NAVLINS1
  inc hl
  ret

; EditorNavigationLineStartContinue

NAVLINS1:

  ld a,h
  or l
  jr nz,NAVLINS2
  ret

;@ROUTINE in HL out HL,carry,zero clobbers sign,parity,halfCarry,A,DE
; EditorNavigationNextLine

NAVNEXLI:

  call LAYNEXLI
  ret z

; EditorNavigationNextLineScan

NAVNEXL1:
%IF PAGED

; TEDP searches each span for the LF
; with CPIR, where TED reads byte by
; byte. BC survives, as in TED.

  push bc
  call NAVNEXL3
  pop bc
  ret

NAVNEXL3:
  push hl
  call DOCREASP
  pop de
  ex de,hl
  ret c          ; EOF: HL there, carry.
  push hl
  push bc
  ex de,hl
  ld a,10
  cpir
  pop hl         ; The span's count.
  jr z,NAVNEXL2
  pop de
  add hl,de      ; Past the whole span.
  jr NAVNEXL3

; Found: HL after the LF.

NAVNEXL2:
  or a
  sbc hl,bc      ; Bytes taken.
  pop de
  add hl,de
  or a
  ret
%ELSE

  push hl
  call BUFBYTAT
  pop hl
  ret c
  inc hl
  cp 10
  jr nz,NAVNEXL1
  or a
  ret
%ENDIF

; Return the visual column
; in A:HL (24 bits).
;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry,BC,DE
; EditorNavigationCursorColumn

NAVCURCO:

  jp LAYCURC1

;@ROUTINE out A,HL,carry,zero clobbers sign,parity,halfCarry,BC,DE
; EditorNavigationCursorColumnScan

NAVCURC1:

  xor a
  ld (COLHIG),a
  ld hl,(CURSOR)
  ld (SCRATCHA),hl
  call NAVLINST
  ld de,0

; EditorNavigationColumnLoop

NAVCOLLO:

  push hl
  ld bc,(SCRATCHA)
  or a
  sbc hl,bc
  pop hl
  jr z,NAVCOLDO
  push hl
  push de
  call BUFBYTAT
  pop de
  pop hl
  jr c,NAVCOLDO
  cp 9
  jr z,NAVCOLTA
  inc de
  ld a,d
  or e
  jr nz,NAVCOLNE
  jr NAVCOLCA

; EditorNavigationColumnTab

NAVCOLTA:

  ex de,hl
  call NAVNEXTA
  ex de,hl
  jr nc,NAVCOLNE

; EditorNavigationColumnCarry

NAVCOLCA:

  ld a,(COLHIG)
  inc a
  ld (COLHIG),a

; EditorNavigationColumnNext

NAVCOLNE:

  inc hl
  jr NAVCOLLO

; EditorNavigationColumnDone

NAVCOLDO:

  ex de,hl
  ld a,(COLHIG)
  or a
  ret

; Advance the low word to the next tab
; stop. Carry reports a 16-bit wrap.
;@ROUTINE in HL out HL,carry,zero clobbers sign,parity,halfCarry,A
; EditorNavigationNextTab

NAVNEXTA:

  ld a,l
  or 7
  inc a
  ld l,a
  ret nz
  inc h
  ret nz
  scf
  ret

; Return the insertion offset on the
; line beginning at HL whose visual
; column is nearest to, but does not
; exceed, A:DE.
;@ROUTINE in A,DE,HL out HL,carry,zero clobbers sign,parity,halfCarry,A,BC,DE
; EditorNavigationOffsetForColumn

NAVOFFFO:

  ld (TARCOLHI),a
  xor a
  ld (COLHIG),a
  ld (SCRATCHA),de
  ld bc,0

; EditorNavigationOffsetLoop

NAVOFFLO:

  ld (SCRATCHC),hl
  push hl
  call BUFBYTAT
  pop hl
  ret c
  cp 10
  ret z
  cp 13
  ret z
  cp 9
  jr z,NAVOFFTA
  inc bc
  ld a,b
  or c
  jr nz,NAVOFFCO
  jr NAVOFFCA

; EditorNavigationOffsetTab

NAVOFFTA:

  ld h,b
  ld l,c
  call NAVNEXTA
  ld b,h
  ld c,l
  jr nc,NAVOFFCO

; EditorNavigationOffsetCarry

NAVOFFCA:

  ld a,(COLHIG)
  inc a
  ld (COLHIG),a

; EditorNavigationOffsetCompare

NAVOFFCO:

  ld a,(TARCOLHI)
  ld d,a
  ld a,(COLHIG)
  cp d
  jr c,NAVOFFT1
  jr nz,NAVOFFRE
  ld h,b
  ld l,c
  ld de,(SCRATCHA)
  or a
  sbc hl,de
  jr c,NAVOFFT1
  jr z,NAVOFFT1

; EditorNavigationOffsetReject

NAVOFFRE:

  ld hl,(SCRATCHC)
  ret

; EditorNavigationOffsetTake

NAVOFFT1:

  ld hl,(SCRATCHC)
  inc hl
  jr NAVOFFLO

; EditorNavigationCodeEnd

NAVCODEN:
