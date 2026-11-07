; The console-only generated-program
; runtime. Native TAS builds these bytes
; at 0100h. The compiler embeds them and
; patches RFOOT before writing a
; standalone COM. No compiler memory or
; runtime file is needed at execution.

  ORG $0100
  jp START
RFOOT:    DW    0

; Print B bytes at HL, including
; embedded zero. Return with HL past the
; text and B zero; C survives. AF and DE
; change. Keep IX, IY and all alternate
; registers across console services. No
; allocation occurs. The caller may
; release the literal after return.

PRBYTES:
  ld a,b
  or a           ; no bytes to print
  ret z          ; no data dereference

PRLOOP:
  push bc        ; text count survives
  push hl        ; keep literal cursor
  ld a,(hl)
  call OUTBYTE
  pop hl         ; resume literal cursor
  inc hl         ; next literal byte
  pop bc
  djnz PRLOOP
  ret

; Send byte A to the console and update
; COLUMN, wrapping after 80 bytes. CR
; and LF reset the column. Main
; registers may change through BDOS; IX,
; IY and alternates survive. Uses
; SAVCHAR across the call and is not
; reentrant. No flags result is
; promised.

OUTBYTE:

; byte survives BDOS

  ld (SAVCHAR),a
  ld e,a
  ld c,6         ; keep TAB as one byte
  cp $FF         ; 6/FFh means input
  jr nz,OUTCALL
  ld c,2         ; FFh uses service 2

OUTCALL:
  call BCALL
  ld a,(SAVCHAR)
  cp 13          ; CR resets the column
  jr z,COLZERO
  cp 10          ; LF resets the column
  jr z,COLZERO
  ld a,(COLUMN)
  inc a          ; advance logical col
  cp 80          ; 80-column wrap
  jr nc,WRAPLINE
  ld (COLUMN),a
  ret

WRAPLINE:
  ld e,13        ; wrap emits CR LF
  ld c,6
  call BCALL
  ld e,10        ; line feed follows
  ld c,6
  call BCALL

COLZERO:
  xor a          ; new line, column 0
  ld (COLUMN),a
  ret

; Exit a generated program successfully.
; Restore DMA to 0080h, set TEC-OS
; return status zero and jump to warm
; boot. Takes no arguments and never
; returns; no caller state is retained.

REXIT:
  ld de,$0080
  ld c,26        ; select DMA record
  call BCALL
  ld de,0        ; program succeeded
  ld c,108       ; TEC-OS return code
  call BCALL
  jp 0           ; page-zero warm boot

; Start a generated COM with the footer
; pointer patched by the compiler.
; Discover the ceiling at 0006h and put
; SP below it. Validate pointer, magic,
; image end, minimum room and startup
; identity before entering application
; code. Initialize the 28-byte context
; and RNG seed. No caller result: jump
; to APPSTART or terminate with status
; one. Main registers are scratch.

START:
  ld hl,(6)      ; exclusive OS boundary
  ld sp,hl       ; stack stays below OS
  ld de,(RFOOT)  ; untrusted footer
  ld a,d
  or a           ; reject page zero
  jp z,FAIL
  or a           ; unsigned address gap
  sbc hl,de      ; unsigned gap below OS
  jp c,FAIL      ; pointer exceeds OS
  ld bc,10       ; ten footer bytes
  or a           ; unsigned footer room
  sbc hl,bc
  jp c,FAIL      ; footer would cross OS
  ld hl,(RFOOT)
  ld de,MAGIC
  ld b,4         ; full BZ01 signature

CHKMAGIC:
  ld a,(de)      ; required magic byte
  cp (hl)
  jp nz,FAIL     ; wrong BZ01 signature
  inc hl
  inc de
  djnz CHKMAGIC  ; four signature bytes
  ld e,(hl)      ; recorded image end
  inc hl
  ld d,(hl)
  inc hl
  push hl        ; save following fields
  ld hl,(RFOOT)
  ld bc,10       ; footer length is 10
  add hl,bc      ; required footer end
  or a           ; compare footer end
  sbc hl,de      ; end matches footer
  jp nz,FAIL     ; recorded end differs
  pop hl
  ld c,(hl)      ; minimum dynamic bytes
  inc hl
  ld b,(hl)
  ld a,b
  cp 3           ; 768-byte minimum
  jp c,FAIL      ; minimum stack missing
  push de        ; keep end during check
  inc hl
  ld e,(hl)      ; recorded entry point
  inc hl
  ld d,(hl)
  ld hl,START    ; known startup address
  or a           ; compare startup entry
  sbc hl,de      ; entry matches START
  jp nz,FAIL     ; wrong startup entry
  pop de         ; recover image end
  push de        ; sum end plus minimum
  pop hl
  add hl,bc      ; image plus stack room
  jp c,FAIL      ; end + minimum wraps
  ex de,hl
  ld hl,(6)
  or a           ; unsigned stack room
  sbc hl,de      ; image + stack fits
  jp c,FAIL      ; stack would cross OS
  ld hl,CONTEXT
  ld b,28        ; whole runtime context
  xor a

CLRCTX:
  ld (hl),a
  inc hl
  djnz CLRCTX    ; empty runtime context
  ld hl,(6)      ; record actual ceiling

; Publish the discovered ceiling.

  ld (CONTEXT+16),hl
  ld bc,768      ; CPU stack reservation
  or a
  sbc hl,bc      ; strings stop at stack

; Strings begin below reserved stack.

  ld (CONTEXT+12),hl
  ld hl,(RFOOT)
  ld bc,10
  add hl,bc

; Record the logical image end.

  ld (CONTEXT+14),hl

; The heap starts after the image.

  ld (CONTEXT+10),hl

; The empty evaluation area starts at
; the image end.

  ld (CONTEXT+8),hl
  ld hl,$1234    ; RNG seed low word

; Store seed 5A4A1234h in the context.

  ld (CONTEXT+24),hl
  ld hl,$5A4A    ; RNG seed high word

; Complete the fixed RNG seed.

  ld (CONTEXT+26),hl

APPJUMP:
  jp APPSTART    ; selected app entry

; Reject an invalid startup image before
; application code runs. Restore default
; DMA, return status one through TEC-OS,
; then warm boot. No arguments or
; return; the partially built startup
; frame is disposable.

FAIL:
  ld de,$0080
  ld c,26        ; select DMA record
  call BCALL
  ld de,1        ; invalid image status
  ld c,108       ; TEC-OS return code
  call BCALL
  jp 0           ; no application runs

; Call BDOS with C and DE as its service
; requires. Return its main-register and
; flag results while preserving IX, IY,
; AF' and the alternate BC/DE/HL bank.
; Save 12 register bytes, in addition to
; caller and BDOS return words. The
; service may use either register bank.

BCALL:
  push ix        ; caller's IX and IY
  push iy
  ex af,af'      ; select alternate AF
  push af        ; alternate flags too
  ex af,af'      ; main AF carries call
  exx            ; save alternate bank
  push bc        ; alternate BC/DE/HL
  push de
  push hl
  exx            ; main bank for BDOS
  call 5         ; OS may use both banks
  exx            ; restore other bank
  pop hl         ; restore alternate HL
  pop de         ; restore alternate DE
  pop bc         ; restore alternate BC
  exx            ; return BDOS main bank
  ex af,af'      ; recover alternate AF
  pop af         ; restore alternate AF
  ex af,af'      ; keep BDOS main result
  pop iy
  pop ix         ; caller state restored
  ret

; Record BASIC source context before an
; effectful helper. DE is line and BC
; the zero-based statement identifier.
; Return with all registers and flags
; unchanged. Only context bytes0..3 are
; written. No allocation or OS call.

SETSRC:
  ld (CONTEXT),de

; stable statement identity

  ld (CONTEXT+2),bc
  ret
MAGIC:    DB    "BZ01"
SAVCHAR:  DB    0
CONTEXT:  DS    28
COLUMN    EQU   CONTEXT+18

APPSTART:
  DB "BZRT"
  DW APPSTART,PRBYTES,REXIT,RFOOT,START
  DW FAIL,APPJUMP+1,COLUMN
  DW CONTEXT,SETSRC
