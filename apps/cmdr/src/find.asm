; Find a literal string in the editor
; or viewer. In the editor, Replace
; asks before each individual change.

findKey:
  xor a
  jr search

replKey:
  ld a,(EdMode)
  or a
  jr nz,search   ; 1: replace
  ld hl,ViewMsg

; Message HL, the selection kept.

msgBack:
  ld (Msg),hl

findBack:
  ld a,(SelWas)  ; no move or edit
  ld (SelOn),a
  ret

search:
  ld (FndHow),a
  ld hl,FindTx
  ld de,FndStr
  call findIn
  jr c,findBack
  ld a,(FndStr)
  or a
  jr z,findBack  ; empty search
  ld a,(FndHow)
  or a
  jr z,.seek
  ld hl,RepTx
  ld de,RepStr
  call findIn
  jr c,findBack

.seek:
  xor a          ; include the cursor
  call findAt
  jr nc,.hit
  ld hl,NoMatch
  jr msgBack

.hit:
  ld a,(FndHow)
  ld hl,FindNav
  or a
  jr z,.view
  ld hl,RepNav

.view:
  ld (Msg),hl
  call fix
  ld a,(Row)
  ld hl,MsgRow
  cp (hl)
  jr nz,.draw    ; not under it
  ld hl,(Top)    ; uncover the match

.lf:
  ld a,(hl)
  inc hl
  cp LF
  jr nz,.lf
  ld (Top),hl
  call fix

.draw:
  call show

.key:
  call key
  cp ESC
  jr z,.leave
  cp KUP
  jr z,.step
  cp KDOWN
  jr z,.step
  cp CR
  jr nz,.key
  ld a,(FndHow)
  or a
  jr z,.leave
  call findPut
  ret c          ; edited text kept
  xor a          ; from the new end
  call findAt
  jr nc,.hit
  ld hl,RepDone
  jr setMsg

.step:
  call findAt
  jr nc,.hit
  ld hl,NoMore
  jr .view

.leave:
  ld hl,0

; Message HL, 0 for none.

setMsg:
  ld (Msg),hl
  ret

; Search the packed text, then reopen
; its gap at the match or old cursor.
; A: 0 includes the cursor. KUP and
; KDOWN start on the previous or next
; byte. CY means there was no match.

findAt:
  ld (FndDir),a
  call edPack
  ld a,(FndStr)
  ld c,a
  ld b,0
  sbc hl,bc      ; CY is clear
  ld (FndEnd),hl ; last possible match
  call subBuf
  jr c,.miss     ; text shorter
  ld hl,(Cur)
  add hl,de      ; the packed cursor
  ld a,(FndDir)
  cp KUP
  jr z,.prev
  cp KDOWN
  jr nz,.bound
  inc hl

.bound:
  ld de,(FndEnd)
  rst subDE
  add hl,de      ; the flags kept
  jr c,.cmp
  jr z,.cmp
  ld a,(FndDir)
  cp KUP
  jr z,.prev
  jr .miss

.cmp:
  push hl
  ld a,(FndStr)
  ld b,a
  ld de,FndStr+1
  call same
  pop hl
  jr z,.hit
  ld a,(FndDir)
  cp KUP
  jr z,.prev
  inc hl
  jr .bound

.prev:
  call subBuf
  add hl,de
  jr z,.miss
  dec hl
  jr .bound

.hit:
  call goto
  or a
  ret

.miss:
  call toCur
  scf
  ret

; Replace the string starting at Tail.
; Reclaim its size only once enough
; room for the replacement is known.

findPut:
  ld a,(FndStr)
  ld c,a
  ld a,(RepStr)
  sub c
  jr nc,.room
  xor a

.room:
  ld c,a
  call edRoom
  ret c
  ld a,(FndStr)
  ld e,a
  ld d,0
  ld hl,(Tail)
  add hl,de
  ld (Tail),hl
  ld a,(RepStr)
  ld c,a
  ld b,0
  or a
  jr z,.dirty    ; empty replacement
  ld hl,RepStr+1
  ld de,(Gap)
  ldir
  ld (Gap),de

.dirty:
  jp changed     ; carry clear

; Read at most 19 printable bytes.
; HL is the title and DE the 20-byte
; length-prefixed field. Esc keeps
; the old field. Enter copies it back.

findIn:
  ld (FndHdr),hl
  ld (FndDst),de
  ex de,hl
  ld de,FndInp
  ld bc,20
  ldir
  call curHide   ; input uses an _

.draw:
  ld hl,(FndHdr)
  call title
  ld de,Scr+20
  ld hl,FndInp+1
  ld a,(FndInp)
  call fldTx
  call entRow
  call rest      ; hide terminal cursor
  call key
  cp ESC
  jr z,.cancel
  cp CR
  jr z,.done
  ld hl,FndInp
  ld de,FndInp+1
  ld c,19
  call fldKey
  jr .draw

.done:
  ld hl,FndInp
  ld de,(FndDst)
  ld bc,20
  ldir
  call curShow
  or a
  ret

.cancel:
  call curShow
  scf
  ret

; Each ends as a Help row does.

RepTx:    DB    "Replace wit",'h'+80h
FindNav:  DB    "Match   "
BackKey:  DB    "Esc Bac"
  DB 'k'+80h
RepNav:   DB    "Enter Replace Esc N",'o'+80h
NoMatch:  DB    "No matc",'h'+80h
NoMore:   DB    "No more hit",'s'+80h
RepDone:  DB    "Replace",'d'+80h
