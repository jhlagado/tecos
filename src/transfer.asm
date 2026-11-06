; Native transfer lowering. Every GOTO
; uses a fixed nine-byte template so
; unresolved forward addresses cannot
; change sizing. Missing targets become
; terminal errors only when executed.

; Recognize GOTO or GO TO at HL. The
; caller has identified initial G. On
; match parse the historical decimal
; target, resolve its line and emit the
; transfer. Continue with the next line;
; historical GOTO ignores its line tail.
; Uses NUMBER as the fault source line.
; All main registers change. GOSUB is
; still pending; malformed GO is a
; deferred grammar fault.

TRYGOTO:
  ld a,1         ; bind optional helper
  ld (MODGO),a
  ld de,KWGOTO   ; first dense keyword
  call MATCH     ; dense historical word

; matched full GOTO

  jr nc,GOTARGET
  ld de,KWGSUB
  call MATCH     ; valid, still pending
  jp nc,SLICE
  ld de,KWGO
  call MATCH
  jp c,SLICE     ; another form pending

; approved ASCII profile

  call SPACES
  ld de,KWTO
  call MATCH     ; separated GO TO form
  jr c,GOSYNTAX  ; missing TO is syntax

GOTARGET:

; approved ASCII profile

  call SPACES
  cp '0'         ; decimal target begins
  jr c,GOZERO    ; missing first digit
  cp '9'+1
  jr nc,GOZERO   ; not a target digit

; spaces may join digits

  call EDLINE
  jr c,GOSYNTAX  ; overflow is deferred
  jr GOLOOK      ; key, not expression

GOZERO:
  ld de,0        ; no digits means line0

GOLOOK:

; absent returns HL zero

  call LLOOKUP

; absolute target or zero

  ex de,hl
  jr GOEMIT

GOSYNTAX:

; deferred target syntax

  ld de,$FFFF

GOEMIT:
  push de        ; survive line encoding

; LD HL,BASIC fault line

  ld a,$21
  call EMIT
  ld de,(NUMBER)
  call WORDOUT   ; fixed width word
  ld a,$11       ; LD DE,native target
  call EMIT
  pop de
  call WORDOUT   ; fixed width word
  ld a,$C3       ; tail JP to helper
  call EMIT
  ld de,GOTOADDR
  call WORDOUT   ; fixed width word
  jp SCAN        ; discard the line tail

; Consume REM's entire physical line,
; including colons and quoted-looking
; text. It emits no code; the line table
; may alias the following line address.
; HL points at initial R. Main registers
; change during keyword recognition.

TRYREM:
  ld de,KWREM
  call MATCH     ; no keyword boundary
  jp c,SLICE     ; another form pending
  jp SCAN        ; REM consumes all text

