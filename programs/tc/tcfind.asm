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
  ld (Msg),hl
  jr findBack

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
  cp 3
  jr nz,.draw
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
  ld (Msg),hl
  ret

.step:
  call findAt
  jr nc,.hit
  ld hl,NoMore
  jr .view

.leave:
  ld hl,0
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
  or a
  sbc hl,bc
  ld (FndEnd),hl ; last possible match
  ld de,(Buf)
  or a
  sbc hl,de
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
  push hl
  ld de,(FndEnd)
  or a
  sbc hl,de
  pop hl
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
  ld de,(Buf)
  or a
  sbc hl,de
  add hl,de
  jr z,.miss
  dec hl
  jr .bound

.hit:
  call goto
  or a
  ret

.miss:
  ld hl,(Cur)
  ld de,(Buf)
  add hl,de
  call goto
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
  ld a,$0C       ; input uses an _
  call edLcd

.draw:
  call clrScr
  ld hl,(FndHdr)
  ld de,Scr
  ld bc,20
  ldir
  ld hl,FndInp+1
  ld a,(FndInp)
  ld c,a
  or a
  jr z,.cur
  ldir

.cur:
  ld a,'_'
  ld (de),a
  call lcdOut
  call key
  cp ESC
  jr z,.cancel
  cp CR
  jr z,.done
  ld hl,FndInp
  cp 8
  jr z,.rub
  cp DELCH
  jr z,.rub
  jr nc,.draw
  cp SPACE
  jr c,.draw
  ld e,(hl)
  ld d,0
  ld c,a
  ld a,e
  cp 19
  jr nc,.draw
  inc (hl)
  add hl,de
  inc hl
  ld (hl),c
  jr .draw

.rub:
  ld a,(hl)
  or a
  jr z,.draw
  dec (hl)
  jr .draw

.done:
  ld hl,FndInp
  ld de,(FndDst)
  ld bc,20
  ldir
  ld a,$0E
  call edLcd
  or a
  ret

.cancel:
  ld a,$0E
  call edLcd
  scf
  ret

FindTx:   DB    "Find                "
RepTx:    DB    "Replace with        "
FindNav:  DB    "Match       Esc Back"
RepNav:   DB    "Enter Replace       "
NoMatch:  DB    "No match            "
NoMore:   DB    "No more matches     "
RepDone:  DB    "Replaced            "
