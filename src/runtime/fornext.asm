; FOR and NEXT. Each active loop has a
; frame in the control arena, on the
; same chain as the GOSUB frames, so
; NEXT finds its loop by variable when
; it runs, as in Microsoft BASIC. A
; frame is 17 bytes:
;
;   +0  tag 2 for an f32 variable, 3
;       for an integer one
;   +1  the frame below, or 0
;   +3  the variable's cell
;   +5  the loop body's address
;   +7  the FOR's BASIC line
;   +9  the f32 limit
;   +13 the f32 step
;
; The imports are the console context,
; the transfer module's error raise,
; the control module's CT_NEXT, with
; CTLIMIT the word before it, the f32
; add, F32CMP and the integer
; conversions.

CTLIMIT   EQU   CT_NEXT-2
CTHEAD    EQU   RT_CTX+6

; Keep the f32 limit at HL in FORLTMP,
; because the step's expression may
; reuse its slot before FORPUSH runs.
; BC, DE, HL and the flags change.

FORLIM:
  ld de,FORLTMP
  ld bc,4        ; one f32 value
  ldir
  ret

; Push a FOR frame and run the body. HL
; is the variable's cell, DE the step's
; f32 slot, or zero for STEP 1, and the
; limit is in FORLTMP. The body is the
; code after the CALL, entered now for
; the first pass: the test is at NEXT.
; A frame for the same variable above
; the newest GOSUB is freed first, with
; every frame above it, as Microsoft
; BASIC does. No room is OUT OF MEMORY.
; Main registers change.

FORPUSHI:
  ld a,3         ; an integer variable
  jr FPTAG

; The same, for an f32 variable.

FORPUSH:
  ld a,2         ; an f32 variable

FPTAG:
  ld (FORTAG),a
  pop bc         ; the loop body
  ld (FORBODY),bc
  ld (FORVAR),hl
  ld a,d         ; the step's slot
  or e           ; STEP given?
  jr nz,FPSTEP
  ld de,FORONE   ; no: STEP 1

FPSTEP:
  ld (FORSTEP),de
  call FFIND     ; HL = its old frame
  jr c,FPROOM    ; none

; Free the old frame and all above it.

  ld (CT_NEXT),hl
  inc hl
  ld e,(hl)      ; the frame below
  inc hl
  ld d,(hl)      ; is the head now
  ld (CTHEAD),de

FPROOM:
  ld hl,(CT_NEXT)
  ld de,17       ; one FOR frame
  add hl,de
  jr c,FPFULL    ; past FFFFh
  ex de,hl       ; DE = its end
  ld hl,(CTLIMIT)
  or a           ; clear borrow
  sbc hl,de      ; inside the arena?
  jr c,FPFULL

; Fill the frame at CT_NEXT.

  ld hl,(CT_NEXT)
  ld a,(FORTAG)
  ld (hl),a      ; the tag
  inc hl
  ld bc,(CTHEAD)
  ld (hl),c      ; the frame below
  inc hl
  ld (hl),b
  inc hl
  ld bc,(FORVAR)
  ld (hl),c      ; the variable's cell
  inc hl
  ld (hl),b
  inc hl
  ld bc,(FORBODY)
  ld (hl),c      ; the body
  inc hl
  ld (hl),b
  inc hl
  ld bc,(RT_CTX)
  ld (hl),c      ; the FOR's line
  inc hl
  ld (hl),b
  inc hl
  ex de,hl       ; DE = limit field
  ld hl,FORLTMP
  ld bc,4        ; the limit
  ldir           ; into +9
  ld hl,(FORSTEP)
  ld bc,4        ; the step
  ldir           ; into +13

; An integer loop's limit and step are
; whole numbers, rounded down, as Level
; II's FOR converts them to the
; variable's type.

  ld a,(FORTAG)
  cp 3           ; an integer loop?
  jr nz,FPPUB
  ld hl,(CT_NEXT)
  ld de,9        ; the limit at +9
  add hl,de
  call FPFLR     ; the limit
  call FPFLR     ; the step at +13

; Publish the frame, then run the body.

FPPUB:
  ld hl,(CT_NEXT)
  ld (CTHEAD),hl
  ld de,17       ; one FOR frame
  add hl,de
  ld (CT_NEXT),hl
  ld hl,(FORBODY)
  jp (hl)        ; the first pass

; Round the f32 at HL down to a whole
; number in place, through FORCTMP, and
; step HL past it. Out of range is
; F32I16's error. Main registers change.

FPFLR:
  push hl        ; the field
  ld de,FORCTMP
  call F32I16    ; floored integer
  pop de
  push de        ; the field again
  ld hl,FORCTMP
  call I16F32    ; back to f32
  pop hl
  ld de,4        ; one f32 value
  add hl,de
  ret

FPFULL:
  ld hl,(RT_CTX)
  ld de,FOROOM   ; OUT OF MEMORY
  ld b,FOROOMN
  jp GORAIS      ; never returns

; NEXT for the variable whose cell is
; HL, or for the newest loop when HL is
; zero. Frames above the loop's are
; freed, and no such loop above the
; newest GOSUB is NEXT WITHOUT FOR. Add
; the step to the variable, and compare
; it with the limit. When the
; comparison's sign is the step's, the
; loop is done: free its frame and
; return. Otherwise make the FOR's line
; current and jump to the body,
; dropping the return.
; Main registers change.

FORNEXT:
  ld (FORVAR),hl
  call FFIND     ; HL = the FOR frame
  jp c,FNNONE
  ld (FORFRM),hl
  ld (CTHEAD),hl

; Free the frames above it.

  ld de,17       ; one FOR frame
  add hl,de
  ld (CT_NEXT),hl
  ld hl,(FORFRM)
  ld a,(hl)      ; its tag
  ld (FORTAG),a
  inc hl
  inc hl
  inc hl         ; the variable field
  ld e,(hl)      ; DE = the cell
  inc hl
  ld d,(hl)
  ld (FORVAR),de
  ld (FORCELL),de
  push hl        ; frame cursor, +4
  cp 3           ; an integer variable?
  jr nz,FNADD

; An integer works on an f32 copy in
; FORITMP, from here to the compare.

  ex de,hl       ; HL = its cell
  ld de,FORITMP
  ld (FORVAR),de
  call I16F32

FNADD:
  pop hl
  ld de,9        ; from +4 to +13
  add hl,de      ; the step
  ex de,hl
  ld hl,(FORVAR)
  xor a          ; add
  call F32BIN    ; variable += step
  ld a,(FORTAG)
  cp 3           ; an integer?
  jr nz,FNCOMP

; Store the sum back, floored. Out of
; range is F32I16's error.

  ld hl,FORITMP
  ld de,(FORCELL)
  call F32I16

; C = the comparison of the variable,
; or its f32 copy, with the limit: 1
; when greater, FFh when less and 0
; when equal.

FNCOMP:
  ld a,1         ; the > mask
  call FNCMP
  ld c,1         ; greater
  jr nz,FNSIGN
  ld a,4         ; the < mask
  call FNCMP
  ld c,$FF       ; less
  jr nz,FNSIGN
  ld c,0         ; equal

; B = the step's sign: 0 when it is
; zero (a zero exponent), 1 when
; positive and FFh when negative. The
; exponent is bit 7 of byte 2 and bits
; 0 to 6 of byte 3.

FNSIGN:
  ld hl,(FORFRM)
  ld de,15       ; the step's byte 2
  add hl,de
  ld a,(hl)
  and $80        ; exponent low bit
  ld b,a
  inc hl         ; byte 3
  ld a,(hl)
  and $7F        ; exponent high bits
  or b
  ld b,0         ; zero step
  jr z,FNTEST
  ld b,1         ; positive step
  bit 7,(hl)     ; the sign bit
  jr z,FNTEST
  ld b,$FF       ; negative step

; Done when they agree: past the limit
; going up, past it going down, or at
; it with a zero step.

FNTEST:
  ld a,c
  cp b           ; done?
  ld hl,(FORFRM)
  jr z,FNDONE
  ld de,7        ; to +7
  add hl,de      ; the FOR's line
  ld e,(hl)      ; is current again
  inc hl
  ld d,(hl)
  ld (RT_CTX),de
  dec hl
  dec hl         ; the body, +6
  ld d,(hl)
  dec hl
  ld e,(hl)      ; DE = the body
  pop hl         ; drop the return
  ex de,hl
  jp (hl)        ; the next pass

; Pop the frame and go on after NEXT.

FNDONE:
  ld (CT_NEXT),hl
  inc hl         ; the link at +1
  ld e,(hl)      ; DE = the frame below
  inc hl
  ld d,(hl)
  ld (CTHEAD),de
  ret            ; on after the NEXT

FNNONE:
  ld hl,(RT_CTX)
  ld de,FORNWF   ; NEXT WITHOUT FOR
  ld b,FORNWFN
  jp GORAIS      ; never returns

; Compare a copy of FORVAR's f32 value
; with the limit in the frame at
; FORFRM, using F32CMP's relation mask
; A. Return NZ when the relation holds.
; Main registers change.

FNCMP:
  push af        ; the mask
  ld hl,(FORVAR)
  ld de,FORCTMP
  ld bc,4        ; one f32 value
  ldir           ; F32CMP writes here
  ld hl,(FORFRM)
  ld de,9        ; to +9
  add hl,de      ; the limit
  ex de,hl
  ld hl,FORCTMP
  pop af
  call F32CMP    ; -1 or 0 in the copy
  ld a,(FORCTMP+3)
  or a           ; -1 has a nonzero top
  ret

; Find, among the FOR frames above the
; newest GOSUB, the newest one for the
; cell in FORVAR, or the newest of all
; when FORVAR is zero. Return HL at it
; and carry clear, or carry set when
; there is none. Main registers change.

FFIND:
  ld hl,(CTHEAD)

FFLOOP:
  ld a,h
  or l           ; no more frames?
  scf            ; none found
  ret z
  ld a,(hl)
  or 1           ; a FOR frame, tag 2
  cp 3           ; or 3?
  scf            ; else a GOSUB: none
  ret nz
  ld de,(FORVAR)
  ld a,d
  or e           ; any variable?
  ret z          ; carry clear from OR
  push hl        ; the frame
  inc hl
  inc hl
  inc hl         ; the variable field
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = its cell
  or a           ; clear borrow
  sbc hl,de      ; the same variable?
  pop hl
  ret z          ; found, carry clear
  inc hl
  ld e,(hl)      ; DE = the frame below
  inc hl
  ld d,(hl)
  ex de,hl
  jr FFLOOP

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
