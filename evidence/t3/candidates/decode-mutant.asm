; TDECODE: decode the Z80 instruction at HL into the 17-byte record at IX.
;
; Design. Each opcode group (unprefixed, CB, ED, DD CB) has a table of
; entries scanned in order:
;       mask, value, mnemonic, operand codes...
; An entry matches when opcode AND mask = value; a mask of 0 always
; matches and has no value byte. Bit 7 (LST) marks the last byte of an
; entry; a mnemonic of 0 marks a byte sequence that is no form. The
; unprefixed entries are split by z and x through the index MAINX, so a
; scan meets at most a handful of them; DD and FD use the same entries.
;
; Operand codes: 1-26 are fixed operand numbers; 27-35 are the special
; codes below; 36 up (YBASE) index a list in AREA by the opcode's y
; field, where a value of 37 or more gives no operand; O_NS (no H, L or
; HL substitution) and the flow codes O_F+1 to O_F+13 lie above the
; lists. Mnemonic codes above 68 index the same lists.
;
; With a DD or FD prefix, H, L, HL and (HL) become the index forms; a
; prefixed byte sequence that substitutes nothing is no form.
;
; Registers while decoding: HL the instruction bytes; IY 12 bytes past the
; next operand slot, moving on 4 bytes per operand; C the opcode; B flags,
; bits 0-1 the prefix (0 none, 1 DD, 2 FD), bit 5 DD CB, bit 6 no
; substitution, bit 7 something substituted. The start address is kept
; on the stack for the length.

LST     EQU     $80             ; last byte of an entry

; mnemonic numbers
M_ADC   EQU     1
M_ADD   EQU     2
M_BIT   EQU     4
M_CALL  EQU     5
M_DEC   EQU     14
M_DI    EQU     15
M_DJNZ  EQU     16
M_EI    EQU     17
M_EX    EQU     18
M_EXX   EQU     19
M_HALT  EQU     20
M_IM    EQU     21
M_IN    EQU     22
M_INC   EQU     23
M_JP    EQU     28
M_JR    EQU     29
M_LD    EQU     30
M_NEG   EQU     35
M_NOP   EQU     36
M_OUT   EQU     40
M_POP   EQU     43
M_PUSH  EQU     44
M_RES   EQU     45
M_RET   EQU     46
M_RETI  EQU     47
M_RETN  EQU     48
M_RLD   EQU     53
M_RRD   EQU     58
M_RST   EQU     59
M_SBC   EQU     60
M_SET   EQU     62

; fixed operand numbers
O_A     EQU     1
O_SP    EQU     15
O_AF    EQU     10
O_AF_   EQU     11
O_DE    EQU     13
O_HL    EQU     14
O_IHL   EQU     24
O_ISP   EQU     25
O_IC    EQU     26

; special operand codes (above the fixed numbers a table names directly)
O_N     EQU     27              ; imm8, kind 2
O_NN    EQU     28              ; imm16, kind 3
O_ADR   EQU     29              ; (nn), kind 4
O_PRT   EQU     30              ; (n), kind 5
O_REL   EQU     31              ; relative target, kind 7
O_RST   EQU     32              ; restart address, kind 8
O_BIT   EQU     33              ; bit number y, kind 9
O_IM    EQU     34              ; interrupt mode y - 1, kind 9
O_RZ    EQU     35              ; register by z; DD CB adds (IX+d)

YBASE   EQU     36              ; code of the list at AREA+0, with y = 0


; Lists indexed by y. Operand lists give fixed operand numbers, mnemonic
; lists give mnemonic numbers. The four bytes at the origin are the unused
; head of the condition list as JR reads it (from y = 4), so the bytes
; decoded there may land on them. An operand list value of 37 or more
; gives no operand, so LALUA (the tail of LX) runs on into LROT. Two codes
; may name one list from different y.
AREA:   DS      4
LCC:    DB      29,30,31,3,32,33,35,34  ; NZ Z NC C PO PE P M
LR:     DB      2,3,4,5,6,7,24,1        ; B C D E H L (HL) A
LRP:    DB      12,12,13,13,14,14,15,15 ; BC DE HL SP, by y
LRP2:   DB      12,36,13,0,14,0,10      ; BC DE HL AF, by even y; 0 for OUT
LIR:    DB      8,9                     ; I R, by y 0-1 and 2-3
LX:     DB      22,22,23,23,14,14       ; (BC) (DE) HL, by y; A A from LALUA
LALUA:  DB      1,1,37,1                ; A for ADD ADC SBC; 37 up is none
LROT:   DB      51,56,49,54,63,65,64,66 ; RLC RRC RL RR SLA SRA SLL SRL
LMISC:  DB      52,57,50,55,13,12,61,6  ; RLCA RRCA RLA RRA DAA CPL SCF CCF
LALU:   DB      2,1,67,60,3,68,37,7     ; ADD ADC SUB SBC AND XOR OR CP
LRETX:  DB      48,47                   ; RETN RETI
LRXD:   DB      58,53                   ; RRD RLD, y 4-5
LLDB:   DB      33,31,34,32             ; LDI LDD LDIR LDDR, y 4-7
LCPB:   DB      10,8,11,9               ; CPI CPD CPIR CPDR
LINB:   DB      26,24,27,25             ; INI IND INIR INDR
LOUTB:  DB      42,41,39,38             ; OUTI OUTD OTIR OTDR

O_CC4   EQU     YBASE+LCC-AREA-4
O_CC    EQU     YBASE+LCC-AREA
O_RY    EQU     YBASE+LR-AREA
O_RP    EQU     YBASE+LRP-AREA
O_RP2   EQU     YBASE+LRP2-AREA
O_ZERO  EQU     YBASE+LRP2+1-AREA-6     ; the 0 of OUT (C),0, y = 6
O_IR    EQU     YBASE+LIR-AREA
O_IR2   EQU     YBASE+LIR-AREA-2
O_X     EQU     YBASE+LX-AREA
O_ALUA  EQU     YBASE+LALUA-AREA
L_ALU   EQU     YBASE+LALU-AREA
L_ROT   EQU     YBASE+LROT-AREA
L_MISC  EQU     YBASE+LMISC-AREA
L_RETX  EQU     YBASE+LRETX-AREA
L_RXD   EQU     YBASE+LRXD-AREA-4
L_LDB   EQU     YBASE+LLDB-AREA-4
L_CPB   EQU     YBASE+LCPB-AREA-4
L_INB   EQU     YBASE+LINB-AREA-4
L_OUTB  EQU     YBASE+LOUTB-AREA-4

O_NS    EQU     O_ALUA+1        ; no substitution of H, L or HL, as flow 0
O_F     EQU     O_NS            ; flow codes O_F+1 to O_F+13

; Byte z*4+x of MAINX holds the distance on from that byte to the
; unprefixed entries for z and x.
MAINX:
        DB      D00,D01,D02,D03
        DB      D04,D05,D06,D07
        DB      D08,D09,D10,D11
        DB      D12,D13,D14,D15
        DB      D16,D17,D18,D19
        DB      D20,D21,D22,D23
        DB      D24,D25,D26,D27
        DB      D28,D29,D30,D31

; unprefixed, DD and FD opcodes
X0Z0:   DB      $FF,$00,M_NOP|LST
        DB      $FF,$08,M_EX,O_AF,O_AF_|LST
        DB      $FF,$10,M_DJNZ,O_F+5,O_REL|LST
        DB      $FF,$18,M_JR,O_F+3,O_REL|LST
        DB      0,M_JR,O_F+4,O_CC4,O_REL|LST
X0Z1:   DB      $08,$00,M_LD,O_RP,O_NN|LST
        DB      0,M_ADD,O_HL,O_RP|LST
X0Z2:   DB      $28,$00,M_LD,O_X,O_A|LST
        DB      $28,$08,M_LD,O_A,O_X|LST
        DB      $28,$20,M_LD,O_ADR,O_X|LST
        DB      0,M_LD,O_X,O_ADR|LST
X0Z3:   DB      $08,$00,M_INC,O_RP|LST
        DB      0,M_DEC,O_RP|LST
X0Z4:   DB      0,M_INC,O_RY|LST
X0Z5:   DB      0,M_DEC,O_RY|LST
X0Z6:   DB      0,M_LD,O_NS,O_RY,O_N|LST
X0Z7:   DB      0,L_MISC|LST
X1Z6:   DB      $FF,$76,M_HALT,O_F+13|LST
        DB      0,M_LD,O_NS,O_RY,O_IHL|LST
X1:     DB      0,M_LD,O_RY,O_RZ|LST    ; (IX+d) first stops the H, L change
X2:     DB      0,L_ALU,O_ALUA,O_RZ|LST
X3Z0:   DB      0,M_RET,O_F+10,O_CC|LST
X3Z1:   DB      $08,$00,M_POP,O_RP2|LST
        DB      $FF,$C9,M_RET,O_F+9|LST
        DB      $FF,$D9,M_EXX|LST
        DB      $FF,$E9,M_JP,O_F+12,O_IHL|LST
        DB      0,M_LD,O_SP,O_HL|LST
X3Z2:   DB      0,M_JP,O_F+2,O_CC,O_NN|LST
X3Z3:   DB      $FF,$C3,M_JP,O_F+1,O_NN|LST
        DB      $FF,$D3,M_OUT,O_PRT,O_A|LST
        DB      $FF,$DB,M_IN,O_A,O_PRT|LST
        DB      $FF,$E3,M_EX,O_ISP,O_HL|LST
        DB      $FF,$EB,M_EX,O_NS,O_DE,O_HL|LST
        DB      $FF,$F3,M_DI|LST
        DB      0,M_EI|LST
X3Z4:   DB      0,M_CALL,O_F+7,O_CC,O_NN|LST
X3Z5:   DB      $08,$00,M_PUSH,O_RP2|LST
        DB      0,M_CALL,O_F+6,O_NN|LST ; a second prefix substitutes nothing
X3Z6:   DB      0,L_ALU,O_ALUA,O_N|LST
X3Z7:   DB      0,M_RST,O_F+8,O_RST|LST

D00     EQU     X0Z0-MAINX-0
D01     EQU     X1-MAINX-1
D02     EQU     X2-MAINX-2
D03     EQU     X3Z0-MAINX-3
D04     EQU     X0Z1-MAINX-4
D05     EQU     X1-MAINX-5
D06     EQU     X2-MAINX-6
D07     EQU     X3Z1-MAINX-7
D08     EQU     X0Z2-MAINX-8
D09     EQU     X1-MAINX-9
D10     EQU     X2-MAINX-10
D11     EQU     X3Z2-MAINX-11
D12     EQU     X0Z3-MAINX-12
D13     EQU     X1-MAINX-13
D14     EQU     X2-MAINX-14
D15     EQU     X3Z3-MAINX-15
D16     EQU     X0Z4-MAINX-16
D17     EQU     X1-MAINX-17
D18     EQU     X2-MAINX-18
D19     EQU     X3Z4-MAINX-19
D20     EQU     X0Z5-MAINX-20
D21     EQU     X1-MAINX-21
D22     EQU     X2-MAINX-22
D23     EQU     X3Z5-MAINX-23
D24     EQU     X0Z6-MAINX-24
D25     EQU     X1Z6-MAINX-25
D26     EQU     X2-MAINX-26
D27     EQU     X3Z6-MAINX-27
D28     EQU     X0Z7-MAINX-28
D29     EQU     X1-MAINX-29
D30     EQU     X2-MAINX-30
D31     EQU     X3Z7-MAINX-31

; ED opcodes
EDT:    DB      $FF,$70,M_IN,O_IC|LST
        DB      $FF,$71,M_OUT,O_IC,O_ZERO|LST
        DB      $C7,$40,M_IN,O_RY,O_IC|LST
        DB      $C7,$41,M_OUT,O_IC,O_RY|LST
        DB      $CF,$42,M_SBC,O_HL,O_RP|LST
        DB      $CF,$4A,M_ADC,O_HL,O_RP|LST
        DB      $F7,$63,LST             ; no ED form of LD with HL
        DB      $CF,$43,M_LD,O_ADR,O_RP|LST
        DB      $CF,$4B,M_LD,O_RP,O_ADR|LST
        DB      $FF,$44,M_NEG|LST
        DB      $F7,$45,L_RETX,O_F+11|LST
        DB      $FF,$46,M_IM,O_BIT|LST  ; IM 0 (y = 0)
        DB      $F7,$56,M_IM,O_IM|LST   ; IM 1 and IM 2 (y - 1)
        DB      $F7,$47,M_LD,O_IR,O_A|LST
        DB      $F7,$57,M_LD,O_A,O_IR2|LST
        DB      $F7,$67,L_RXD|LST
        DB      $E7,$A0,L_LDB|LST
        DB      $E7,$A1,L_CPB|LST
        DB      $E7,$A2,L_INB|LST
        DB      $E7,$A3,L_OUTB|LST
        DB      0,LST                   ; no form

; DD CB and FD CB opcodes start here: BIT has no register copy; the rest
; are the CB entries, with (IX+d) put in by ORZ
DDCBT:  DB      $C7,$46,M_BIT,O_BIT,O_RZ|LST
        DB      $C0,$40,LST             ; BIT with a copy: no form
; CB opcodes
CBT:    DB      $C0,$00,L_ROT,O_RZ|LST
        DB      $C0,$40,M_BIT,O_BIT,O_RZ|LST
        DB      $C0,$80,M_RES,O_BIT,O_RZ|LST
        DB      0,M_SET,O_BIT,O_RZ|LST

TDECODE:
        push    iy              ; IY is preserved
        push    hl              ; keep the start for the length
        xor     a               ; A = 0, carry clear: decoding follows
.clr:   push    ix              ; zero the record (flags kept)
        pop     de              ; DE = record
        ld      b,17
.lp:    ld      (de),a          ; 17 zero bytes
        inc     de
        djnz    .lp
        jp      c,.done         ; carry set: a non-form, A = 0
        push    de
        pop     iy              ; IY = IX+17, 12 past the first slot; B = 0
        ld      a,(hl)          ; first byte
        inc     hl
        ld      de,CBT          ; CB table
        cp      $CB
        jr      z,.next         ; CB group
        ld      de,EDT          ; ED table
        cp      $ED
        jr      z,.next         ; ED group
        cp      $DD
        jr      z,.dd           ; DD prefix
        cp      $FD             ; FD prefix?
        jr      nz,.go          ; unprefixed
        inc     b               ; FD: prefix 2
.dd:    inc     b               ; DD: prefix 1
        ld      a,(hl)          ; byte after the prefix
        inc     hl
        cp      $CB             ; DD CB or FD CB?
        jr      nz,.go          ; DD or FD on the main group
        ld      de,DDCBT        ; DD CB d op
        set     5,b             ; ORZ puts in (IX+d)
        inc     hl              ; past d
        ld      c,(hl)          ; C = the opcode, after d
        dec     hl              ; HL at d for the displacement
        ex      (sp),hl         ; HL = start
        dec     hl              ; count the opcode byte in the length
        ex      (sp),hl         ; HL at d again
        jr      .scan
.next:  ld      c,(hl)          ; C = the opcode after CB or ED
        inc     hl
        jr      .scan
.go:    ld      c,a             ; main group: C = opcode, then the
        and     $C7             ;   entries for z and x
        rlca
        rlca                    ; z*4 + x
        add     a,MAINX-LCC     ; as an index from LCC
        call    LOOK            ; A = distance on, DE at its byte
        add     a,e             ; DE = the entries
        ld      e,a
        jr      nc,.g2
        inc     d
.g2:
; find the entry for opcode C in the entries at DE, then fill the record
.scan:  ld      a,(de)          ; mask
        inc     de
        or      a
        jr      z,.hit          ; mask 0: always, and no value byte
        and     c               ; opcode AND mask
        ex      de,hl
        cp      (hl)            ; = value?
        ex      de,hl
        inc     de
        jr      z,.hit          ; a match
.skip:  ld      a,(de)          ; pass the rest of the entry
        inc     de
        rla                     ; last byte?
        jr      nc,.skip
        jr      .scan           ; the next entry
.hit:   ld      a,(de)          ; mnemonic
        inc     de
        push    de              ; keep the table pointer
        push    af              ;   and the last-byte flag
        and     $7F
        jr      nz,.mn
        inc     b               ; mnemonic 0: no form; B now fails below
.mn:    cp      69              ; above 68: a mnemonic list
        call    nc,YLOOK        ; a mnemonic chosen by y
        ld      (ix+1),a        ; the mnemonic
        jr      .nx
.op:    ld      a,(de)          ; operand code
        inc     de
        push    de              ; keep the table pointer
        push    af              ;   and the last-byte flag
        and     $7F
        call    OPND            ; emit it
.nx:    pop     af
        pop     de
        rla                     ; last byte?
        jr      nc,.op          ; more operands
        pop     de              ; DE = start
        ld      a,b             ; check the prefix was used
        add     a,a             ; carry: something substituted
        jr      c,.ok
        and     6               ; any prefix?
        jr      nz,.bad         ; a prefix that changes nothing
.ok:    ld      a,l
        sub     e               ; length
        ld      (ix+0),a        ; the record's length
        or      a               ; carry clear
.done:  pop     iy              ; restore IY
        ret
.bad:   xor     a               ; the record of a non-form is zeros
        scf                     ;   and carry is set
        jp      .clr

; operand codes that give a value
VIMM:   ld      e,(hl)          ; low byte
        inc     hl
        ld      d,a             ; keep the kind
        and     3               ; kinds 2 and 5 have odd parity here
        ld      a,d
        ld      d,0             ; value high byte 0
        jp      po,EMV          ; imm8 or port
        ld      d,(hl)          ; high byte
        inc     hl
        jr      EMV
VREL:   ld      a,(hl)          ; DE = the signed byte at HL
        inc     hl
        ld      e,a
        rla
        sbc     a,a
        ld      d,a
        ex      de,hl           ; HL = offset, DE = next PC
        add     hl,de           ; target from the next PC
        ex      de,hl           ; DE = target, HL back
        ld      a,7             ; kind rel
        jr      EMV
VRST:   ld      a,c
        and     $38             ; restart address y*8
        ld      e,a
        ld      a,8             ; kind rst
        jr      EMV0
VNUM:   ld      e,a             ; 8 bit, 9 IM
        ld      a,c             ; A = y
        rrca
        rrca
        rrca
        and     7
        sub     e               ; y - kind code
        add     a,8             ; y for BIT, y - 1 for IM
        ld      e,a
        ld      a,9             ; kind number
EMV0:   ld      d,0             ; value high byte 0
EMV:    ld      (iy-10),e       ; value
        ld      (iy-9),d
EMK:    ld      (iy-12),a       ; kind
        inc     (ix+4)          ; count
        ld      de,4            ; one slot on
        add     iy,de           ; next slot
        ret

DISPD:  dec     d               ; the displacement
        ld      (iy-11),d       ; 0 IX, 1 IY
        ld      a,(hl)          ; DE = the signed byte at HL
        inc     hl
        ld      e,a
        rla
        sbc     a,a
        ld      d,a
        ld      a,6             ; kind disp
        jr      EMV

; emit the operand for code A
OPND:   cp      O_F
        jr      nc,OFLOW        ; flow class, or no substitution
        cp      YBASE
        jr      nc,OYL          ; list by y
        cp      O_N
        jr      c,FIXS          ; fixed operand
        sub     O_N-2           ; kinds for the first codes
        cp      6
        jr      c,VIMM          ; imm8 imm16 addr port
        jr      z,VREL
        cp      8
        jr      c,VRST
        cp      10
        jr      c,VNUM
ORZ:    ld      a,c
        and     7               ; z
        bit     5,b
        jr      z,OLK
        cp      6
        jr      z,OLK           ; DD CB with z = 6: (HL) gives (IX+d)
        push    af
        ld      a,O_IHL         ; else (IX+d) first, then the copy
        call    FIXS
        pop     af
OLK:    add     a,LR-LCC
        call    LOOK
        jr      OY2
OYL:    call    YLOOK
OY2:    cp      37
        ret     nc              ; no operand

; fixed operand A, with the index substitution
FIXS:   ld      e,a
        ld      a,b
        and     3
        ld      d,a             ; D = prefix
        ld      a,e
        jr      z,FIXN          ; no prefix
        cp      O_IHL
        jr      z,DISP
        bit     6,b
        jr      nz,FIXN         ; substitution is off
        cp      O_HL
        jr      z,.hl
        sub     6
        cp      2
        ld      a,e
        jr      nc,FIXN         ; not H or L
        add     a,9             ; H L to IXH IXL or IYH IYL
        add     a,d
.hl:    inc     a               ; HL to IX or IY
        add     a,d
        set     7,b             ; substituted
FIXN:   ld      (iy-11),a       ; register
        ld      a,1             ; kind fixed
        jr      EMK
DISP:   ld      a,b             ; (HL) to (IX+d) or (IY+d): substituted,
        or      $C0             ;   and no H, L or HL after it
        ld      b,a
        ld      a,(ix+2)
        cp      12
        jr      nz,DISPD
        ld      (ix+3),d        ; JP (IX) or (IY): condition 1 or 2
        ld      a,O_IHL+2
        add     a,d
        jr      FIXN

OFLOW:  set     6,b             ; no substitution after a flow code
        sub     O_F
        ld      (ix+2),a        ; the flow class
        ret

; A = list code: A = AREA[code - YBASE + y], which is LCC[code - YBASE
; - 4 + y]; an index into LCC itself is the condition
YLOOK:  sub     YBASE+4         ; index within LCC, before y
        ld      e,a
        ld      a,c             ; A = y
        rrca
        rrca
        rrca
        and     7
        add     a,e
        cp      8
        jr      nc,LOOK
        ld      (ix+3),a        ; the condition
LOOK:   ld      de,LCC          ; A = LCC[A]
        add     a,e             ; DE = LCC+A
        ld      e,a
        jr      nc,.nc
        inc     d
.nc:    ld      a,(de)
        ret

