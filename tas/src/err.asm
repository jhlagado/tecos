; Errors. Every error stops the build
; and prints file, line, column and
; message. Most entries are three bytes:
; LD A with the message's number, then
; 01h, the opcode of LD BC,nn, which
; takes the next entry's load as its
; operand. So each entry keeps its
; number in A and runs on through the
; rest into error.

; The command line named no source.

erUse:
  ld a,1

; LD BC,nn: passes over erBeg's load.

  DB 1

; No statement can start with this byte.

erBeg:
  ld a,2

; LD BC,nn: passes over erUnk's load.

  DB 1

; A name that is no operation.

erUnk:
  ld a,3

; LD BC,nn: passes over erLong's load.

  DB 1

; A name past its length.

erLong:
  ld a,4

; LD BC,nn: passes over erNum's load.

  DB 1

; A malformed number.

erNum:
  ld a,5

; LD BC,nn: passes over erStr's load.

  DB 1

; A malformed string or character.

erStr:
  ld a,6

; LD BC,nn: passes over erExpr's load.

  DB 1

; An expression is missing or malformed.

erExpr:
  ld a,7

; LD BC,nn: passes over erRng's load.

  DB 1

; A value that does not fit its place.

erRng:
  ld a,8

; LD BC,nn: passes over erFwd's load.

  DB 1

; A forward expression needs more than a
; pending entry holds.

erFwd:
  ld a,9

; LD BC,nn: passes over erKnow's load.

  DB 1

; This value must be known here.

erKnow:
  ld a,10

; LD BC,nn: passes over erDup's load.

  DB 1

; A name defined twice.

erDup:
  ld a,11

; LD BC,nn: passes over erUnd's load.

  DB 1

; A symbol never defined.

erUnd:
  ld a,12

; LD BC,nn: passes over erPriv's load.

  DB 1

; A private label left undefined as its
; scope closed.

erPriv:
  ld a,13

; LD BC,nn: passes over erScop's load.

  DB 1

; A private name with no global label
; before it.

erScop:
  ld a,14

; LD BC,nn: passes over erFar's load.

  DB 1

; A jump past a signed byte.

erFar:
  ld a,15

; LD BC,nn: passes over erText's load.

  DB 1

; Text after a statement.

erText:
  ld a,16

; LD BC,nn: passes over erFull's load.

  DB 1

; The arena has run out.

erFull:
  ld a,17

; LD BC,nn: passes over erLine's load.

  DB 1

; A line too long: past 128 characters
; of code, or past the window.

erLine:
  ld a,18

; LD BC,nn: passes over erFile's load.

  DB 1

; A source file that cannot be opened.

erFile:
  ld a,19

; LD BC,nn: passes over erIncl's load.

  DB 1

; A malformed %INCLUDE.

erIncl:
  ld a,20

; LD BC,nn: passes over erCyc's load.

  DB 1

; A file that includes itself.

erCyc:
  ld a,21

; LD BC,nn: passes over erInc2's load.

  DB 1

; Includes nested past the limit.

erInc2:
  ld a,22

; LD BC,nn: passes over erDir's load.

  DB 1

; A directive this assembler does
; not have.

erDir:
  ld a,23

; LD BC,nn: passes over erDiv0's load.

  DB 1

; Division by zero in an expression.

erDiv0:
  ld a,24

; LD BC,nn: passes over erDeep's load.

  DB 1

; An expression nested past the stack.

erDeep:
  ld a,25

; LD BC,nn: passes over erDisk's load.

  DB 1

; A write that failed: usually a
; full disk.

erDisk:
  ld a,26

; LD BC,nn: passes over erRel's load.

  DB 1

; A value no page offset can correct.

erRel:
  ld a,27

; LD BC,nn: passes over erBase's load.

  DB 1

; A COM or driver that does not start
; at 0100h.

erBase:
  ld a,28

; LD BC,nn: passes over erBack's load.

  DB 1

; An ORG below the cursor.

erBack:
  ld a,29

; LD BC,nn: passes over erCond's load.

  DB 1

; A %IF, %ELSE or %ENDIF out of balance
; in its file.

erCond:
  ld a,32

; LD BC,nn: passes over erNeed's load.

  DB 1

; A driver with no INIT or REMOVE.

erNeed:
  ld a,30
  jr error       ; This entry is the
                 ; last of the run.

; erForm reports operands that fit no
; form, pointing at the mnemonic.

erForm:
  ld hl,(MNPOS)  ; A form error points
                 ; at the operation.
  ld (ERRP),hl   ; ERRP had the last
                 ; token read.
  ld a,31

; error prints the place and the message
; numbered A, then ends the build. No
; place is printed before the first
; line. Never returns.

error:
  ld (ERRNO),a

; Any depth of stack may be left behind.

  ld hl,(TPATOP)
  ld sp,hl
  call spinClr   ; Before recording the
                 ; diagnostic line.
  ld hl,DEFDMA   ; What prints now is
                 ; also kept, for
                 ; TED.ERR.
  ld (ERRTP),hl

; Line 0: no source reading has begun.

  ld hl,(LINENO)
  ld a,h
  or l
  jr z,.msg

; The current file's record has
; its name.

  ld hl,(CURNAME)
  ld de,NNAME
  add hl,de
  call prName    ; NAME.TYP, without its
                 ; blanks.

; Then the line.

  ld hl,(LINENO)
  call prColon
  ld hl,(ERRP)   ; The column is the
                 ; place in the line.
  ld de,(LINEP)  ; Less the line's
                 ; start, plus one.
  or a
  sbc hl,de
  inc hl
  call prColon   ; The column.
  ld a,':'       ; Then a colon and a
                 ; space.
  call prCh
  call prSp

.msg:
  ld a,(ERRNO)   ; Saved through the
                 ; printing above.
  call msgOut

; An undefined symbol is named as well.

  ld hl,(UNDEFR)
  ld a,h         ; Zero unless one was
                 ; set.
  or l
  jr z,.nl
  call prSp

; Its flags, just before its name.

  ld hl,(UNDEFR)
  call nameLen   ; B: the name length.
  push bc        ; The count waits.
  ld de,RFLAG
  add hl,de
  ld a,(hl)
  push af        ; Flags survive the
                 ; period's print.
  and FLPRIV     ; A private name prints
                 ; with its period.
  push hl
  ld a,'.'
  call nz,prCh
  pop hl
  pop af         ; The flags again.
  pop bc         ; B: the name's length.
  inc hl         ; Past its number and
  inc hl         ; case, to one before
  inc hl         ; its name.

.nm:
  inc hl         ; The next character of
                 ; the name.
  ld a,(hl)
  and $7F        ; Bit 7 is the end.
  push hl        ; The BDOS changes all
                 ; registers.
  push bc
  call prCh
  pop bc
  pop hl
  djnz .nm       ; Each character of the
                 ; name.

.nl:
  ld hl,TXTNL
  call prText
  jp errExit     ; Any work file must
                 ; go.

; A line's end on the console.

TXTNL:    ISTR  "\r\n"

; erRead: a source read gave a status
; other than the end of the file.

erRead:
  ld a,34
  jp error

; erRename: the output or the debug
; file could not take its name.

erRename:
  ld a,35
  jp error

; prColon prints a colon, then HL in
; decimal with no leading zeros.

prColon:
  xor a          ; No digit has been
                 ; shown yet.
  ld (PRSEEN),a
  push hl        ; The number waits
                 ; while the colon
                 ; prints.
  ld a,':'
  call prCh
  pop hl
  ld de,10000    ; The ten thousands
                 ; digit.
  call .dig      ; .dig drops a leading
                 ; zero.
  ld de,1000     ; The thousands digit.
  call .dig
  ld de,100      ; Hundreds.
  call .dig
  ld de,10       ; Tens.
  call .dig
  ld a,l         ; What remains is the
                 ; units.
  add a,'0'
  jr prCh

.dig:
  ld a,'0'-1     ; A counts how many DE
                 ; fit in HL.

.sub:
  inc a          ; The loop goes one
                 ; subtraction too far.
  or a
  sbc hl,de
  jr nc,.sub
  add hl,de      ; The last subtraction
                 ; is undone.
  ld c,a         ; C holds the digit
                 ; from here on.
  ld a,(PRSEEN)  ; A zero prints only
                 ; after a nonzero.
  or a
  jr nz,.show
  ld a,c         ; Still in the leading
                 ; zeros.
  cp '0'         ; Another zero is
                 ; dropped.
  ret z
  ld (PRSEEN),a  ; A non-zero digit ends
                 ; them.

.show:
  ld a,c
  push hl        ; The rest of the
                 ; number waits.
  call prCh
  pop hl
  ret

; prSp prints a space.

prSp:
  ld a,' '

; prCh prints the character in A.
; Changes all registers but those the
; BDOS keeps.

prCh:
  ld e,a
  ld hl,(ERRTP)  ; Bit 7 of L: an
                 ; error's line is being
                 ; kept.
  bit 7,l
  jr z,.con      ; Off before an error,
                 ; and past the record.
  ld (hl),e      ; E is still the
                 ; character.
  inc l
  ld (ERRTP),hl

.con:
  ld c,FBCON
  jp BDOS

; prText prints the text at HL, which
; has bit 7 on its last byte.

prText:
  ld a,(hl)
  and $7F        ; The mark is not
                 ; printed.
  push hl        ; The BDOS changes HL.
  call prCh
  pop hl
  bit 7,(hl)     ; Tested before the
                 ; INC, which leaves Z.
  inc hl
  jr z,prText
  ret

; prName prints the 11-byte file name at
; HL as NAME.TYP, without its blanks.

prName:
  ld b,8         ; Eight of name first.
  call .part
  ld a,(hl)      ; A blank type prints
                 ; nothing, no period.
  cp ' '
  ret z
  push hl        ; Kept while the period
                 ; prints.
  ld a,'.'
  call prCh
  pop hl
  ld b,3         ; Then three of type.

.part:
  ld a,(hl)      ; Up to B characters,
                 ; the blanks left out.
  inc hl
  and $7F        ; Attribute bits are
                 ; not part of a name.
  push hl        ; Pointer and count
                 ; stay safe.
  push bc
  cp ' '         ; A blank pads the
                 ; field; it is not
                 ; shown.
  call nz,prCh
  pop bc
  pop hl
  djnz .part     ; All B bytes of the
                 ; field.
  ret
