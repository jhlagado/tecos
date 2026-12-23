; Startup for a program that uses the
; control module. Free memory then runs:
; the image, the control arena of at
; most CTSIZE bytes for GOSUB and FOR
; frames, arrays growing up from the
; arena's end, strings growing down to
; meet them, as in Microsoft BASIC, and
; the 768-byte CPU stack below the OS.
; The context words used are 10, the
; arrays' free end, 12, the strings'
; low end, 14, the image end, and 20,
; the arrays' base.

CTSIZE    EQU   1024

; Entered by the console's startup jump
; once it has checked the footer and set
; up the context. Give the arena the
; bytes from the image end, up to
; CTSIZE or the strings' low end, and
; start the arrays after it. Then run
; the first BASIC statement. A refused
; arena is RT_FAIL. Main registers
; change.

CTRLBOOT:
  ld hl,(RT_CTX+14)
  ld de,CTSIZE   ; a full arena
  add hl,de      ; would end here
  jr c,CTSMALL   ; past FFFFh
  ex de,hl       ; DE = that end
  ld hl,(RT_CTX+12)
  or a           ; clear borrow
  sbc hl,de      ; below the strings?
  jr nc,CTFITS

; Less room: the arena takes all of it.

CTSMALL:
  ld de,(RT_CTX+12)

CTFITS:
  ld hl,(RT_CTX+14)
  push de        ; the arena's end
  call CTINIT    ; arena from HL to DE
  pop de
  jp c,RT_FAIL   ; START rules it out

; The arrays start, empty, at its end.

  ex de,hl       ; HL = the arena's end
  ld (RT_CTX+10),hl
  ld (RT_CTX+20),hl
  jp CTAPP       ; first BASIC statement
%include "CONTROL.ASM"

; The template builder reads the export
; table here and drops it. The program's
; code starts at CTAPP.

CTAPP:
  DB "BZCT"
  DW CTRLBOOT,GSUBCTX,RRETURN,CTAPP
  DW CTBASE,CTLIMIT,CTNEXT,GSUBPUSH
