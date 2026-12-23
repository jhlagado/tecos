; DEF FN calls. The compiler emits each
; body as a subroutine when it compiles
; the DEF, and running the DEF stores
; the body's address in the function's
; three-byte cell: the address word,
; zero until the DEF has run, then a
; byte that is 1 while the body runs.

; Each call in progress keeps a frame on
; the CPU stack: the caller's frame, so
; the frames form a chain from context
; word 4, then the running flag's
; address. The body saves the parameter
; variable's old value just below it.
; An ON ERROR trap walks the chain to
; clear each flag and put each parameter
; back (RGFNUN in the transfer module).
; The imports are the console context
; and that module's error raise.

FNROOM    EQU   160

; Call the function whose cell is HL
; with its argument in the f32 slot DE.
; The body leaves the result in the
; same slot. Before the DEF has run the
; call is UNDEF'D FUNCTION. A function
; that calls itself, or a chain of calls
; too deep for the CPU stack, is OUT OF
; MEMORY, which is where the reference's
; endless recursion ends up. Both go
; through GORAIS and never return.
; Main registers change.

FN_CALL:
  ld c,(hl)      ; BC = the body
  inc hl
  ld b,(hl)
  inc hl         ; the running flag
  ld a,b
  or c           ; has its DEF run?
  jr z,FNUNDEF
  ld a,(hl)
  or a           ; already running?
  jr nz,FNREC

; A chain of calls must leave room on
; the CPU stack: FNROOM bytes of its
; 768 stay for the runtime below. Word
; 16 of the context is the stack's top.

  push de        ; argument slot
  push hl        ; running flag
  ld hl,(RT_CTX+16)
  ld de,768-FNROOM
  or a           ; for the SBC
  sbc hl,de      ; the lowest SP
  ex de,hl
  ld hl,0
  add hl,sp      ; SP now
  or a           ; for the SBC
  sbc hl,de      ; below the floor?
  pop hl
  pop de
  jr c,FNREC
  ld (hl),1      ; running now
  push hl        ; its flag

; The frame: the caller's frame, then
; the running flag. The body saves the
; parameter just below it.

  ld hl,(RT_CTX+4)
  push hl
  ld (RT_CTX+4),sp
  ld h,b
  ld l,c         ; HL = the body
  call FNJUMP    ; DE = argument slot
  pop hl         ; the caller's frame
  ld (RT_CTX+4),hl
  pop hl
  ld (hl),0      ; finished
  ret

; A CALL to here enters the body at HL
; with the return to FN_CALL stacked.

FNJUMP:
  jp (hl)        ; enter the body

FNUNDEF:
  ld de,FNUNM    ; UNDEF'D FUNCTION
  ld b,FNUNN
  jr FNRAISE

FNREC:
  ld de,FNOOM    ; OUT OF MEMORY
  ld b,FNOOMN

; GORAIS takes the message at DE, its
; length in B and the BASIC line in HL.

FNRAISE:
  ld hl,(RT_CTX)
  jp GORAIS      ; never returns

FNUNM:    DB    "?UNDEF'D FUNCTION"
          DB    " ERROR IN "
FNUNN     EQU   $-FNUNM
FNOOM:    DB    "?OUT OF MEMORY"
          DB    " ERROR IN "
FNOOMN    EQU   $-FNOOM
