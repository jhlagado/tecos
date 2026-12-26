; The LCD views and the keys that drive
; them. Each view has a row in ViewTab:
; the routine that draws it, the routine
; for the arrow keys, the routine that
; finds the address Space marks, Enter's
; routine and the routine that supplies
; an address for Memory. A new view is a
; new row and needs no other dispatch.
; KeyTab maps keys to commands.

; The views, as LcdView holds them, in
; Tab order.

V_CODE    EQU   0   ; The first stop's
                    ; view.
V_REGS    EQU   1
V_SYMS    EQU   2   ; Labels, given a
                    ; valid map.
V_MEM     EQU   4
V_TEXT    EQU   5
NVIEW     EQU   6

; The number of each of a view's
; routines in its row of words.

VW_NAV    EQU   1
VW_MARK   EQU   2
VW_ENTER  EQU   3
VW_ADDR   EQU   4

; Polls of the matrix that the
; first-stop hint or a view's title
; stays on the bottom row, about half a
; second.

TITLEN    EQU   1100

ViewTab:

; Code

  DW lcdCode,lcdCNav,cdMark,cdEnter
  DW markCode

; Registers

  DW regView,regNav,markNone,regEdit
  DW regAddr

; Labels

  DW lcdSym,symNav,markSym,symEnter
  DW markSym

; Stack

  DW lcdStack,stkNav,markNone,stkEnter
  DW stkAddr

; Hex Memory and Text share the same
; operations.

  DW lcdBytes,memNav,markMem,memEdit
  DW memAddr

; An arrow or Enter goes to the view.
; Ctrl+Up/Down page Names and Stack.
; LIVE Code walks references. Memory
; handles its own paging.

viewNav:
  bit 1,b        ; Ctrl in lcdKey
  jr z,.one
  ld a,c         ; arrow
  cp K_LEFT
  jr nc,.one     ; Up and Down only.
  ld a,(LcdView)
  cp V_REGS+1    ; Code or Registers
  jr c,.one
  cp V_MEM
  jr nc,.one
  ld b,4

.page:
  push bc
  call .one
  pop bc
  djnz .page
  ret

.one:
  ld a,VW_NAV
  jr viewTo

; Enter opens the selection. Its key
; group leaves it out once the program
; has ended.

viewOpen:
  ld a,VW_ENTER

viewTo:

; Jump to the current view's routine
; number A in its row.
; In A.

viewGo:
  ld e,a
  ld a,(LcdView)
  cp V_TEXT
  jr c,.row
  dec a          ; Text uses the Hex
                 ; Memory row.

.row:
  ld d,a
  add a,a
  add a,a
  add a,d        ; Five words a row.
  add a,e
  ld hl,ViewTab
  call wordAt
  ld a,(KeyNow)  ; The arrows' routines
                 ; take the key.
  jp (hl)

; A group byte sets bit 7 and gives the
; required modifiers in bits 0..2. Bit 6
; waits for release. Bit 5 ignores the
; group's keys once the program has
; ended. Each key in the group has its
; command word.

KANY      EQU   7
KEYGROUP  EQU   $80
KEYWAIT   EQU   $40
KEYLIVE   EQU   $20

KeyTab:
  DB KEYGROUP+KEYWAIT+KEYLIVE+KM_FN
  DB K_5
  DW lcdRun      ; Fn+5: run, or run to
                 ; the selected line.
  DB K_1+1
  DW cdAddrs     ; Fn+2: Code's
                 ; addresses.
  DB K_1+2
  DW cdBase      ; Fn+3: hex or decimal.
  DB KEYGROUP+KEYWAIT+KM_FN
  DB K_6
  DW lcdFin      ; Fn+6: step out.
  DB K_7
  DW lcdOver     ; Fn+7: step over.
  DB K_8
  DW lcdStep     ; Fn+8: step into.
  DB KEYGROUP+KEYLIVE+0
  DB K_SPACE
  DW lcdBreak    ; Space: toggle a
                 ; breakpoint.
  DB KEYGROUP+0
  DB K_TAB
  DW viewNext    ; The next view.
  DB KEYGROUP+KEYLIVE+KANY
  DB K_ENTER
  DW viewOpen    ; Open the selection.
  DB K_F
  DW symFind     ; Find a name or
                 ; address.
  DB K_P
  DW viewPc

; Tab goes straight to viewSet.
; A direct jump saves its origin.

  DB K_M
  DW viewAddr
  DB K_C
  DW memCode
  DB KEYGROUP+0
  DB K_S
  DW pairSave
  DB K_L
  DW pairRead
  DB KEYGROUP+KANY
  DB K_E
  DW viewEdit
  DB K_Q
  DW viewQuit    ; Quit, once Y or Q
                 ; confirms.
  DB K_ESC
  DW lcdEsc      ; Retrace a jump.
  DB KEYGROUP+KEYWAIT+KM_FN
  DB K_1
  DW lcdHelp
  DB K_0
  DW viewRst     ; Fn+0: restart, once
                 ; asked.
  DB KEYGROUP+KM_SHIFT
  DB K_TAB
  DW viewPrev    ; The view before.
  DB KNONE

; Finish the message row with the
; question after the call, show it and
; read a key: zero when it is Y.
; Out A, Z.

ask:
  pop hl         ; The question.
  call istr      ; Print it.
  push hl        ; Return past it.
  call lcdMsg    ; Shown.
  call keyNext   ; The answer.
  cp K_Y         ; Yes?
  ret            ; Return.

; Zero when view A is unavailable.
; In A. Out Z. Keeps A.

vwNo:
  cp V_SYMS
  ret nz

.need:
  ld hl,SyOk

.test:
  inc (hl)
  dec (hl)
  ret

; Tab and Shift+Tab move through the
; views in order.

viewNext:
  ld c,1
  jr viewStep

viewPrev:
  ld c,NVIEW-1   ; Back one.

viewStep:
  ld a,(LcdView)

.step:
  add a,c
  cp NVIEW
  jr c,.in
  sub NVIEW

.in:
  call vwNo
  jr z,.step

; Show view A, with its name on row 0
; until a key or TITLEN polls.
; In A.

viewSet:
  ld (LcdView),a
  call lcdStop
  call whyA
  ret nz         ; The exit page needs
                 ; no view title.
  ld a,(LcdView)
  ld c,a
  ld hl,TtlPad
  call addA
  ld b,(hl)      ; Centred on the bottom
                 ; row:

.pad:
  call space     ; the spaces before it,
  djnz .pad
  ld a,c
  inc a
  ld hl,TtlNames
  call tabStr    ; the name

; After tabStr, C still names the view.
; Show both lines away from the cursor.
; Use rows 2/3 for bytes 0..7 and
; rows 0/1 for bytes 8..15. Then
; show free and total bytes in hex.
; The normal title timer clears both.

  call msgPos
  ld a,c
  cp V_MEM
  jr nz,ttlShow
  ld hl,SESSION-257
  call hex4      ; last usable byte
  ld a,(MmMark)
  and 8
  rrca
  rrca
  inc a          ; 1 or 3, XOR 3 at draw
  ld (MsgUp),a
  push af
  call lcdMsg
  pop af
  dec a          ; following row
  ld (MsgUp),a
  call say
  ISTR "FREE "
  ld hl,SESSION-256
  ld de,(SvcEnd)
  or a
  sbc hl,de      ; capacity less image
  call hex4
  call say
  ISTR "/"
  ld hl,SESSION-512
  call hex4      ; total from 0100h

; Draw the twenty characters at HL on
; the bottom row as a hint that clears
; after TITLEN polls or at the next key,
; as a title does.
; In HL.

ttlShow:
  call lcdMsg    ; Bottom by default.

ttlTime:
  ld hl,TITLEN
  ld (TtlLeft),hl
  ret

TtlNames:
  ISTR "CODE"
  ISTR "REGISTERS"
  ISTR "NAMES"
  ISTR "STACK"
  ISTR "MEMORY 0100-"
  ISTR "TEXT"
TtlPad:   DB    8,5,7,7,2,8

; Q confirms exit from the session.

pairRead:
  call ask
  ISTR "Reload? Lose all Y/N"
  jp nz,lcdStop
  ld a,'R'
  jr pairExit

pairSave:
  ld a,'W'

pairExit:
  push af
  call keyFree
  call saveLive
  jr c,.fail
  call stopSave
  jr c,.fail
  ld hl,StopTag
  ld a,(hl)
  or a
  jr z,.out
  ld (hl),'R'

.out:
  pop af
  jp liveExit

.fail:
  pop af
  jp lcdStop

viewQuit:
  call isDirty
  jr z,.clean
  call ask
  ISTR "Save? Y/N Esc stay"
  jr nz,.discard
  ld a,'K'
  jr pairExit

.discard:
  cp 49          ; N discards
  jr z,.yes
  jr .stay

.clean:
  call ask       ; Y quits, and so does
                 ; Q again, as
  ISTR "Quit LIVE? Y/N"
  jr z,.yes      ; in TED. Any other key
                 ; stays.
  cp K_Q
  jr nz,.stay

.yes:
  call keyFree   ; Let go first, so the
                 ; CCP does not read it.
  ld a,(KeyMods)
  and KM_SHIFT
  call z,saveLive
  jp nc,cmdQ

.stay:
  jp lcdStop

; Restart only the current RAM image.

viewRst:
  call ask
  ISTR "Restart program? Y/N"
  jp nz,lcdStop
  call keyFree
  call startNew
  xor a          ; Disk errors end
  ld (ErrMode),a
  ld e,a         ; the program, as when
  call bpErr     ; the CCP starts it.
  call dmaBack
  jp showStop

; Space needs a code selection.

markNone:

markMem:
  call refuse
  ISTR "C: Code, Space: BP"

; C follows a name or a byte cursor.
; Elsewhere reopen the Code listing.

memCode:
  ld a,(LcdView)
  cp V_SYMS
  jr z,.name
  sub V_MEM
  cp 2           ; Memory or Text
  jr nc,.home
  call memCur
  jp cdPush

.name:
  call markSym
  ret c
  jp cdPush

.home:
  xor a
  jp viewSet
