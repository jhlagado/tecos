; tSucc: list where control can go after
; the instruction tDecode decoded at
; RegPC, into the record at SucRec: the
; count of successors; the flags, bit 0
; a call or RST and bit 1 HALT;
; successor 0; successor 1, when there
; are two; and the step-over address of
; a call or RST. The flags' other bits
; are the descriptor's.

tSucc:
  ld a,(DecFlow)
  ld hl,Tab      ; The flow's
  call addA      ; descriptor,
  ld c,(hl)      ; in C.
  ld hl,(RegPC)  ; PC
  ld a,(DecLen)  ; plus the length:
  call addA      ; N, the next address,
  ld (SucRec+4),hl
  ld (SucRec+6),hl
  ex de,hl       ; in DE.
  ld hl,SucRec+1    ; The flags:
  ld (hl),c      ; bits 0 and 1.
  dec hl         ; The count:
  ld a,c         ; bits 2
  rrca           ; and 3,
  rrca           ; moved
  and 3          ; down.
  ld (hl),a      ; Kept.
  bit 4,c        ; Successor 0 is N?
  jr z,.s0       ; Yes.
  ld de,(DecVal)
  bit 5,c        ; The operand's
  jr nz,.s0      ; target?
  ld hl,(RegSP)  ; The image's SP.
  bit 6,c        ; The word there?
  jr nz,.word    ; Yes.

; JP (rr): 0 HL, 1 IX, 2 IY, which
; follow one another in the image.

  ld a,(DecCond)
  add a,a        ; Two bytes each,
  ld hl,RegHL    ; from HL:
  call addA      ; the register.

.word:
  call ldDE      ; Its word.

.s0:
  ld (SucRec+2),de
  ret            ; Return.

; Descriptor per flow class: bit 0 a
; call or RST; bit 1 HALT; bits 2-3 the
; count of successors; bit 4 successor 0
; is not N; bit 5 it is the operand's
; target; bit 6 it is the word at SP.
; JP (rr) has bit 4 alone of the last
; three.

; 0 seq

Tab:      DB    4
  DB 4+16+32     ; 1 jp
  DB 8+16+32     ; 2 jpcc
  DB 4+16+32     ; 3 jr
  DB 8+16+32     ; 4 jrcc
  DB 8+16+32     ; 5 djnz
  DB 1+4+16+32   ; 6 call
  DB 1+8+16+32   ; 7 callcc
  DB 1+4+16+32   ; 8 rst
  DB 4+16+64     ; 9 ret
  DB 8+16+64     ; 10 retcc
  DB 4+16+64     ; 11 retn, reti
  DB 4+16        ; 12 jpind
  DB 2+16+32     ; 13 halt

; Matrix key events while the Debugger
; owns the keyboard. TN_KEYS gives the
; eight matrix rows with a 1 for each
; key held. A key's number is its row
; times eight plus its bit, as Tecos
; numbers them. Keys 0 to 2 are Shift,
; Ctrl and Fn, reported as modifiers
; rather than as keys.

; No key.

KNONE     EQU   $FF
K_UP      EQU   3   ; Row 0, the arrows.
K_DOWN    EQU   4
K_LEFT    EQU   5
K_RIGHT   EQU   6
K_BS      EQU   8   ; Row 1.
K_TAB     EQU   9
K_ENTER   EQU   10
K_ESC     EQU   12
K_SPACE   EQU   13
K_0       EQU   19  ; Row 2: 0 to 4,
                    ; then 5 to 9.
K_1       EQU   20
K_5       EQU   24
K_6       EQU   25
K_7       EQU   26
K_8       EQU   27
K_A       EQU   36  ; Row 4: A to F,
                    ; then G.
K_C       EQU   38
K_E       EQU   40
K_K       EQU   46
K_L       EQU   47
K_N       EQU   49
K_F       EQU   41
K_M       EQU   48
K_P       EQU   51
K_Q       EQU   52
K_R       EQU   53
K_S       EQU   54
K_T       EQU   55
K_Y       EQU   60

; Modifier bits, as they sit in row 0.

KM_SHIFT  EQU   1
KM_CTRL   EQU   2
KM_FN     EQU   4

; Read the matrix once. A is the
; lowest-numbered key held other than a
; modifier, or KNONE with Z set when
; there is none. C holds the modifier
; bits held. Clobbers B, DE and HL.
; Out A, C, Z.

keyScan:
  ld hl,LcdKeys
  ld c,6         ; TN_KEYS
  call TEC_SVC   ; TEC_SVC fills the
                 ; eight rows.
  ld hl,LcdKeys
  ld a,(hl)
  and KM_SHIFT+KM_CTRL+KM_FN
  ld c,a         ; The modifiers.
  ld a,(hl)
  and $F8        ; Row 0 less its
                 ; modifiers.
  ld e,0         ; The key number of the
                 ; row's bit 0.
  ld b,8         ; Rows.

.row:
  or a
  jr nz,.bit     ; A key in this row.
  ld a,e
  add a,8
  ld e,a
  inc hl
  dec b
  jr z,.none
  ld a,(hl)
  jr .row

.bit:
  rrca
  jr c,.found
  inc e
  jr .bit

.found:
  ld a,e         ; At least 3, so NZ.
  or a
  ret

.none:
  ld a,KNONE
  cp a           ; Z: none.
  ret

; Wait for a key to go down and return
; it at once, with C its modifiers. A
; key already held when the wait began
; is not a press, and no key repeats:
; each press acts once, however long it
; is held. While waiting, the view title
; counts down and is cleared when it
; ends.
; Out A, C.

keyNext:
  call keyPoll
  ret nz
  call ttlTick
  jr keyNext

; A new press returns NZ and A.
; Find polls between disk reads.

keyPoll:
  call keyScan
KeyLast   EQU   $+1
  cp 0
  ret z
  ld (KeyLast),a
  cp KNONE
  ret

; Wait until no key other than a
; modifier is held. A command that runs
; the program calls this first, so its
; key never reaches the program.

keyFree:
  call keyHeld
  jr nz,keyFree  ; KeyLast is KNONE at
                 ; the end.
  ret

; Take whatever is held now as already
; seen, so a key held when the program
; stopped is not a press.

keyHeld:
  call keyScan
  ld (KeyLast),a
  ret

; A field accepts ordinary and shifted
; keys. Test modifiers before decoding a
; digit.

keyInput:
  call keyNext
  ld b,a
  ld a,c
  and KM_CTRL+KM_FN
  ld a,b
  ret z
  cp K_1
  jr nz,keyInput
  bit 2,c        ; Fn
  call nz,fldHelp
  jr keyInput

; Printable matrix keys for Text
; editing. Shift selects capitals and
; the shifted symbols. Ctrl and Fn
; chords do not insert characters.

keyAscii:
  ld e,a
  ld d,c
  ld c,21        ; TN_ASCII.
  jp TEC_SVC
