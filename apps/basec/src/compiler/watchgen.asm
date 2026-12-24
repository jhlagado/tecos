; ON CHANGE, YIELD and KEY. Their two
; runtime modules are WATCHRT.ASM and
; KEYRT.ASM, held in BASEC.COM and
; selected by bits 1 and 2 of MODWAT.

MODWAT:   DB    0
NOUTWAT:  DW    0
NOUTKEY:  DW    0

; Crunch's last step for a keyword. KEY(
; has the bracket in its spelling, as
; TAB( has. Write the bracket again for
; the parser of a function's arguments.

waCrunch:
  cp $E0         ; KEY(
  jp nz,lxPut
  ld (de),a
  inc de
  ld a,'('
  jp lxPut

; Select ON CHANGE's module and those it
; uses. HL survives.

waUse:
  push hl
  call setArr    ; arrays and frames
  call intHooks  ; which they use
  pop hl
  ld a,1

; Add bit A to the modules.

waSel:
  push hl
  ld hl,MODWAT
  or (hl)
  ld (hl),a
  pop hl
  ret

; ON CHANGE list GOSUB line, with HL at
; CHANGE. The code is CALL waOpen and JP
; line, then for each value its address
; in HL, its kind in A and CALL waAdd.
; The line is read first and again in
; its place, where the statement ends.

waOnChg:
  inc hl
  push hl        ; the list

waSeek:
  ld a,(hl)
  or a           ; no GOSUB
  jp z,synErr
  inc hl
  cp $8D         ; GOSUB
  jr nz,waSeek
  call onDest    ; DE = the line's code
  push de
  call waUse
  ld de,WaOpen
  call waCall
  pop de
  ld a,$C3       ; JP line
  call emitW
  pop hl

waItem:
  xor a
  ld (INTT),a    ; no element yet
  call swapOper  ; pushes the address
  push hl
  push af        ; the kind
  ld a,(INTT)
  or a           ; subscripts' slots?
  call nz,xpEmpty
  rst $18        ; POP HL: LD A,kind
  DB 2,$E1,$3E
  pop af
  rst $08
  ld de,WaAdd
  call waCall
  pop hl
  rst $20
  inc hl
  cp ','
  jr z,waItem
  cp $8D         ; GOSUB
  jp nz,synErr
  call onDest
  call spendSt   ; statement end?
  jp nz,synErr
  jp nextStmt

; YIELD, a statement with nothing after
; it.

waYld:
  call spendSt   ; statement end?
  jp nz,synErr
  call waUse
  push hl
  ld de,WaYield
  call waCall
  jp popNxt

; CALL entry DE of ON CHANGE's module.

waCall:
  ld hl,(NOUTWAT)
  jp callRel

; KEY for fsFn, with its argument at
; place p: a string, or a number made a
; checked byte. LD HL,Tp, then CALL the
; entry for its type.

waKey:
  ld a,2
  call waSel
  ld a,(RGPOS)   ; the argument's entry
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)
  ld de,WaKeyN
  and $C0        ; a number's
  cp $80         ; temporary?
  jr z,waKeyGo
  call fsArg0    ; Tp, a string
  ld de,WaKeyT

waKeyGo:
  push de
  call fsHlP     ; LD HL,Tp
  pop de
  ld hl,(NOUTKEY)
  call callRel
  jp fsNum       ; a number at p
