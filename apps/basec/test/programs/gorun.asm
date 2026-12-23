; Test program for RGERROR, the error
; raise of the transfer module in
; src/runtime/goto.asm. Run by
; tools/qualify-goto-runtime.mjs, which
; links in the console runtime with its
; footer pointer set to FOOTER and its
; application jump aimed at TESTAPP, as
; the compiler would patch them.
; For each case the host sets LINEARG,
; DESTARG and an optional console
; prefix. A target of VALID must arrive
; with IX and IY kept and print PASS.
; Zero or FFFFh is raised through
; RGERROR as UNDEF'D STATEMENT or
; SYNTAX for that line. Each run ends in
; warm boot with its exit status
; checked.

%include "GOADDR.INC"
%include "CONSOLE.ASM"
%include "GOTO.ASM"

; Print the prefix, if there is one, so
; the error must start a new line, then
; transfer to DESTARG for BASIC line
; LINEARG. Never returns. Main registers
; and flags are scratch.

TESTAPP:
  ld a,(PREFLEN)
  or a           ; no prefix to print?
  jr z,NOPREFIX
  ld hl,PREFBUF  ; the prefix text
  ld b,a         ; its length
  call RT_PRINT

NOPREFIX:
  ld hl,(LINEARG)
  ld de,(DESTARG)
  ld a,d         ; the target
  and e
  inc a          ; FFFFh?
  jr z,TSYNTAX
  ld a,d
  or e           ; zero?
  jr z,TUNDEF
  ex de,hl
  jp (hl)        ; the target

TSYNTAX:
  ld de,SYNTMSG
  ld b,SYNTLEN   ; its length
  jp RGERROR

TUNDEF:
  ld de,UNDEFMSG
  ld b,UNDEFLEN  ; its length
  jp RGERROR

; The transfer worked.

VALID:
  ld hl,TEXT     ; PASS
  ld b,4         ; the length of PASS
  call RT_PRINT
  jp REXIT       ; exit with status 0
TEXT:     DB    "PASS"
UNDEFMSG: DB    "?UNDEF'D STATEMENT"
  DB " ERROR IN "

UNDEFEND:
UNDEFLEN  EQU   UNDEFEND-UNDEFMSG
SYNTMSG:  DB    "?SYNTAX ERROR IN "

SYNTEND:
SYNTLEN   EQU   SYNTEND-SYNTMSG
LINEARG:  DW    0
DESTARG:  DW    0
PREFLEN:  DB    0
PREFBUF:  DS    80

; The program footer START checks: the
; magic, the image end, 768 bytes of
; room for the stack and the entry.

FOOTER:   DB    "BZ01"
  DW PROGEND,768,START

; Magic and the addresses the host
; reads, after the program image.

PROGEND:
  DB "BZGT"
  DW TESTAPP,VALID,LINEARG,DESTARG
  DW GOBASE,DECBUF,CONTEXT,START
  DW PREFLEN,PREFBUF
