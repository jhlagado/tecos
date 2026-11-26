; Synchronous semantic command boundary.
; No console, file or rendering calls.
; One request/result is live at a time.
; Result flags: content=1, cursor=2,
; status/session-flags=4, failure=8. The
; document change record carries ranges.
; EditorSessionCodeStart

SESCODST:

;@ROUTINE in A,E out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorSessionExecute

SESEXE:

  ld (SESOPC),a
  ld a,e
  ld (SESBYT),a
  ld hl,(CURSOR)
  ld (SESOLDCU),hl
  ld a,(FLAGS)
  ld (SESOLDFL),a
  and $FD
  ld (FLAGS),a
  ld a,(STATUS)
  ld (SESOLDST),a
  xor a
  ld (DOCCHAFL),a
  ld (SESRESFL),a
  call SESDIS
  push af
  ld (SESOUT),a
  ld a,0
  adc a,a
  add a,a
  add a,a
  add a,a
  ld b,a
  ld a,(DOCCHAFL)
  and 1
  or b
  ld b,a
  ld hl,(CURSOR)
  ld de,(SESOLDCU)
  or a
  sbc hl,de
  jr z,SESCURSA
  set 1,b

; EditorSessionCursorSame

SESCURSA:

  ld a,(FLAGS)
  ld c,a
  ld a,(SESOLDFL)
  cp c
  jr nz,SESSTACH
  ld a,(STATUS)
  ld c,a
  ld a,(SESOLDST)
  cp c
  jr z,SESRESRE

; EditorSessionStatusChanged

SESSTACH:

  set 2,b

; EditorSessionResultReady

SESRESRE:

  ld a,b
  ld (SESRESFL),a
  pop af
  ret

; EditorSessionDispatch

SESDIS:

  ld a,(SESOPC)
  or a
  jr z,SESINS
  dec a
  jp z,EDENTER   ; Enter keeps indent
  dec a
  jp z,BUFBAC
  dec a
  jp z,BUFDEL
  dec a
  jp z,MOVELEFT
  dec a
  jp z,MOVRIG
  dec a
  jp z,MOVEUP
  dec a
  jp z,MOVEDOWN
  dec a
  jp z,SEAINI
  dec a
  jp z,SEAREP
  dec a
  jr z,SESREP
  dec a
  jp z,MOVHOME
  dec a
  jp z,MOVEND
  dec a
  jp z,MOVPGUP
  dec a
  jp z,MOVPGDN
  jp BUFBOU

; EditorSessionInsert

SESINS:

  ld a,(SESBYT)
  jp BUFINSBY

; EditorSessionReplace

SESREP:

  ld a,(QUELEN)
  or a
  jp z,SEANOQUE
  ld c,a
  ld hl,(CURSOR)
  call REPMATAT
  jp nz,SEANOTFO
  jp REPAPP

; EditorSessionCodeEnd

SESCODEN:
