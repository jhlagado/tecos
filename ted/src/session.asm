; Synchronous semantic command boundary.
; Document reads may fetch a page from
; disk. The caller handles the console
; and screen.
; One request/result is live at a time.
; Result flags: content=1, cursor=2,
; status/session-flags=4, failure=8. The
; document change record carries ranges.
; EditorSessionCodeStart

sesCodSt:

;@ROUTINE in A,E out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorSessionExecute

sesExe:

  ld (SesOpc),a
  ld a,e
  ld (SesByt),a
  ld hl,(Cursor)
  ld (SesOldCu),hl
  ld a,(Flags)
  ld (SesOldFl),a
  and $FD
  ld (Flags),a
  ld a,(Status)
  ld (SesOldSt),a
  xor a
  ld (DocChaFl),a
  ld (SesResFl),a
  call sesDis
  push af
  ld (SesOut),a
  ld a,0
  adc a,a
  add a,a
  add a,a
  add a,a
  ld b,a
  ld a,(DocChaFl)
  and 1
  or b
  ld b,a
  ld hl,(Cursor)
  ld de,(SesOldCu)
  or a
  sbc hl,de
  jr z,.curSa
  set 1,b

; EditorSessionCursorSame

.curSa:

  ld a,(Flags)
  ld c,a
  ld a,(SesOldFl)
  cp c
  jr nz,.staCh
  ld a,(Status)
  ld c,a
  ld a,(SesOldSt)
  cp c
  jr z,.resRe

; EditorSessionStatusChanged

.staCh:

  set 2,b

; EditorSessionResultReady

.resRe:

  ld a,b
  ld (SesResFl),a
  pop af
  ret

; EditorSessionDispatch

sesDis:

  ld a,(SesOpc)
  or a
  jr z,.ins
  dec a
  jp z,edEnter   ; Enter keeps indent
  dec a
  jp z,bufBac
  dec a
  jp z,bufDel
  dec a
  jp z,moveLeft
  dec a
  jp z,movRig
  dec a
  jp z,moveUp
  dec a
  jp z,moveDown
  dec a
  jp z,seaIni
  dec a
  jp z,seaRep
  dec a
  jr z,.rep
  dec a
  jp z,movHome
  dec a
  jp z,movEnd
  dec a
  jp z,movPgup
  dec a
  jp z,movPgdn
  jp bufBou

; EditorSessionInsert

.ins:

  ld a,(SesByt)
  jp bufInsBy

; EditorSessionReplace

.rep:

  ld a,(QueLen)
  or a
  jp z,seaNoQue
  ld c,a
  ld hl,(Cursor)
  call repMatAt
  jp nz,seaNotFo
  jp repApp

; EditorSessionCodeEnd

sesCodEn:
