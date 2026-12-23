; The program file's fields, and its
; end: the operands of each statement as
; they were written, then the names and
; labels once all is assembled.

; staOff gives HL the cursor's offset
; from the statement's start. Changes
; DE.

staOff:
  call here      ; DE is the cursor.
  ld hl,(STA)
  ex de,hl
  or a
  sbc hl,de
  ret

; tsOff notes the field's offset: the
; cursor's address less the statement's.
; Keeps all registers.

tsOff:
  push af
  push de
  push hl
  call staOff    ; The field's end.
  ld a,l
  ld (FLDOFF),a
  pop hl
  pop de
  pop af
  ret

; tsItB writes a DB item's field, a
; byte; tsItW a DW item's, a word. Both
; keep BC, DE and HL.

tsItB:
  ld a,3
  jr tsItem

tsItW:
  ld a,1

; tsItem writes a DB or DW item's field,
; of kind A. Keeps all registers.

tsItem:
  ld (FKIND),a
  jr tsFld

; tsD0 writes a directive's first
; operand, its text from SPS to HL; tsD1
; its second. Both keep BC, DE and HL.

tsD1:
  ld a,1
  jr tsF0

tsD0:
  xor a

tsF0:
  ld (FLDOFF),a
  xor a
  jr tsItem

; tsImm writes the field of an immediate
; operand at IX, of class A less C_N: a
; byte, a word, or a jump's distance.
; Keeps all registers.

tsImm:
  push af
  cp C_E-C_N
  ld a,2         ; Relative.
  jr z,.kind
  pop af
  push af
  dec a
  cp 2
  ld a,1         ; A word.
  jr c,.kind
  ld a,3         ; A byte.

.kind:
  call tsIns
  pop af
  ret

; tsIns writes the field of kind A of
; the operand at IX, at the cursor.
; Keeps all registers but the flags.

tsIns:
  cp 4           ; (IX) has no text.
  jr nz,.span
  bit 0,(ix+OBARE)
  ret nz

.span:
  exx
  call capPtr
  ld de,SPS
  ldir
  exx
  call tsOff
  jr tsItem

; The parser starts with a number.
; A single minus may precede it.
; Anything more needs expression text.

capName:
  ld a,FM_NAME
  jr capFirst

capNeg:
  ld a,$10

capFirst:
  ex af,af'
  ld a,(TFORM)
  or a
  jr nz,capText
  ex af,af'
  jr capSet

; A binary operator only stays compact
; for a name followed by + or -.
; A second name or operator forces text.

capOp:
  sub 5
  cp 2
  jr nc,capText
  ld (TSUB),a
  ld a,(TFORM)
  dec a
  jr nz,capText
  ld a,FM_ADD
  jr capSet

; At the closing bracket only a name
; or name with addend can stay compact.

capFn:
  ex af,af'
  ld a,(TFORM)
  dec a
  cp 2
  jr nc,capText
  ex af,af'
  cp VK_LOW
  ld a,FM_LOW
  jr z,capSet
  inc a
  jr capSet

capText:
  ld a,FM_CON

capSet:
  ld (TFORM),a
  ret

; Use the saved value or reference.
; Only general expressions need text.

tsFld:
  push af
  push bc
  push de
  push hl
  call .work
  jp popRet

.work:
  ld a,(TFORM)
  cp FM_CON
  jp z,fdExpr
  ld de,(TADD)
  ld c,a
  and $0F
  jr z,fdNum
  ld a,(TSUB)
  or a
  call nz,negDE
  ld a,c
  jr fdAdd

; fdHead adds the field's offset and its
; form A with its kind; fdHd the offset
; and A, the kind and form.

fdHead:
  ld b,a
  ld a,(FKIND)
  add a,a
  add a,a
  add a,a
  add a,a
  or b

fdHd:
  ld b,a
  ld a,(FLDOFF)
  call fdByte
  ld a,b
  jp fdByte

; A displacement is in the image.
; C holds the optional minus bit.

fdNum:
  ld a,(FKIND)
  cp 4
  ret z
  xor a
  call fdHead
  ld a,(THEX)
  ld b,a         ; B: the style.
  ld a,(FKIND)   ; Wide only in a
                 ; directive.
  or a
  jr nz,.minus
  ld a,b
  ld l,3         ; Over two hex digits.
  dec a
  jr z,.wide
  ld l,9         ; Over eight binary.
  dec a
  jr nz,.minus

.wide:
  ld a,(NDIG)
  cp l
  jr c,.minus
  set 5,b

.minus:
  ld a,b
  or c           ; Bit 4 for a minus.
  call fdByte
  ld a,(FKIND)
  or a
  ret nz
  bit 4,c
  call nz,negDE

.word:
  ex de,hl
  jp fdWord

; negDE negates DE.

negDE:
  xor a
  sub e
  ld e,a
  sbc a,a
  sub d
  ld d,a
  ret

; Only nonzero hex addends set bit 7.
; NAME+0 is a plain name.

fdAdd:
  ld b,a
  ld a,d
  or e
  jr nz,.style
  ld a,b
  cp FM_ADD
  jr nz,.head
  dec b
  jr .head

.style:
  ld a,(TSUB)    ; The addend is a
                 ; signed word. One
  rrca           ; whose sign is not its
                 ; operator's
  xor d          ; is past that range.
  jp m,fdExpr
  ld a,(THEX)
  dec a
  jr nz,.head
  set 7,b

.head:
  push de
  ld a,b
  push af
  call fdHead
  call refTok
  pop af
  pop hl
  cp FM_NAME
  ret z
  jp fdWord

refTok:
  ld hl,(TSYM)
  ld de,(TREF)
  call refOf     ; Use original case.
  push af
  ld h,b
  ld l,c
  call fdWord
  pop af
  ret z
  jp fdByte

; fdExpr adds an expression or a
; constant, as its text: in normal form
; unless a quote or \ is in it.

fdExpr:
  ld a,(TSYM+1)
  or a
  ld a,FM_CON
  jr z,.form
  inc a

.form:
  call fdHead
  ld hl,(SPS)
  ld de,(SPE)
  call trimR
  ld a,(de)
  push de
  push af
  xor a
  ld (de),a
  call .write
  pop af
  pop de
  ld (de),a
  ret

.write:
  call skipB     ; Blanks at its start
  push hl        ; go.

.scan:
  ld a,(hl)
  or a
  jr z,.norm
  inc hl
  cp '"'
  jr z,.raw
  cp '\\'
  jr nz,.scan

.raw:
  pop hl
  jp fdText

.norm:
  pop hl
  push hl
  ld hl,(FLDP)
  ex (sp),hl
  xor a
  call fdByte    ; Reserve the length.

; The parser has checked the grammar.
; Only remainder needs separating
; blanks. A quoted or escaped source
; took the raw path above.

.next:
  call skipB
  or a
  jp z,.done
  ld b,h
  ld c,l
  inc hl
  cp $27
  jr z,.char
  cp '%'
  jr z,.pct
  cp '$'
  jr z,.dollar
  cp '.'
  jr z,.name
  ld d,HIGH(CLS)
  ld e,a
  ld a,(de)
  or a
  jr z,.punct
  cp 'A'
  jr nc,.name
  jr .num

.punct:
  ld a,e

.one:
  call fdByte
  jr .next

.pct:
  ld a,(hl)
  and $FE
  cp '0'
  jr z,.num
  ld a,' '
  call fdByte
  ld a,'%'
  call fdByte
  ld a,' '
  jr .one

.dollar:
  ld a,(hl)
  call hexDig
  ld a,'$'
  jr nc,.one

.num:
  dec hl
  call number
  push hl
  ld a,(THEX)
  call fdNumT
  pop hl
  jr .next

.char:
  inc hl         ; Plain printable
  inc hl         ; character and '.
  jr .plain

.name:
  ld d,HIGH(CLS)

.run:
  ld e,(hl)
  ld a,(de)
  or a
  jr z,.end
  inc hl
  jr .run

.end:
  call fnQ
  ld d,$DF       ; Uppercase functions.
  jr z,.copy

.plain:
  ld d,$FF

.copy:
  ld a,(bc)
  and d
  call fdByte
  inc bc
  ld a,c
  cp l
  jr nz,.copy
  ld a,b
  cp h
  jr nz,.copy
  jp .next

.done:
  pop de         ; Reserved count.
  ld hl,(FLDP)
  scf
  sbc hl,de      ; Text length.
  inc hl
  ld a,h         ; Length >= 255?
  dec hl
  or a
  ld a,l
  ld (de),a
  ret z

; Open two bytes after the marker.
; Copy backwards as the text overlaps.

  ld a,255
  ld (de),a
  push hl
  ld b,h
  ld c,l
  ld hl,(FLDP)
  inc hl
  inc hl
  ld (FLDP),hl
  dec hl
  ld d,h
  ld e,l
  dec hl
  dec hl
  lddr           ; DE at the high byte
  pop hl         ; of the new count.
  ld a,h
  ld (de),a
  dec de
  ld a,l
  ld (de),a
  ret

; fdNumT adds number DE of kind A as an
; expression has it: hex in two digits
; or four, binary in eight or sixteen,
; or decimal.

fdNumT:
  or a
  jr z,.dec
  dec a
  jr z,.hex
  jr .bin

.dec:
  ex de,hl
  jr fdDec

.hex:
  ld a,'$'
  call fdByte
  ld a,(NDIG)
  cp 3
  jr c,.h2
  ld a,d
  call fdHex

.h2:
  ld a,e
  jr fdHex

.bin:
  ld a,'%'
  call fdByte
  ld a,(NDIG)
  cp 9
  jr c,.b8
  ld a,d
  call fdBin

.b8:
  ld a,e

; fdBin adds A in eight binary digits.

fdBin:
  ld c,a
  ld b,8

.bit:
  rlc c
  ld a,'0'
  adc a,0
  call fdByte
  djnz .bit
  ret

; fdHex adds A in two hex digits.

fdHex:
  push af
  rrca
  rrca
  rrca
  rrca
  call .nib
  pop af

.nib:
  call hexDigit
  jp fdByte

; fdDec adds HL in decimal.

fdDec:
  ld e,0         ; No digit yet.
  ld bc,-10000
  call .dig
  ld bc,-1000
  call .dig
  ld bc,-100
  call .dig
  ld bc,-10
  call .dig
  ld a,l
  add a,'0'
  jp fdByte

.dig:
  ld a,'0'-1

.sub:
  inc a
  add hl,bc
  jr c,.sub
  sbc hl,bc
  cp '0'
  jr nz,.put
  inc e
  dec e
  ret z

.put:
  ld e,1
  jp fdByte

; fdStr adds a string item, from FLDOFF
; to the cursor. Keeps all registers.

tsStr:
  push af
  push bc
  push de
  push hl
  call staOff    ; Its end.
  ld a,(FLDOFF)
  ld e,a
  ld d,0
  sbc hl,de
  ld a,3*16+FM_STR
  call fdHd
  ld a,l         ; A DB string is at
  call fdByte    ; most 253 bytes.

; popRet restores HL, DE, BC and AF, in
; that order, and returns.

popRet:
  pop hl
  pop de
  pop bc
  pop af
  ret

; Z for LOW or HIGH followed by a
; bracket. Keep BC and HL, change DE.

fnQ:
  push bc
  push hl
  or a
  sbc hl,bc
  ld a,l
  ld de,TXTLOW
  cp 3
  jr z,.cmp
  ld de,TxtHigh
  cp 4
  jr nz,.no

.cmp:
  ld h,b
  ld l,c
  ld b,a

.char:
  ld a,(de)
  xor (hl)
  and $DF
  jr nz,.no
  inc hl
  inc de
  djnz .char
  pop hl
  push hl
  call skipB
  cp '('

.no:
  pop hl
  pop bc
  ret

; Restart the statement at its ORG.

tsOrg0:
  push de
  call here
  ld (STA),de
  pop de
  ret

; dbgGlob ends the file: the last
; scope's privates, then the sections
; from the spool, the names, the label
; directory and the header.

dbgGlob:
  call tsScope
  call splEnd
  call dbgPad
  ld (SECF+2),hl    ; The privates.
  ld a,'P'
  call splCopy
  call dbgPad
  ld (SECF+4),hl    ; The index.
  ld a,'I'
  call splCopy
  call dbgPad
  ld (SECF+6),hl

; The names, by number.

  ld a,RNUM
  call gSort

.name:
  ld a,h
  or l
  jr z,.vals
  call recFlag   ; Only the defined: a
  add a,a        ; driver's lookups may
  jr nc,.nund    ; leave one that isn't.
  call nmEnt
  push hl
  ld hl,NMBUF
  ld bc,16
  call dbgBlk
  pop hl

.nnext:
  call nextHL
  jr nz,.name
  jr .vals

.nund:
  push hl        ; One name fewer.
  ld hl,(GNUM)
  dec hl
  ld (GNUM),hl
  pop hl
  jr .nnext

.vals:
  call dbgPad

; Labels in definition order.

  ld (SECF+8),hl
  ld a,'L'
  call splCopy
  ld de,SPLFCB
  ld c,FBDEL
  call BDOS
  call dbgPad
  ld hl,TxtTDbg
  ld bc,5
  call dbgBlk
  ld a,(TBGC)    ; Comments?
  and 1
  call dbgPut
  call orgOf     ; The origin.
  call dbgWord
  ld hl,(DBGENDA)
  call dbgWord
  ld hl,(DBGSUM)
  call dbgWord
  ld a,5
  call dbgPut
  ld b,3         ; Three zeros: dbgPut

.zero:
  xor a          ; changes A.
  call dbgPut
  djnz .zero

; The sections, each its kind, a zero,
; its first record and its length.

  ld a,4
  ld hl,(TPOS)
  ld bc,(TPOS+2)
  ld de,0        ; Statements start at
                 ; record zero.
  call .ent
  ld a,3
  ld hl,(PBASE)
  ld de,(SECF+2)
  call .ent16
  ld a,5
  ld hl,(NCHK)
  ld de,(SECF+4)
  call .ent16
  ld a,1
  ld hl,(GNUM)
  ld de,(SECF+6)
  call .ent16
  ld a,2
  ld hl,(NLAB)
  ld de,(SECF+8)
  ld b,2
  call .entS
  call dbgPad
  ld de,DBGFCB
  ld c,FBCLOSE
  jp bdosOk

; An entry of kind A, its first record
; DE, HL counts of 16 bytes (or 2^B).

.ent16:
  ld b,4

.entS:
  ld c,0

.mul:
  add hl,hl
  rl c
  djnz .mul

; An entry of kind A, first record DE,
; length C:HL.

.ent:
  call dbgPut
  xor a
  call dbgPut
  ex de,hl
  call dbgWord
  ex de,hl
  call dbgWord
  ld a,c
  call dbgPut
  xor a
  jp dbgPut

TxtTDbg:
  DB "TDBG",4

; Copy BC bytes from HL. DBGBUF ends
; at 0100h. Flush each full record and
; leave the last partial one in place.

dbgBlk:
  ld a,b
  or c
  ret z
  ld de,(DBGP)
  push hl
  ld h,d
  ld l,e
  add hl,bc      ; End of this copy.
  ld a,h
  or a
  jr nz,.full
  pop hl
  ldir
  ld (DBGP),de
  ret

.full:
  dec h          ; HL counts the bytes
  ex (sp),hl     ; beyond this record.
  xor a
  sub e          ; Room up to 0100h.
  ld c,a
  ld b,0
  ldir
  call dbgFlush
  pop bc
  jr dbgBlk

; gSort gives HL the global records in
; order of the word at offset A: each
; bucket's chain is put through the
; bins.

gSort:
  ld (MKOFF),a
  call binClr
  ld hl,HASHT
  ld b,HASHMSK+1

.bkt:
  push bc
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  push hl
  ex de,hl
  call reAdd
  pop hl
  pop bc
  djnz .bkt
  jr binAll

; reSort puts list HL in order of the
; word at offset A; of equal words the
; first stays first.

reSort:
  ld (MKOFF),a
  push hl
  call binClr
  pop hl
  call reAdd

; binAll merges the bins into one list,
; HL.

binAll:
  ld hl,SBINS
  ld de,0
  ld b,SBINCNT

.all:
  push bc
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  push hl
  ld h,b
  ld l,c
  call merge
  ex de,hl
  pop hl
  pop bc
  djnz .all
  ex de,hl
  ret

; binClr empties the bins.

binClr:
  ld de,SBINS
  ld b,SBINCNT*2
  jp clrB

; splEnd writes what the spool holds and
; closes it.

splEnd:
  ld hl,(SPLP)
  ld a,l
  cp LOW(SPLBUF)
  call nz,splWr
  ld de,SPLFCB
  ld c,FBCLOSE
  jp bdosOk

; splCopy copies the spool's units
; tagged A to the file: reads it all
; from the start, all three kinds.

splCopy:
  ld (SPTAG),a
  call splClr
  ld de,SPLFCB
  ld c,FBOPEN
  call bdosOk
  ld hl,SPLBUF+128  ; Nothing read yet.
  ld (SPLP),hl
  ld hl,(PBASE)
  ld de,(NCHK)
  add hl,de
  jr c,erFull
  ld de,(NLAB)
  add hl,de
  jr c,erFull

.unit:
  ld a,h
  or l
  ret z
  dec hl
  push hl
  call splGet
  ld c,a
  ld b,16
  cp 'L'
  jr nz,.tag
  ld b,4

.tag:
  ld a,(SPTAG)
  sub c
  ld c,a

.byte:
  call splGet
  inc c
  dec c
  call z,dbgPut
  djnz .byte
  pop hl
  jr .unit

; splGet gives A the spool's next byte.
; Keeps all registers but A.

splGet:
  push hl
  ld hl,(SPLP)
  ld a,l
  cp LOW(SPLBUF+128)
  jr nz,.have
  push de
  push bc
  ld c,FBREAD
  call splIO
  or a
  jr nz,erRead
  pop bc
  pop de
  ld hl,SPLBUF

.have:
  ld a,(hl)
  inc hl
  ld (SPLP),hl
  pop hl
  ret

