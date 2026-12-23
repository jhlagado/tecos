; Synchronous semantic command boundary.
; Document reads may fetch a page from
; disk. The caller handles the console
; and screen.
; One request is live at a time. The
; document change record carries
; ranges, and the caller gets the
; command's own A and flags.
; EditorSessionCodeStart

sesCodSt:

;@ROUTINE in A,E out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX
; EditorSessionExecute

sesExe:

  ld (SesOpc),a
  ld a,e
  ld (SesByt),a
  ld hl,Flags
  res 1,(hl)
  xor a
  ld (DocChaFl),a

; On into the dispatch, whose command
; returns to sesExe's caller.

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
