; ON CHANGE, YIELD and KEY.

; ON CHANGE keeps a record for each
; value it lists: a scalar, a string or
; one element. YIELD compares each value
; with the copy in its record and calls
; the routine of the first list that
; differs. An assignment does nothing
; extra.

; A record is an array of eleven bytes,
; so it never moves and the collector
; steps over it. After the four-byte
; header:
;   0 the next record
;   2 its list, the first item's token
;   4 the value's cell
;   6 its size, bit 7 set until compared
;   7 the copy of a number
; For a string that is the address of
; its copy, in a string array of one
; element, so the collector keeps its
; text and moves both descriptors
; together.

; HL at a link: go to the link of the
; record that it names, or stay there
; with Z if there is none. DE changes.

wNext:
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  ld a,d
  or e
  ret z
  ld hl,4
  add hl,de      ; past the header
  ret

; Compare B bytes at DE and HL. Z if
; they are the same.

wSame:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz wSame
  ret

; ON CHANGE list GOSUB line, HL at
; CHANGE. An item that this list has
; already is left alone, so the
; statement can run again.

xOnChg:
  inc hl
  ld (WGroup),hl
ocItem:
  call target
  push hl
  ld hl,Watches
ocSeek:
  call wNext
  jr z,ocNew
  push hl
  inc hl
  inc hl
  ld de,WGroup   ; then Rdadr, the cell
  ld b,4
  call wSame
  pop hl
  jr nz,ocSeek
  jr ocNext

; A string's copy is made first. If
; there is no room for the record after
; it, no record is left without its
; copy.
ocNew:
  push hl        ; the last link
  ld a,(RdKind)
  call elSize    ; C = the size
  push bc
  ld a,c
  cp 3
  jr nz,ocRecord
  ld hl,0
  ld (RdVal),hl
  ex de,hl       ; one element
  ld hl,RdVal
  call ocBlock
; The last link is zero, as the cell of
; a new array is, so this DIM joins the
; record to the chain.
ocRecord:
  pop bc
  pop hl
  push hl
  push bc
  ld de,10       ; eleven bytes
  ld c,1
  call ocBlock
  pop bc
  pop hl
  call wNext
  inc hl
  inc hl
  ex de,hl
  ld hl,WGroup
  push bc
  ld bc,4
  ldir
  pop bc
  ld a,c
  or 128
  ld (de),a
  cp 3+128
  jr nz,ocNext
  inc de
  ld hl,(RdVal)
  inc hl         ; past the header
  inc hl
  inc hl
  inc hl
  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
ocNext:
  pop hl         ; the source
  ld a,(hl)
  inc hl
  cp ','
  jr z,ocItem
  dec hl
  cp 17          ; GOSUB and its line
  jp nz,synErr
  call tokSkip
  rst $28

; Make an array of DE + 1 elements of C
; bytes for the zero cell at HL.
ocBlock:
  ld (ARWORD),de
  ld de,ARWORD
  ld b,1
  jp AR_DIM

; YIELD, HL after it. The first value
; that differs chooses its list. The
; rest of the list is brought up to date
; too, so one call answers for all of
; it. The routine returns to this YIELD,
; which looks again and goes on when
; nothing differs.

xYield:
  dec hl
  push hl        ; YIELD itself
  ld hl,0
  ld (WGroup),hl ; no list chosen
  ld hl,Watches
ywNext:
  call wNext
  jr z,ywEnd
  push hl
  inc hl
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)      ; BC = its list
  inc hl
  push bc
  ex de,hl
  ld hl,(WGroup)
  ld a,h
  or l
  jr z,ywTest
  sbc hl,bc      ; OR cleared carry
  jr nz,ywSkip   ; not the one chosen
ywTest:
  ex de,hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the cell
  inc hl
  ld a,(hl)
  res 7,(hl)
  inc hl         ; HL = the copy
  ld c,a
  res 7,c        ; its size, which is
  ld b,c         ; odd for a string
  rla            ; C: never compared
  bit 0,c
  jr z,ywOld
  ld a,(hl)      ; where the copy is
  inc hl
  ld h,(hl)
  ld l,a
ywOld:
  push hl
  push de
  jr c,ywNew     ; never compared
  bit 0,c
  jr z,ywByte
  ld a,(de)      ; the lengths
  ld b,a
  cp (hl)
  jr nz,ywNew
  or a
  jr z,ywTold
  call ywText    ; then the text
  call ywText
ywByte:
  call wSame
ywTold:
  jr z,ywKeep
ywNew:
  pop hl         ; the cell
  pop de         ; its copy
  ld b,0
  ldir
  pop bc
  ld (WGroup),bc
  jr ywBack
ywKeep:
  pop de
  pop hl
ywSkip:
  pop bc
ywBack:
  pop hl
  jr ywNext

ywEnd:
  ld hl,(WGroup)
  ld a,h
  or l
  jr nz,ywCall
  pop hl         ; nothing differs
  inc hl
  rst $28
ywCall:
  ex (sp),hl     ; back to YIELD
  call subFrame
  pop hl         ; the list
ywFind:
  ld a,(hl)
  cp 17
  jp z,xGoto
  call tokSkip
  jr ywFind

; Exchange DE and HL, with HL the text
; of the descriptor that was at DE.
ywText:
  ex de,hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret

; KEY(x) is -1 while a key of the matrix
; is down, else 0. A number is row times
; eight plus bit, 0 to 63. A string
; gives its first character: a letter of
; either case, a digit, a space or one
; of , - . / : ; and =. Their keys are
; in the order of ASCII, 29 below it,
; but for the space bar. ? and > are the
; keys of / and . again. On a serial
; console no key is down.

prHeld:
  call prbrack   ; DE = the value
  push hl
  call topTag
  dec a          ; a string?
  jr nz,khNum
  ld a,(de)
  or a
  jr z,khBad     ; empty
  call ywText
  ld a,(hl)
  call upper
  sub '@'        ; 2 has its key
  jr z,khBad
  add a,2        ; > gives 0, ? gives 1
  cp 2
  jr nc,khPlain
  sub 16         ; as . and /
khPlain:
  add a,'>'-29
  cp 15
  jr nc,khCode
  cp 3           ; a space
  ld a,13
  jr z,khCode
khBad:
  jp QHOOK
khNum:
  call chkByte
  ld a,(de)
khCode:
  cp 64
  jr nc,khBad
  ld c,$FE       ; row 0, active low
khRow:
  sub 8
  jr c,khRead
  rlc c
  jr khRow
khRead:
  add a,9        ; the bit, from 1
  ld b,a
  ld a,c
  in a,($FE)
  cpl
khBit:
  rrca
  djnz khBit
  sbc a,a        ; FF if down
  ld c,a
  ld a,(Console)
  or a
  jr z,khPut     ; serial: none
  ld a,c
khPut:
  ld c,a
  rst $20
  call newWord
  ld a,c
  ld (de),a
  inc de
  ld (de),a
  dec de
  pop hl
  ret
