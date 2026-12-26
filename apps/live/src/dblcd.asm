; The Debugger's LCD views and their
; drawing. dbviews.asm dispatches to
; them and dbkeys.asm reads the matrix.

; The last row is available for
; confirmation and error messages.

ExitLcd:
  ISTR "Program ended"
  ISTR "F10 restart"
  ISTR "Q Quit LIVE"
  ISTR "E Edit"

; Write B rows of text at HL into the
; cleared LcdMem, from row 0. Each row's
; last character has bit 7 set, and the
; spaces after it stay.
; In HL, B.

lcdPage:
  ld de,LcdMem

lcdText:

.row:
  push de

.char:
  ld a,(hl)
  and $7F
  ld (de),a
  inc de
  bit 7,(hl)     ; The row's last?
  inc hl
  jr z,.char
  ex (sp),hl     ; The row's start,
  ld a,20
  call addA      ; and the next row's.
  ex de,hl
  pop hl
  djnz .row
  ret

; Prepare the text field for an address
; row. Column 0 is the marker, 1 to 4
; the address and 5 the gutter. Text can
; use columns 6 to 18. A selects the
; row. Return its start in HL.

lcdAddr:
  call lcdRowAt
  push hl
  ld e,6         ; lcdRowAt left D zero.
  add hl,de
  ld e,13
  jr lcdSpan

; With labels, a label at LsAt gets a
; row of its own, NAME:, above its
; instruction, but never the last row.
; sName finds none without labels.

cdLabel:
  ld a,(CdLine)
  cp 3
  ret nc
  call lcdRow
  ld hl,(LsAt)
  call sName
  jr c,.none
  ld a,':'
  call putc
  ld hl,CdLine
  inc (hl)

.none:

; End a formatted row: putc writes to
; the message row again.

lcdDone:
  xor a
  ld (LcdSkip),a    ; Nothing more is
                    ; dropped.
  ld h,a
  ld l,a

outSet:
  ld (LcdOut),hl
  ret

; Row A of LcdMem formatted from column
; 0 to 19: its start in HL.

lcdRow:
  call lcdRowAt
  push hl        ; DE is 20.

; LcdOut at HL, LcdEnd DE past it; HL
; the row's start from the stack.

lcdSpan:
  ld (LcdOut),hl
  add hl,de
  ld (LcdEnd),hl
  pop hl
  ret

; Start of LCD row A.

lcdRowAt:
  ld hl,LcdMem-20
  ld de,20

; Add DE to HL, A plus one times.
; In A, DE, HL. Out HL.

stepTo:
  add hl,de
  dec a
  jp p,stepTo
  ret

; Count the hint down; redraw the view
; when it ends.

ttlTick:
  ld hl,(TtlLeft)
  ld a,h
  or l
  ret z
  dec hl
  ld (TtlLeft),hl
  ld a,h
  or l
  ret nz

; Draw LcdMem, or the four rows at HL.

; Draw the current view, or the exit
; page once the program has ended, with
; any message on its row.

lcdStop:
  call lcdPause
  call lcdClear
  call whyA
  jp z,viewGo    ; A is VW_DRAW.
  ld hl,ExitLcd
  ld b,3
  inc b          ; and the Edit row
  call lcdPage

lcdShow:
  ld hl,LcdMem

lcdDraw:
  ld bc,4        ; From row B, C rows.
  call lcdRows
  ret c

; Text printed outside a formatted row,
; such as a step refusal, replaces the
; last row until the next redraw, or row
; 0 when MsgUp is set: B's message above
; a selection on the last row.

lcdMsg:
  ld hl,MsgN
  ld a,(hl)
  or a
  ret z          ; No message.
  ld (hl),0      ; Shown once.
  ld c,a
  ld hl,MsgBuf
  call addA      ; Past its text.
  ex de,hl
  ld a,20
  sub c
  ld b,a
  ld a,' '
  call nz,fill   ; Spaces to the row's
                 ; end.
  ld hl,MsgUp
  ld a,(hl)      ; 3 for row 0,
  ld (hl),0
  xor 3          ; else row 3.
  ld b,a
  ld hl,MsgBuf

rowOut:
  ld c,2         ; TN_LCD
  jp TEC_SVC

; Advance the spinner in cell 20 once
; a snapshot holds the program's LCD.
; Keeps HL. No caller holds DE.

insStep:

LcdValid:
  ret            ; NOP after lcdSnap.
  push hl
  ld hl,InsRow+19
  ld a,(hl)
  xor '|'^'-'    ; Alternate.
  ld (hl),a
  ld d,a
  ld bc,$E716    ; LCMD row 3 col 19
  call TEC_SVC
  ld b,d
  ld c,24        ; TN_LBYTE
  call nc,TEC_SVC   ; Not after a
                    ; timeout.
  pop hl
  ret

InsRow:   DB    "Entering debug...  -"

lcdRows:
  push bc
  ld c,2         ; TN_LCD advances HL.
  call TEC_SVC
  pop bc
  ret c
  inc b
  dec c
  jr nz,lcdRows
  ret

; putc calls putTo with its registers
; saved and the character in E. The
; character goes into a formatted row
; while LcdOut is set. Otherwise the
; message row keeps it if it is
; printable, up to MsgN of twenty.

putTo:
  ld hl,(LcdOut)
  ld a,h
  or l
  jr nz,lcdPut   ; Into a formatted row,
  ld a,e         ; else the message row.
  cp ' '
  ret c
  ld hl,MsgN
  ld a,(hl)
  cp 20
  ret nc         ; The row is full.
  inc (hl)
  ld hl,MsgBuf
  call addA
  ld (hl),e
  ret

; From putTo with HL not zero.

lcdPut:

; Keep the output pointer in HL on
; the usual unpanned path.

  ld a,(LcdSkip)
  or a
  jr z,.put
  dec a
  ld (LcdSkip),a
  ret

.put:
LcdEnd    EQU   $+1
  ld bc,0        ; Where the row's field
                 ; ends.
  or a
  sbc hl,bc
  jr z,.clip
  add hl,bc
  ld (hl),e
  inc hl
  jp outSet

.clip:
  ld a,1
  ld (LcdClip),a
  dec bc
  ld a,$7E       ; The LCD's right
                 ; arrow.
  ld (bc),a
  ret

; Four hex digits of HL at DE, which
; moves past them.
; In HL, DE.

incW:
  inc de

lcdW:
  ld a,h
  call lcdHex
  ld a,l

lcdHex:
  push af
  rrca
  rrca
  rrca
  rrca
  call lcdDigit
  pop af

lcdDigit:
  and $0F
  cp 10
  sbc a,$69
  daa
  ld (de),a
  inc de
  ret

; Clear all four character rows.

lcdClear:
  call cgFree    ; The last Code draw
                 ; kept the program's
                 ; CGRAM here.

lcdBlank:
  ld de,LcdMem
  ld b,80
  ld a,' '
  jp fill

; Space toggles a breakpoint at the
; address the view marks and says so on
; the message row, or on row 0 when
; Code's selection is on the last row.
; Only loaded COM addresses are
; writable.

lcdBreak:
  ld a,VW_MARK
  call viewGo    ; HL the address, carry
                 ; for none.
  jr c,.show     ; None, perhaps with a
                 ; message why.
  call inCom
  jr c,.row
  push hl
  call say
  ISTR "BP "
  call bpFind
  jr c,.add
  xor a
  ld (hl),a
  inc hl
  ld (hl),a
  call say
  ISTR "REMOVED "
  jr .addr

.add:
  ld hl,0
  call bpFind
  pop de
  push de
  jr c,.full
  ld (hl),e
  inc hl
  ld (hl),d
  call say
  ISTR "SET "

.addr:
  ld a,1
  ld (BpDirty),a
  ld (PairMod),a
  ld (SESSION+135),a
  pop hl
  call hex4

.row:
  jp cdSay

.show:
  jp lcdStop

.full:
  pop hl
  call say
  ISTR "FULL (8)"
  jr .row

; A title or breakpoint message must
; leave the selected Code row clear.

msgPos:
  ld a,(LcdView)
  or a
  ret nz
CdSelR    EQU   $+1
  ld a,0
  cp 3
  ret nz
  ld (MsgUp),a
  ret

; Only the loaded COM can carry a stop:
; carry, and the message, when HL is
; outside the program's memory or past
; the COM's end.
; In HL. Out carry. Keeps HL.

inCom:
  call outside
  jr c,.out
  call cpEnd
  ccf
  ret nc         ; Below the COM's end.

.out:
  call refuse    ; Carry, to the caller.
  ISTR "Not in the COM"

LcdKeys   EQU   SESSION+495

lcdPause:
  ld a,(LcdOwn)
  or a
  ret z
  xor a
  ld (LcdOwn),a

; GuestLcd takes the program's four rows
; and its address, and the panel is left
; in Tecos's normal modes for the
; Debugger to draw.

lcdSnap:
  ld b,0
  call lcdSav
  ret c
  ld (LcdValid),a   ; A=0 is NOP.
  ret

; The entry snapshot, then the note on
; the bottom row. Stops take theirs
; through lcdPause without a note.

insSnap:
  call lcdSnap
  ret c

insNote:
  ld hl,InsRow
  ld b,3
  jp rowOut

; Keep the program's LCD across debugger
; stops through Tecos's TN_LSAV (ABI
; 6.3). The panel reports its text and
; address, which TN_LSAV reads back for
; every program. It cannot report the
; entry mode, display control or display
; shift: Tecos records them when the
; program sets them through TN_LCMD, as
; Tecos programs and MON3 do, and
; TN_LSAV gives them back. A program
; that sets them at the port gets
; Tecos's normal modes. Code borrows and
; returns the program's CGRAM. The
; program owns the panel until the next
; stop.

lcdPlay:
  ld a,(LcdOwn)
  or a
  ret nz
  inc a
  ld (LcdOwn),a

; The restore goes through TN_LSAV, not
; TN_LCD, so it does not tell Tecos the
; program claimed the ROM's bottom
; status row.

lcdGuest:
  ld a,(LcdValid)
  or a
  ret nz         ; RET: no snapshot.
  ld b,1

lcdSav:
  ld c,TN_LSAV
  ld hl,GuestLcd
  jp TEC_SVC
