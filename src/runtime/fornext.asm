; FOR and NEXT. Each active loop has a
; frame in the control arena, on the
; same chain as the GOSUB frames, so
; NEXT finds its loop by variable when
; it runs, as in Microsoft BASIC. A
; frame is 28 bytes:
;
;   +0  tag 2 for an f32 variable, 3
;       for an integer one
;   +1  the frame below, or 0
;   +3  the variable's cell
;   +5  the loop body's address
;   +7  the FOR's BASIC line
;   +9  the limit
;   +13 the step
;   +17 1 when an f32 loop is counted
;       in 16 bits, else 0
;   +18 the count, limit and step as
;       signed words
;   +24 the f32 value NEXT last gave
;       the variable
;
; An f32 loop's limit and step are f32
; values. An integer loop's are signed
; words in the first two bytes of each
; field, so its NEXT is 16-bit work.
;
; An f32 loop whose start, limit and
; step are whole numbers within 32767
; is counted in 16 bits as well. NEXT
; adds and compares the count and
; stores it in the variable as an f32.
; If the program has changed the
; variable since, or the count would
; pass 32767, the loop goes back to f32
; arithmetic for good.
;
; The imports are the console context,
; the transfer module's error raise,
; the control module's CT_NEXT, with
; CTLIMIT the word before it, the f32
; add, F32CMP and F32I16.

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

; A FOR whose integer variable has its
; start already, as BAZC's code makes
; it from integer values: the limit a
; word in DE, and BC the step's f32
; slot, or zero for STEP 1. HL is the
; variable's cell. As FORPUSHI, with no
; f32 limit to convert. Main registers
; change.

FORPUSHW:
  ld (FORLTMP),de   ; the limit
  ld a,b
  or c           ; STEP given?
  ld a,2         ; no: words both
  ld de,FORWONE  ; STEP 1, a word
  jr z,FPIW
  ld d,b
  ld e,c         ; the step's slot
  ld a,1         ; the limit a word
  jr FPIW

; A FOR whose integer variable runs
; from a constant to a constant limit,
; STEP 1. The CALL is followed by the
; variable's cell, its start as a word
; and the limit's four f32 bytes, then
; the body. Store the start, keep the
; limit and run on into FORPUSHI, as
; the long form does. Main registers
; change.

FORCONST:
  pop hl         ; the inline words
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the cell
  inc hl
  ld a,(hl)
  ld (de),a      ; the start's low byte
  inc hl
  inc de
  ld a,(hl)
  ld (de),a      ; and its high byte
  inc hl         ; HL = the limit
  dec de
  push de        ; the cell
  call FORLIM    ; HL = the body
  ex (sp),hl     ; HL = the cell
  ld de,0        ; STEP 1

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
  xor a          ; f32 limit and step

FPIW:
  ld (FORLW),a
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
  ld de,28       ; one FOR frame
  add hl,de
  jp c,FPFULL    ; past FFFFh
  ex de,hl       ; DE = its end
  ld hl,(CTLIMIT)
  or a           ; clear borrow
  sbc hl,de      ; inside the arena?
  jp c,FPFULL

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
  xor a
  ld (de),a      ; +17: not counted

; An integer loop's limit and step
; become signed words, rounded down, as
; Level II's FOR converts them to the
; variable's type. An f32 loop is
; counted if it can be.

  ld a,(FORTAG)
  cp 3           ; an integer loop?
  jr nz,FPF32
  ld a,(FORLW)
  cp 2           ; words both?
  jr z,FPPUB
  ld hl,(CT_NEXT)
  ld de,9        ; the limit at +9
  add hl,de
  or a           ; the limit an f32?
  jr z,FPFLIM
  ld de,4        ; no: the step's
  add hl,de      ; field, +13
  jr FPFSTP

FPFLIM:
  call FPFLR     ; the limit

FPFSTP:
  call FPFLR     ; the step at +13
  jr FPPUB

FPF32:
  call FPCOUNT   ; counted if whole

; Publish the frame, then run the body.

FPPUB:
  ld hl,(CT_NEXT)
  ld (CTHEAD),hl
  ld de,28       ; one FOR frame
  add hl,de
  ld (CT_NEXT),hl
  ld hl,(FORBODY)
  jp (hl)        ; the first pass

; Round the f32 at HL down to a signed
; word, stored over its first two bytes,
; and step HL past the field. Out of
; range is F32I16's error. Main
; registers change.

FPFLR:
  push hl        ; the field
  ld d,h
  ld e,l         ; converted in place
  call F32I16    ; the floored word
  pop hl
  ld de,4        ; one field
  add hl,de
  ret

; Make the f32 frame at CT_NEXT a
; counted one when the variable, the
; limit and the step are all whole
; numbers within 32767. Main registers
; change.

FPCOUNT:
  ld hl,(FORVAR)
  call FPWHOLE   ; the start
  ret c
  ld (FORSH),de
  ld hl,(CT_NEXT)
  ld de,9        ; the limit at +9
  add hl,de
  call FPWHOLE
  ret c          ; not whole
  ld (FORIL),de
  ld hl,(CT_NEXT)
  ld de,13       ; the step at +13
  add hl,de
  call FPWHOLE
  ret c          ; not whole
  ld (FORIS),de
  ld hl,(CT_NEXT)
  ld de,17       ; the mark at +17
  add hl,de
  ld (hl),1      ; counted
  inc hl
  ex de,hl       ; DE = the words, +18
  ld hl,FORSH
  ld bc,6        ; count, limit, step
  ldir
  ld hl,(FORVAR)
  ld bc,4        ; the value it has
  ldir           ; into +24
  ret

; Return carry clear and DE the value
; when the f32 at HL is a whole number
; from -32767 to 32767, or carry set.
; An exponent of 142 or more, 32768 and
; up, is refused before F32I16 could
; raise an error. Main registers
; change.

FPWHOLE:
  push hl        ; the value
  inc hl
  inc hl
  ld a,(hl)
  rla            ; exponent bit 0
  inc hl
  ld a,(hl)
  adc a,a        ; A = the exponent
  pop hl
  cp 142         ; 32768 or more?
  ccf
  ret c
  push hl        ; the value again
  ld de,FORWRD
  call F32I16    ; rounded down
  ld hl,FORWRD
  ld de,FORCTMP
  call I16F32    ; and back to f32
  pop hl
  ld de,FORCTMP
  ld b,4         ; the same four bytes?

FPWSAME:
  ld a,(de)
  cp (hl)        ; whole if they match
  scf
  ret nz         ; carry: not whole
  inc hl
  inc de
  djnz FPWSAME   ; all four match
  ld de,(FORWRD)
  or a           ; carry clear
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
; dropping the return. An integer
; variable going out of range is
; ILLEGAL QUANTITY. Main registers
; change.

FORNEXT:

; The usual case first: the newest
; frame is an integer loop, for this
; variable or for NEXT alone, and its
; step is positive. The sum is stored,
; and the loop goes on while the limit
; less the sum is not negative.
; Anything else takes the general path,
; with the cell asked, or the newest
; loop's, which FFIND finds the same.

  ex de,hl       ; DE = the cell asked
  ld hl,(CTHEAD)    ; the newest frame
  ld a,h
  or l           ; any?
  jr z,FNGB
  ld a,(hl)      ; its tag
  cp 3           ; an integer loop?
  jr nz,FNGB
  inc hl
  inc hl
  inc hl         ; its cell, +3
  ld a,d
  or e           ; NEXT alone?
  jr z,FNFC      ; then any loop
  ld a,(hl)
  cp e           ; this variable's?
  jr nz,FNGB
  inc hl
  ld a,(hl)      ; its high byte
  dec hl
  cp d           ; and its high byte?
  jr nz,FNGB

FNFC:
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = its cell, +4
  ld bc,10       ; to +14
  add hl,bc      ; the step's high byte
  ld a,(hl)
  dec hl         ; +13
  or a           ; negative?
  jp m,FNGB
  ld b,a
  ld c,(hl)      ; BC = the step
  or c           ; zero?
  jr z,FNGB
  push hl        ; the step's field
  ex de,hl       ; HL = the cell
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the variable
  ex de,hl       ; DE = its high byte
  or a           ; no carry in
  adc hl,bc      ; plus the step
  pop bc         ; BC = +13, flags kept
  jp pe,FNIOVF   ; past 32767
  ex de,hl       ; DE = the sum
  ld (hl),d      ; stored back
  dec hl
  ld (hl),e
  ld h,b
  ld l,c         ; HL = +13
  dec hl
  dec hl
  dec hl         ; +10, the limit's
  ld a,(hl)      ; high byte
  dec hl         ; +9
  ld c,(hl)
  ld b,a         ; BC = the limit
  push hl        ; +9
  ld h,b
  ld l,c         ; HL = the limit
  or a           ; no borrow in
  sbc hl,de      ; limit - sum
  pop hl         ; +9, flags kept
  jp pe,FNFV     ; the sign turned
  jp m,FNFDONE   ; below the sum: done

; On: the FOR's line is current again,
; and the body runs.

FNFON:
  dec hl         ; +8
  ld d,(hl)
  dec hl         ; +7, the FOR's line
  ld e,(hl)
  ld (RT_CTX),de
  dec hl         ; +6
  ld d,(hl)
  dec hl         ; +5, the body
  ld e,(hl)
  pop hl         ; drop the return
  ex de,hl
  jp (hl)        ; the next pass

FNFV:
  jp m,FNFON     ; above it after all

FNFDONE:
  ld hl,(CTHEAD)    ; the loop's frame
  jp FNDONE      ; the loop is done

FNGB:
  ld (FORVAR),de    ; the cell asked

; The general path.

FNGEN:
  call FFIND     ; HL = the FOR frame
  jp c,FNNONE
  ld (FORFRM),hl
  ld (CTHEAD),hl

; Free the frames above it.

  ld de,28       ; one FOR frame
  add hl,de
  ld (CT_NEXT),hl
  ld hl,(FORFRM)
  ld a,(hl)      ; its tag
  inc hl
  inc hl
  inc hl         ; the variable field
  ld e,(hl)      ; DE = the cell
  inc hl
  ld d,(hl)
  ld (FORVAR),de
  cp 3           ; an integer variable?
  jp nz,FNF32

; An integer loop: BC = the limit and
; DE = the step, both signed words.

  ld de,5        ; from +4 to +9
  add hl,de
  ld c,(hl)      ; the limit
  inc hl
  ld b,(hl)
  inc hl
  inc hl
  inc hl         ; the step, at +13
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(FORVAR)
  ld a,(hl)      ; the variable
  inc hl
  ld h,(hl)
  ld l,a
  or a           ; no carry in
  adc hl,de      ; variable += step
  jp pe,FNIOVF   ; out of range
  push de        ; the step
  ex de,hl       ; DE = the sum
  ld hl,(FORVAR)
  ld (hl),e      ; stored back
  inc hl
  ld (hl),d
  ex de,hl

; A counted f32 loop joins here, with
; the sum in HL, the limit in BC and
; the step on the stack.

FNISUB:
  or a           ; no borrow in
  sbc hl,bc      ; sum - limit
  pop de         ; flags are kept

; C = the signed comparison. A set sign
; means less, unless the subtraction
; overflowed, which turns it around.

  ld c,0         ; equal
  jr z,FNISTEP
  ld c,1         ; greater
  jp pe,FNIFLIP
  jp p,FNISTEP
  ld c,$FF       ; less
  jr FNISTEP

FNIFLIP:
  jp m,FNISTEP   ; greater after all
  ld c,$FF       ; less

; B = the step's sign: 0, 1 or FFh.

FNISTEP:
  ld a,d
  or e           ; a zero step?
  ld b,0
  jp z,FNTEST
  ld b,1         ; positive
  bit 7,d
  jp z,FNTEST
  ld b,$FF       ; negative
  jp FNTEST

; Past 32767 or below -32768: raise
; ILLEGAL QUANTITY by converting a
; value F32I16 must refuse.

FNIOVF:
  ld hl,FORBIG
  ld de,FORCTMP
  jp F32I16      ; never returns

; An f32 loop. A counted one whose
; variable still holds the value NEXT
; last gave it adds and compares the
; count, then stores it as an f32.

FNF32:
  push hl        ; frame cursor, +4
  ld de,13
  add hl,de      ; the mark at +17
  ld a,(hl)
  pop hl
  or a           ; counted?
  jr z,FNADD
  ld hl,(FORFRM)
  ld de,24       ; the last value
  add hl,de
  ld de,(FORVAR)
  ld b,4         ; four bytes

FNCSAME:
  ld a,(de)
  cp (hl)        ; changed by the body?
  jr nz,FNCDROP
  inc hl
  inc de
  djnz FNCSAME   ; all four match
  ld hl,(FORFRM)
  ld de,18       ; the words at +18
  add hl,de
  ld e,(hl)      ; DE = the count
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)      ; BC = the limit
  inc hl
  ld b,(hl)
  inc hl
  push bc
  ld c,(hl)      ; BC = the step
  inc hl
  ld b,(hl)
  ld (FORIS),bc
  ex de,hl       ; HL = the count
  or a           ; no carry in
  adc hl,bc      ; count += step
  pop bc         ; the limit
  jp pe,FNCDROP  ; past 32767
  ld (FORSH),hl
  push bc
  ex de,hl       ; DE = the sum
  ld hl,(FORFRM)
  ld bc,18
  add hl,bc
  ld (hl),e      ; the new count
  inc hl
  ld (hl),d
  ld hl,FORSH    ; the sum's word
  ld de,(FORVAR)
  call I16F32    ; the variable's value
  ld hl,(FORFRM)
  ld de,24
  add hl,de
  ex de,hl       ; DE = the last value
  ld hl,(FORVAR)
  ld bc,4        ; kept for next time
  ldir
  pop bc         ; the limit
  ld hl,(FORIS)
  push hl        ; the step
  ld hl,(FORSH)  ; the sum
  jp FNISUB

; Back to f32 arithmetic for the rest
; of this loop.

FNCDROP:
  ld hl,(FORFRM)
  ld de,17       ; the mark at +17
  add hl,de
  ld (hl),0      ; no longer counted
  ld de,-13
  add hl,de      ; frame cursor, +4

FNADD:
  ld de,9        ; from +4 to +13
  add hl,de      ; the step
  ex de,hl
  ld hl,(FORVAR)
  xor a          ; add
  call F32BIN    ; variable += step

; One comparison settles it, chosen by
; the step's sign: past the limit going
; up, past it going down, or at it with
; a zero step. The step's exponent is
; bit 7 of byte 2 and bits 0 to 6 of
; byte 3, and zero for a zero step.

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
  ld a,2         ; zero: the = mask
  jr z,FNMASK
  ld a,1         ; positive: the >
  bit 7,(hl)     ; the sign bit
  jr z,FNMASK
  ld a,4         ; negative: the <

FNMASK:
  call FNCMP     ; NZ: the loop is done
  ld bc,0        ; so that C = B
  jr nz,FNTEST
  inc c          ; or they differ

; Done when C and B agree: for an
; integer loop, the comparison's sign
; and the step's.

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
FORWONE:  DB    1,0,0,0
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
FORTAG:   DB    0
FORLW:    DB    0
FORSH:    DW    0
FORIL:    DW    0
FORIS:    DW    0
FORWRD:   DW    0
FORBIG:   DB    $00,$00,$80,$47
FORLTMP:  DS    4
FORCTMP:  DS    4
