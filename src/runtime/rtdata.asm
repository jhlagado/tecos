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
; for f32.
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
