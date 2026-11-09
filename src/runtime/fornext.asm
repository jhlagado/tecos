; FOR and NEXT frames in the control
; arena. A frame is 17 bytes: tag 2, or
; 3 for an integer variable, the
; previous frame, the variable's cell,
; the body address, the FOR line, the
; f32 limit and the f32 step. RETURN
; already skips them. The imports are
; the console context, the transfer
; module's error raise, the control
; arena words, the binary arithmetic
; adapter, the comparison helper and the
; integer conversions.

CTLIMIT   EQU   CT_NEXT-2
CTHEAD    EQU   RT_CTX+6

; Keep the limit of the FOR being set
; up. HL points at its f32 value. Main
; registers change.

FORLIM:
  ld de,FORLTMP
  ld bc,4        ; one f32 value
  ldir           ; copied out of slot 0
  ret

; Push a FOR frame. HL is the variable's
; cell, DE the step value or zero for
; STEP 1, and the limit is in FORLTMP.
; The return address is the loop body,
; entered once now. An earlier frame for
; the same variable above the nearest
; GOSUB is discarded with everything
; above it, as Microsoft BASIC does. A
; full arena is OUT OF MEMORY. Main
; registers change.

FORPUSHI:
  ld a,3         ; an integer variable
  jr FPTAG

; The same for an f32 variable.

FORPUSH:
  ld a,2         ; an f32 variable

FPTAG:
  ld (FORTAG),a
  pop bc         ; the loop body
  ld (FORBODY),bc
  ld (FORVAR),hl
  ld a,d         ; step pointer
  or e           ; STEP given?
  jr nz,FPSTEP
  ld de,FORONE   ; default step 1

FPSTEP:
  ld (FORSTEP),de
  call FFIND     ; HL = matching frame
  jr c,FPROOM    ; none to replace

; Drop the old frame and all above it.

  ld (CT_NEXT),hl
  inc hl
  ld e,(hl)      ; its previous frame
  inc hl
  ld d,(hl)
  ld (CTHEAD),de

FPROOM:
  ld hl,(CT_NEXT)
  ld de,17       ; one FOR frame
  add hl,de
  jr c,FPFULL    ; address wraps
  ex de,hl       ; DE = new end
  ld hl,(CTLIMIT)
  or a           ; clear borrow
  sbc hl,de      ; room below the limit?
  jr c,FPFULL
  ld hl,(CT_NEXT)
  ld a,(FORTAG)
  ld (hl),a      ; FOR tag
  inc hl
  ld bc,(CTHEAD)
  ld (hl),c      ; previous frame
  inc hl
  ld (hl),b
  inc hl
  ld bc,(FORVAR)
  ld (hl),c      ; variable cell
  inc hl
  ld (hl),b
  inc hl
  ld bc,(FORBODY)
  ld (hl),c      ; body address
  inc hl
  ld (hl),b
  inc hl
  ld bc,(RT_CTX)
  ld (hl),c      ; FOR line
  inc hl
  ld (hl),b
  inc hl
  ex de,hl       ; DE = limit field
  ld hl,FORLTMP
  ld bc,4        ; f32 limit
  ldir
  ld hl,(FORSTEP)
  ld bc,4        ; f32 step
  ldir

; Publish the frame, then run the body.

  ld hl,(CT_NEXT)
  ld (CTHEAD),hl
  ld (CT_NEXT),de
  ld hl,(FORBODY)
  jp (hl)        ; body runs once now

FPFULL:
  ld hl,(RT_CTX)
  ld de,FOROOM   ; error text
  ld b,FOROOMN
  jp GORAIS      ; never returns

; NEXT for the variable at HL, or for
; the innermost FOR when HL is zero.
; Frames above the one found are
; discarded. The step is added, and the
; loop ends when comparing the variable
; with the limit gives the sign of the
; step; then the frame is popped and
; NEXT returns. Otherwise the FOR line
; becomes current and the body runs
; again. Main registers change.

FORNEXT:
  ld (FORVAR),hl
  call FFIND     ; HL = the FOR frame
  jp c,FNNONE
  ld (FORFRM),hl
  ld (CTHEAD),hl
  ld de,17       ; one FOR frame
  add hl,de
  ld (CT_NEXT),hl
  ld hl,(FORFRM)
  ld a,(hl)      ; its tag
  ld (FORTAG),a
  inc hl
  inc hl         ; variable field
  inc hl
  ld e,(hl)      ; variable cell
  inc hl
  ld d,(hl)
  ld (FORVAR),de
  ld (FORCELL),de
  push hl        ; frame cursor
  cp 3           ; an integer variable?
  jr nz,FNADD
  ex de,hl       ; HL = its cell
  ld de,FORITMP  ; work on an f32 copy
  ld (FORVAR),de
  call I16F32

FNADD:
  pop hl
  ld de,9        ; to frame+13
  add hl,de      ; step field
  ex de,hl
  ld hl,(FORVAR)
  xor a          ; add
  call F32BIN    ; variable += step
  ld a,(FORTAG)
  cp 3           ; store an integer?
  jr nz,FNCOMP
  ld hl,FORITMP
  ld de,(FORCELL)
  call F32I16    ; back, checked

FNCOMP:

; Compare a copy of the variable with
; the limit: greater gives 1, less FFh
; and equal 0.

  ld a,1         ; greater
  call FNCMP
  ld c,1         ; result if greater
  jr nz,FNSIGN
  ld a,4         ; less
  call FNCMP
  ld c,$FF       ; result if less
  jr nz,FNSIGN
  ld c,0         ; equal

; The step's sign: 0 for zero, 1 for
; positive and FFh for negative.

FNSIGN:
  ld hl,(FORFRM)
  ld de,15
  add hl,de      ; step bytes 2 and 3
  ld a,(hl)
  and $80        ; exponent low bit
  ld b,a
  inc hl
  ld a,(hl)
  and $7F        ; exponent high bits
  or b
  ld b,0         ; zero step
  jr z,FNTEST
  ld b,1         ; positive step
  bit 7,(hl)
  jr z,FNTEST
  ld b,$FF       ; negative step

FNTEST:
  ld a,c
  cp b           ; finished?
  ld hl,(FORFRM)
  jr z,FNDONE
  ld de,7        ; to frame+7
  add hl,de      ; FOR line field
  ld e,(hl)      ; FOR line
  inc hl
  ld d,(hl)
  ld (RT_CTX),de
  dec hl         ; body field
  dec hl
  ld d,(hl)      ; body high byte
  dec hl
  ld e,(hl)      ; body low byte
  pop hl         ; drop our return
  ex de,hl
  jp (hl)        ; run the body again

FNDONE:
  ld (CT_NEXT),hl
  inc hl         ; previous field
  ld e,(hl)
  inc hl
  ld d,(hl)      ; previous frame
  ld (CTHEAD),de
  ret            ; continue after NEXT

FNNONE:
  ld hl,(RT_CTX)
  ld de,FORNWF   ; error text
  ld b,FORNWFN
  jp GORAIS      ; never returns

; Compare a copy of the variable with
; the frame's limit using mask A. Return
; NZ when the relation holds. Main
; registers change.

FNCMP:
  push af        ; relation mask
  ld hl,(FORVAR)
  ld de,FORCTMP
  ld bc,4        ; one f32 value
  ldir           ; copy of the variable
  ld hl,(FORFRM)
  ld de,9        ; to frame+9
  add hl,de      ; limit field
  ex de,hl
  ld hl,FORCTMP  ; left value
  pop af
  call F32CMP    ; -1 or 0 in the copy
  ld a,(FORCTMP+3)
  or a           ; -1 has a nonzero top
  ret

; Find, among the FOR frames above the
; nearest GOSUB, the one for the cell in
; FORVAR, or the innermost one when
; FORVAR is zero. Return HL at it with
; carry clear, or carry set when none.
; Main registers change.

FFIND:
  ld hl,(CTHEAD)

FFLOOP:
  ld a,h
  or l           ; no more frames
  scf
  ret z
  ld a,(hl)
  or 1           ; FOR frames only
  cp 3           ; are tags 2 and 3
  scf
  ret nz         ; GOSUB ends the search
  ld de,(FORVAR)
  ld a,d         ; variable wanted
  or e           ; innermost wanted?
  ret z          ; carry clear from OR
  push hl        ; frame
  inc hl
  inc hl         ; variable field
  inc hl
  ld a,(hl)      ; frame's variable
  inc hl
  ld h,(hl)
  ld l,a
  or a
  sbc hl,de      ; same variable?
  pop hl
  ret z          ; found, carry clear
  inc hl         ; previous field
  ld e,(hl)
  inc hl
  ld d,(hl)      ; previous frame
  ex de,hl
  jr FFLOOP      ; examine it

FORONE:   DB    $00,$00,$80,$3F
FOROOM:   DB    "?OUT OF MEMORY ERROR"
          DB    " IN "
FOROOMN   EQU   $-FOROOM
FORNWF:   DB    "?NEXT WITHOUT FOR"
          DB    " ERROR IN "
FORNWFN   EQU   $-FORNWF
FORVAR:   DW    0
FORSTEP:  DW    0
FORBODY:  DW    0
FORFRM:   DW    0
FORCELL:  DW    0
FORTAG:   DB    0
FORITMP:  DS    4
FORLTMP:  DS    4
FORCTMP:  DS    4
