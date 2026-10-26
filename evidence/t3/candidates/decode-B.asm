; TDECODE: decode the Z80 instruction at HL into the 17-byte record at IX.
;
; Design.  A page of opcodes is a table of 6-byte rows
;     mask, value, mnemonic, flow, operand 1, operand 2
; and the first row with (opcode & mask) == value is the instruction.  A
; row's operand codes are expanded by OPER into 4-byte operand slots:
;     1..36   a fixed operand, its number
;     50..57  an operand of kind 2..9 (immediate, address, relative, ...)
;     58..60  the literal number 0..2
;     $40..   a register picked out of the opcode (a field of 3 or 2 bits)
;             and looked up in TAB: type<<6 | offset in TAB
; A mnemonic of $80 or more is picked from TAB by opcode bits instead.
; DD and FD run the main page, then HL, H and L are renamed and (HL) is read
; as (IX+d); DD CB d op is the CB page with the displacement taken from the
; stream.  No form: the record is cleared again and A=0, carry set.
;
; Registers during a decode: HL read pointer, DE operand slot, C opcode,
; (IX+15) the prefix (1 IX, 2 IY, +2 for DD CB, bit 7 once a register was
; renamed).

; mnemonic numbers
M_ADC   EQU 1
M_ADD   EQU 2
M_BIT   EQU 4
M_CALL  EQU 5
M_DEC   EQU 14
M_DJNZ  EQU 16
M_EX    EQU 18
M_EXX   EQU 19
M_HALT  EQU 20
M_IM    EQU 21
M_IN    EQU 22
M_INC   EQU 23
M_JP    EQU 28
M_JR    EQU 29
M_LD    EQU 30
M_NEG   EQU 35
M_NOP   EQU 36
M_OUT   EQU 40
M_POP   EQU 43
M_PUSH  EQU 44
M_RES   EQU 45
M_RET   EQU 46
M_RST   EQU 59
M_SBC   EQU 60
M_SET   EQU 62
; mnemonics picked from TAB by opcode bits 5-3 (block: opcode & $1B): $80 + offset
T_BLK   EQU $84
T_MISC  EQU $B0
T_ALU   EQU $B8
T_ROT   EQU $C0
T_X07   EQU $C8
; fixed operand numbers
R_A     EQU 1
R_AF    EQU 10
R_AFS   EQU 11
R_DE    EQU 13
R_HL    EQU 14
R_SP    EQU 15
R_HLI   EQU 24
R_SPI   EQU 25
R_CI    EQU 26
R_ZERO  EQU 36
; operand kinds: 48 + kind
K_I8    EQU 50
K_I16   EQU 51
K_ADDR  EQU 52
K_PORT  EQU 53
K_REL   EQU 55
K_RST   EQU 56
K_NUM   EQU 57
; literal numbers: 58 + n
N_0     EQU 58
N_1     EQU 59
N_2     EQU 60
; register parameters: type<<6 | offset in TAB; type 1 uses opcode bits 2-0,
; type 2 bits 5-3, type 3 bits 5-4
P_RZ    EQU $60                 ; r from bits 2-0
P_RY    EQU $A0                 ; r from bits 5-3
P_CCY   EQU $A8                 ; condition from bits 5-3
P_CC2   EQU $A4                 ; JR condition, bits 5-3 are 4 to 7
P_IR    EQU $B2                 ; I or R, bits 5-3 are 0, 1
P_IR2   EQU $B0                 ; I or R, bits 5-3 are 2, 3
P_RP    EQU $C8                 ; BC DE HL SP from bits 5-4
P_RP2   EQU $D0                 ; BC DE HL AF from bits 5-4
P_HLA   EQU $D8                 ; (BC) (DE) HL A from bits 5-4

; The first four bytes are never read: an instruction placed at the origin
; overwrites them.  The block table is indexed by opcode & $1B plus 4, so its
; gaps hold the small tables.
TAB:
        DS 4,0
        DB 33,10,26,42          ; 4   LDI CPI INI OUTI
        DB 12,13,14,15          ; 8   rp: BC DE HL SP
        DB 31,8,24,41           ; 12  LDD CPD IND OUTD
        DB 12,13,14,10          ; 16  rp2: BC DE HL AF
        DB 34,11,27,39          ; 20  LDIR CPIR INIR OTIR
        DB 22,23,14,1           ; 24  (BC) (DE) HL A
        DB 32,9,25,38           ; 28  LDDR CPDR INDR OTDR
        DB 2,3,4,5,6,7,24,1     ; 32  r: B C D E H L (HL) A
        DB 29,30,31,3,32,33,34,35 ; 40 cc: NZ Z NC C PO PE P M (4 for JR)
        DB 48,47,8,9,58,53,15,17 ; 48 RETN RETI, I R, RRD RLD, DI EI
        DB 2,1,67,60,3,68,37,7  ; 56  ADD ADC SUB SBC AND XOR OR CP
        DB 51,56,49,54,63,65,64,66 ; 64 RLC RRC RL RR SLA SRA SLL SRL
        DB 52,57,50,55,13,12,61,6 ; 72 RLCA RRCA RLA RRA DAA CPL SCF CCF

TDECODE:
        PUSH HL                 ; the start: the PC, and the length base
        CALL CLEAR              ; zero the record
        LD C,(HL)               ; C = first byte
        INC HL
        LD DE,CBT
        LD A,C
        CP $CB
        JR Z,.pg                ; CB page
        LD DE,EDT
        CP $ED
        JR Z,.pg                ; ED page
        LD B,1
        CP $DD
        JR Z,.px                ; IX prefix
        INC B
        CP $FD
        JR NZ,.mn               ; no prefix
.px:    LD (IX+15),B            ; the prefix, 1 IX 2 IY
        LD C,(HL)               ; the second byte
        INC HL
        LD A,C
        CP $CB
        JR Z,DCP                ; DD CB d op
        CP $EB                  ; EX DE,HL takes no prefix
        JR Z,BAD
.mn:    LD DE,MA                ; the main page is two tables
        LD A,C
        CP $C0
        JR C,.dec
        LD DE,MB
        JR .dec
.pg:    LD C,(HL)               ; the opcode proper
        INC HL
.dec:   CALL DECODE
        LD A,(IX+15)
        OR A
        JR NZ,PFXPOST           ; prefixed: rename registers
PFXFIN: XOR A
        LD (IX+15),A            ; the scratch byte goes back to zero
FIN:    POP DE                  ; the start
        LD A,L
        SUB E                   ; the length, 1 to 4
        LD (IX+0),A
        OR A                    ; carry clear
        RET
BAD2:   POP AF                  ; drop DECODE's return and the read pointer
        POP AF
BAD:    CALL CLEAR              ; no form: an all-zero record
        POP DE                  ; the start
        XOR A
        SCF
        RET

; DD CB d op.  The prefix + 2 tells OPER that the displacement is the next
; byte of the stream; the opcode follows it.
DCP:    INC B
        INC B
        LD (IX+15),B
        INC HL                  ; peek at the opcode after d
        LD C,(HL)
        DEC HL
        LD DE,CBT
        CALL DECODE
        INC HL                  ; and skip it
        LD A,(IX+1)
        CP M_BIT
        JR NZ,PFXFIN
        LD A,(IX+4)
        CP 3
        JR Z,BAD                ; BIT has no register-copy form
        ; BIT n,(IX+d) goes on into PFXPOST, which finds its displacement

; The prefixed main page: HL, H, L and JP (HL) become IX or IY forms.
PFXPOST:
        LD C,(IX+15)            ; C = prefix
        LD A,(IX+5)
        CP 6
        JR Z,PFXFIN             ; a displacement operand: valid as it stands
        LD A,(IX+9)
        CP 6
        JR Z,PFXFIN
        CP 2
        JR Z,BAD                ; LD H,n, ADD A,n and the like: no prefix form
        CALL SLOT
        INC DE                  ; the register byte of the first operand
        LD B,2
.l:     LD A,(DE)
        CP R_HL
        JR NZ,.n1
        LD A,15                 ; HL -> IX or IY
        ADD A,C
        JR .st
.n1:    CP R_HLI
        JR NZ,.nh
        LD A,26                 ; JP (HL) -> JP (IX) or JP (IY)
        ADD A,C
        LD (IX+3),C             ; and the condition byte says which
        JR .st
.nh:    SUB 6                   ; H, L -> 0, 1
        CP 2
        JR NC,.nx               ; some other register stays
        ADD A,16                ; IXH IXL, or IYH IYL with the prefix added twice
        ADD A,C
        ADD A,C
.st:    LD (DE),A
        SET 7,(IX+15)           ; a register was renamed
.nx:    INC DE                  ; next operand slot
        INC DE
        INC DE
        INC DE
        DJNZ .l
        BIT 7,(IX+15)
        JR NZ,PFXFIN
        JR BAD                  ; the prefix changed nothing: no form

; zero the 17 bytes of the record
CLEAR:  PUSH IX
        POP DE
        LD B,17
        XOR A
.l:     LD (DE),A
        INC DE
        DJNZ .l
        RET

; DE = the first operand slot, IX+5
SLOT:   PUSH IX
        POP DE
        INC DE
        INC DE
        INC DE
        INC DE
        INC DE
        RET

; Find the row for opcode C in the table DE, fill in the mnemonic, flow and
; operands.  HL is the read pointer; a table ends in a row of zeros.
DECODE: EX DE,HL                ; HL walks the table
        PUSH DE                 ; the read pointer waits on the stack
        LD DE,5
.row:   LD A,(HL)
        AND C
        INC HL
        XOR (HL)                ; (opcode & mask) ^ value
        JR Z,.hit
        ADD HL,DE               ; the next row
        JR .row
.hit:   INC HL
        LD A,(HL)               ; the mnemonic
        INC HL
        OR A
        JP Z,BAD2               ; the end-of-table row, or a row that says no form
        CALL M,MNEM             ; $80 or more: from TAB
        LD (IX+1),A
        LD A,(HL)               ; flow
        INC HL
        LD (IX+2),A
        LD A,(HL)               ; operand 1 code, parked in its slot
        INC HL
        LD (IX+5),A
        LD A,(HL)               ; operand 2 code
        LD (IX+9),A
        POP HL                  ; the read pointer
        CALL SLOT
        CALL OPER               ; operand 1, then operand 2
        JR OPER

; A = $80 + table offset: look up the mnemonic by opcode bits
MNEM:   AND $7F
        LD B,A                  ; B = table offset
        CP 4
        LD A,C
        JR Z,.blk
        RRA                     ; bits 5-3
        RRA
        RRA
        AND 7
        JR .ad
.blk:   AND $1B                 ; block instructions: bits 4, 3, 1, 0
.ad:    ADD A,B
                                ; and on into LKUP

; A = TAB[A]; HL is kept
LKUP:   PUSH HL
        LD HL,TAB
        ADD A,L
        LD L,A
        ADC A,H
        SUB L
        LD H,A
        LD A,(HL)
        POP HL
        RET

; Expand the operand code in the slot at DE; DE moves to the next slot, HL
; past any bytes read.  C is the opcode.
OPER:   LD A,(DE)
        OR A
        RET Z                   ; no operand
        INC (IX+4)              ; the count
        CP 37
        JR NC,.nf
.fx:    LD B,A                  ; a fixed operand
.pl:    LD A,1                  ; kind 1, the number in the register byte
        LD (DE),A
        INC DE
        LD A,B
        LD (DE),A
        INC DE
        INC DE
        INC DE
        RET
.dsp:   LD A,6                  ; kind 6: [6, 0 or 1 for IX or IY, d, sign of d]
        LD (DE),A
        INC DE
        LD A,(IX+15)
        DEC A
        AND 1
        LD (DE),A
        INC DE
        LD A,(HL)               ; d
        INC HL
        LD (DE),A
        INC DE
        ADD A,A
        SBC A,A                 ; 0 or $FF
        LD (DE),A
        INC DE
        RET
.prm:   LD B,A                  ; a register parameter: type<<6 | offset
        LD A,C
        BIT 7,B
        JR Z,.t0                ; type 1: bits 2-0
        RRA                     ; type 2: bits 5-3
        RRA
        RRA
        BIT 6,B
        JR Z,.t0
        RRA                     ; type 3: bits 5-4
        AND 3
        JR .ba
.t0:    AND 7
.ba:    ADD A,B
        AND $3F                 ; the offset in TAB
        LD B,A
        LD A,(IX+2)
        OR A
        LD A,B
        JR Z,.lk
        AND 7                   ; a flow with a parameter: it is a condition
        LD (IX+3),A
        LD A,B
.lk:    CALL LKUP               ; the fixed operand number
        LD B,A
        LD A,(IX+15)
        OR A
        JR Z,.pl                ; no prefix
        LD A,B
        CP R_HLI
        JR Z,.dsp               ; (HL) becomes (IX+d)
        LD A,(IX+15)
        CP 3
        JR C,.pl                ; other registers are as they were
        CALL .dsp               ; DD CB d op, copy to a register: (IX+d) first
        INC (IX+4)
        JR .pl
.nf:    CP 58
        JR C,.kind
        CP 64
        JR NC,.prm
        SUB 58                  ; a literal number
        LD B,9
        JR WK
.kind:  SUB 48
        LD B,A                  ; B = kind 2..9
        CP 8
        JR C,.imm
        LD A,C                  ; RST address (8) or bit number (9)
        AND $38
        BIT 0,B
        JR Z,WK
        RRA
        RRA
        RRA
        JR WK
.imm:   LD A,B
        CP 7
        JR Z,.rel
        SUB 3
        CP 2
        LD A,(HL)               ; the low byte
        INC HL
        JR NC,WK                ; imm8 and port: low byte only
        CALL WK
        DEC DE
        LD A,(HL)               ; the high byte
        INC HL
        LD (DE),A
        INC DE
        RET
.rel:   LD A,(HL)               ; displacement
        INC HL
        PUSH HL
        LD C,A
        ADD A,A
        SBC A,A
        LD B,A                  ; BC = the sign-extended displacement
        ADD HL,BC               ; HL = the target
        LD A,L
        LD B,7
        CALL WK
        DEC DE
        LD A,H                  ; the high byte of the target
        LD (DE),A
        INC DE
        POP HL                  ; the read pointer again
        RET

; B = kind, A = low byte: write [kind, 0, low, 0]; DE moves to the next slot
WK:     PUSH AF
        LD A,B
        LD (DE),A
        INC DE
        INC DE
        POP AF
        LD (DE),A
        INC DE
        INC DE
        RET

; Main page, opcodes 00-BF.  Rows that can take a prefix come first.
MA:     DB $CF,$01,M_LD,0,P_RP,K_I16      ; LD rp,nn
        DB $CF,$09,M_ADD,0,R_HL,P_RP      ; ADD HL,rp
        DB $EF,$22,M_LD,0,K_ADDR,P_HLA    ; LD (nn),HL / LD (nn),A
        DB $EF,$2A,M_LD,0,P_HLA,K_ADDR    ; LD HL,(nn) / LD A,(nn)
        DB $CF,$03,M_INC,0,P_RP,0         ; INC rp
        DB $CF,$0B,M_DEC,0,P_RP,0         ; DEC rp
        DB $C7,$04,M_INC,0,P_RY,0         ; INC r
        DB $C7,$05,M_DEC,0,P_RY,0         ; DEC r
        DB $C7,$06,M_LD,0,P_RY,K_I8       ; LD r,n
        DB $FF,$76,M_HALT,13,0,0          ; HALT
        DB $C0,$40,M_LD,0,P_RY,P_RZ       ; LD r,r
        DB $F0,$80,T_ALU,0,R_A,P_RZ       ; ADD A,r / ADC A,r
        DB $F8,$98,T_ALU,0,R_A,P_RZ       ; SBC A,r
        DB $C0,$80,T_ALU,0,P_RZ,0         ; SUB AND XOR OR CP r
        DB $FF,$00,M_NOP,0,0,0            ; NOP
        DB $FF,$08,M_EX,0,R_AF,R_AFS      ; EX AF,AF'
        DB $FF,$10,M_DJNZ,5,K_REL,0       ; DJNZ
        DB $FF,$18,M_JR,3,K_REL,0         ; JR
        DB $E7,$20,M_JR,4,P_CC2,K_REL     ; JR cc
        DB $EF,$02,M_LD,0,P_HLA,R_A       ; LD (BC),A / LD (DE),A
        DB $EF,$0A,M_LD,0,R_A,P_HLA       ; LD A,(BC) / LD A,(DE)
        DB $C7,$07,T_X07,0,0,0            ; RLCA RRCA RLA RRA DAA CPL SCF CCF

; Main page, opcodes C0-FF.
MB:     DB $CF,$C1,M_POP,0,P_RP2,0        ; POP rp2
        DB $CF,$C5,M_PUSH,0,P_RP2,0       ; PUSH rp2
        DB $FF,$E9,M_JP,12,R_HLI,0        ; JP (HL)
        DB $FF,$F9,M_LD,0,R_SP,R_HL       ; LD SP,HL
        DB $FF,$E3,M_EX,0,R_SPI,R_HL      ; EX (SP),HL
        DB $C7,$C0,M_RET,10,P_CCY,0       ; RET cc
        DB $FF,$C9,M_RET,9,0,0            ; RET
        DB $FF,$D9,M_EXX,0,0,0            ; EXX
        DB $C7,$C2,M_JP,2,P_CCY,K_I16     ; JP cc,nn
        DB $FF,$C3,M_JP,1,K_I16,0         ; JP nn
        DB $FF,$D3,M_OUT,0,K_PORT,R_A     ; OUT (n),A
        DB $FF,$DB,M_IN,0,R_A,K_PORT      ; IN A,(n)
        DB $FF,$EB,M_EX,0,R_DE,R_HL       ; EX DE,HL
        DB $F7,$F3,T_MISC,0,0,0           ; DI / EI
        DB $C7,$C4,M_CALL,7,P_CCY,K_I16   ; CALL cc,nn
        DB $FF,$CD,M_CALL,6,K_I16,0       ; CALL nn
        DB $F7,$C6,T_ALU,0,R_A,K_I8       ; ADD A,n / ADC A,n
        DB $FF,$DE,T_ALU,0,R_A,K_I8       ; SBC A,n
        DB $C7,$C6,T_ALU,0,K_I8,0         ; SUB AND XOR OR CP n
        DB $C7,$C7,M_RST,8,K_RST,0        ; RST p
        ; CB, DD, ED and FD run on into the ED table, which ends the search

; ED page.  The row of zeros at its end is no form.
EDT:    DB $FF,$70,M_IN,0,R_CI,0          ; IN (C)
        DB $FF,$71,M_OUT,0,R_CI,R_ZERO    ; OUT (C),0
        DB $C7,$40,M_IN,0,P_RY,R_CI       ; IN r,(C)
        DB $C7,$41,M_OUT,0,R_CI,P_RY      ; OUT (C),r
        DB $CF,$42,M_SBC,0,R_HL,P_RP      ; SBC HL,rp
        DB $CF,$4A,M_ADC,0,R_HL,P_RP      ; ADC HL,rp
        DB $F7,$63,0,0,0,0                ; ED 63 and ED 6B: no form
        DB $CF,$43,M_LD,0,K_ADDR,P_RP     ; LD (nn),rp
        DB $CF,$4B,M_LD,0,P_RP,K_ADDR     ; LD rp,(nn)
        DB $FF,$44,M_NEG,0,0,0            ; NEG
        DB $F7,$45,T_MISC,11,0,0          ; RETN / RETI
        DB $FF,$46,M_IM,0,N_0,0           ; IM 0
        DB $FF,$56,M_IM,0,N_1,0           ; IM 1
        DB $FF,$5E,M_IM,0,N_2,0           ; IM 2
        DB $F7,$47,M_LD,0,P_IR,R_A        ; LD I,A / LD R,A
        DB $F7,$57,M_LD,0,R_A,P_IR2       ; LD A,I / LD A,R
        DB $F7,$67,T_MISC,0,0,0           ; RRD / RLD
        DB $E4,$A0,T_BLK,0,0,0            ; LDI ... OTDR
        DB 0,0,0

; CB page: every opcode matches.
CBT:    DB $C0,$00,T_ROT,0,P_RZ,0         ; shifts and rotates
        DB $C0,$40,M_BIT,0,K_NUM,P_RZ     ; BIT n,r
        DB $C0,$80,M_RES,0,K_NUM,P_RZ     ; RES n,r
        DB $C0,$C0,M_SET,0,K_NUM,P_RZ     ; SET n,r
