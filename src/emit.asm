; The code emitter. Every byte of the
; generated program goes through EMIT in
; both passes. Pass 1 only counts POS,
; so each address and the footer come
; from the same layout that pass 2
; writes. Pass 2 also stores the byte in
; OUTBUF and writes each full 128-byte
; record to the temporary. No image and
; no list of forward fixups is kept.

; The emission helpers here advance POS,
; and a full record is written through
; the BDOS, so IX, IY and the alternate
; registers may change. A failed write
; is IOERR, and code past FFFFh is
; CAPACITY. RST 1, 2, 3, 5 and 6 are
; EMIT, WORDOUT, EMITS, LDHLW and EMITW.

; The image is a JP to the console's
; START at 0100h, the application from
; 0103h, the selected runtime modules,
; the scalar cells and a ten-byte
; footer: BZ01, the image's end, the
; stack minimum of 768 bytes and
; START's address, all of which START
; checks before it runs the program.

; Begin a pass's image with a JP to the
; console's START, after the program.
; Its address comes from pass 1's
; console delta, so it is right in pass
; 2. Also start again the state the
; statement compilers carry through the
; program: the DATA chain, PRINT's space
; run, the INPUT and ELSE key count, the
; FN regions and DEFINT's letter table.
; AF, B, DE and HL change.

STARTJP:
  ld hl,0        ; no DATA yet
  ld (LASTDT),hl
  ld (PRSPACE),hl
  ld (INSTMT),hl
  xor a          ; no FN regions yet
  ld (FNACC),a
  ld hl,DEFTAB   ; every letter f32
  ld b,26

STDEFCLR:
  ld (hl),a
  inc hl
  djnz STDEFCLR
  ld a,$C3       ; JP START
  ld de,RTSTART  ; console template
  jp EMITRT      ; relocated target

; Append the selected runtime after the
; application: the console, transfer,
; control and the numeric groups, each
; relocated as it streams. Numeric code
; and control both use transfer, so any
; of them selects it. In pass 1 LIBGET
; only counts each module, and in pass
; 2 it is loaded and copied. The entry
; and footer addresses are set later in
; the pass, so pass 2 uses pass 1's,
; which match. Main and index registers
; change.

RUNTIME:
  ld a,(MODNUM)  ; numeric display
  ld b,a
  ld a,(MODMATH)
  or b           ; or arithmetic
  ld b,a
  ld a,(MODCTRL)
  or b           ; or control flow
  jr z,RTCON
  call SETGO     ; transfer selected

; The console template starts at 0100h
; with JP START, which STARTJP's JP
; stands in for. So its copy starts at
; offset 3, RFOOT, placed at POS.

RTCON:
  ld hl,(POS)
  ld de,$0103    ; template offset 3
  or a
  sbc hl,de      ; the console's delta
  ld (RTDELTA),hl

; START's last JP enters the numeric
; setup when arithmetic is used, else
; control's boot, else the program.

  ld hl,(NOUTAPP)
  ld a,(MODMATH)
  or a           ; arithmetic used?
  jr nz,RTENTRY1
  ld hl,$0103    ; the program itself
  ld a,(MODCTRL)
  or a           ; control used?
  jr z,RTENTRY1
  ld hl,(CTDELTA)
  ld de,CT_BOOT  ; control template
  add hl,de      ; relocated boot

; The entry word is a console fixup, so
; it is stored less the console delta,
; which the copy adds back.

RTENTRY1:
  ld de,(RTDELTA)
  or a           ; clear borrow
  sbc hl,de      ; biased entry address
  ld (RTENTW),hl
  ld hl,RL_CON   ; console module
  call LIBGET
  jr c,RTGO      ; pass1 has counted

; Patch the loaded copy's footer
; pointer, entry word and the arena's
; base that RST 6 restores, then
; relocate it. The base is not a fixup,
; as the template holds 0 there.

  push hl        ; console bytes
  ld de,RTPTR-3
  add hl,de      ; footer pointer word
  ld de,(FOOTADDR)
  ld (hl),e      ; pass 1's footer
  inc hl
  ld (hl),d
  pop hl
  push hl        ; console bytes
  ld de,RTENTRY-3
  add hl,de      ; entry word
  ld de,(RTENTW)
  ld (hl),e      ; biased entry
  inc hl
  ld (hl),d
  pop hl         ; console bytes
  push hl
  ld de,RT_EVB-3
  add hl,de      ; the base's word
  ld de,(NOUTEVL)
  ld (hl),e      ; the arena's base
  inc hl
  ld (hl),d
  pop hl         ; console bytes
  call RTCOPY    ; console relocated

RTGO:
  ld a,(MODGO)
  or a           ; transfer selected?
  jr z,RTNUM
  ld hl,(POS)    ; transfer base
  ld de,GOTOADDR
  or a
  sbc hl,de      ; less its origin
  ld (GODELTA),hl
  ld hl,RL_GO    ; transfer module
  call LIBGET    ; pass2 loads it
  call nc,RTCOPY
  ld a,(MODCTRL)
  or a           ; control selected?
  jr z,RTNUM
  ld hl,(POS)    ; control base
  ld de,CT_BOOT  ; control origin
  or a
  sbc hl,de      ; less its origin
  ld (CTDELTA),hl
  ld hl,RL_CT    ; control module
  call LIBGET    ; pass2 loads it
  call nc,RTCOPY

; Control's boot ends with a jump to its
; own end. Continue to the application.

  ld a,$C3       ; JP application
  ld de,$0103
  rst $30

RTNUM:
  ld hl,(POS)    ; numeric groups next
  call NLAYOUT   ; bind selected layout
  jp NUMPREF     ; emit those groups

; Stream the BC module bytes at HL with
; the fixup table at IX, which LIBGET
; gives, adding the console, transfer
; and control deltas from RTDELTA on.
; IY survives. Main registers change.

RTCOPY:
  push iy        ; caller's IY
  ld iy,RTDELTA  ; console, transfer,
  call NMSTREAM  ; control deltas
  pop iy
  ret

; Emit word DE plus a module's delta:
; RTWORD for a console address, GOWORD
; for transfer and CTWORD for control.
; In pass 1 a delta may still be zero,
; but the length is the same. Registers
; other than AF survive.

RTWORD:
  push hl
  push de        ; caller's word
  ld hl,(RTDELTA)
  jr DWORD

GOWORD:
  push hl
  push de        ; caller's word
  ld hl,(GODELTA)
  jr DWORD

CTWORD:
  push hl
  push de        ; caller's word
  ld hl,(CTDELTA)

DWORD:
  add hl,de      ; relocated address
  ex de,hl
  rst $10        ; two bytes
  pop de
  pop hl         ; caller state
  ret

; Emit the source record: RST 1 and the
; line word for a line's first
; statement, three bytes, or RST 2, the
; line word and the statement byte for
; a later one, four. The helper reads
; them and returns past them. STMTID
; then counts on. A statement past 255
; is CAPACITY. AF, BC and HL survive
; token dispatch; DE changes.

GENCTX:
  push af        ; token and flags
  push hl        ; source body cursor
  ld de,(STMTID)
  ld a,d
  or a           ; past 255?
  jp nz,CAPACITY
  or e           ; the line's first?
  ld a,$CF       ; RST 1
  jr z,GENCTXR
  ld a,$D7       ; RST 2

GENCTXR:
  rst $08
  ld de,(NUMBER)
  rst $10        ; inline BASIC line
  ld de,(STMTID)
  ld a,e
  or a           ; statement 0?
  jr z,GENCTXN
  rst $08        ; the statement byte

GENCTXN:
  inc de         ; next statement
  ld (STMTID),de
  pop hl         ; source body cursor
  pop af         ; token and flags
  ret

; Emit RST 4, the inline print, then
; the length and the literal bytes. The
; helper returns past the inline bytes.
; Empty text still emits the RST and a
; zero length.
; LITPTR may point into LINEBUF, which
; output record writes leave alone.
; AF, BC, DE and HL change.

GENLIT:
  ld a,$E7       ; RST 4
  rst $08
  ld a,(LITLEN)
  rst $08        ; inline length
  ld hl,(POS)
  ld (STRADDR),hl
  jr LITBYTES    ; inline text

; Emit JP past the literal, then its
; LITLEN bytes from LITPTR, in the
; source line, and leave the bytes'
; address in STRADDR.
; CAPACITY if they pass the top of
; memory. AF, B, DE and HL change.

LITJP:
  ld a,$C3       ; JP past the text
  rst $08
  ld hl,(POS)    ; at the JP's word
  inc hl
  inc hl         ; the text follows it
  ld (STRADDR),hl
  ld a,(LITLEN)
  ld e,a
  ld d,0
  call MADD      ; past the text
  ex de,hl       ; the JP's target
  rst $10

LITBYTES:
  ld a,(LITLEN)
  or a           ; no text to copy?
  ret z
  ld b,a
  ld hl,(LITPTR)

; Emit the B bytes at HL, B nonzero. HL
; ends past them and B is zero. AF
; changes.

EMITHB:
  ld a,(hl)
  rst $08        ; the byte as it is
  inc hl
  djnz EMITHB
  ret

; Emit DE, low byte first, for RST 2.
; Registers other than AF survive, and
; A ends as the high byte.

WORDOUT:
  ld a,e         ; low byte comes first
  rst $08
  ld a,d         ; then the high byte
  jp EMIT

; Close the image: the program's final
; JP to the runtime exit, then the
; runtime, the scalar cells and the
; footer. Sets APPXIT, FOOTADDR and
; IMGEND. CAPACITY unless the image and
; 768 bytes of stack fit below the top
; of the TPA, at 0006h, with no wrap.
; Main and index registers change.

ENDIMAGE:

; A false IF on the last line jumps to
; the exit JP below.

  ld hl,(POS)
  ld (APPXIT),hl
  ld a,$C3       ; JP RT_EXIT
  ld de,RT_EXIT
  call EMITRT
  call CALLSUP   ; CALL's support
  call RUNTIME   ; selected modules
  call VCELLS    ; append scalar cells
  ld hl,(POS)    ; the footer's address
  ld (FOOTADDR),hl
  ld de,10       ; its ten bytes
  add hl,de
  jp c,CAPACITY  ; past FFFFh
  ld (IMGEND),hl
  ld de,768      ; the stack minimum
  add hl,de
  jp c,CAPACITY  ; past FFFFh
  ex de,hl
  ld hl,(6)
  or a
  sbc hl,de      ; room below the BDOS?
  jp c,CAPACITY
  ld hl,MAGIC
  ld b,4         ; BZ01

MAGOUT:
  ld a,(hl)
  rst $08
  inc hl
  djnz MAGOUT    ; four signature bytes
  ld de,(IMGEND)
  rst $10        ; the image's end
  ld de,768
  rst $10        ; the stack minimum
  ld de,RTSTART
  jp RTWORD      ; START's address

; Select the transfer module, which
; holds the error raise. A changes.

SETGO:
  ld a,1
  ld (MODGO),a
  ret

; Emit the address of entry DE of the
; 16-bit conversions, relocated with
; them. AF, DE and HL change.

I16WORD:
  ld hl,(NOUTI16)
  add hl,de      ; relocated
  ex de,hl
  rst $10        ; the word
  ret

; DE = POS plus A, the address A bytes
; on in the program. AF and HL change.

POSFWD:
  ld hl,(POS)
  ld e,a
  ld d,0         ; DE = A
  add hl,de
  ex de,hl
  ret

; Select the arrays, control and
; transfer modules: an array's block is
; above the control arena, and its
; errors go through transfer. A is 1.

SETARR:
  call SETCTRL
  ld (MODARR),a  ; the array module
  ret

; Select control and transfer, for FOR
; and GOSUB frames. A is 1.

SETCTRL:
  call SETGO
  ld (MODCTRL),a
  ret

; Call BDOS function C with DE and
; return its result in A, with Z when
; it is FFh, the failure of an open,
; close, make or rename. All registers
; may change.

BDOSFF:
  call 5
  cp $FF         ; failure?
  ret

; Emit LD HL,nn for RST 5, or LD DE,nn
; from LDDEW, with nn the word DE, as
; EMITW does.

LDHLW:
  ld a,$21       ; LD HL,word
  jr EMITW

LDDEW:
  ld a,$11       ; LD DE,word

; Emit opcode A, then the word DE, for
; RST 6. Registers other than AF
; survive.

EMITW:
  rst $08
  jp WORDOUT

; Emit a CALL to HL plus DE: the entry
; at offset DE in the group placed at
; HL, such as NOUTSTR. AF changes, DE
; ends as the target and HL as the old
; DE.

CALLREL:
  ld a,$CD       ; CALL
  rst $08
  add hl,de      ; relocated entry
  ex de,hl
  jp WORDOUT

; Emit opcode A, then the word DE moved
; as a console address, as RTWORD does.
; EMITGO and EMITCT do the same for
; transfer and control. Registers other
; than AF survive.

EMITRT:
  rst $08        ; the opcode
  jp RTWORD

EMITGO:
  rst $08        ; the opcode
  jp GOWORD

EMITCT:
  rst $08        ; the opcode
  jp CTWORD

; Emit the bytes inline after the RST 3,
; a count from 1 to 255 and then the
; bytes, and return past them. Registers
; other than AF survive.

EMITS:
  ex (sp),hl     ; HL = the count
  push bc
  ld b,(hl)      ; bytes to emit

EMSNEXT:
  inc hl
  ld a,(hl)      ; the next byte
  rst $08
  djnz EMSNEXT
  inc hl         ; past the last
  pop bc
  ex (sp),hl     ; return past them
  ret

; Emit byte A, for RST 1: advance POS,
; and in pass 2 store the byte in OUTBUF
; and write the record once it holds
; 128. POS wrapping to 0, a byte at
; FFFFh, is CAPACITY. All registers and
; flags survive but those the BDOS
; changes.

EMIT:
  push af        ; preserve caller state
  push bc
  push de
  push hl

; A is needed for the tests, so the
; byte waits in OUTCHAR.

  ld (OUTCHAR),a
  ld hl,(POS)    ; next output address
  inc hl
  ld (POS),hl
  ld a,h
  or l           ; past FFFFh?
  jp z,CAPACITY
  ld a,(PASS)
  cp 2           ; pass2 writes bytes
  jr nz,EMITRET

OUTSTORE:
  ld a,(OUTIDX)  ; bytes in the record
  ld e,a
  ld d,0
  ld hl,OUTBUF
  add hl,de      ; the byte's place
  ld a,(OUTCHAR)
  ld (hl),a      ; the byte, stored
  ld a,(OUTIDX)
  inc a
  cp 128         ; the record full?
  jr z,EMITFULL
  ld (OUTIDX),a
  jr EMITRET

EMITFULL:
  call FLUSH     ; write it

EMITRET:
  pop hl
  pop de
  pop bc
  pop af         ; caller byte and flags
  ret

; Write OUTBUF to the temporary through
; OUTFCB: a full record, or PUBLISH's
; last one, then empty OUTBUF and zero
; it, so that last record ends in zeros.
; A write failure is IOERR. The DMA is
; left at OUTBUF. All registers may
; change.

FLUSH:
  ld de,OUTBUF
  call SETDMA    ; select DMA record
  ld de,OUTFCB
  ld c,21        ; sequential write
  call 5
  or a           ; only zero is written
  jp nz,IOERR
  xor a          ; record now empty
  ld (OUTIDX),a
  ld hl,OUTBUF
  ld b,128       ; zero next record

CLEAROUT:
  ld (hl),a
  inc hl
  djnz CLEAROUT
  ret

; Set the DMA to DE for a disk record,
; and turn the progress mark on the
; first record and every eighth after
; it, so that a long compile
; shows that it is working. The mark is
; |, /, - or \ in turn, then a
; backspace, so the cursor stays on it
; and the next mark or message covers
; it. Marks go straight to the console
; through BDOS function 6, so THOR.ERR
; never holds one. The loader shows |
; first, so the marks here start at /.
; All main registers may change.

SETDMA:
  ld a,(TICKS)   ; records so far
  inc a
  ld (TICKS),a
  and 7          ; the first of eight?
  cp 1
  jr nz,SETDMAX
  push de        ; the DMA address
  ld a,(TICKS)
  rrca           ; eighths
  rrca
  rrca
  and 3          ; which mark
  ld e,a
  ld d,0
  ld hl,MARKS    ; its character
  add hl,de
  ld e,(hl)      ; the mark
  call CONOUT
  ld e,8         ; then a backspace
  call CONOUT
  pop de         ; the DMA address

SETDMAX:
  ld c,26        ; BDOS set DMA
  jp 5

; Send E to the console through BDOS
; function 6. All registers may change.

CONOUT:
  ld c,6         ; direct console I/O
  jp 5

; The four progress marks.

MARKS:    DB    47,45,92,124
