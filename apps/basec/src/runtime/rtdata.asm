; DATA, READ and RESTORE. Each DATA
; statement's items are a block in the
; program's code, which the code jumps
; over:
;
;   +0  link to another block, or 0
;   +2  the DATA statement's line
;   +4  the items, then a zero tag
;
; An item is a tag, a length byte and
; the text without its quotes, then for
; tag 2 its f32 value. Tag 1 is text
; that is not a number, tag 2 text that
; is one and tag 3 a number too large
; for f32. Tag 4 is a whole number's
; digits, perhaps after a minus sign,
; whose value READ makes from them.
;
; The compiler links each block to the
; one before it, and DT_INIT reverses
; the chain so that READ takes the
; blocks in source order. The imports
; are the console context and the
; transfer module's error raise.

; Reverse the chain from block HL, the
; last block, or zero when there is no
; DATA, then RESTORE. Run once, at the
; start. Main registers change.

DT_INIT:
  ld de,0        ; the reversed chain

DTILOOP:
  ld a,h
  or l           ; any block left?
  jr z,DTIDONE
  ld c,(hl)      ; BC = the old link,
  inc hl
  ld b,(hl)      ; the earlier block
  ld (hl),d      ; now the later one
  dec hl
  ld (hl),e
  ex de,hl       ; DE = this block
  ld h,b
  ld l,c         ; on to the earlier
  jr DTILOOP

; The block reached last is the first.

DTIDONE:
  ld (DTFIRST),de

; RESTORE: the next READ takes the
; first item of the first block. Main
; registers change.

DT_REST:
  ld hl,(DTFIRST)
  ld (DTBLK),hl  ; current block
  ld de,4        ; past link and line
  add hl,de
  ld (DTPTR),hl  ; its first item
  ret

; READ the next item into the slot at
; DE: its f32 value when A is 0, or
; when A is 2 a descriptor of its text,
; which stays in the image. No item
; left is OUT OF DATA at the READ's
; line, a number too large is OVERFLOW
; there, and text that is not a number
; is SYNTAX at the DATA line, as in the
; reference. Main registers change.

DT_READ:
  ld (DTSLOT),de
  ld (DTKIND),a  ; kind wanted

DTRNEXT:
  ld hl,(DTBLK)  ; current block
  ld a,h
  or l           ; past the last block?
  jr z,DTOUT
  ld hl,(DTPTR)  ; current item
  ld a,(hl)      ; its tag
  or a           ; the block's end?
  jr nz,DTRITEM

; On to the next block's first item.

  ld hl,(DTBLK)
  ld e,(hl)      ; its link
  inc hl
  ld d,(hl)
  ex de,hl
  ld (DTBLK),hl  ; the next block
  ld de,4        ; past link and line
  add hl,de
  ld (DTPTR),hl  ; its first item
  jr DTRNEXT

DTRITEM:
  ld c,a         ; C = tag
  inc hl         ; the length
  ld b,(hl)      ; B = text length
  inc hl         ; HL = the text
  ld a,(DTKIND)  ; kind wanted
  or a           ; a number wanted?
  jr z,DTRNUM

; Any item reads as a string: point the
; descriptor at its text.

  ld de,(DTSLOT)
  ex de,hl       ; HL = the slot
  ld (hl),b      ; the length
  inc hl
  push de        ; the text
  ld a,b         ; text length
  or a           ; empty is address 0
  jr nz,DTRADDR
  ld d,a         ; DE = 0
  ld e,a

DTRADDR:
  ld (hl),e      ; the text's address
  inc hl
  ld (hl),d
  pop hl         ; the text again
  jr DTRSKIP

DTRNUM:
  ld a,c         ; the tag
  cp 4           ; digits alone?
  jp z,DTRINT
  cp 3           ; too large?
  jr z,DTOVER
  cp 2           ; a number?
  jr nz,DTSYN
  push hl        ; the text
  ld e,b
  ld d,0         ; length word
  add hl,de      ; its f32 value
  ld de,(DTSLOT)
  ld bc,4        ; one f32
  ldir           ; into the slot

; LDIR cleared B and C: reload them.

  pop hl         ; the text
  dec hl
  ld b,(hl)      ; the length again
  inc hl         ; the text again
  ld c,2         ; a number item

DTRSKIP:
  ld e,b
  ld d,0         ; length word
  add hl,de      ; past the text
  ld a,c         ; the tag
  cp 2           ; with a value?
  jr nz,DTRSET
  ld de,4        ; f32 bytes
  add hl,de      ; past it

DTRSET:
  ld (DTPTR),hl  ; the next item
  ret

DTOUT:
  ld hl,(RT_CTX)
  ld de,DTOUTM   ; OUT OF DATA
  ld b,DTOUTN
  jp GORAIS      ; never returns

DTOVER:
  ld hl,(RT_CTX)
  ld de,DTOVM    ; OVERFLOW
  ld b,DTOVN
  jp GORAIS      ; never returns

DTSYN:
  ld hl,(DTBLK)  ; current block
  inc hl
  inc hl         ; its line field
  ld a,(hl)      ; the DATA line
  inc hl
  ld h,(hl)
  ld l,a         ; HL = the line
  ld de,DTSYNM   ; SYNTAX
  ld b,DTSYNN
  jp GORAIS      ; never returns

; Make the f32 of a tag 4 item from its
; B bytes of text at HL: a minus sign
; and up to four digits, or none for 0.
; The value normalised to bit 15 of DE
; gives the fraction and the exponent.

DTRINT:
  push hl        ; the text
  push bc        ; length and tag
  ld de,0        ; the value
  ld c,d         ; the sign, so far +
  ld a,b
  or a           ; empty is 0
  jr z,DTRIF
  ld a,(hl)
  cp '-'         ; negative?
  jr nz,DTRID
  ld c,$80       ; the sign bit
  inc hl
  dec b

DTRID:
  ld a,(hl)
  sub '0'        ; the digit
  push hl        ; the text
  ld h,d
  ld l,e         ; HL = the value
  add hl,hl      ; times 2
  add hl,hl      ; times 4
  add hl,de      ; times 5
  add hl,hl      ; times 10
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ex de,hl       ; DE = the value
  pop hl         ; the text
  inc hl
  djnz DTRID

DTRIF:
  ld hl,(DTSLOT)
  ld (hl),0      ; the low byte
  inc hl
  ld a,d         ; the value
  or e           ; zero?
  jr z,DTRIZ
  ld a,127+15    ; 2 to the 15

DTRIN:
  bit 7,d        ; normalised?
  jr nz,DTRIS
  sla e
  rl d           ; DE times 2
  dec a          ; exponent less one
  jr DTRIN

DTRIS:
  ld (hl),e      ; fraction's low bits
  inc hl
  ld b,a         ; the exponent
  ld a,d
  and $7F        ; less its leading 1
  srl b          ; its low bit out
  jr nc,DTRIH
  or $80         ; into bit 7

DTRIH:
  ld (hl),a      ; the next byte
  inc hl
  ld a,b
  or c           ; and the sign
  ld (hl),a      ; the top byte
  jr DTRIX

DTRIZ:
  ld (hl),a      ; zero: A is 0
  inc hl
  ld (hl),a      ; the next byte
  inc hl
  ld (hl),a      ; the top byte

DTRIX:
  pop bc         ; length and tag
  pop hl         ; the text
  jp DTRSKIP

DTOUTM:   DB    "?OUT OF DATA"
          DB    " ERROR IN "
DTOUTN    EQU   $-DTOUTM
DTOVM:    DB    "?OVERFLOW ERROR IN "
DTOVN     EQU   $-DTOVM
DTSYNM:   DB    "?SYNTAX ERROR IN "
DTSYNN    EQU   $-DTSYNM
DTFIRST:  DW    0
DTBLK:    DW    0
DTPTR:    DW    0
DTSLOT:   DW    0
DTKIND:   DB    0
