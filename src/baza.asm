; The native compiler's entry and three
; source scans. One parser counts before
; the final scan writes. Only a closed,
; rechecked temporary becomes the final
; COM. The generated runtime is embedded
; data before START. The remaining
; includes retain their link order.

  ORG $0100
  jp START
%include "RT.INC"
%include "GOTO.INC"
%include "CONTROL.INC"
%include "NUMBODY.ASM"

; Start the native compiler from the
; CP/M command tail. Check that its
; image fits below (0006h), then use its
; private stack. Parse one source name
; and run the same parser three times.
; Scans 1 and 2 count; scan 3 writes the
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
  call NORMAL    ; editor loading phase
  call STINIT    ; line/symbol arenas
  xor a
  ld (MODGO),a   ; runtime dependencies
  ld (MODCTRL),a
  ld (MODNUM),a  ; select display only
  ld (MODMATH),a
  ld (XPMAXALL),a
  ld a,1         ; discover line keys
  ld (PASS),a    ; scan 3 alone writes

; Reset per-scan text and layout state.
; Output ownership survives into scan 3.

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
  call PREFIX    ; same prefix each scan
  call SCAN      ; one parser for all
  call LCLOSE    ; no missing table tail
  call ENDIMAGE  ; exit and footer count
  call CLOSESRC  ; close must succeed
  ld a,(PASS)    ; scan 3 alone writes
  cp 1           ; scan 1 is baseline
  jr nz,CHECKIT
  ld hl,(HASH)   ; CRC of consumed text
  ld (HASH1),hl
  jr NEXTPASS

; Later scans match the first CRC. Pass2
; binds addresses and size; pass3 checks
; that layout before publication.

CHECKIT:
  ld hl,(HASH)   ; CRC of consumed text
  ld de,(HASH1)
  or a
  sbc hl,de      ; same text CRC
  jp nz,CHANGED  ; reject source changes
  ld a,(PASS)

; sizing binds addresses

  cp 2
  jr nz,SIZECHK
  ld hl,(POS)
  ld (SIZE1),hl  ; emission must agree
  jr NEXTPASS

SIZECHK:
  ld hl,(POS)    ; next output address
  ld de,(SIZE1)
  or a
  sbc hl,de      ; same final image size
  jp nz,CHANGED  ; reject layout changes

; Only the third scan may write; claim
; its temporary before reading again.

NEXTPASS:
  ld a,(PASS)    ; scan 3 alone writes
  cp 3           ; last scan owns bytes
  jp z,PUBLISH
  inc a          ; next layout phase
  ld (PASS),a    ; scan 3 alone writes
  cp 3           ; last scan owns bytes

  jr nz,PASSLOOP
  call MAKETEMP  ; old temps stay intact
  jr PASSLOOP
%include "COMMAND.ASM"
%include "SOURCE.ASM"
%include "SCAN.ASM"
%include "EMIT.ASM"
%include "FILES.ASM"
%include "ERRORS.ASM"
%include "NORMAL.ASM"
%include "EDITOR.ASM"
%include "NORMIO.ASM"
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
