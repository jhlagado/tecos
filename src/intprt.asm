; PRINT of a word. An item the range
; pipeline proves a word is computed in
; HL and shown by the integer printer,
; which a program that prints one gets
; in place of the slots, the f32
; conversion and the 1,044-byte decimal
; formatter group.

; Compile the PRINT item at XPSOURCE
; when it is a proven word: its value
; in HL, then CALL the printer and CALL
; RT_PRINT, six bytes. Then on through
; printEnd at the tail, dropping our
; return. Otherwise return with nothing
; emitted, for exprPnt's slots. Main
; registers change.

rngPnt:
  ld a,1         ; record
  ld (RGON),a    ; the flag
  dec a          ; zero
  ld (RGCOUNT),a    ; no records yet
  call xpSpan    ; HL, B = the rest
  call xpParse   ; A = its status
  ld c,a         ; the status
  xor a          ; zero
  ld (RGON),a    ; recording off
  or c           ; accepted?
  ret nz         ; no: the slots
  push hl        ; the tail
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  jr c,.pnno     ; not provable
  ld a,(RGCOUNT)    ; the count
  dec a          ; the value
  call rgFits    ; a word?
  call nc,rgAdmit   ; the checks
  jr c,.pnno     ; not provable
  call rgMark    ; truths in A
  call rgEmit    ; the value in HL
  ld a,1         ; the printer
  ld (MODIPR),a  ; is linked
  ld de,(NOUTIPR)   ; its address
  ld a,$CD       ; CALL it
  call emitW     ; emitted
  ld a,$CD       ; CALL RT_PRINT
  rst $08        ; emitted
  ld de,RT_PRINT    ; the console's
  call rtWord    ; relocated
  pop hl         ; the tail
  pop af         ; drop our return
  jp printEnd    ; the next item

.pnno:
  pop hl         ; drop the tail
  ret            ; the slots

; Copy the integer printer to POS when
; a PRINT uses it, its address in
; NOUTIPR and its one fixup moved by
; its distance from the compiler's own
; copy. Main registers change; IX and
; IY survive.

ipEmit:
  ld a,(MODIPR)  ; selected?
  or a           ; selected?
  ret z          ; no
  ld hl,(POS)    ; its address
  ld (NOUTIPR),hl   ; for the calls
  ld de,NIpr     ; our own copy
  or a           ; carry clear
  sbc hl,de      ; the distance
  ld (NDELTAS),hl   ; class 0
  push ix        ; kept
  push iy        ; kept
  ld hl,NIpr     ; the bytes
  ld bc,NIPLEN   ; all of them
  ld ix,NIp_Fix  ; one fixup
  ld iy,NDELTAS  ; its delta
  call nmStream  ; copied
  pop iy         ; back
  pop ix         ; back
  ret            ; done

; The integer printer, as a program
; holds it: HL's value shown as PRINT
; shows a number, a space or its sign,
; its digits and a space, at HL for B
; bytes, for RT_PRINT. The digits come
; from HL / 10 by 16 shifts, one at a
; time from the right. Its one fixup is
; the LD DE of its buffer's end. AF,
; BC, DE and HL change.

NIpr:
  ld de,NIpEnd   ; the trailing space
  ld bc,$0220    ; 2 bytes, a space
  bit 7,h        ; negative?
  jr z,.ipdig    ; no
  xor a          ; zero
  sub l          ; HL = -HL, 8000h
  ld l,a         ; as 32768
  sbc a,a        ; the borrow
  sub h          ; the high byte
  ld h,a         ; negated
  ld c,'-'       ; its sign

.ipdig:
  push bc        ; count and sign
  ld b,16        ; the bits
  xor a          ; no remainder

.ipdiv:
  add hl,hl      ; a bit up
  rla            ; into A
  cp 10          ; a ten?
  jr c,.ipnx     ; no
  sub 10         ; taken off
  inc l          ; a quotient bit

.ipnx:
  djnz .ipdiv    ; all 16
  pop bc         ; count and sign
  add a,'0'      ; the digit
  dec de         ; its place
  ld (de),a      ; stored
  inc b          ; counted
  ld a,h         ; more of HL?
  or l           ; more of HL?
  jr nz,.ipdig   ; the next digit
  dec de         ; the sign's place
  ld a,c         ; the sign
  ld (de),a      ; stored
  ex de,hl       ; HL = the text
  ret            ; B its length

          DB    0,0,0,0,0,0
NIpEnd:   DB    32
NIPLEN    EQU   $-NIpr

; Its fixup: class 0 at offset 1.

NIp_Fix:  DB    1,0

; STR$(V%), an integer scalar, as one
; value: LD HL,(V%), CALL the printer,
; DEC B for no trailing space, then LD
; DE,slot and CALL ST_MAKE, as STR$
; through the formatter makes it.
; Entered by JP from xpAtom with HL at
; the token. Any other form, or a DEF
; body, which may not make strings, is
; status 6, and the parser takes STR$
; as a function.

xpAStrI:
  ld a,(FNMODE)  ; in a DEF body?
  or a           ; in a DEF body?
  jr nz,.sino    ; then declined
  push hl        ; the token
  inc hl         ; past it
  ld a,(hl)      ; its bracket?
  cp '('         ; its bracket?
  jr nz,.sinx    ; no
  inc hl         ; past it
  call nameKey   ; DE = the name
  jr c,.sinx     ; not a name
  cp 1           ; an integer?
  jr nz,.sinx    ; no
  ld a,(hl)      ; after the name
  cp ')'         ; the bracket?
  jr nz,.sinx    ; something else
  inc hl         ; past it
  ld a,1         ; an integer
  call vCell     ; DE = its cell
  pop af         ; drop the token
  push de        ; the cell
  call xpATail   ; the tail
  call xpDVal    ; the free slot
  pop de         ; the cell
  ld a,$2A       ; LD HL,(cell)
  call emitW     ; emitted
  call setGo     ; errors, A = 1
  ld (MODSTR),a  ; ST_MAKE
  ld (MODIPR),a  ; the printer
  ld de,(NOUTIPR)   ; its address
  ld a,$CD       ; CALL it
  call emitW     ; emitted
  ld a,$05       ; DEC B
  rst $08        ; emitted
  ld de,(XPVALADR)  ; the slot
  call ldDew     ; LD DE,slot
  ld hl,(NOUTSTR)   ; strings
  ld de,SR_MAKE  ; ST_MAKE
  call callRel   ; CALL it
  ld a,1         ; a string
  jp xpAPubT     ; published

.sinx:
  pop hl         ; the token

.sino:
  ld a,6         ; declined
  jp xpCbRet     ; to the parser
