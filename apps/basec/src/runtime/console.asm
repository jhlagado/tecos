; The core runtime that starts every
; compiled program, assembled by
; native TAS at 0100h. The compiler
; copies these bytes to the front of
; each COM, patches RFOOT to point at
; the image's footer, and appends the
; optional modules and the program's
; code. A program needs nothing else
; when it runs.

; The footer is the image's last ten
; bytes:
;
;   +0  "BZ01"
;   +4  the image end, just past the
;       footer
;   +6  the fewest bytes the program
;       needs above its image
;   +8  the startup address, START

; The context holds the run-time state
; that every module shares:
;
;   +0  current BASIC line
;   +2  statement number in the line
;   +4  DEF FN call chain, 0 if none
;   +6  newest control frame, 0 if none
;   +8  first free evaluation slot
;   +10 arrays' free end
;   +12 strings' low end
;   +14 the image end
;   +16 the ceiling, the stack's top
;   +18 COLUMN, a byte (19 is spare)
;   +20 arrays' base, 0 if none
;   +22 string collector, 0 if none
;   +24 RND's 32-bit state

; Every BDOS call goes through BCALL,
; which keeps IX, IY and the alternate
; registers for the program.

  ORG $0100
  jp START
RFOOT:    DW    0

; Print inline text after a CALL:
; length byte, then that many bytes.
; PRBYTES leaves HL past the text, so
; jump there after it returns. Popping
; the inline address before the call
; keeps the old peak stack depth. HL
; ends at the continuation, B is zero;
; C, IX, IY and alternates survive.
; A, DE and flags change.

INLPRINT:
  pop hl         ; inline length
  ld b,(hl)
  inc hl         ; start of text
  call PRBYTES   ; HL ends past text
  jp (hl)        ; inline continuation

; Print CR LF through the same console
; path, including column accounting.
; The PRBYTES register contract holds.

PRNEW:
  ld hl,CRLF
  ld b,2         ; CR LF
  jr PRBYTES

CRLF:     DB    13,10

; Put a number constant in a slot: the
; CALL is followed by the slot's tag
; address and the four f32 bytes. The
; value goes in first, then the tag
; and then evalTop, past the slot, as
; the inline stores did. Returns past
; the bytes. A, BC, DE and HL change.

NUMLIT:
  pop hl         ; the tag address
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl         ; the value
  push de        ; the tag
  inc de         ; the payload
  ld bc,4
  ldir           ; the value first
  ex (sp),hl     ; HL = the tag

NUMTAG:
  xor a
  ld (hl),a      ; a number
  ld (CONTEXT+8),de
  ret            ; past the bytes

; Publish a computed number already in
; its slot: the CALL is followed by the
; slot's tag address. Store tag 0, then
; evalTop past the slot, as NUMLIT
; does, leaving A zero and Z. Returns
; past the word. BC, DE and HL change.

PUBNUM:
  pop hl         ; the tag address
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the tag
  inc hl
  push hl        ; the return
  ld hl,5        ; a slot's size
  add hl,de      ; past the slot
  ex de,hl       ; HL = the tag
  jr NUMTAG

; Free every evaluation slot: evalTop
; back to the arena's base, which the
; compiler writes into this LD when it
; copies the core into a program. HL
; changes. A and the flags survive: a
; compiled IF tests the flags after a
; reset, and OUT sends A.

EVEMPTY:
  ld hl,0        ; the arena's base
  ld (CONTEXT+8),hl
  ret

; Print the B bytes at HL, a zero byte
; included, through OUTBYTE. Return HL
; past them and B zero. C survives, A,
; DE and the flags change.

PRBYTES:
  ld a,b
  or a           ; nothing to print?
  ret z

PRLOOP:
  push bc        ; the count
  push hl        ; the cursor
  ld a,(hl)
  call OUTBYTE
  pop hl
  inc hl         ; the next byte
  pop bc
  djnz PRLOOP
  ret

; Send byte A to the console. COLUMN
; counts the bytes since the last CR or
; LF, and after the 80th the line wraps
; with CR LF. The byte waits in SAVCHAR
; across the BDOS, so this is not
; reentrant. Main registers and flags
; change.

OUTBYTE:
  ld (SAVCHAR),a
  ld e,a         ; the byte to send

; Function 6 sends TAB as one byte where
; function 2 would expand it. But to
; function 6, FFh asks for a key, so
; FFh goes through function 2, by way
; of BDOS2, which returns Z.

  ld c,6         ; direct output
  cp $FF
  call z,BDOS2   ; FFh
  call nz,BCALL  ; any other byte
  ld a,(SAVCHAR)
  cp 13          ; CR?
  jr z,COLZERO   ; a new line
  cp 10          ; LF?
  jr z,COLZERO
  ld a,(COLUMN)
  inc a          ; one more on the line
  cp 80          ; the screen is full?
  jr nc,WRAPLINE
  ld (COLUMN),a
  ret

WRAPLINE:
  ld e,13        ; CR
  ld c,6
  call BCALL
  ld e,10        ; LF
  ld c,6
  call BCALL

COLZERO:
  xor a          ; column 0
  ld (COLUMN),a
  ret

; The COM's entry. The context, cleared
; once the checks pass, is the stack for
; them and for a refusal. Check the
; footer that RFOOT names: it lies
; in memory below the ceiling, has the
; magic, its end word matches, it asks
; for at least 768 bytes, which fit
; below the ceiling, and it names this
; START. Any failure is FAIL. Then clear
; the context, fill it in, move the
; stack to just after the image and jump
; to the program, through APPJUMP, which
; the compiler patches.

START:
  ld hl,(6)      ; the ceiling
  ld sp,CONTEXT+28
  ld de,(RFOOT)  ; not yet trusted
  ld a,d
  or a           ; in page zero?
  jp z,STFAIL    ; carry is clear
  sbc hl,de      ; above the ceiling?
  jp c,STFAIL
  ld bc,10       ; the footer's size
  or a           ; clear borrow
  sbc hl,bc      ; all of it below?
  jp c,STFAIL
  ld hl,(RFOOT)
  ld de,MAGIC
  ld b,4         ; "BZ01"

CHKMAGIC:
  ld a,(de)
  cp (hl)        ; the magic?
  jp nz,STFAIL
  inc hl
  inc de
  djnz CHKMAGIC
  ld e,(hl)      ; DE = the image end
  inc hl
  ld d,(hl)
  inc hl
  push hl        ; the next field
  ld hl,(RFOOT)
  ld bc,10       ; the footer's size
  add hl,bc      ; just past the footer
  or a           ; clear borrow
  sbc hl,de      ; the same?
  jr nz,STFAIL
  pop hl
  ld c,(hl)      ; BC = bytes needed
  inc hl
  ld b,(hl)
  ld a,b
  cp 3           ; at least 768?
  jr c,STFAIL
  push de        ; the image end
  inc hl
  ld e,(hl)      ; DE = the entry
  inc hl
  ld d,(hl)
  ld hl,START
  or a           ; clear borrow
  sbc hl,de      ; this START?
  jr nz,STFAIL
  pop de         ; the image end
  push de
  pop hl
  add hl,bc      ; plus the bytes needed
  jr c,STFAIL    ; past FFFFh
  ex de,hl
  ld hl,(6)      ; the ceiling
  or a           ; clear borrow
  sbc hl,de      ; room below it?
  jr c,STFAIL
  ld hl,CONTEXT
  ld b,28        ; the context's size
  xor a

CLRCTX:
  ld (hl),a
  inc hl
  djnz CLRCTX    ; all zero

; Strings start empty at the ceiling.

  ld hl,(6)      ; the ceiling
  ld (CONTEXT+12),hl

; The stack takes the 768 bytes after
; the image, a fixed place low in
; memory: Tecos maps its block cache at
; 8000h to BFFFh during its own disk
; work, and whatever runs then pushes
; on SP. The frames and arrays start
; above the stack, and evaluation
; slots at the image end.

  ld hl,(RFOOT)
  ld bc,10       ; the footer's size
  add hl,bc      ; the image end
  ld (CONTEXT+8),hl
  ld bc,768      ; the stack's share
  add hl,bc      ; the stack's top
  ld (CONTEXT+16),hl
  ld (CONTEXT+14),hl
  ld (CONTEXT+10),hl
  ld sp,hl       ; the stack moves there

; RND starts from the fixed seed
; 5A4A1234h.

  ld hl,$1234    ; the low word
  ld (CONTEXT+24),hl
  ld hl,$5A4A    ; the high word
  ld (CONTEXT+26),hl

; The program claims RST 1 to 5 for its
; most repeated calls, and every exit
; gives the old vectors back.

  call RSTSWAP

APPJUMP:
  jp APPSTART    ; patched: the program

; END, or the end of the program: give
; RST 1 to 5 back, then give Tecos
; status 0, set the DMA back to 0080h
; and warm boot. Never returns.

REXIT:
  call RSTSWAP   ; RST 1 to 5 back
  ld de,0        ; success
  jr EXCODE

; Refuse an image that fails START's
; checks, before any of the program
; runs, as REXIT does but with status
; 1. FAIL, the exit after a run-time
; error message, first gives RST 1 to 5
; back; START's own checks use STFAIL,
; as nothing is claimed yet. Never
; returns.

FAIL:
  call RSTSWAP   ; RST 1 to 5 back

STFAIL:
  ld de,1        ; failure

; Give Tecos status DE, set the DMA
; back and leave by BDOS 0. Warm boot
; rebuilds page zero, so a program that
; poked 0000h still gets back.

EXCODE:
  ld c,108       ; set the return code
  call BCALL
  ld de,$0080
  ld c,26        ; set the DMA address
  call BCALL
  ld c,0         ; BDOS 0: warm boot
  jp 5

; Call the BDOS with the function in C
; and its argument in DE. The main
; registers and flags return as the
; BDOS leaves them. It may use both
; banks, so IX, IY, AF' and the other
; BC, DE and HL are saved: 12 bytes of
; stack beside the two return words.

BCALL:
  push ix
  push iy
  ex af,af'      ; the alternate AF
  push af
  ex af,af'      ; the main AF again
  exx            ; the alternate bank
  push bc
  push de
  push hl
  exx            ; main, for the BDOS
  call 5
  exx            ; alternate bank back
  pop hl
  pop de
  pop bc
  exx            ; the BDOS's results
  ex af,af'
  pop af         ; alternate AF back
  ex af,af'      ; the BDOS's A, flags
  pop iy
  pop ix
  ret

; Record the source context. A line's
; first statement is RST 1 and the line
; word, so its statement is 0; a later
; statement is RST 2, the line word and
; the statement byte. Return past them.
; DE and BC receive the line and the
; statement. HL, AF and the flags, and
; the other registers, survive. Only
; context bytes 0 to 3 are written. EX
; (SP),HL borrows the return word.

SRCLINE:
  ex (sp),hl     ; inline data cursor
  ld bc,0        ; statement 0
  jr SRCWORD

SRCSTMT:
  ex (sp),hl     ; inline data cursor
  ld e,(hl)
  inc hl         ; line high byte
  ld d,(hl)
  inc hl         ; the statement
  ld c,(hl)
  ld b,0
  inc hl         ; next instruction
  jr SRCSET

SRCWORD:
  ld e,(hl)
  inc hl         ; line high byte
  ld d,(hl)
  inc hl         ; next instruction

SRCSET:
  ex (sp),hl     ; HL back, skip data
  ld (CONTEXT),de
  ld (CONTEXT+2),bc
  ret

; Send byte E, FFh, through function 2.

BDOS2:
  ld c,2         ; console output

; Make BDOS call C with argument DE, as
; BCALL does, with the old RST 1 to 5
; back in place across it. A ^C typed
; in a console line read, function 10,
; or after ^S in function 2's output,
; warm boots straight from the BDOS,
; never reaching REXIT or FAIL. Then
; the program's vectors go back, as
; this runs on into RSTSWAP. Return Z
; and A zero, the BDOS's results lost.
; The other main registers change.

BSAFE:
  call RSTSWAP   ; the old vectors
  call BCALL
  xor a          ; Z, for OUTBYTE

; Exchange RST 1 to 5, 0008h to 0028h,
; with RSTVEC: at the start this puts
; the program's jumps in place and keeps
; the old vectors here, and at an exit
; it puts the old ones back. BC, DE and
; the Z flag survive. A and HL change.

RSTSWAP:
  push bc
  push de
  ld hl,8        ; RST 1
  ld de,RSTVEC
  ld b,5         ; vectors

RSWVEC:
  push bc
  ld b,3         ; a JP's bytes

RSWBYTE:
  ld a,(de)
  ld c,(hl)
  ld (hl),a      ; the new byte
  ld a,c
  ld (de),a      ; the old one kept
  inc hl
  inc de
  djnz RSWBYTE
  ld bc,5        ; to the next vector
  add hl,bc
  pop bc
  djnz RSWVEC
  pop de         ; the caller's
  pop bc
  ret

; The program's vectors, RST 1 to 5.
; RST 6 is left alone: TDB, which runs
; a program under it, keeps its
; breakpoints there.

RSTVEC:   DB    $C3
          DW    SRCLINE
          DB    $C3
          DW    SRCSTMT
          DB    $C3
          DW    INLPRINT
          DB    $C3
          DW    PRNEW
          DB    $C3
          DW    EVEMPTY
MAGIC:    DB    "BZ01"
SAVCHAR:  DB    0
CONTEXT:  DS    28
COLUMN    EQU   CONTEXT+18

; The template builder reads the export
; table here and drops it. The code that
; follows the core starts at APPSTART.

APPSTART:
  DB "BZRT"
  DW APPSTART,PRBYTES,REXIT,RFOOT,START
  DW FAIL,APPJUMP+1,COLUMN
  DW CONTEXT,SRCLINE,INLPRINT,PRNEW
  DW NUMLIT,SRCSTMT,EVEMPTY+1,BSAFE
  DW PUBNUM
