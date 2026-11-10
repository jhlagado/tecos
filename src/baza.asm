; The native compiler's entry and two
; source passes. One parser counts and
; binds addresses in pass1 and writes in
; pass2. Only a closed, rechecked
; temporary becomes the final COM. The
; runtime modules are read from
; BAZA.RTL and copied after the
; application in generated programs.

; Zero-filled workspace lives at a fixed
; address after the code, as in TAS, so
; the COM file holds none of it. START
; clears all of it but the stack. The
; guard at the end of DATA.ASM fails
; assembly if the code reaches BSSBASE,
; which then moves up.

BSSBASE   EQU   $3B00

; The build tools set RECEIPTS to 1 in a
; probe assembly that appends the
; receipt; BAZA.COM is built without.

RECEIPTS  EQU   0
NUMWORK   EQU   BSSBASE
XPOPS     EQU   NUMWORK+400
XPTYPES   EQU   XPOPS+256
XPEND     EQU   XPTYPES+256
LIBFCB    EQU   XPEND
SRCFCB    EQU   LIBFCB+36
FINFCB    EQU   SRCFCB+36
OUTFCB    EQU   FINFCB+36
RENFCB    EQU   OUTFCB+36
SRCBUF    EQU   RENFCB+36
OUTBUF    EQU   SRCBUF+128
LINEBUF   EQU   OUTBUF+128
ELSTK     EQU   LINEBUF+256
ELSDEP    EQU   ELSTK+16
FORKIND   EQU   ELSDEP+1
DEFTAB    EQU   FORKIND+1

; The compiler's state follows DEFTAB,
; then the stack; DATA.ASM lays them
; out.

  ORG $0100
  jp START
%include "RTL.INC"
%include "NUMBODY.ASM"

; Start the native compiler from the
; CP/M command tail. Check that its
; image fits below (0006h), then use its
; private stack. Parse one source name
; and run the same parser twice. Pass1
; counts and binds; pass2 writes the
; owned temporary. Nothing returns to
; the loader: FINISH restores DMA and
; warm boots. Main registers and flags
; are scratch.

START:
  ld hl,(6)
  ld de,COMEND   ; whole compiler image
  or a
  sbc hl,de
  jp c,NOMEM
  ld hl,BSSBASE  ; workspace start
  ld de,BSSBASE+1
  ld bc,BSSLEN-1
  ld (hl),0      ; zero the workspace
  ldir           ; up to the stack
  ld sp,STKTOP   ; own compiler stack

; BDOS error mode FEh, CP/M 3's: a disk
; error prints its message and returns
; A = FFh, instead of ending the program
; by warm boot. So every failure comes
; back here and leaves through FINISH,
; which gives back RST 1 to RST 6. Warm
; boot sets the default mode again.

  ld e,$FE       ; display and return
  ld c,45        ; BDOS error mode
  call 5

; Claim RST 1 to RST 6: each becomes a
; JP to one of the six routines the code
; calls most, so each call is one byte.
; They belong to the running program, so
; whatever they hold, even a service's
; jump, is kept and FINISH puts it back.

  call RSTSWAP   ; claim all six
  call CMDLINE   ; tail before DMA use
  call FINALNAM  ; same drive and stem
  call NOFINAL   ; a read-only COM stays
  call LIBOPEN   ; runtime library
  call STINIT    ; line/symbol arenas
  xor a
  ld (MODGO),a   ; runtime dependencies
  ld (MODCTRL),a
  ld (MODNUM),a  ; select display only
  ld (MODMATH),a
  ld (XPMAXALL),a
  ld a,1         ; discover line keys
  ld (PASS),a    ; pass2 alone writes

; Reset per-scan text and layout state.
; Output ownership survives into pass2.

PASSLOOP:
  call LRESET    ; same canonical keys
  call RESETIN   ; fresh CRC and cursors
  ld hl,0

  ld (LASTLINE),hl
  xor a          ; no preceding line yet

  ld (LINSEEN),a
  ld (OUTIDX),a  ; empty output record
  ld hl,$0100    ; fixed COM load origin
  ld (POS),hl    ; next output address
  call OPENSRC   ; fresh extent state
  call STARTJP   ; JP to runtime start
  call SCAN      ; one parser for all
  ld hl,0        ; no line is read now
  ld (PHYSLN),hl
  call LCLOSE    ; no missing table tail
  call ENDIMAGE  ; runtime and footer
  call CLOSESRC  ; close must succeed
  ld a,(PASS)
  cp 1           ; pass1 is baseline
  jr nz,CHECKIT
  ld hl,(HASH)   ; CRC of consumed text
  ld (HASH1),hl
  ld hl,(POS)
  ld (SIZE1),hl  ; emission must agree
  jr NEXTPASS

; Pass2 must read the same text and
; reach the same image size before the
; temporary is published.

CHECKIT:
  ld hl,(HASH)   ; CRC of consumed text
  ld de,(HASH1)
  or a
  sbc hl,de      ; same text CRC
  jp nz,CHANGED  ; reject source changes
  ld hl,(POS)    ; next output address
  ld de,(SIZE1)
  or a
  sbc hl,de      ; same final image size
  jp nz,CHANGED  ; reject layout changes

; Only pass2 may write; claim its
; temporary before reading again.

NEXTPASS:
  ld a,(PASS)
  cp 2           ; last pass owns bytes
  jp z,PUBLISH
  inc a
  ld (PASS),a    ; pass2 alone writes
  call MAKETEMP  ; old temps stay intact
  jr PASSLOOP
%include "COMMAND.ASM"
%include "SOURCE.ASM"
%include "SCAN.ASM"
%include "EMIT.ASM"
%include "FILES.ASM"
%include "LIBIO.ASM"
%include "ERRORS.ASM"
%include "EDITOR.ASM"
%include "LINES.ASM"
%include "TRANSFER.ASM"
%include "IFLOW.ASM"
%include "LEVEL2.ASM"
%include "FORLOOP.ASM"
%include "ARRAYS.ASM"
%include "DATACOMP.ASM"
%include "FNCOMP.ASM"
%include "NAMES.ASM"
%include "SYMBOLS.ASM"
%include "BINDING.ASM"
%include "STRCOMP.ASM"
%include "NUMCOMP.ASM"
%include "MATHOUT.ASM"
%include "EXPR.ASM"
%include "EXPRCOMP.ASM"
%include "STREXPR.ASM"
%include "LEX.ASM"
%include "KEYWORDS.INC"
%include "DATA.ASM"
