; One byte path for counting and output.
; Literal addresses and footer fields
; come from the same layout in each
; scan. The compiler streams records
; instead of retaining an application
; image or forward-fixup list.

; Emit the console core and the optional
; transfer module selected during pass1.
; Patch footer and app-entry words in
; RTDATA from stable layout state. No
; arguments; changes AF/BC/DE/HL and the
; two template words. Each count is u16.
; No separately installed runtime file
; is read or required by the output.

PREFIX:
  call NLAYOUT   ; selected numeric
                 ; layout

; footer from size scan

  ld hl,(FOOTADDR)

  ld (RTDATA+RTPTR),hl

; console-only app entry

  ld hl,RT_APP
  ld a,(MODGO)

; optional transfer code

  or a
  jr z,ENTRYSET
  ld hl,GOAPP    ; skip optional module

ENTRYSET:
  ld a,(MODCTRL)
  or a           ; arena startup
  jr z,ENTNUM
  ld hl,CT_BOOT  ; initialize then enter
  jr ENTDONE

ENTNUM:
  ld a,(MODNUM)  ; display or expression
  ld b,a
  ld a,(MODMATH)
  or b           ; any numeric prefix
  jr z,ENTDONE
  ld hl,(NOUTAPP)

ENTDONE:
  ld (RTDATA+RTENTRY),hl
  ld hl,RTDATA   ; console template
  ld bc,RTLEN    ; 16-bit template count

PREFLOOP:
  ld a,(hl)
  call EMIT      ; same count or write
  inc hl
  dec bc         ; all template bytes
  ld a,b
  or c           ; length may exceed 255

  jr nz,PREFLOOP
  ld a,(MODGO)
  or a           ; omit unused helper
  jp z,NUMPREF
  ld hl,GODATA   ; selected module bytes
  ld bc,GOLEN    ; module already linked

GOLOOP:
  ld a,(hl)
  call EMIT      ; identical count/write
  inc hl
  dec bc
  ld a,b
  or c           ; entire optional image
  jr nz,GOLOOP
  ld a,(MODCTRL)
  or a           ; control uses transfer
  jp z,NUMPREF
  ld hl,CTDATA
  ld bc,CTLEN    ; boot and frame code

CTLOOP:
  ld a,(hl)
  call EMIT      ; same count and bytes
  inc hl
  dec bc
  ld a,b
  or c           ; entire module
  jr nz,CTLOOP
  jp NUMPREF

; Emit nine bytes recording NUMBER and
; STMTID before statement effects.
; Increment the compile-time ID once.
; Preserve source HL and AF for token
; dispatch; BC/DE change. No allocation.
; CALL returns before language effects.

GENCTX:
  push af        ; keep token and flags
  push hl        ; source body cursor
  ld a,$11       ; LD DE,BASIC line
  call EMIT
  ld de,(NUMBER)
  call WORDOUT
  ld a,1         ; LD BC,statement ID
  call EMIT
  ld de,(STMTID)
  call WORDOUT
  inc de         ; next nonempty token
  ld (STMTID),de
  ld a,$CD       ; CALL source recorder
  call EMIT
  ld de,RT_SRC
  call WORDOUT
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
  ld a,$21       ; LD HL,literal address
  call EMIT
  call WORDOUT
  ld a,6         ; LD B,literal length
  call EMIT
  ld a,(LITLEN)  ; number of text bytes
  call EMIT
  ld a,$CD       ; CALL console helper
  call EMIT

  ld de,RT_PRINT
  call WORDOUT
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

LITLOOP:
  ld a,(hl)
  call EMIT      ; literal stays exact
  inc hl
  djnz LITLOOP   ; exact literal length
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
  ld a,$C3       ; skip footer on exit
  call EMIT
  ld de,RT_EXIT
  call WORDOUT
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
  jp WORDOUT     ; startup identity word

; Store byte A in the canonical source
; without changing code POS. Preserve
; main registers and flags; BDOS may
; change index/alternate registers. The
; caller owns OUTFCB. IO failures do not
; return. Share the exact record writer
; used for emitted machine code.

NPUT:
  push af        ; keep source byte
  push bc
  push de
  push hl        ; preserve line cursor

  ld (OUTCHAR),a
  jp OUTSTORE    ; no code-size counting

; Count byte A in every scan; only scan
; 3 stores it in OUTBUF and writes full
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
  ld a,(PASS)    ; scan 3 alone writes
  cp 3           ; scan 3 writes bytes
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
