; Errors. Every error stops the build
; and prints file, line, column and
; message. Most entries are three bytes:
; LD A with the message's number, then
; 01h, the opcode of LD BC,nn, which
; takes the next entry's load as its
; operand. So each entry keeps its
; number in A and runs on through the
; rest into ERROR.

; The command line named no source.

ERUSE:
  ld a,1

; LD BC,nn: passes over ERBEG's load.

  DB 1

; No statement can start with this byte.

ERBEG:
  ld a,2

; LD BC,nn: passes over ERUNK's load.

  DB 1

; A name that is no operation.

ERUNK:
  ld a,3

; LD BC,nn: passes over ERLONG's load.

  DB 1

; A name past its length.

ERLONG:
  ld a,4

; LD BC,nn: passes over ERNUM's load.

  DB 1

; A malformed number.

ERNUM:
  ld a,5

; LD BC,nn: passes over ERSTR's load.

  DB 1

; A malformed string or character.

ERSTR:
  ld a,6

; LD BC,nn: passes over EREXPR's load.

  DB 1

; An expression is missing or malformed.

EREXPR:
  ld a,7

; LD BC,nn: passes over ERRNG's load.

  DB 1

; A value that does not fit its place.

ERRNG:
  ld a,8

; LD BC,nn: passes over ERFWD's load.

  DB 1

; A forward expression needs more than a
; pending entry holds.

ERFWD:
  ld a,9

; LD BC,nn: passes over ERKNOW's load.

  DB 1

; This value must be known here.

ERKNOW:
  ld a,10

; LD BC,nn: passes over ERDUP's load.

  DB 1

; A name defined twice.

ERDUP:
  ld a,11

; LD BC,nn: passes over ERUND's load.

  DB 1

; A symbol never defined.

ERUND:
  ld a,12

; LD BC,nn: passes over ERPRIV's load.

  DB 1

; A private label left undefined as its
; scope closed.

ERPRIV:
  ld a,13

; LD BC,nn: passes over ERSCOP's load.

  DB 1

; A private name with no global label
; before it.

ERSCOP:
  ld a,14

; LD BC,nn: passes over ERFAR's load.

  DB 1

; A jump past a signed byte.

ERFAR:
  ld a,15

; LD BC,nn: passes over ERTEXT's load.

  DB 1

; Text after a statement.

ERTEXT:
  ld a,16

; LD BC,nn: passes over ERFULL's load.

  DB 1

; The arena has run out.

ERFULL:
  ld a,17

; LD BC,nn: passes over ERLINE's load.

  DB 1

; A line too long: past 128 characters
; of code, or past the window.

ERLINE:
  ld a,18

; LD BC,nn: passes over ERFILE's load.

  DB 1

; A source file that cannot be opened.

ERFILE:
  ld a,19

; LD BC,nn: passes over ERINCL's load.

  DB 1

; A malformed %INCLUDE.

ERINCL:
  ld a,20

; LD BC,nn: passes over ERCYC's load.

  DB 1

; A file that includes itself.

ERCYC:
  ld a,21

; LD BC,nn: passes over ERINC2's load.

  DB 1

; Includes nested past the limit.

ERINC2:
  ld a,22

; LD BC,nn: passes over ERDIR's load.

  DB 1

; A directive this assembler does
; not have.

ERDIR:
  ld a,23

; LD BC,nn: passes over ERDIV0's load.

  DB 1

; Division by zero in an expression.

ERDIV0:
  ld a,24

; LD BC,nn: passes over ERDEEP's load.

  DB 1

; An expression nested past the stack.

ERDEEP:
  ld a,25

; LD BC,nn: passes over ERDISK's load.

  DB 1

; A write that failed: usually a
; full disk.

ERDISK:
  ld a,26

; LD BC,nn: passes over ERREL's load.

  DB 1

; A value no page offset can correct.

ERREL:
  ld a,27

; LD BC,nn: passes over ERBASE's load.

  DB 1

; A COM or driver that does not start
; at 0100h.

ERBASE:
  ld a,28

; LD BC,nn: passes over ERBACK's load.

  DB 1

; An ORG below the cursor.

ERBACK:
  ld a,29

; LD BC,nn: passes over ERCOND's load.

  DB 1

; A %IF, %ELSE or %ENDIF out of balance
; in its file.

ERCOND:
  ld a,32

; LD BC,nn: passes over ERNEED's load.

  DB 1

; A driver with no INIT or REMOVE.

ERNEED:
  ld a,30
  jr ERROR       ; This entry is the
                 ; last of the run.

; ERFORM reports operands that fit no
; form, pointing at the mnemonic.

ERFORM:
  ld hl,(MNPOS)  ; A form error points
                 ; at the operation.
  ld (ERRP),hl   ; ERRP had the last
                 ; token read.
  ld a,31

; ERROR prints the place and the message
; numbered A, then ends the build. No
; place is printed before the first
; line. Never returns.

ERROR:
  ld (ERRNO),a

; Any depth of stack may be left behind.

  ld hl,(TPATOP)
  ld sp,hl
  call SPINCLR   ; Before recording the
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
  call PRNAME    ; NAME.TYP, without its
                 ; blanks.

; Then the line.

  ld hl,(LINENO)
  call PRCOLON
  ld hl,(ERRP)   ; The column is the
                 ; place in the line.
  ld de,(LINEP)  ; Less the line's
                 ; start, plus one.
  or a
  sbc hl,de
  inc hl
  call PRCOLON   ; The column.
  ld a,':'       ; Then a colon and a
                 ; space.
  call PRCH
  call PRSP

.msg:
  ld a,(ERRNO)   ; Saved through the
                 ; printing above.
  call MSGOUT

; An undefined symbol is named as well.

  ld hl,(UNDEFR)
  ld a,h         ; Zero unless one was
                 ; set.
  or l
  jr z,.nl
  call PRSP

; Its flags, just before its name.

  ld hl,(UNDEFR)
  ld de,RFLAG
  add hl,de
  ld a,(hl)
  push af        ; Flags survive the
                 ; period's print.
  and FLPRIV     ; A private name prints
                 ; with its period.
  push hl
  ld a,'.'
  call nz,PRCH
  pop hl
  pop af         ; The flags again.
  and FLLEN      ; The record's length,
                 ; less one.
  inc a          ; B counts the
                 ; characters to print.
  ld b,a

.nm:
  inc hl         ; The next character of
                 ; the name.
  ld a,(hl)
  push hl        ; The BDOS changes all
                 ; registers.
  push bc
  call PRCH
  pop bc
  pop hl
  djnz .nm       ; Each character of the
                 ; name.

.nl:
  ld hl,TXTNL
  call PRTEXT
  jp ERREXIT     ; Any work file must
                 ; go.

; A line's end on the console.

TXTNL:    ISTR  "\r\n"

; ERREAD: a source read gave a status
; other than the end of the file.

ERREAD:
  ld a,34
  jp ERROR

; ERRENAME: the output or the debug
; file could not take its name.

ERRENAME:
  ld a,35
  jp ERROR

; PRCOLON prints a colon, then HL in
; decimal with no leading zeros.

PRCOLON:
  xor a          ; No digit has been
                 ; shown yet.
  ld (PRSEEN),a
  push hl        ; The number waits
                 ; while the colon
                 ; prints.
  ld a,':'
  call PRCH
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
  jr PRCH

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
  call PRCH
  pop hl
  ret

; PRSP prints a space.

PRSP:
  ld a,' '

; PRCH prints the character in A.
; Changes all registers but those the
; BDOS keeps.

PRCH:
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

; PRTEXT prints the text at HL, which
; has bit 7 on its last byte.

PRTEXT:
  ld a,(hl)
  and $7F        ; The mark is not
                 ; printed.
  push hl        ; The BDOS changes HL.
  call PRCH
  pop hl
  bit 7,(hl)     ; Tested before the
                 ; INC, which leaves Z.
  inc hl
  jr z,PRTEXT
  ret

; PRNAME prints the 11-byte file name at
; HL as NAME.TYP, without its blanks.

PRNAME:
  ld b,8         ; Eight of name first.
  call .part
  ld a,(hl)      ; A blank type prints
                 ; nothing, no period.
  cp ' '
  ret z
  push hl        ; Kept while the period
                 ; prints.
  ld a,'.'
  call PRCH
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
  call nz,PRCH
  pop bc
  pop hl
  djnz .part     ; All B bytes of the
                 ; field.
  ret
