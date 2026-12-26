; tDecode: decode the Z80 instruction at
; HL into the record at DecRec, and with
; decode print it as well.
;
; Design. Each opcode group (unprefixed,
; CB, ED, DD CB) has a table of entries
; scanned in order, in runs that share a
; mask:
; mask, count, then count entries of
; value, mnemonic, operand codes... An
; entry matches when opcode AND mask =
; value, so the masks pick out the
; opcode's x, y, z, p and q fields. Bit
; 7 (LST) marks the last byte of an
; entry; a mnemonic of 0 marks a byte
; sequence that is no form. DD and FD
; use the unprefixed entries. Some entry
; of a table matches every opcode. A
; scan passes each entry before the one
; it finds, so the unprefixed entries
; have the commonest opcodes first, and
; a scan for x = 0 or x = 3 starts past
; those for x = 1 and x = 2.
;
; A mnemonic code is a mnemonic's
; number, or with BYY the number of the
; one y names in a run of MnTab.
;
; Operand codes: 1-26 are fixed operand
; numbers; 27-36 are the special codes
; below; 37 up (YBASE) index a list in
; Area by the opcode's y field, where a
; value of 37 or more gives no operand;
; O_NS (no H, L or HL substitution) and
; the flow codes O_F+1 to O_F+13 lie
; above the lists.
;
; With a DD or FD prefix, H, L, HL and
; (HL) become the index forms; a
; prefixed byte sequence that
; substitutes nothing is no form, which
; is known only after its last operand.
; So the one walk of an entry both
; measures and prints: tDecode walks it
; with QUIET set, which prints nothing
; and looks no label up, and stCode
; walks it again without, once tDecode
; has found a form. Only bytes after DD,
; ED or FD can be no form, so stCode
; asks tDecode about those alone.
;
; Registers while decoding: HL the
; instruction bytes; DE the entry; C
; the opcode; B flags, bits 0-1 the
; prefix (0 none, 1 DD, 2 FD), bit 3 an
; operand printed, bit 4 QUIET, bit 5
; DD CB, bit 6 no substitution, bit 7
; something substituted. The start
; address is kept on the stack for the
; length.

; B's bit 4: print nothing

QUIET     EQU   $10

; last byte of an entry

LST       EQU   $80

; mnemonic numbers

M_LD      EQU   1
M_JP      EQU   2
M_CALL    EQU   3
M_JR      EQU   4
M_RET     EQU   5
M_PUSH    EQU   6
M_POP     EQU   7
M_INC     EQU   8
M_DEC     EQU   9
M_ADD     EQU   10
M_ADC     EQU   11
M_SBC     EQU   13
M_DJNZ    EQU   18
M_EX      EQU   19
M_IN      EQU   20
M_OUT     EQU   21
M_RST     EQU   22
M_NOP     EQU   23
M_HALT    EQU   24
M_EXX     EQU   25
M_DI      EQU   26
M_EI      EQU   27
M_NEG     EQU   28
M_IM      EQU   29
M_BIT     EQU   30
M_RES     EQU   31
M_SET     EQU   32

; A mnemonic code with BYY names the
; mnemonic y past the rest of the code.

BYY       EQU   $40

; ADD ADC SUB SBC AND XOR OR CP

L_ALU     EQU   BYY+10

; RLC RRC RL RR SLA SRA SLL SRL

L_ROT     EQU   BYY+33

; RLCA RRCA RLA RRA DAA CPL SCF CCF

L_MISC    EQU   BYY+41

; RETN RETI

L_RETX    EQU   BYY+49

; RRD RLD, y 4-5

L_RXD     EQU   BYY+51-4

; LDI LDD LDIR LDDR, y 4-7

L_LDB     EQU   BYY+53-4

; CPI CPD CPIR CPDR

L_CPB     EQU   BYY+57-4

; INI IND INIR INDR

L_INB     EQU   BYY+61-4

; OUTI OUTD OTIR OTDR

L_OUTB    EQU   BYY+65-4

; fixed operand numbers

O_A       EQU   1
O_AF      EQU   21
O_AF_     EQU   22
O_DE      EQU   18
O_HL      EQU   12
O_SP      EQU   20
O_IHL     EQU   15
O_ISP     EQU   23
O_IC      EQU   24

; special operand codes (above the fixed
; numbers a table names directly)

; imm8, kind 0

O_N       EQU   27

; (n), kind 1

O_PRT     EQU   28

; imm16, kind 2

O_NN      EQU   29

; (nn) read, kind 3

O_ADR     EQU   30

; relative target, kind 4

O_REL     EQU   31

; (nn) stored to, kind 5

O_ADRD    EQU   32

; restart address

O_RST     EQU   33

; bit number y

O_BIT     EQU   34

; interrupt mode y - 1

O_IM      EQU   35

; register by z; DD CB adds (IX+d)

O_RZ      EQU   36

; code of the list at Area+0, with y = 0

YBASE     EQU   37

; The kinds DecKind holds: a code's
; distance from O_N.

K_NN      EQU   O_NN-O_N
K_ADR     EQU   O_ADR-O_N
K_ADRD    EQU   O_ADRD-O_N

; The lists by y, in oper.asm.

O_CC4     EQU   YBASE+LCc-Area-4
O_CC      EQU   YBASE+LCc-Area
O_RY      EQU   YBASE+Lr-Area
O_RP      EQU   YBASE+LRp-Area
O_RP2     EQU   YBASE+LRp2-Area

; the 0 of OUT (C),0, y = 6

O_ZERO    EQU   YBASE+LRp2+1-Area-6
O_IR      EQU   YBASE+LIr-Area
O_IR2     EQU   YBASE+LIr-Area-2
O_X       EQU   YBASE+Lx-Area
O_ALUA    EQU   YBASE+LAluA-Area

; no substitution of H, L or HL, as
; flow 0

O_NS      EQU   O_ALUA+1

; flow codes O_F+1 to O_F+13

O_F       EQU   O_NS

; unprefixed, DD and FD opcodes, the
; commonest first where the order is
; free, since a scan passes every entry
; before the one it finds; x = 1 and
; x = 2 first

MainT:    DB    $FF,1
  DB $76,M_HALT,O_F+13|LST
  DB $C7,1

; (IX+d) first stops the H, L change

  DB $46,M_LD,O_NS,O_RY,O_IHL|LST

; by x, after HALT and LD r,(HL)

  DB $C0,2
  DB $40,M_LD,O_RY,O_RZ|LST
  DB $80,L_ALU,O_ALUA,O_RZ|LST

; x = 0 and x = 3 start here: the
; commonest single opcodes, with NOP
; for memory that holds nothing

MainX:    DB    $FF,5
  DB $00,M_NOP|LST
  DB $CD,M_CALL,O_F+6,O_NN|LST
  DB $C9,M_RET,O_F+9|LST
  DB $18,M_JR,O_F+3,O_REL|LST
  DB $C3,M_JP,O_F+1,O_NN|LST

; JR cc: x = 0, z = 0, y from 4

  DB $E7,1
  DB $20,M_JR,O_F+4,O_CC4,O_REL|LST

; x = 0, z = 2, by q and bit 5

  DB $EF,4
  DB $22,M_LD,O_ADRD,O_X|LST
  DB $2A,M_LD,O_X,O_ADR|LST
  DB $02,M_LD,O_X,O_A|LST
  DB $0A,M_LD,O_A,O_X|LST

; by q

  DB $CF,6
  DB $01,M_LD,O_RP,O_NN|LST
  DB $C1,M_POP,O_RP2|LST
  DB $C5,M_PUSH,O_RP2|LST
  DB $03,M_INC,O_RP|LST
  DB $09,M_ADD,O_HL,O_RP|LST
  DB $0B,M_DEC,O_RP|LST

; by x and z

  DB $C7,10
  DB $C6,L_ALU,O_ALUA,O_N|LST
  DB $06,M_LD,O_NS,O_RY,O_N|LST
  DB $C0,M_RET,O_F+10,O_CC|LST
  DB $04,M_INC,O_RY|LST
  DB $05,M_DEC,O_RY|LST
  DB $C2,M_JP,O_F+2,O_CC,O_NN|LST
  DB $C4,M_CALL,O_F+7,O_CC,O_NN|LST
  DB $07,L_MISC|LST
  DB $C7,M_RST,O_F+8,O_RST|LST

; a second prefix, after PUSH and CALL:
; no form

  DB $C5,LST

; the other single opcodes

  DB $FF,11
  DB $EB,M_EX,O_NS,O_DE,O_HL|LST
  DB $10,M_DJNZ,O_F+5,O_REL|LST
  DB $E9,M_JP,O_F+12,O_IHL|LST
  DB $08,M_EX,O_AF,O_AF_|LST
  DB $D9,M_EXX|LST
  DB $F9,M_LD,O_SP,O_HL|LST
  DB $E3,M_EX,O_ISP,O_HL|LST
  DB $D3,M_OUT,O_PRT,O_A|LST
  DB $DB,M_IN,O_A,O_PRT|LST
  DB $F3,M_DI|LST
  DB $FB,M_EI|LST

; ED opcodes

Edt:      DB    $FF,4
  DB $70,M_IN,O_IC|LST
  DB $71,M_OUT,O_IC,O_ZERO|LST
  DB $44,M_NEG|LST

; IM 0 (y = 0)

  DB $46,M_IM,O_BIT|LST
  DB $F7,6

; no ED form of LD with HL

  DB $63,LST
  DB $45,L_RETX,O_F+11|LST

; IM 1 and IM 2 (y - 1)

  DB $56,M_IM,O_IM|LST
  DB $47,M_LD,O_IR,O_A|LST
  DB $57,M_LD,O_A,O_IR2|LST
  DB $67,L_RXD|LST
  DB $C7,2
  DB $40,M_IN,O_RY,O_IC|LST
  DB $41,M_OUT,O_IC,O_RY|LST
  DB $CF,4
  DB $42,M_SBC,O_HL,O_RP|LST
  DB $4A,M_ADC,O_HL,O_RP|LST
  DB $43,M_LD,O_ADRD,O_RP|LST
  DB $4B,M_LD,O_RP,O_ADR|LST
  DB $E7,4
  DB $A0,L_LDB|LST
  DB $A1,L_CPB|LST
  DB $A2,L_INB|LST
  DB $A3,L_OUTB|LST

; the rest: no form

  DB 0,1
  DB 0,LST

; DD CB and FD CB opcodes start here:
; BIT has no register copy; the rest are
; the CB entries, with (IX+d) put in
; by oRz

DdcbT:    DB    $C7,1
  DB $46,M_BIT,O_BIT,O_RZ|LST

; BIT with a copy: no form

  DB $C0,1
  DB $40,LST

; CB opcodes

CbT:      DB    $C0,4
  DB $00,L_ROT,O_RZ|LST
  DB $40,M_BIT,O_BIT,O_RZ|LST
  DB $80,M_RES,O_BIT,O_RZ|LST
  DB $C0,M_SET,O_BIT,O_RZ|LST

; Decode the instruction at HL into
; DecRec and print nothing. Carry when
; the bytes are no instruction; else A
; is its length.
; In HL. Out A, carry.

tDecode:
  ld a,QUIET     ; Print nothing.

; Decode the instruction at HL into
; DecRec, and print it through putc
; unless A is QUIET: A is 0 only for
; bytes tDecode found to be a form.
; In A, HL. Out A, carry.

decode:
  push hl        ; The start, for the
                 ; length.
  push af        ; The flags.
  ld de,DecRec   ; The record
  ld b,6         ; is zeros
  call zFill     ; until set.
  pop bc         ; B the flags.
  ld a,(hl)      ; The first byte.
  inc hl         ; Past it.
  cp $DD         ; A DD prefix?
  jr z,.dd       ; Prefix 1.
  cp $FD         ; An FD prefix?
  jr nz,.none    ; Neither.
  inc b          ; FD: prefix 2.

.dd:
  inc b          ; DD: prefix 1.
  ld a,(hl)      ; The byte after it.
  inc hl         ; Past it.
  cp $CB         ; DD CB or FD CB?
  jr nz,.main    ; No: the main group.
  ld de,DdcbT    ; DD CB d op.
  set 5,b        ; oRz puts in (IX+d).
  inc hl         ; Past d:
  ld c,(hl)      ; C the opcode.
  dec hl         ; HL at d again.
  ex (sp),hl     ; The start,
  dec hl         ; one back, counts
  ex (sp),hl     ; the opcode byte.
  jr .scan       ; Find it.

.none:
  ld de,CbT      ; The CB group?
  cp $CB         ; Test.
  jr z,.next     ; Yes.
  ld de,Edt      ; The ED group?
  cp $ED         ; Test.
  jr z,.next     ; Yes.

.main:
  ld de,MainT    ; The main group:
  dec hl         ; its byte again.
  ld a,(hl)      ; Is its x
  add a,$40      ; 1 or 2?
  jp m,.next     ; Yes: from the top.
  ld de,MainX    ; Else past those.

.next:
  ld c,(hl)      ; C the opcode.
  inc hl         ; Past it.

; Find the entry for opcode C in the
; entries at DE.

.scan:
  ex de,hl       ; HL the entries.
  push de        ; Keep the bytes.

.run:
  ld d,(hl)      ; A run's mask
  inc hl         ; and
  ld e,(hl)      ; its count.
  inc hl         ; Past them.

.entry:
  ld a,c         ; The opcode,
  and d          ; masked:
  cp (hl)        ; the value?
  inc hl         ; Past it.
  jr z,.hit      ; A match.

.skip:
  ld a,(hl)      ; Pass the rest of
  inc hl         ; the entry
  rla            ; to its last byte.
  jr nc,.skip    ; Not yet.
  dec e          ; More in the run?
  jr nz,.entry   ; The next entry.
  jr .run        ; The next run.

; Walk the entry: the mnemonic, then
; the operand codes.

.hit:
  pop de         ; The bytes,
  ex de,hl       ; and DE the entry.
  ld a,(de)      ; The mnemonic.
  push de        ; Keep the entry.
  and $7F        ; Without bit 7.
  jr nz,.mn      ; A mnemonic.
  inc b          ; None, no form: B now
                 ; fails below.

.mn:
  cp BYY         ; By y?
  jr c,.is       ; No.
  sub BYY        ; The run's start,
  ld e,a         ; kept.
  call yOf       ; Plus y.
  add a,e        ; The mnemonic.

.is:
  ld de,MnTab    ; Its name,
  call name      ; printed.
  jr .nx         ; Its operands.

.op:
  inc de         ; The next byte:
  ld a,(de)      ; an operand code.
  push de        ; Keep the entry.
  and $7F        ; Without bit 7.
  call opnd      ; The operand.

.nx:
  pop de         ; The entry:
  ld a,(de)      ; the byte done.
  rla            ; The last?
  jr nc,.op      ; More operands.
  pop de         ; The start.
  ld a,b         ; Was the prefix used?
  add a,a        ; Carry: substituted.
  jr c,.ok       ; Yes.
  and 6          ; Any prefix?
  scf            ; One that changes
  ret nz         ; nothing: no form.

.ok:
  ld a,l         ; The length,
  sub e          ; from the start.
  ld (DecLen),a  ; Kept.
  or a           ; No carry.
  ret            ; Return.

; A byte or a word of the instruction:
; A is its code less O_RST. Bit 0 of
; its kind puts it in parentheses;
; kinds 2 up are words.

oVal:
  add a,O_RST-O_N
  ld (DecKind),a    ; The kind.
  srl a          ; Carry: parentheses.
                 ; Zero: a byte.
  push af        ; Keep both.
  ld a,'('       ; Opened,
  call c,ech     ; if so.
  pop af         ; Both.
  ld (FieldAt),hl
  ld e,(hl)      ; The low byte.
  inc hl         ; Past it.
  jr z,.byte     ; A byte.
  jr c,.word     ; (nn).
  dec a          ; nn?
  jr z,.word     ; Yes.

; A relative target: the signed byte,
; from the next instruction.

  ld a,e         ; Its sign
  rla            ; in carry,
  sbc a,a        ; extended
  ld d,a         ; into D.
  ex de,hl       ; HL the offset.
  add hl,de      ; Plus the address.
  ex de,hl       ; DE the target.
  jr .wide       ; A word.

.word:
  ld d,(hl)      ; The high byte.
  inc hl         ; Past it.

.wide:
  ld (DecVal),de    ; The record's
                    ; value.
  call wide      ; Printed.
  jr .end        ; Close.

.byte:
  ld a,e         ; As xx,
  bit 4,b        ; unless
  call z,byteName

.end:
  ld a,(DecKind)
  rra            ; Parentheses?
  ret nc         ; No.
  jp close       ; Closed.

; Print A, negative when carry is set,
; as a sign and its size in decimal,
; unless QUIET.
; In A, B, carry. Keeps BC, HL.

sgn:
  ld e,'+'       ; Plus,
  jr nc,.size    ; or
  neg            ; minus, with
  ld e,'-'       ; the size negated.

.size:
  push af        ; Keep the size.
  ld a,e         ; The sign,
  call ech       ; printed.
  pop af         ; The size.
  jr decq        ; In decimal.

; A flow class, O_F+1 up, or O_NS.

oFlow:
  set 6,b        ; No substitution after
                 ; either.
  sub O_F        ; The class.
  ld (DecFlow),a    ; Kept.
  ret            ; Return.

; Take operand code A: print the
; operand, pass its bytes at HL and keep
; what the record holds of it.
; In A, B, C, HL. Out B, HL.

opnd:
  cp O_F         ; A flow class, or
  jr nc,oFlow    ; no substitution.
  cp YBASE       ; A list
  jr nc,oYl      ; by y.
  cp O_N         ; A fixed
  jr c,fixS      ; operand.
  cp O_RZ        ; A register
  jr z,oRz       ; by z.
  call sep       ; A value follows.
  sub O_RST      ; A byte or a word
  jr c,oVal      ; of the instruction.
  jr z,.rst      ; A restart.

; A bit number, y, or a mode, y - 1.

  ld e,a         ; 1 bit, 2 mode.
  call yOf       ; y.
  sub e          ; y for a bit,
  inc a          ; y - 1 for a mode.
  jr decq        ; In decimal.

; A restart's address, y * 8.

.rst:
  ld a,c         ; The opcode's
  and $38        ; bits 3-5.
  ld (DecVal),a  ; The target.

; Print A in decimal, unless QUIET.
; In A, B. Keeps BC, HL.

decq:
  bit 4,b        ; QUIET?
  ret nz         ; Yes.
  push hl        ; Keep the bytes
  push bc        ; and the flags.
  call dec8      ; Printed.
  pop bc         ; The flags.
  pop hl         ; The bytes.
  ret            ; Return.

; A register by z. DD CB with z not 6
; has (IX+d) first, then the copy.

oRz:
  ld a,c         ; The opcode's
  and 7          ; z.
  bit 5,b        ; DD CB?
  jr z,oLk       ; No.
  cp 6           ; (HL), which gives
  jr z,oLk       ; (IX+d) alone?
  push af        ; Keep z.
  ld a,O_IHL     ; (IX+d) first,
  call fixS      ; printed.
  pop af         ; z.

oLk:
  add a,Lr-LCc   ; z in the registers.
  call look      ; Its operand.
  jr oY2         ; Printed.

oYl:
  call yLook     ; The list's value.

oY2:
  cp 37          ; No operand?
  ret nc         ; None.

; Fixed operand A, with the index
; substitution.

fixS:
  ld e,a         ; Keep it.
  ld a,b         ; The prefix,
  and 3          ; 0 to 2,
  ld d,a         ; in D.
  ld a,e         ; The operand.
  jr z,fixN      ; No prefix.
  cp O_IHL       ; (HL)?
  jr z,disp      ; Indexed.
  bit 6,b        ; Substitution off?
  jr nz,fixN     ; As it is.
  cp O_HL        ; HL?
  jr z,.hl       ; IX or IY.

; Only H and L need byte substitution.

  sub 6          ; H is 6
  cp 2           ; and L 7.
  ld a,e         ; The operand.
  jr nc,fixN     ; Neither.
  add a,d        ; H L to IXH IXL or IYH
                 ; IYL, two on each.

.hl:
  add a,d        ; HL to IX or IY.
  set 7,b        ; Substituted.

; Print fixed operand A.

fixN:
  call sep       ; Space or comma.

; Print fixed operand A alone.

fixA:
  ld de,FxTab    ; Its name.

; Print name A of the table at DE,
; unless QUIET.
; In A, B, DE. Keeps BC, HL.

name:
  bit 4,b        ; QUIET?
  ret nz         ; Yes.
  push hl        ; Keep the bytes
  push bc        ; and the flags.
  ex de,hl       ; The names.
  call tabStr    ; Printed.
  pop bc         ; The flags.
  pop hl         ; The bytes.
  ret            ; Return.

; (HL) to (IX+d) or (IY+d): substituted,
; and no H, L or HL after it.

disp:
  ld a,b         ; The flags,
  or $C0         ; both set.
  ld b,a         ; Kept.

; JP (IX) and JP (IY) have no
; displacement.

  ld a,(DecFlow)
  cp 12          ; JP (rr)?
  jr nz,.d       ; No.
  ld a,d         ; Its register:
  ld (DecCond),a    ; 1 IX, 2 IY.
  add a,O_IHL    ; (IX) or (IY).
  jr fixN        ; Printed.

; (IX+d) or (IY-d).

.d:
  call sep       ; Space or comma.
  ld a,'('       ; Opened.
  call ech       ; Printed.
  ld a,d         ; IX or IY,
  add a,O_HL     ; from HL,
  call fixA      ; printed.
  ld a,(hl)      ; The displacement.
  call dispName

; Print a closing parenthesis, unless
; QUIET.
; In B. Keeps BC, DE, HL.

close:
  ld a,')'       ; Closed.

; Print the character in A, unless
; QUIET.
; In A, B. Keeps BC, DE, HL.

ech:
  bit 4,b        ; QUIET?
  ret nz         ; Yes.
  jp putc        ; Printed.

; Print what separates an operand from
; the text before it: a space after the
; mnemonic, a comma after an operand.
; In B. Out B. Keeps AF, C, DE, HL.

sep:
  push af        ; Keep A.
  bit 3,b        ; An operand before?
  set 3,b        ; One now.
  ld a,' '       ; A space,
  jr z,.out      ; the first.
  ld a,','       ; A comma.

.out:
  call ech       ; Printed.
  pop af         ; A.
  ret            ; Return.

; A = list code: A = Area[code - YBASE +
; y], which is LCc[code - YBASE
; - 4 + y]; an index into LCc itself is
; the condition

yLook:
  sub YBASE+4    ; Index within LCc,
                 ; before y.
  ld e,a         ; Kept.
  call yOf       ; y.
  add a,e        ; The index.
  cp 8           ; In LCc?
  jr nc,look     ; No.
  ld (DecCond),a    ; The condition.

look:
  ld de,LCc      ; A = LCc[A].
  add a,e        ; DE = LCc+A.
  ld e,a         ; Low.

; Carry advances the lookup page.

  jr nc,.nc      ; None.
  inc d          ; Carry.

.nc:
  ld a,(de)      ; The value.
  ret            ; Return.

; The opcode's y field, bits 3 to 5.
; In C. Out A. Keeps BC, DE, HL.

yOf:
  ld a,c         ; The opcode's
  rrca           ; bits 3-5,
  rrca           ; moved
  rrca           ; down:
  and 7          ; y.
  ret            ; Return.
