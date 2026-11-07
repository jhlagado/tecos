; Native optional-transfer helper probe.
; The harness links the console source
; with link-time footer/app pointers,
; and supplies line/destination data at
; TESTAPP. All helper execution is Z80.

%include "GOADDR.INC"
%include "CONSOLE.ASM"
%include "GOTO.ASM"

; Dispatch the requested transfer. The
; test observes either VALID or terminal
; error output and warm boot. Main
; registers/flags are scratch.

TESTAPP:
  ld a,(PREFLEN)
  or a           ; prefix is optional
  jr z,NOPREFIX
  ld hl,PREFBUF  ; native prefix bytes
  ld b,a         ; counted prefix bytes
  call RT_PRINT  ; write supplied prefix

NOPREFIX:
  ld hl,(LINEARG)
  ld de,(DESTARG)
  jp RGOTO       ; no resident compiler

VALID:
  ld hl,TEXT
  ld b,4         ; successful transfer
  call RT_PRINT
  jp REXIT       ; normal runtime exit
TEXT:     DB    "PASS"
LINEARG:  DW    0
DESTARG:  DW    0
PREFLEN:  DB    0
PREFBUF:  DS    80
FOOTER:   DB    "BZ01"
  DW PROGEND,768,START

PROGEND:
  DB "BZGT"
  DW TESTAPP,VALID,LINEARG,DESTARG
  DW RGOTO,DECBUF,CONTEXT,START
  DW PREFLEN,PREFBUF
