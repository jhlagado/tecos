; Baza's main file: the compiler's entry
; and its two passes over the source.
; The same parser runs both times. Pass
; 1 counts every statement's code and
; binds each line and variable to its
; address. Pass 2 emits the same code
; into a temporary file, and must read
; the same source and reach the same
; size. Only a temporary that closed
; and passed those checks becomes the
; final COM. The runtime modules come
; from BAZC.RTL and follow the
; application in the generated program.

; The workspace is zero-filled memory at
; a fixed address after the code, as in
; TAS, so BAZC.COM holds none of it.
; start clears all of it but the stack.
; The guard at the end of DATA.ASM fails
; assembly if the code passes BSSBASE,
; which then has to move up.

BSSBASE   EQU   $6D00

; The build tools set RECEIPTS to 1 in a
; probe assembly that appends the
; receipt. BAZC.COM is built without.

RECEIPTS  EQU   0

; The fixed workspace buffers: the
; numeric work area, the expression
; parser's operator and type stacks,
; five FCBs (library, source, final
; COM, temporary and rename), the source
; and output records, the line buffer,
; the IF stack of ELSE targets and its
; depth, FOR's kind and DEFTAB, the
; default kind of each letter.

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

; The compiler's state, known before any
; code uses it.

%include "WORK.ASM"

; The compiler's state follows DEFTAB,
; then the stack. DATA.ASM lays them
; out.

  ORG $0100
  jp start
%include "RTL.INC"
%include "NUMBODY.ASM"

; Start the compiler from the CP/M
; command tail. Check that its image and
; workspace fit below the BDOS at
; 0006h, else noMem. Clear the
; workspace and move to the private
; stack. Parse the source's name, run
; the parser in pass 1 and then pass 2,
; and publish the COM. Nothing returns:
; publish and every error leave through
; finish, which gives back the RST
; vectors and warm boots.

start:
  ld hl,(6)      ; the BDOS's base
  ld de,COMEND   ; the compiler's top
  or a
  sbc hl,de
  jp c,noMem     ; it does not fit
  ld hl,BSSBASE
  ld de,BSSBASE+1
  ld bc,BSSLEN-1
  ld (hl),0      ; zero the workspace
  ldir           ; up to the stack
  ld sp,STKTOP   ; the compiler's stack

; BDOS error mode FEh, CP/M 3's: a disk
; error prints its message and returns
; A = FFh, instead of ending the program
; by warm boot. So every failure comes
; back here and leaves through finish,
; which gives back RST 1 to RST 5. Warm
; boot sets the default mode again.

  ld e,$FE       ; display and return
  ld c,45        ; BDOS error mode
  call 5

; Claim RST 1 to RST 5: each becomes a
; JP to one of the five routines the
; code calls most, so each call is one
; byte. RST 6 is left to the debugger.
; They belong to the running program, so
; whatever they hold, even a service's
; jump, is kept and finish puts it back.

  call rstSwap   ; claim all five

; The tail is read before anything sets
; the DMA over 0080h. A read-only COM of
; the same name ends the build here,
; before any work.

  call cmdLine   ; the source's name
  call finalNam  ; NAME.COM
  call noFinal   ; a read-only COM?
  call libOpen   ; BAZC.RTL
  call stInit    ; line and symbol table
  ld a,1         ; pass 1 first
  ld (PASS),a

; Each pass starts the line table's
; cursor, the reader and the output
; again. The temporary made for pass 2
; stays open across the loop.

passLoop:
  call lReset    ; the first line entry
  call resetIn   ; CRC and cursors
  ld hl,0        ; no line read yet
  ld (LASTLINE),hl
  xor a
  ld (LINSEEN),a
  ld (OUTIDX),a  ; an empty record
  ld hl,$0100    ; a COM's load address
  ld (POS),hl    ; where code goes next
  call openSrc   ; from its first byte
  call startJp   ; JP to the runtime
  call scan      ; every line

; Errors from here on name no line.

  ld hl,0
  ld (PHYSLN),hl
  call lClose    ; no line went missing
  call endImage  ; runtime and footer
  call closeSrc  ; close must succeed
  ld a,(PASS)
  cp 1           ; pass 1 just ended?
  jr nz,checkIt
  ld hl,(HASH)   ; the source's CRC and
  ld (HASH1),hl  ; the image's size,
  ld hl,(POS)    ; for pass 2 to match
  ld (SIZE1),hl
  jr nextPass

; Pass 2 must have read the same text
; and reached the same image size, or
; the source changed between the passes.

checkIt:
  ld hl,(HASH)   ; the source's CRC
  ld de,(HASH1)
  or a
  sbc hl,de      ; the same as pass 1's?
  jp nz,changed
  ld hl,(POS)    ; the image's size
  ld de,(SIZE1)
  or a
  sbc hl,de      ; the same as pass 1's?
  jp nz,changed

; After pass 2 the temporary becomes
; the COM. Before it, make the
; temporary pass 2 writes.

nextPass:
  ld a,(PASS)
  cp 2           ; pass 2 just ended?
  jp z,publish
  inc a
  ld (PASS),a    ; pass 2
  call makeTemp  ; a free name: old
  jr passLoop    ; temporaries stay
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
%include "CALLCOMP.ASM"
%include "INTCOMP.ASM"
%include "RANGE.ASM"
%include "RGANAL.ASM"
%include "RGEMIT.ASM"
%include "RGWIDE.ASM"
%include "RGLOGIC.ASM"
%include "RGTYPE.ASM"
%include "F32LET.ASM"
%include "STREMIT.ASM"
%include "F32ELEM.ASM"
%include "PIPE.ASM"
%include "INTPRT.ASM"
%include "NAMES.ASM"
%include "SYMBOLS.ASM"
%include "BINDING.ASM"
%include "STRCOMP.ASM"
%include "NUMCOMP.ASM"
%include "MATHOUT.ASM"
%include "EXPR.ASM"
%include "EXPRCOMP.ASM"
%include "WORDCOMP.ASM"
%include "MATHCOMP.ASM"
%include "STREXPR.ASM"
%include "LEX.ASM"
%include "KEYWORDS.INC"
%include "DATA.ASM"
