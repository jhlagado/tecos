; The program file's fields, and its
; end: the operands of each statement as
; they were written, then the names and
; values once all is assembled.

; The hooks that give a field's text.
; tsS notes HL its start; tsE notes HL
; its end and the field's offset in the
; statement. Both keep all registers.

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
  call here
  ld hl,(STA)
  ex de,hl
  or a
  sbc hl,de
  ld a,l
  ld (FLDOFF),a
  pop hl
  pop de
  pop af
  ret

; tsItB writes a DB item's field, a
; byte; tsItW a DW item's, a word. Both
; keep all registers.

tsItB:
  push af
  ld a,3
  jr tsIt

tsItW:
  push af
  ld a,1

tsIt:
  call tsItem
  pop af
  ret

; tsItem writes a DB or DW item's field,
; of kind A. Keeps all registers.

tsItem:
  ld (FKIND),a
  jr tsFld

; tsF0 writes a directive's operand A, 0
; or 1, as a field of kind 0. Keeps all
; registers.

tsF0:
  ld (FLDOFF),a
  xor a
  ld (FKIND),a
  jr tsFld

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
; Keeps all registers.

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
; SPE. Keeps all registers, and the name
; TAS has read.

tsFld:
  push af
  push bc
  push de
  push hl
  call nmKeep
  call .work
  call nmBack
  pop hl
  pop de
  pop bc
  pop af
  ret

.work:
  ld hl,(SPE)    ; Blanks at its end go.
  ld de,(SPS)

.trim:
  ld a,l
  cp e
  jr nz,.tchk
  ld a,h
  cp d
  jr z,.trimd

.tchk:
  dec hl
  ld a,(hl)
  cp ' '
  jr z,.trim
  cp 9
  jr z,.trim
  inc hl

.trimd:
  ld (TKEND),hl
  ex de,hl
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
  ld (TOKS),a
  ld de,TOKS

.pass:
  call tok
  jr z,.form
  ld (TK),a
  cp TNAME
  jr nz,.nn
  ld (TNAMES),a

.nn:
  ld a,(TOKN)    ; Seven counted at
                 ; most.
  inc a
  cp 8
  jr nc,.pass
  ld (TOKN),a
  cp 7
  jr z,.pass
  ld a,(TK)
  ld (de),a
  inc de
  ld a,c
  ld (de),a
  inc de
  ld a,b
  ld (de),a
  inc de
  ld a,l
  ld (de),a
  inc de
  ld a,h
  ld (de),a
  inc de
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
  jp .expr

.two:
  dec b
  jr nz,.three
  cp '-'         ; A number after a
                 ; minus.
  jp nz,.expr
  ld a,(TOKS+5)
  cp TNUM
  jp nz,.expr
  ld hl,TOKS+5
  inc e
  jp fdNum

.three:
  dec b
  jr nz,.four
  cp TNAME       ; A name, a sign and a
                 ; number.
  jr nz,.expr
  ld a,(TOKS+10)
  cp TNUM
  jr nz,.expr
  ld a,(TOKS+5)
  ld hl,TOKS+10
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
  ld a,(TOKS+20)
  cp TNUM
  jr nz,.expr
  ld a,(TOKS+15)
  ld hl,TOKS+20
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
  jp fdAdd

.expr:
  jp fdExpr

; nmKeep keeps what getName and lookup
; change; nmBack puts it back.

nmKeep:
  ld hl,NAMBUF
  ld de,NMSAVE
  ld bc,8
  ldir
  ld a,(NAMLEN)
  ld (de),a
  inc de
  ld a,(HASHV)
  ld (de),a
  inc de
  ld a,(PRIVF)
  ld (de),a
  inc de
  ld hl,(BUCKET)
  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
  ret

nmBack:
  ld hl,NMSAVE
  ld de,NAMBUF
  ld bc,8
  ldir
  ld a,(hl)
  ld (NAMLEN),a
  inc hl
  ld a,(hl)
  ld (HASHV),a
  inc hl
  ld a,(hl)
  ld (PRIVF),a
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld (BUCKET),de
  ret

; fdHead adds the field's offset and its
; form A with its kind.

fdHead:
  ld b,a
  ld a,(FLDOFF)
  call fdByte
  ld a,(FKIND)
  add a,a
  add a,a
  add a,a
  add a,a
  or b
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
  jr z,.word
  xor a          ; Less than nothing.
  sub e
  ld e,a
  ld a,0
  sbc a,d
  ld d,a

.word:
  ex de,hl
  jp fdWord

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
  pop de
  jp fdRef

; addOf takes sign A and the number at
; token HL: NZ if A is no sign, else
; TADD the amount and THEX whether it
; was hex.

addOf:
  cp '+'
  jr z,.sign
  cp '-'
  ret nz

.sign:
  push af
  call numTok
  dec a
  ld a,0
  jr nz,.hex
  inc a

.hex:
  ld (THEX),a
  pop af
  cp '-'
  jr nz,.keep
  xor a
  sub e
  ld e,a
  ld a,0
  sbc a,d
  ld d,a

.keep:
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
  ld de,(TKEND)

.lead:
  call tkPeek    ; Blanks at its start
                 ; go.
  cp ' '
  jr z,.skip
  cp 9
  jr nz,.look

.skip:
  inc hl
  jr .lead

.look:
  push hl

.scan:
  call tkPeek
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
  ld hl,ESCS

.find:
  ld a,(hl)
  inc hl
  cp $FF
  jr z,.x
  cp e
  ld a,(hl)
  inc hl
  jr nz,.find
  ld e,a

.esc:
  ld a,'\\'
  call fdByte
  ld a,e

.plain:
  call fdByte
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

.close:
  ld a,$27
  jp fdByte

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

; The escapes a character's value is
; given back with.

ESCS:
  DB 0,'0',10,'n',13,'r',9,'t',$FF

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
  call here
  ld hl,(STA)
  ex de,hl
  or a
  sbc hl,de
  ld a,(FLDOFF)
  ld e,a
  ld d,0
  sbc hl,de
  push hl
  ld a,3*16+FM_STR
  ld b,a
  ld a,(FLDOFF)
  call fdByte
  ld a,b
  call fdByte
  pop hl
  ld a,h
  or a
  jr nz,.big
  ld a,l
  cp 255
  jr c,.small

.big:
  ld a,255
  call fdByte
  call fdWord
  jr .out

.small:
  call fdByte

.out:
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
  ld b,a
  ld c,e
  call digsIn
  pop af         ; A: the kind.
  ret

.char:
  xor a
  ld (NDIG),a
  inc bc
  ld a,(bc)
  cp '\\'
  jr nz,.one
  inc bc
  ld a,(bc)
  cp 'x'
  jr z,.x
  ld hl,ESCS

.esc:
  ld e,(hl)      ; Its value,
  inc hl
  ld d,(hl)      ; its letter.
  inc hl
  inc e
  jr z,.one      ; No more: itself.
  dec e
  cp d
  jr nz,.esc
  ld a,e

.one:
  ld e,a
  ld d,0
  ld a,3
  ret

.x:
  inc bc
  ld h,b
  ld l,c
  ld bc,$0210
  call digsIn
  ld a,3
  ret

; digits gives DE the value of the B
; digits at HL in base C.

digsIn:
  ld de,0
  inc b
  jr .next

.dig:
  ld a,(hl)
  inc hl
  or $20
  sub '0'
  cp 10
  jr c,.got
  sub 'a'-'0'-10

.got:
  push hl
  push bc
  ld hl,0
  ld b,c

.mul:
  add hl,de
  djnz .mul
  ld e,a
  ld d,0
  add hl,de
  ex de,hl
  pop bc
  pop hl

.next:
  djnz .dig
  ret

; tkPeek gives A the byte at HL, or 0 at
; TKEND. Keeps all registers but A.

tkPeek:
  push hl
  push de
  ld de,(TKEND)
  or a
  sbc hl,de
  pop de
  pop hl
  ld a,0
  ret nc
  ld a,(hl)
  ret

; tok reads the token at HL, blanks
; before it passed: A its kind, TNAME,
; TFN or TNUM for a name, LOW or HIGH
; before a bracket, or a number, or else
; the character; BC its start, HL past
; it. Z at the end. Keeps DE.

tok:
  call tkPeek
  or a
  ret z
  cp ' '
  jr z,.blank
  cp 9
  jr nz,.go

.blank:
  inc hl
  jr tok

.go:
  ld b,h
  ld c,l
  inc hl
  cp '.'
  jr nz,.word
  call tkPeek
  call nmSt
  jr c,.name
  ld a,'.'
  jp .one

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
  call tkPeek
  call hexQ
  jr c,.run
  ld a,'$'
  jr .one

.pct:
  cp '%'
  jr nz,.apos
  call tkPeek
  cp '0'
  jr z,.run
  cp '1'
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
  ld a,TNUM
  jr .one

.run:
  call tkPeek
  call nmChr
  jr nc,.num
  inc hl
  jr .run

.num:
  ld a,TNUM
  jr .one

.name:
  call tkPeek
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
  ld de,TxLow
  cp 3
  jr z,.cmp
  ld de,TxHigh
  cp 4
  jr nz,.no

.cmp:
  ld h,b
  ld l,c
  ld b,a

.char:
  ld a,(hl)
  and $DF
  ex de,hl
  cp (hl)
  ex de,hl
  jr nz,.no
  inc hl
  inc de
  djnz .char
  pop hl
  push hl

.blank:
  call tkPeek
  inc hl
  cp ' '
  jr z,.blank
  cp 9
  jr z,.blank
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

TxLow:
  DB "LOW"

TxHigh:
  DB "HIGH"

; nmSt sets carry if A starts a name: a
; letter or _. nmChr if A goes in one: a
; digit too. hexQ if A is a hex digit.
; All keep A.

nmChr:
  cp '0'
  ccf
  ret nc
  cp '9'+1
  ret c

nmSt:
  cp '_'
  scf
  ret z
  push bc
  ld b,a
  or $20
  sub 'a'
  cp 26
  ld a,b
  pop bc
  ret

hexQ:
  cp '0'
  ccf
  ret nc
  cp '9'+1
  ret c
  push bc
  ld b,a
  or $20
  sub 'a'
  cp 6
  ld a,b
  pop bc
  ret

; tsD0 writes a directive's first
; operand, its text from SPS to HL; tsD1
; its second. Both keep all registers.

tsD1:
  push af
  ld a,1
  jr tsD

tsD0:
  push af
  xor a

tsD:
  ld (SPE),hl
  call tsF0
  pop af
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
  ld hl,(DBRECS)    ; The privates.
  ld (SECF+2),hl
  ld a,'P'
  call splCopy
  call dbgPad
  ld hl,(DBRECS)    ; The index.
  ld (SECF+4),hl
  ld a,'I'
  call splCopy
  call dbgPad
  ld de,SPLFCB   ; The spool goes.
  ld c,FBDEL
  call BDOS

; The names, by number.

  ld hl,(DBRECS)
  ld (SECF+6),hl
  ld a,RNUM
  call gSort
  push hl        ; The list, again for
                 ; the values.

.name:
  ld a,h
  or l
  jr z,.vals
  call defQ      ; Only the defined: a
  jr z,.nund     ; driver's lookups may
                 ; leave one that isn't.
  call nmEnt
  push hl
  ld hl,NMBUF
  ld b,16

.nbyte:
  ld a,(hl)
  call dbgPut
  inc hl
  djnz .nbyte
  pop hl

.nnext:
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  jr .name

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

  ld de,(DBRECS)
  ld (SECF+8),de
  pop hl
  ld a,RVAL
  call reSort

.val:
  ld a,h
  or l
  jr z,.head
  push hl
  call defQ
  jr z,.vnext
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
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  jr .val

.head:
  call dbgPad
  ld hl,TxtTDbg
  ld b,5

.sig:
  ld a,(hl)
  call dbgPut
  inc hl
  djnz .sig
  ld a,(TBGC)    ; Comments?
  and 1
  call dbgPut
  ld hl,(IMGBASE)
  ld de,(DELTA)
  or a
  sbc hl,de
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
  ld de,(SECF)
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
  add hl,hl
  ld c,0
  rl c
  add hl,hl
  rl c
  ld de,(SECF+8)
  call .ent
  call dbgPad
  ld de,DBGFCB
  ld c,FBCLOSE
  call BDOS
  inc a
  jp z,erDisk
  ret

; An entry of kind A, its first record
; DE, HL counts of 16 bytes.

.ent16:
  ld c,0
  ld b,4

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

; defQ: NZ when the name at HL is
; defined. Keeps HL.

defQ:
  push hl
  ld de,RFLAG
  add hl,de
  bit 7,(hl)
  pop hl
  ret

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

.rec:
  ld a,d
  or e
  jr z,.next
  ex de,hl
  ld e,(hl)      ; The next, before
                 ; binAdd takes the
                 ; link.
  inc hl
  ld d,(hl)
  dec hl
  push de
  call binAdd
  pop de
  jr .rec

.next:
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

.rec:
  ld a,h
  or l
  jr z,binAll
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  push de
  call binAdd
  pop hl
  jr .rec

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
  ld hl,SBINS
  ld b,SBINCNT*2

.zero:
  ld (hl),0
  inc hl
  djnz .zero
  ret

; splEnd writes what the spool holds and
; closes it.

splEnd:
  ld hl,(SPLP)
  ld a,l
  cp LOW(SPLBUF)
  jr z,.close
  ld de,SPLBUF
  ld c,FBDMA
  call wBdos
  ld de,SPLFCB
  ld c,FBWRITE
  call wBdos
  or a
  jp nz,erDisk

.close:
  ld de,SPLFCB
  ld c,FBCLOSE
  call BDOS
  inc a
  jp z,erDisk
  ret

; splCopy copies the spool's units
; tagged A to the file: reads it all
; from the start, PBASE and NCHK units.

splCopy:
  ld (SPTAG),a
  call splClr
  ld de,SPLFCB
  ld c,FBOPEN
  call BDOS
  inc a
  jp z,erDisk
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
  ld de,SPLBUF
  ld c,FBDMA
  call wBdos
  ld de,SPLFCB
  ld c,FBREAD
  call wBdos
  pop bc
  pop de
  ld hl,SPLBUF

.have:
  ld a,(hl)
  inc hl
  ld (SPLP),hl
  pop hl
  ret

; spanS notes HL, where an operand's
; value starts, in the operand at IX;
; spanE where it ends. Both keep all
; registers.

spanS:
  ld (ix+OSPS),l
  ld (ix+OSPS+1),h
  ret

spanE:
  ld (ix+OSPE),l
  ld (ix+OSPE+1),h
  ret
