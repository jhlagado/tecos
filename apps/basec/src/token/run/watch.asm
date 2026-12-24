; ON CHANGE, YIELD and KEY.

; ON CHANGE keeps a record for each
; value it lists: a scalar, a string or
; one element. YIELD compares each value
; with the copy in its record and calls
; the routine of the first list that
; differs. An assignment does nothing
; extra.

; A record is an array of eleven bytes,
; so it never moves and the collector
; steps over it. After the four-byte
; header:
;   0 the next record
;   2 its list, the first item's token
;   4 the value's cell
;   6 its size, bit 7 set until compared
;   7 the copy of a number
; For a string that is the address of
; its copy, in a string array of one
; element, so the collector keeps its
; text and moves both descriptors
; together.

%include "WATCHREC.ASM"
; ON CHANGE list GOSUB line, HL at
; CHANGE. An item that this list has
; already is left alone, so the
; statement can run again.

xOnChg:
  inc hl
  ld (WGroup),hl
ocItem:
  call target
  push hl
%include "WATCHADD.ASM"
ocNext:
  pop hl         ; the source
  ld a,(hl)
  inc hl
  cp ','
  jr z,ocItem
  dec hl
  cp 17          ; GOSUB and its line
  jp nz,synErr
  call tokSkip
  rst $28

; Make an array of DE + 1 elements of C
; bytes for the zero cell at HL.
ocBlock:
  ld (ARWORD),de
  ld de,ARWORD
  ld b,1
  jp AR_DIM

; YIELD, HL after it. The first value
; that differs chooses its list. The
; rest of the list is brought up to date
; too, so one call answers for all of
; it. The routine returns to this YIELD,
; which looks again and goes on when
; nothing differs.

xYield:
  dec hl
  push hl        ; YIELD itself
%include "WATCHCMP.ASM"
ywEnd:
  ld hl,(WGroup)
  ld a,h
  or l
  jr nz,ywCall
  pop hl         ; nothing differs
  inc hl
  rst $28
ywCall:
  ex (sp),hl     ; back to YIELD
  call yldFrame
  pop hl         ; the list
ywFind:
  ld a,(hl)
  cp 17
  jp z,xGoto
  call tokSkip
  jr ywFind

; Exchange DE and HL, with HL the text
; of the descriptor that was at DE.
ywText:
  ex de,hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret

; KEY(x) is -1 while a key of the matrix
; is down, else 0. A number is row times
; eight plus bit, 0 to 63. A string
; gives its first character: a letter of
; either case, a digit, a space or one
; of , - . / : ; and =. Their keys are
; in the order of ASCII, 29 below it,
; but for the space bar. ? and > are the
; keys of / and . again. On a serial
; console no key is down.

prHeld:
  call prbrack   ; DE = the value
  push hl
  call topTag
  dec a          ; a string?
  jr nz,khNum
%include "KEYTEXT.ASM"
khNum:
  call chkByte
  ld a,(de)
%include "KEYBIT.ASM"
  ld a,(Console)
  or a
  jr z,khPut     ; serial: none
  ld a,c
khPut:
  ld c,a
  rst $20
  call newWord
  ld a,c
  ld (de),a
  inc de
  ld (de),a
  dec de
  pop hl
  ret
