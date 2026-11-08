; DEF FN. Each function has a 3-byte
; cell: the address of its body, set
; when its DEF statement runs and zero
; before, and a byte that is 1 while
; the body runs. The body is compiled
; at the DEF statement and called here.
; The imports are the console context
; and the transfer module's error
; raise.

FNROOM    EQU   160

; Call the function whose cell is HL
; with the argument slot DE. Before its
; DEF has run it is UNDEF'D FUNCTION; a
; function calling itself, or a chain of
; calls too deep for the CPU stack, is
; OUT OF MEMORY, as it would be in time
; on the reference. Main registers
; change.

FN_CALL:
  ld c,(hl)      ; body address
  inc hl
  ld b,(hl)
  inc hl
  ld a,b
  or c           ; defined yet?
  jr z,FNUNDEF
  ld a,(hl)
  or a           ; already running?
  jr nz,FNREC

; A chain of calls must leave room on
; the CPU stack: FNROOM bytes of its
; 768 stay for the runtime below.

  push de        ; argument slot
  push hl        ; running flag
  ld hl,(RT_CTX+16)
  ld de,768-FNROOM
  or a           ; clear borrow
  sbc hl,de      ; the lowest SP
  ex de,hl
  ld hl,0
  add hl,sp      ; SP now
  or a           ; clear borrow
  sbc hl,de      ; below the floor?
  pop hl
  pop de
  jr c,FNREC
  ld (hl),1      ; running now
  push hl
  ld h,b
  ld l,c         ; HL = the body
  call FNJUMP    ; DE = argument slot
  pop hl
  ld (hl),0      ; finished
  ret

FNJUMP:
  jp (hl)        ; enter the body

FNUNDEF:
  ld de,FNUNM    ; UNDEF'D FUNCTION
  ld b,FNUNN
  jr FNRAISE

FNREC:
  ld de,FNOOM    ; OUT OF MEMORY
  ld b,FNOOMN

FNRAISE:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

FNUNM:    DB    "?UNDEF'D FUNCTION"
          DB    " ERROR IN "
FNUNN     EQU   $-FNUNM
FNOOM:    DB    "?OUT OF MEMORY"
          DB    " ERROR IN "
FNOOMN    EQU   $-FNOOM
