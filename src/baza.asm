; The native compiler's entry and two
; source passes. One parser counts and
; binds addresses in pass1 and writes in
; pass2. Only a closed, rechecked
; temporary becomes the final COM. The
; runtime templates are embedded data
; before START, copied after the
; application in generated programs.

  ORG $0100
  jp START
%include "RT.INC"
%include "GOTO.INC"
%include "CONTROL.INC"
%include "RTFIX.INC"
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
  ld sp,STKTOP   ; own compiler stack
  call CMDLINE   ; tail before DMA use
  call FINALNAM  ; same drive and stem
  call NOFINAL   ; protect the old COM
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
%include "ERRORS.ASM"
%include "EDITOR.ASM"
%include "LINES.ASM"
%include "TRANSFER.ASM"
%include "NAMES.ASM"
%include "SYMBOLS.ASM"
%include "BINDING.ASM"
%include "STRCOMP.ASM"
%include "NUMCOMP.ASM"
%include "MATHOUT.ASM"
%include "EXPR.ASM"
%include "EXPRCOMP.ASM"
%include "LEX.ASM"
%include "KEYWORDS.INC"
%include "DATA.ASM"
