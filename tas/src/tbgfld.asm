; The program file's fields, and its
; end: the operands of each statement as
; they were written, then the names and
; values once all is assembled.

; The hooks that give a field's text.
; tsS notes HL its start; tsE notes HL
; its end and the field's offset in the
; statement. Both keep all registers.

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

tsS:
  ld (SPS),hl
  ret

tsE:
  ld (SPE),hl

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
  jr tsD

tsD0:
  xor a

tsD:
  ld (SPE),hl

; tsF0 writes a directive's operand A, 0
; or 1, as a field of kind 0. Keeps BC,
; DE and HL.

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
  push hl
  ld l,(ix+OSPS)
  ld h,(ix+OSPS+1)
  ld (SPS),hl
  ld l,(ix+OSPE)
  ld h,(ix+OSPE+1)
  ld (SPE),hl
  pop hl
  call tsOff
  ld (FKIND),a

; tsFld writes the field of kind FKIND
; at offset FLDOFF, its text from SPS to
; SPE. Keeps all registers.

tsFld:
  push af
  push bc
  push de
  push hl
  ld hl,(SPS)    ; Blanks at its end go.
  ld de,(SPE)
  call trimR
  ld (TKEND),de  ; Hold the end byte so
  ld a,(de)      ; a zero stops scans.
  push de
  push af
  xor a
  ld (de),a
  call .work
  pop af
  pop de
  ld (de),a
  jp popRet      ; The registers back.

.work:
  ld a,(FKIND)   ; A displacement's +
                 ; goes.
  cp 4
  jr nz,.start
  ld a,(hl)
  cp '+'
  jr nz,.start
  inc hl

.start:
  ld (TKBEG),hl

; The first pass: the tokens' kinds, the
; first six kept.

  xor a
  ld (TOKN),a
  ld (TNAMES),a
  ld de,TOKS

.pass:
  call tok
  jr z,.form
  cp TNAME
  jr nz,.nn
  ld (TNAMES),a

.nn:
  ex af,af'
  ld a,(TOKN)    ; Seven counted at
                 ; most.
  inc a
  cp 8
  jr nc,.pass
  ld (TOKN),a
  cp 7
  jr z,.pass
  ex af,af'
  ld (de),a
  inc de
  ex de,hl
  ld (hl),c
  inc hl
  ld (hl),b
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ex de,hl
  jr .pass

; Its form, from the kinds.

.form:
  ld a,(TOKN)
  ld b,a
  ld a,(TOKS)    ; The first's kind.
  ld c,a
  ld hl,TOKS
  ld e,0
  dec b
  jr nz,.two
  cp TNUM        ; A number.
  jp z,fdNum
  cp TNAME       ; A name.
  jp z,fdName
  jr .expr

.two:
  dec b
  jr nz,.three
  cp '-'         ; A number after a
                 ; minus.
  jr nz,.expr
  ld a,(TOKS+5)
  cp TNUM
  jr nz,.expr
  ld hl,TOKS+5
  inc e
  jp fdNum

.three:
  dec b
  jr nz,.four
  cp TNAME       ; A name, a sign and a
                 ; number.
  jr nz,.expr
  ld hl,TOKS+5
  call addOf
  jr nz,.expr
  ld hl,(TADD)   ; Nothing added: a
                 ; name.
  ld a,h
  or l
  ld hl,TOKS
  jp z,fdName
  ld a,FM_ADD
  jp fdAdd

.expr:
  jp fdExpr

.four:
  ld a,c         ; LOW or HIGH of one.
  cp TFN
  jr nz,.expr
  ld a,(TOKS+5)
  cp '('
  jr nz,.expr
  ld a,(TOKS+10)
  cp TNAME
  jr nz,.expr
  ld hl,0
  ld (TADD),hl
  dec b
  jr nz,.six
  ld a,(TOKS+15)
  cp ')'
  jr nz,.expr
  jr .fn

.six:
  dec b
  dec b
  jr nz,.expr
  ld a,(TOKS+25)
  cp ')'
  jr nz,.expr
  ld hl,TOKS+15
  call addOf
  jr nz,.expr

.fn:

; LOW has three letters.

  ld de,(TOKS+1)
  ld hl,(TOKS+3)
  or a
  sbc hl,de
  ld a,l
  cp 3
  ld a,FM_LOW
  jr z,.lh
  inc a

.lh:
  ld hl,TOKS+10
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

; fdNum adds the number of token HL,
; after a minus if E is 1: its style,
; and its value in a directive. A
; displacement's is left to the image.

fdNum:
  ld a,(FKIND)
  cp 4
  ret z
  push de
  push hl
  xor a          ; FM_NUM.
  call fdHead
  pop hl
  call numTok
  pop bc         ; C: the minus.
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
  bit 0,c
  jr z,.put
  set 4,b

.put:
  ld a,b
  call fdByte
  ld a,(FKIND)
  or a
  ret nz
  bit 0,c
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

; fdName adds token HL, a name, as a
; reference.

fdName:
  push hl
  ld a,FM_NAME
  call fdHead
  pop hl
  jr refTok

; fdAdd adds form A, a name at token HL
; and TADD added: F_HEX when TADD is not
; 0 and THEX says hex.

fdAdd:
  push hl
  ld b,a
  ld hl,(TADD)
  ld a,h
  or l
  jr z,.head
  ld a,(THEX)
  or a
  jr z,.head
  set 7,b

.head:
  ld a,b
  call fdHead
  pop hl
  call refTok
  ld hl,(TADD)
  jp fdWord

; refTok adds the reference to the name
; at token HL, as spelt.

refTok:
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  xor a
  ld (PRIVF),a
  ld a,(hl)
  cp '.'
  jr nz,.find
  inc hl
  ld a,1
  ld (PRIVF),a

.find:
  push hl
  call getName
  call lookup
  pop de         ; The reference, to the
  call refOf     ; fields.
  push af
  ld h,b
  ld l,c
  call fdWord
  pop af
  ret z
  jp fdByte

; addOf takes token HL, a sign followed
; by a number: NZ if not, else TADD the
; amount and THEX whether it was hex.

addOf:
  ld a,(hl)
  cp '+'
  jr z,.sign
  cp '-'
  ret nz

.sign:
  ld de,5
  add hl,de
  ld d,a
  ld a,(hl)
  cp TNUM
  ret nz
  push de
  call numTok
  dec a
  ld a,0
  jr nz,.hex
  inc a

.hex:
  ld (THEX),a
  pop af
  cp '-'
  call z,negDE
  ld (TADD),de
  cp a
  ret

; fdExpr adds an expression or a
; constant, as its text: in normal form
; unless a quote or \ is in it.

fdExpr:
  ld a,(TNAMES)
  or a
  ld a,FM_CON
  jr z,.form
  inc a

.form:
  call fdHead
  ld hl,(TKBEG)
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
  ld de,(TKEND)
  jp fdText

.norm:
  pop hl
  push hl
  ld hl,(FLDP)   ; The count goes here.
  ex (sp),hl
  xor a
  call fdByte
  ld (TPREV),a

.tok:
  call tok
  jr z,.done
  push hl
  ld e,a
  ld a,(TPREV)   ; A blank either side
                 ; of %, and between
                 ; words.
  or a
  jr z,.text
  cp '%'
  jr z,.blank
  ld d,a
  ld a,e
  cp '%'
  jr z,.blank
  ld a,d
  cp TNAME
  jr c,.text
  ld a,e
  cp TNAME
  jr c,.text

.blank:
  ld a,' '
  call fdByte

.text:
  ld a,e
  ld (TPREV),a
  pop hl
  push hl
  cp TNUM
  jr z,.num
  ld d,$FF       ; As written,
  cp TFN
  jr nz,.copy
  ld d,$DF       ; or in capitals.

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
  jr .next

.num:
  call numVal
  call fdNumT

.next:
  pop hl
  jr .tok

.done:
  pop de         ; Its count.
  ld hl,(FLDP)
  scf
  sbc hl,de
  ld a,l
  ld (de),a
  ret

; fdNumT adds number DE of kind A as an
; expression has it: hex in two digits
; or four, binary in eight or sixteen,
; decimal, or a character.

fdNumT:
  or a
  jr z,.dec
  dec a
  jr z,.hex
  dec a
  jr z,.bin
  ld a,$27       ; A character.
  call fdByte
  ld a,e
  cp $27
  jr z,.esc
  cp '\\'
  jr z,.esc
  cp ' '
  jr c,.named
  cp 127
  jr c,.plain

.named:
  ld hl,ESCTAB   ; Its selector, from
  ld b,4         ; the first four pairs,
                 ; or \xHH.

.find:
  ld d,(hl)
  inc hl
  ld a,(hl)
  inc hl
  cp e
  jr z,.sel
  djnz .find
  jr .x

.sel:
  ld e,d

.esc:
  ld a,'\\'
  call fdByte
  ld a,e

.plain:
  call fdByte

.close:
  ld a,$27
  jp fdByte

.x:
  ld a,'\\'
  call fdByte
  ld a,'x'
  call fdByte
  ld a,e
  call fdHex
  ld hl,(FLDP)   ; In small letters.
  dec hl
  set 5,(hl)
  dec hl
  set 5,(hl)
  jr .close

.dec:
  ex de,hl
  jr fdDec

.hex:
  ld a,'$'
  call fdByte
  ld a,(NDIG)
  cp 3
  jr nc,.h4
  ld a,d
  or a
  jr z,.h2

.h4:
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
  jr nc,.b16
  ld a,d
  or a
  jr z,.b8

.b16:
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
  and $0F
  add a,$90
  daa
  adc a,$40
  daa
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

; numTok reads the number at token HL:
; DE its value, A its kind, 0 decimal, 1
; hex, 2 binary, 3 a character, and NDIG
; its digits.

numTok:
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a

; numVal reads the number from BC to HL,
; as numTok.

numVal:
  ld a,(bc)
  cp $27
  jr z,.char
  cp '$'
  jr z,.hex
  cp '%'
  jr z,.bin
  dec hl         ; Its last: H, B or a
                 ; digit.
  ld a,(hl)
  or $20
  ld d,1
  ld e,16
  cp 'h'
  jr z,.conv
  inc d
  ld e,2
  cp 'b'
  jr z,.conv
  inc hl
  ld d,0
  ld e,10
  jr .conv

.hex:
  inc bc
  ld de,$0110
  jr .conv

.bin:
  inc bc
  ld de,$0202

.conv:
  push de
  or a
  sbc hl,bc
  ld a,l
  ld (NDIG),a
  ld h,b
  ld l,c
  ld c,e
  call digits    ; The value, in DE.
  pop af         ; A: the kind.
  ret

.char:
  xor a
  ld (NDIG),a
  inc bc
  ld a,(bc)
  cp '\\'
  jr nz,.one
  inc bc         ; An escape, as the
  ld h,b         ; source's was read.
  ld l,c
  call escape

.one:
  ld e,a
  ld d,0
  ld a,3         ; The kind: character.
  ret

; tok reads the token at HL, blanks
; before it passed: A its kind, TNAME,
; TFN or TNUM for a name, LOW or HIGH
; before a bracket, or a number, or else
; the character; BC its start, HL past
; it. Z at the end (the zero sentinel
; at TKEND). Keeps DE.

tok:
  call skipB
  or a
  ret z
  ld b,h
  ld c,l
  inc hl
  cp '.'
  jr nz,.word
  ld a,(hl)
  call nmSt
  jr c,.name
  ld a,'.'
  jr .one

.word:
  call nmSt
  jr c,.name
  cp '0'
  jr c,.dollar
  cp '9'+1
  jr c,.run

.dollar:
  cp '$'
  jr nz,.pct
  ld a,(hl)
  call hexDig
  jr c,.run
  ld a,'$'
  jr .one

.pct:
  cp '%'
  jr nz,.apos
  ld a,(hl)
  and $FE
  cp '0'
  jr z,.run
  ld a,'%'
  jr .one

.apos:
  cp $27
  jr nz,.one
  push hl        ; After a name's
                 ; character, a plain '.
  ld hl,(TKBEG)
  or a
  sbc hl,bc
  pop hl
  jr z,.lit
  dec bc
  ld a,(bc)
  inc bc
  call nmChr
  ld a,$27
  jr c,.one

.lit:
  ld a,(hl)      ; A character: ', one,
                 ; \ and one, or \x and
                 ; two; then '.
  cp '\\'
  ld a,2
  jr nz,.skip
  inc hl
  ld a,(hl)
  dec hl
  cp 'x'
  ld a,5
  jr z,.skip
  ld a,3

.skip:
  add a,l
  ld l,a
  adc a,h
  sub l
  ld h,a
  jr .num

.run:
  ld a,(hl)
  call nmChr
  jr nc,.num
  inc hl
  jr .run

.num:
  ld a,TNUM
  jr .one

.name:
  ld a,(hl)
  call nmChr
  jr nc,.fn
  inc hl
  jr .name

.fn:
  call fnQ

.one:
  or a
  ret

; fnQ gives A TFN if the name from BC to
; HL is LOW or HIGH, a bracket next,
; else TNAME. Keeps all registers but A.

fnQ:
  push bc
  push de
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
  ld a,TFN
  jr z,.out

.no:
  ld a,TNAME

.out:
  pop hl
  pop de
  pop bc
  ret

; nmSt sets carry if A starts a name: a
; letter or _. nmChr if A goes in one: a
; digit too. Both keep A.

nmChr:
  push hl
  ld h,HIGH(CLS)
  ld l,a
  ld a,(hl)
  cp 1
  jr nmEnd

nmSt:
  push hl
  ld h,HIGH(CLS)
  ld l,a
  ld a,(hl)
  cp 'A'

nmEnd:
  ccf
  ld a,l
  pop hl
  ret

; tsOrg0 starts the statement again at
; the origin the first ORG gives. Keeps
; all registers.

tsOrg0:
  push de
  call here
  ld (STA),de
  pop de
  ret

; dbgGlob ends the file: the last
; scope's privates, then the sections
; from the spool, the names and their
; values, and the header.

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
  ld de,SPLFCB   ; The spool goes.
  ld c,FBDEL
  call BDOS

; The names, by number.

  ld a,RNUM
  call gSort
  push hl        ; The list, again for
                 ; the values.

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

; Their values, in order, then by
; number, each with its number and the
; label and data flags.

  ld (SECF+8),hl
  pop hl
  ld a,RVAL
  call reSort

.val:
  ld a,h
  or l
  jr z,.head
  push hl
  call recFlag
  add a,a
  jr nc,.vnext
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)      ; The flags.
  ex de,hl
  call dbgWord
  ex de,hl
  inc hl
  ld a,(hl)      ; The number,
  inc hl
  ld h,(hl)
  ld l,a
  bit 3,c        ; with bit 15 for a
  jr z,.vdat     ; label
  set 7,h

.vdat:
  bit 0,c        ; and 14 for data.
  jr z,.vout
  set 6,h

.vout:
  call dbgWord

.vnext:
  pop hl
  call nextHL
  jr nz,.val

.head:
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
  ld hl,(GNUM)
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
  DB "TDBG",3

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
; from the start, PBASE and NCHK units.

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

.unit:
  ld a,h
  or l
  ret z
  dec hl
  push hl
  call splGet
  ld c,a
  ld a,(SPTAG)
  sub c          ; Zero: this one.
  ld c,a
  ld b,16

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
  pop bc
  pop de
  ld hl,SPLBUF

.have:
  ld a,(hl)
  inc hl
  ld (SPLP),hl
  pop hl
  ret

