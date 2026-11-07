; Optional transfer/error module.
; The native template builder supplies
; console addresses and this module's
; fixed origin. Transfer, control and
; deferred-error consumers select it.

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

GOSTATE:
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
