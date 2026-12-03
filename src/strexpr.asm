; The functions of the expression
; parser: which tokens open a function
; call, and the callback at a string
; function's closing bracket. Their
; tokens: B8h FRE, B9h POS, C2h PEEK,
; C3h LEN, C4h STR$, C5h VAL, C6h ASC,
; C7h CHR$, C8h LEFT$, C9h RIGHT$, CAh
; MID$, CEh INP, D1h STRING$, DBh
; VARPTR and DEh HEX$.

; The parser's callback for function A
; at its closing bracket, with XPARN
; arguments recorded: RGTYPE.ASM's
; rgSFn records the call. Status A as
; xpReduce gives it. IX, IY and the
; alternates survive.

xpSFn:
  call xSave     ; callback ABI
  push af        ; the function
  jp rgSFn       ; RGTYPE.ASM

; LEN to MID$: the argument type bits
; and least argument count of each.

XpSfTab:
  DB 1,1,0,1,1,1,1,1,0,1,1,2,1,2,1,2

; Return carry when token A starts a
; function call: FN, INKEY$, ERR, ERL,
; a unary numeric function, LEN to
; MID$, INP, STRING$, PEEK, FRE or POS.
; A survives.

isFunc:
  call inSet     ; FN, INKEY$, ERR, ERL
  DB 5,$A5,$CD,$D3,$D4,$D9
  jr z,isFYes    ; or REG
  call isUnFn    ; a unary function?
  ret c

; Return carry when token A is a
; function whose arguments xpSfunc
; takes: LEN to MID$, PEEK, VARPTR, FRE,
; POS, INP, STRING$ or HEX$. A
; survives.

isSFn:
  call inSet     ; PEEK, VARPTR, FRE,
  DB 7,$C2,$DB,$B8,$B9,$CE,$D1,222
  jr z,isFYes    ; POS, INP, STRING$
  cp $C3         ; before LEN
  jr c,isFNo
  cp $CB         ; carry: LEN to MID$
  ret

; Return Z when A is one of the bytes
; listed after the CALL: a count, then
; the bytes. Returns past the list. A,
; BC, DE and HL survive.

inSet:
  ex (sp),hl     ; HL = the list
  push bc
  ld c,(hl)      ; its count
  ld b,0
  inc hl
  push hl        ; its first byte
  add hl,bc      ; past it
  ex (sp),hl     ; the return address
  cpir           ; Z: found
  pop hl         ; the return
  pop bc
  ex (sp),hl     ; HL as it was
  ret

isFNo:
  or a           ; no carry
  ret

; Return carry when token A is a unary
; numeric function: SGN, INT and ABS, or
; SQR to ATN. A survives.

isUnFn:
  cp $B4         ; before SGN
  jr c,isFNo
  cp $B7         ; SGN, INT or ABS
  jr c,isFYes
  cp $BA         ; before SQR
  jr c,isFNo
  cp $C2         ; SQR to ATN
  ret

isFYes:
  scf            ; a function
  ret
