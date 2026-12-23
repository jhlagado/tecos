; HL in decimal at DE. C is the number
; of digits.

wDec:
  xor a
  ld (WdCnt),a   ; no digit yet
  ld bc,-10000
  call wdPlace   ; ten thousands
  ld bc,-1000
  call wdPlace   ; thousands
  ld bc,-100
  call wdPlace   ; hundreds
  ld bc,-10
  call wdPlace   ; tens
  ld a,l
  add a,'0'      ; units always
  call wdPut
  ld c,a
  ret

; One decimal digit of HL, for the
; place whose negated value is BC. A
; leading zero is skipped.

wdPlace:
  ld a,'0'-1     ; counts the place

wdSub:
  inc a
  add hl,bc      ; one less of it
  jr c,wdSub     ; until it goes under
  sbc hl,bc      ; put the last back
  cp '0'         ; a zero digit?
  jr nz,wdPut
  ld c,a
  ld a,(WdCnt)
  or a           ; a leading zero?
  ld a,c
  ret z          ; skipped

wdPut:
  ld (de),a      ; the digit
  inc de
  ld a,(WdCnt)
  inc a          ; one more
  ld (WdCnt),a
  ret

WdCnt:    DB    0
