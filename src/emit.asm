; One byte path for counting and output.
; Literal addresses and footer fields
; come from the same layout in each
; scan. The compiler streams records
; instead of retaining an application
; image or forward-fixup list.

; Begin the image with a JP to the
; runtime startup, which the runtime
; follows by entering the application
; at 0103h. The target is the console
; START after the application, known in
; pass2 from pass1's layout. DEFINT and
; the like start again. Changes AF, B,
; DE and HL.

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
  ld a,$C3       ; JP startup
  ld de,RTSTART  ; console template
  jp EMITRT      ; relocated target

; Append the selected runtime after the
; application (BZ-25). The console's
; offset 3 lands at POS so its leading
; JP is not copied; transfer, control
; and the numeric groups follow. Each
; template is relocated as it streams.
; Numeric code needs transfer and
; control needs transfer, so those are
; selected first. Pass1 binds the
; deltas and pass2 reuses them. No
; arguments; main and index registers
; change.

RUNTIME:
  ld a,(MODNUM)  ; display dependency
  ld b,a
  ld a,(MODMATH)
  or b           ; any numeric output
  ld b,a         ; merged numeric
  ld a,(MODCTRL)
  or b           ; any transfer user
  jr z,RTCON
  call SETGO     ; transfer selected

RTCON:
  ld hl,(POS)    ; console offset 3
  ld de,$0103    ; template offset 3
  or a
  sbc hl,de      ; at the image POS
  ld (RTDELTA),hl
  ld hl,(NOUTAPP)
  ld a,(MODMATH)
  or a           ; arithmetic first
  jr nz,RTENTRY1
  ld hl,$0103    ; application entry
  ld a,(MODCTRL)
  or a           ; control boots first
  jr z,RTENTRY1
  ld hl,(CTDELTA)
  ld de,CT_BOOT  ; control template
  add hl,de      ; relocated boot

; The entry word is itself relocated, so
; store it less the console delta.

RTENTRY1:
  ld de,(RTDELTA)
  or a           ; clear borrow
  sbc hl,de      ; biased entry address
  ld (RTENTW),hl
  ld hl,RL_CON   ; console module
  call LIBGET
  jr c,RTGO      ; pass1 has counted

; Patch the loaded copy's footer pointer
; and entry word, then relocate it.

  push hl        ; console bytes
  ld de,RTPTR-3
  add hl,de      ; footer pointer word
  ld de,(FOOTADDR)
  ld (hl),e      ; footer address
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
  call RTCOPY    ; console relocated

RTGO:
  ld a,(MODGO)
  or a           ; omit unused helper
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
  or a           ; control is optional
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
  call EMITW

RTNUM:
  ld hl,(POS)    ; numeric groups next
  call NLAYOUT   ; bind selected layout
  jp NUMPREF     ; emit those groups

; Stream BC loaded module bytes from HL
; with fixup table IX against the
; console, transfer and control deltas.
; IY survives. Main registers change.

RTCOPY:
  push iy        ; caller's IY
  ld iy,RTDELTA  ; console, transfer,
  call NMSTREAM  ; control deltas
  pop iy
  ret

; Write word DE plus one module's delta:
; RTWORD for console, GOWORD for
; transfer and CTWORD for control
; addresses. Registers other than AF
; survive, as with WORDOUT.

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
  call WORDOUT   ; two bytes
  pop de
  pop hl         ; caller state
  ret

; Emit nine bytes recording NUMBER and
; STMTID before statement effects.
; Increment the compile-time ID once.
; Preserve source HL and AF for token
; dispatch; BC/DE change. No allocation.
; CALL returns before language effects.

GENCTX:
  push af        ; keep token and flags
  push hl        ; source body cursor
  ld de,(NUMBER)
  call LDDEW     ; LD DE,BASIC line
  ld a,1         ; LD BC,statement ID
  ld de,(STMTID)
  call EMITW
  inc de         ; next nonempty token
  ld (STMTID),de
  ld a,$CD       ; CALL source recorder
  ld de,RT_SRC
  call EMITRT
  pop hl         ; resume token dispatch
  pop af         ; original token flags
  ret

; Emit the literal at LITPTR, length
; LITLEN. Its 11-byte native prefix
; loads the pointer and count, calls
; PRBYTES, then jumps over inline
; data. Even an empty literal has that
; prefix. Returns with POS advanced;
; changes AF, BC, DE and HL. The line
; buffer remains valid while output
; records flush.

GENLIT:
  ld hl,(POS)    ; current code address
  ld de,11       ; fixed literal prefix
  add hl,de      ; address past prefix
  ex de,hl       ; absolute data address
  call LDHLW     ; LD HL,literal address
  ld a,6         ; LD B,literal length
  call EMIT
  ld a,(LITLEN)  ; number of text bytes
  call EMIT
  ld a,$CD       ; CALL console helper
  call EMIT

  ld de,RT_PRINT
  call RTWORD
  ld a,$C3       ; JP past inline data
  call EMIT
  ld hl,(POS)    ; JP lacks 2 bytes
  ld a,(LITLEN)  ; number of text bytes
  ld e,a
  ld d,0
  add hl,de      ; past the text bytes
  ld de,2        ; pending address word
  add hl,de      ; skip pending JP word
  ex de,hl       ; absolute data address
  call WORDOUT
  ld a,(LITLEN)  ; number of text bytes
  or a           ; empty literal valid
  ret z
  ld b,a

; LITPTR names either a source-line
; literal or the static CR LF pair.

  ld hl,(LITPTR)

; Emit the B bytes at HL, B nonzero.

EMITHB:
  ld a,(hl)
  call EMIT      ; literal stays exact
  inc hl
  djnz EMITHB    ; exact literal length
  ret

; Emit DE as an absolute little-endian
; word through EMIT. DE, BC and HL
; survive; A ends with the high byte.
; Flags have no public meaning here. A
; write failure does not return; BDOS
; may change index and alternate
; registers.

WORDOUT:
  ld a,e         ; low byte comes first
  call EMIT
  ld a,d         ; then the high byte
  jp EMIT

; Append a fall-through exit and the
; ten-byte BZ01 footer. Set FOOTADDR and
; IMGEND; require image plus 768 stack
; bytes below the discovered ceiling
; without arithmetic wrap. Returns after
; counting or emitting the footer;
; changes AF, BC, DE and HL. Output is
; streamed, not resident beside the
; compiler.

ENDIMAGE:

; A false IF on the last line jumps to
; the exit JP below.

  ld hl,(POS)
  ld (APPXIT),hl
  ld a,$C3       ; end before runtime
  ld de,RT_EXIT
  call EMITRT
  call RUNTIME   ; selected modules
  call VCELLS    ; append scalar cells
  ld hl,(POS)    ; next output address

; footer from size scan

  ld (FOOTADDR),hl
  ld de,10       ; ten-byte image footer
  add hl,de
  jp c,CAPACITY  ; insufficient room

; logical end, no pad

  ld (IMGEND),hl
  ld de,768      ; reserved CPU stack
  add hl,de
  jp c,CAPACITY  ; insufficient room
  ex de,hl
  ld hl,(6)
  or a
  sbc hl,de      ; room below actual OS
  jp c,CAPACITY  ; insufficient room
  ld hl,MAGIC
  ld b,4         ; BZ01 signature bytes

MAGOUT:
  ld a,(hl)
  call EMIT
  inc hl
  djnz MAGOUT    ; four signature bytes

; logical end, no pad

  ld de,(IMGEND)
  call WORDOUT   ; exclusive image end
  ld de,768
  call WORDOUT   ; dynamic stack minimum
  ld de,RTSTART
  jp RTWORD      ; startup identity word

; Select the transfer module, which
; holds the error raise. A changes.

SETGO:
  ld a,1
  ld (MODGO),a
  ret

; Call BDOS with C and DE and return Z
; when it gave FFh, its failure. Main
; registers may change.

BDOSFF:
  call 5
  cp $FF         ; failure?
  ret

; Emit LD HL,DE or LD DE,DE: opcode 21h
; or 11h then the word DE, as EMITW.

LDHLW:
  ld a,$21       ; LD HL,word
  jr EMITW

LDDEW:
  ld a,$11       ; LD DE,word

; Emit opcode A, then the word DE. As
; EMIT and WORDOUT, registers other
; than AF survive.

EMITW:
  call EMIT
  jp WORDOUT

; Emit a CALL to the module entry at HL
; plus DE, its relocated address.

CALLREL:
  ld a,$CD       ; CALL
  call EMIT
  add hl,de      ; relocated entry
  ex de,hl
  jp WORDOUT

; Emit opcode A, then the word DE moved
; as a console, transfer or control
; address, as RTWORD, GOWORD or CTWORD.

EMITRT:
  call EMIT      ; the opcode
  jp RTWORD

EMITGO:
  call EMIT      ; the opcode
  jp GOWORD

EMITCT:
  call EMIT      ; the opcode
  jp CTWORD

; Emit the bytes that follow the CALL, a
; count first, and return past them.
; Registers other than AF survive.

EMITS:
  ex (sp),hl     ; HL = the count
  push bc
  ld b,(hl)      ; bytes to emit

EMSNEXT:
  inc hl
  ld a,(hl)      ; the next byte
  call EMIT
  djnz EMSNEXT
  inc hl         ; past the last
  pop bc
  ex (sp),hl     ; return past them
  ret

; Count byte A in every pass; only pass
; 2 stores it in OUTBUF and writes full
; records. Preserve AF, BC, DE and HL on
; normal return. BDOS may change other
; registers. POS wrap or I/O failure
; terminates, retaining any owned
; temporary. The same path fixes size
; and emission layout.

EMIT:
  push af        ; preserve caller state
  push bc        ; caller counter stays
  push de        ; retain target address
  push hl        ; retain caller cursor

; byte survives BDOS

  ld (OUTCHAR),a
  ld hl,(POS)    ; next output address
  inc hl
  ld (POS),hl
  ld a,h
  or l           ; 16-bit output wrap
  jp z,CAPACITY
  ld a,(PASS)    ; pass2 alone writes
  cp 2           ; pass2 writes bytes
  jr nz,EMITRET

OUTSTORE:
  ld a,(OUTIDX)  ; pending record bytes
  ld e,a
  ld d,0
  ld hl,OUTBUF
  add hl,de

; byte survives BDOS

  ld a,(OUTCHAR)
  ld (hl),a
  ld a,(OUTIDX)  ; pending record bytes
  inc a
  cp 128         ; one CP/M record full
  jr z,EMITFULL
  ld (OUTIDX),a  ; pending record bytes
  jr EMITRET

EMITFULL:
  call FLUSH     ; owned temporary only

EMITRET:
  pop hl
  pop de
  pop bc
  pop af         ; caller byte and flags
  ret

; Write one full OUTBUF record through
; OUTFCB. Final partial records already
; have zero padding. On success reset
; OUTIDX and clear the buffer for the
; next record. Changes registers through
; BDOS. A nonzero write result
; terminates through IOERR; no success
; is reported.

FLUSH:
  ld de,OUTBUF
  ld c,26        ; select DMA record
  call 5
  ld de,OUTFCB
  ld c,21        ; sequential write
  call 5
  or a           ; only zero is written
  jp nz,IOERR
  xor a          ; record now empty
  ld (OUTIDX),a  ; pending record bytes
  ld hl,OUTBUF
  ld b,128       ; zero next record

CLEAROUT:
  ld (hl),a
  inc hl
  djnz CLEAROUT  ; zero unused tail
  ret
