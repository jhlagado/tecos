; Optional transfer/error module.
; The native template builder supplies
; console addresses and this module's
; fixed origin. Transfer, control and
; deferred-error consumers select it.
; It also holds ON ERROR's handler and
; the ERR and ERL of the last trap.

; Transfer to address DE, attributing a
; fault to BASIC line HL. Zero target
; means UNDEF'D STATEMENT; FFFFh means
; deferred SYNTAX. Valid transfer keeps
; IX/IY and alternate registers; main
; AF, DE and HL change. No call frame is
; pushed. A fault prints its diagnostic
; and exits; no state is returned.

RGOTO:
  ld a,d         ; target high byte
  cp $FF         ; impossible TPA target
  jr nz,RGCHECK
  ld a,e         ; target low byte
  cp $FF
  jr z,RGSYNTAX  ; encoded parse fault

RGCHECK:
  ld a,d         ; target high byte

; zero is unbound target

  or e
  jr z,RGUNDEF

; resolved native address

  ex de,hl
  jp (hl)        ; no CPU stack growth

RGSYNTAX:
  ld de,SYNTMSG
  ld b,SYNTLEN   ; exact prefix length
  jr RGERROR

RGUNDEF:
  ld de,UNDEFMSG
  ld b,UNDEFLEN  ; exact prefix length

; Print B prefix bytes at DE followed
; by unsigned BASIC line HL and CR LF.
; First finish a partial output line;
; add no blank line at column zero.
; Uses five decimal-buffer bytes and
; indexed registers only on this fatal
; path. Restores DMA/status through the
; console module's terminal error exit.
; No return or caller state survives.

RGERROR:
  push hl        ; preserve BASIC line
  ld hl,(GOTRAP)
  ld a,h
  or l           ; ON ERROR armed?
  jr nz,RGTRAP
  ld a,(RT_COL)
  or a           ; complete target line
  jr z,RGPREFIX

; preserve prefix length

  push bc
  push de        ; preserve prefix bytes
  ld hl,GOCRLF
  ld b,2         ; finish partial PRINT
  call RT_PRINT
  pop de
  pop bc         ; resume error prefix

RGPREFIX:

; prefix pointer for print

  ex de,hl
  call RT_PRINT

; unsigned line to format

  pop hl
  ld ix,DECBUF   ; five digit workspace
  ld iy,DIVISORS

; exactly five positions

  ld b,5         ; full decimal field

RGDIGIT:
  ld e,(iy+0)
  ld d,(iy+1)    ; next decimal divisor
  ld c,'0'-1     ; start before zero

RGSUB:
  inc c          ; digit count, at most9

; clear numeric borrow

  or a
  sbc hl,de
  jr nc,RGSUB
  add hl,de      ; restore positive rest
  ld (ix+0),c
  inc ix         ; next output position
  inc iy
  inc iy         ; divisor words are u16
  djnz RGDIGIT
  ld hl,DECBUF
  ld b,5         ; full decimal field

RGZERO:
  ld a,b
  cp 1           ; zero keeps one digit
  jr z,RGPRINT
  ld a,(hl)      ; leading decimal byte
  cp '0'
  jr nz,RGPRINT
  inc hl
  dec b          ; omit leading zero
  jr RGZERO

RGPRINT:
  call RT_PRINT  ; decimal source line
  ld hl,GOCRLF
  ld b,2         ; diagnostic terminator
  call RT_PRINT  ; terminate diagnostic
  jp RT_FAIL     ; status1 and warm boot

; ON ERROR is armed, with the handler at
; HL: find ERR from the message's first
; letter and length B, keep it and the
; line as ERL, disarm, empty the CPU
; stack and the evaluation arena, whose
; base ON ERROR left in GOEVL, after
; undoing DEF FN calls, and go to the
; handler. FOR and GOSUB frames are
; kept.

RGTRAP:
  push hl        ; the handler
  ld hl,RGCODES
  inc de         ; past the ?
  ld a,(de)
  ld c,a         ; its first letter

RGCLOOP:
  ld a,(hl)      ; an entry's letter
  or a           ; the end: ERR 0
  jr z,RGCODE
  inc hl
  cp c           ; this letter?
  ld a,(hl)      ; its length
  inc hl
  jr nz,RGCNEXT
  cp b           ; and this length?
  jr z,RGCFOUND

RGCNEXT:
  inc hl         ; past its number
  jr RGCLOOP

RGCFOUND:
  ld a,(hl)      ; MBASIC's number

RGCODE:
  ld (GOERR),a
  pop de         ; the handler
  pop hl         ; the BASIC line
  ld (GOERL),hl
  push de        ; the handler
  call RGFNUN    ; abandon DEF FN calls
  pop de
  ld hl,0        ; disarmed
  ld (GOTRAP),hl
  ld hl,(GOEVL)  ; the empty evaluation
  ld (RT_CTX+8),hl
  ld sp,(RT_CTX+16)
  ex de,hl
  jp (hl)        ; the handler runs

; Undo each DEF FN call in progress,
; innermost first, from the frames
; FN_CALL links from context word 4:
; clear its running flag and give back
; its parameter's saved value. The body
; starts PUSH DE then LD HL,(param), so
; the parameter's address is its third
; and fourth bytes, and it saved the
; parameter's two words six and eight
; bytes below the frame. Main registers
; change.

RGFNUN:
  ld hl,(RT_CTX+4)

RGFNLP:
  ld a,h
  or l           ; no more calls?
  jr z,RGFNEND
  push hl        ; the frame
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the caller's frame
  inc hl
  push de
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = running flag
  xor a
  ld (de),a      ; finished
  ex de,hl
  dec hl
  ld d,(hl)
  dec hl
  ld e,(hl)      ; DE = the body
  ex de,hl
  inc hl
  inc hl         ; the parameter word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the parameter
  pop bc         ; the caller's frame
  pop hl         ; the frame
  push bc
  ld bc,-6
  add hl,bc      ; its low word
  ldi
  ldi
  ld bc,-4
  add hl,bc      ; its high word
  ldi
  ldi
  pop hl         ; the caller's frame
  jr RGFNLP

RGFNEND:
  ld (RT_CTX+4),hl
  ret

; ERR or ERL as f32 in the slot at DE: a
; whole number from 0 to 65535. GOWORDF
; does the same for the word in HL, as
; FRE uses. Main registers change.

GOERRF:
  ld a,(GOERR)
  ld l,a
  ld h,0         ; ERR as a word
  jr GOWORDF

GOERLF:
  ld hl,(GOERL)

GOWORDF:
  ld b,127+15    ; exponent of bit 15
  ld a,h
  or l           ; zero?
  jr nz,GONORM
  ld b,a         ; zero is all zeros
  jr GOSTORE

GONORM:
  bit 7,h        ; leading bit up?
  jr nz,GOSTORE
  add hl,hl      ; one place up
  dec b
  jr GONORM

GOSTORE:
  xor a          ; no low bits
  ld (de),a
  inc de
  ld a,l         ; the middle bits
  ld (de),a
  inc de
  ld a,b         ; exponent low bit
  rrca           ; to bit 7
  and $80
  ld c,a
  ld a,h         ; the top bits
  and $7F        ; less the leading 1
  or c
  ld (de),a
  inc de
  ld a,b
  srl a          ; exponent high bits
  ld (de),a
  ret

; First letter, message length and
; MBASIC error number.

RGCODES:  DB    'N',27,1,'S',17,2
          DB    'R',31,3,'O',22,4
          DB    'I',27,5,'O',19,6
          DB    'O',24,7,'U',28,8
          DB    'B',24,9,'R',24,10
          DB    'D',27,11,'T',24,13
          DB    'S',26,15,'U',27,18
          DB    0

GOSTATE:
GOTRAP:   DW    0
GOEVL:    DW    0
GOERL:    DW    0
GOERR:    DB    0
UNDEFMSG: DB    "?UNDEF'D STATEMENT"
  DB " ERROR IN "

UNDEFEND:
UNDEFLEN  EQU   UNDEFEND-UNDEFMSG
SYNTMSG:  DB    "?SYNTAX ERROR IN "

SYNTEND:
SYNTLEN   EQU   SYNTEND-SYNTMSG
GOCRLF:   DB    13,10
DIVISORS: DW    10000,1000,100,10,1
DECBUF:   DS    5

GOEND:
  DB "BZGO"
  DW RGOTO,GOSTATE,GOEND,RGERROR
  DW GOTRAP,GOERRF,GOERLF,GOWORDF
