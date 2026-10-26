; TDECODE: decode the Z80 instruction at HL into the 17-byte record at IX.
; Table driven: each page has (mask, value, mnemonic, flow, op1, op2) rows,
; the first row whose (opcode & mask) == value wins.
;
; the first four bytes are dead: a case at 4000h overwrites them
TAB:
    DS 4,0
    DB 33,10,26,42                   ; 4  block, indexed by opcode & $1B plus 4
    DB 12,13,14,15                   ; 8  rp
    DB 31,8,24,41
    DB 12,13,14,10                   ; 16 rp2
    DB 34,11,27,39
    DB 29,30,31,3                    ; 24 JR conditions
    DB 32,9,25,38
    DB 2,3,4,5,6,7,24,1              ; 32 r
    DB 29,30,31,3,32,33,34,35        ; 40 cc
    DB 22,23                         ; 48 (BC) (DE)
    DB 2,1,67,60,3,68,37,7           ; 50 alu
    DB 51,56,49,54,63,65,64,66       ; 58 rot
    DB 52,57,50,55,13,12,61,6        ; 66 x=0 z=7

; mnemonic numbers
M_ADC EQU 1
M_ADD EQU 2
M_BIT EQU 4
M_CALL EQU 5
M_DEC EQU 14
M_DI EQU 15
M_DJNZ EQU 16
M_EI EQU 17
M_EX EQU 18
M_EXX EQU 19
M_HALT EQU 20
M_IM EQU 21
M_IN EQU 22
M_INC EQU 23
M_JP EQU 28
M_JR EQU 29
M_LD EQU 30
M_NEG EQU 35
M_NOP EQU 36
M_OUT EQU 40
M_POP EQU 43
M_PUSH EQU 44
M_RES EQU 45
M_RET EQU 46
M_RETI EQU 47
M_RETN EQU 48
M_RLD EQU 53
M_RRD EQU 58
M_RST EQU 59
M_SBC EQU 60
M_SET EQU 62
; table-selected mnemonics: $80 + offset in TAB
T_ALU EQU $B2
T_ROT EQU $BA
T_X07 EQU $C2
T_BLK EQU $84
; fixed operand numbers
R_A EQU 1
R_I EQU 8
R_R EQU 9
R_AF EQU 10
R_AFS EQU 11
R_DE EQU 13
R_HL EQU 14
R_SP EQU 15
R_HLI EQU 24
R_SPI EQU 25
R_CI EQU 26
R_ZERO EQU 36
; operand kinds: 48 + kind
K_I8 EQU 50
K_I16 EQU 51
K_ADDR EQU 52
K_PORT EQU 53
K_REL EQU 55
K_RST EQU 56
K_NUM EQU 57
; literal numbers 58 + n
N_0 EQU 58
N_1 EQU 59
N_2 EQU 60
; register parameters: $80 | shift flags | table offset
P_RZ EQU $60
P_RY EQU $A0
P_CCY EQU $A8
P_CC2 EQU $94
P_RP EQU $C8
P_RP2 EQU $D0
P_BCDE EQU $F0

TDECODE:
    PUSH HL              ; the start is the PC and the length base
    CALL CLEAR           ; zero the record
    LD C,(HL)            ; C = first byte
    INC HL
    LD DE,CBT
    LD A,C
    CP $CB
    JR Z,.pg             ; CB page
    LD DE,EDT
    CP $ED
    JR Z,.pg             ; ED page
    LD DE,MAINT
    LD B,1
    CP $DD
    JR Z,PX             ; IX prefix
    INC B
    CP $FD
    JR Z,PX             ; IY prefix
    JR .go
.pg:
    LD C,(HL)            ; the opcode proper
    INC HL
.go:
    CALL DECODE
FIN:
    POP DE               ; the start
    AND A
    SBC HL,DE            ; HL = length
    LD (IX+0),L
    LD A,L
    OR A                 ; carry clear
    RET
PX:
    LD (IX+3),B          ; prefix 1 IX, 2 IY, kept in the condition byte
    LD C,(HL)            ; the second byte
    INC HL
    LD A,(HL)            ; the byte after it: a displacement if one is used
    LD (IX+16),A
    LD A,C
    CP $CB
    JR Z,DCP
    CP $EB               ; EX DE,HL takes no prefix
    JP Z,BAD
    AND $F7
    CP $26               ; nor does LD H,n or LD L,n
    JP Z,BAD
    CALL DECODE
    JR PFXPOST
DCP:
    INC HL               ; skip the displacement
    LD C,(HL)            ; the CB opcode
    INC HL
    LD DE,CBT
    CALL DECODE
    ; DD CB d op: the operand that was r becomes (IX+d)
    CALL SLOT
    LD A,(IX+4)
    CP 2
    JR C,.s1
    INC DE
    INC DE
    INC DE
    INC DE
.s1:
    INC DE
    LD A,(DE)            ; the register
    DEC DE
    CP R_HLI
    JR Z,.cv
    LD B,A
    LD A,(IX+1)
    CP M_BIT
    JP Z,BAD             ; BIT has no register-copy form
    CALL CVT
    LD A,1               ; and the register follows the displacement
    LD (DE),A
    INC DE
    LD A,B
    LD (DE),A
    INC (IX+4)
    JR PFXFIN
.cv:
    CALL CVT
PFXFIN:
    XOR A
    LD (IX+16),A
    LD (IX+3),A
    JR FIN

; the prefixed main page: HL, H, L, (HL) become IX or IY forms
PFXPOST:
    LD C,(IX+3)
    LD A,(IX+2)
    CP 12
    JR NZ,.nj
    LD A,C               ; JP (HL) becomes JP (IX) or JP (IY)
    ADD A,26
    LD (IX+6),A
    XOR A
    LD (IX+16),A
    JR FIN
.nj:
    CALL SLOT
    LD A,(IX+6)
    CP R_HLI
    JR Z,.mem
    LD A,(IX+10)
    CP R_HLI
    JR NZ,.reg
    INC DE
    INC DE
    INC DE
    INC DE
.mem:
    CALL CVT             ; (HL) becomes (IX+d)
    INC HL
    LD A,(IX+9)
    CP 2
    JR NZ,PFXFIN
    DEC HL               ; LD (IX+d),n: n follows d
    LD A,(HL)
    LD (IX+11),A
    INC HL
    JR PFXFIN
.reg:
    XOR A
    LD (IX+16),A         ; set when some register was replaced
    INC DE               ; the register byte of the first operand
    LD B,2
.l:
    LD A,(DE)
    CP R_HL
    JR NZ,.nh
    LD A,15
    ADD A,C
    JR .st
.nh:
    SUB 6                ; H, L -> 0, 1
    CP 2
    JR NC,.nx
    ADD A,16
    ADD A,C
    ADD A,C
.st:
    LD (DE),A
    LD (IX+16),A
.nx:
    INC DE
    INC DE
    INC DE
    INC DE
    DJNZ .l
    LD A,(IX+16)
    OR A
    JR NZ,PFXFIN
BAD:
    CALL CLEAR
    POP DE
    XOR A
    SCF
    RET
BAD2:
    POP AF
    JR BAD

; turn the slot at DE into the displacement (IX+d) or (IY+d); DE moves on
CVT:
    LD A,6
    LD (DE),A
    INC DE
    LD A,(IX+3)
    DEC A
    LD (DE),A
    INC DE
    LD A,(IX+16)
    LD (DE),A
    INC DE
    ADD A,A
    SBC A,A
    LD (DE),A
    INC DE
    RET

CLEAR:
    PUSH IX
    POP DE
    LD B,17
    XOR A
.l:
    LD (DE),A
    INC DE
    DJNZ .l
    RET

SLOT:
    PUSH IX
    POP DE
    INC DE
    INC DE
    INC DE
    INC DE
    INC DE
    RET

; DE = table, C = opcode, HL = read pointer
DECODE:
    LD A,(DE)
    OR A
    JR Z,BAD2            ; end of table
    AND C
    INC DE
    EX DE,HL
    XOR (HL)
    EX DE,HL
    INC DE
    JR Z,.hit
    INC DE
    INC DE
    INC DE
    INC DE
    JR DECODE
.hit:
    LD A,(DE)
    INC DE
    OR A
    JR Z,BAD2            ; a row that says no form
    LD (IX+1),A
    JP P,.nm
    CALL MNEM
.nm:
    LD A,(DE)
    INC DE
    LD (IX+2),A
    LD A,(DE)
    INC DE
    LD (IX+5),A
    LD A,(DE)
    LD (IX+9),A
    CALL SLOT
    CALL OPER
    JR OPER

; A = $80 + table offset: the mnemonic is indexed by the opcode
MNEM:
    AND $7F
    LD B,A
    CP 4
    LD A,C
    JR Z,.blk
    RRA
    RRA
    RRA
    AND 7
    JR .ad
.blk:
    AND $1B
.ad:
    ADD A,B
    CALL LKUP
    LD (IX+1),A
    RET

; A = TAB[A]
LKUP:
    PUSH HL
    LD HL,TAB
    ADD A,L
    LD L,A
    ADC A,H
    SUB L
    LD H,A
    LD A,(HL)
    POP HL
    RET

; the operand whose template code is at DE
OPER:
    LD A,(DE)
    OR A
    RET Z
    INC (IX+4)
    CP 37
    JR C,.fx
    CP 58
    JR C,.kind
    CP 64
    JR NC,.prm
    SUB 58               ; literal number
    LD B,9
    JR WK
.kind:
    SUB 48
    LD B,A
    CP 8
    JR C,.imm
    LD A,C               ; RST address or bit number
    AND $38
    BIT 0,B
    JR Z,WK
    RRA
    RRA
    RRA
    JR WK
.imm:
    LD A,B
    CP 7
    JR Z,.rel
    SUB 3
    CP 2
    LD A,(HL)            ; the low byte
    INC HL
    JR NC,WK             ; imm8 and port: low byte only
    CALL WK
    DEC DE
    LD A,(HL)            ; the high byte
    INC HL
    LD (DE),A
    INC DE
    RET
.rel:
    LD A,(HL)
    INC HL
    PUSH HL
    LD C,A
    ADD A,A
    SBC A,A
    LD B,A               ; BC = the sign-extended displacement
    ADD HL,BC            ; HL = the target
    LD A,L
    LD B,7
    CALL WK
    DEC DE
    LD A,H
    LD (DE),A
    INC DE
    POP HL
    RET
.prm:
    LD B,A
    LD A,C
    BIT 7,B
    JR Z,.t0             ; 01: opcode bits 2-0
    BIT 6,B
    JR Z,.t3             ; 10: bits 5-3
    RRA                  ; 11: bits 5-4
    RRA
    RRA
    RRA
    AND 3
    JR .ba
.t3:
    RRA
    RRA
    RRA
.t0:
    AND 7
.ba:
    ADD A,B
    AND $3F              ; table offset
    LD B,A
    LD A,(IX+2)
    OR A
    LD A,B
    JR Z,.lk
    AND 7                ; a flow with a register parameter: it is a condition
    LD (IX+3),A
    LD A,B
.lk:
    CALL LKUP
.fx:
    INC DE
    LD (DE),A            ; the register byte
    DEC DE
    LD A,1
    LD (DE),A            ; kind 1
    INC DE
    INC DE
    INC DE
    INC DE
    RET

; B = kind, A = low byte: write [kind, 0, low, 0]; DE moves to the next slot
WK:
    INC DE
    INC DE
    LD (DE),A
    DEC DE
    DEC DE
    LD A,B
    LD (DE),A
    INC DE
    INC DE
    INC DE
    INC DE
    RET

MAINT:
    DB $FF,$00,M_NOP,0,0,0
    DB $FF,$08,M_EX,0,R_AF,R_AFS
    DB $FF,$10,M_DJNZ,5,K_REL,0
    DB $FF,$18,M_JR,3,K_REL,0
    DB $E7,$20,M_JR,4,P_CC2,K_REL
    DB $CF,$01,M_LD,0,P_RP,K_I16
    DB $CF,$09,M_ADD,0,R_HL,P_RP
    DB $EF,$02,M_LD,0,P_BCDE,R_A
    DB $EF,$0A,M_LD,0,R_A,P_BCDE
    DB $FF,$22,M_LD,0,K_ADDR,R_HL
    DB $FF,$2A,M_LD,0,R_HL,K_ADDR
    DB $FF,$32,M_LD,0,K_ADDR,R_A
    DB $FF,$3A,M_LD,0,R_A,K_ADDR
    DB $CF,$03,M_INC,0,P_RP,0
    DB $CF,$0B,M_DEC,0,P_RP,0
    DB $C7,$04,M_INC,0,P_RY,0
    DB $C7,$05,M_DEC,0,P_RY,0
    DB $C7,$06,M_LD,0,P_RY,K_I8
    DB $C7,$07,T_X07,0,0,0
    DB $FF,$76,M_HALT,13,0,0
    DB $C0,$40,M_LD,0,P_RY,P_RZ
    DB $F0,$80,T_ALU,0,R_A,P_RZ
    DB $F8,$98,T_ALU,0,R_A,P_RZ
    DB $C0,$80,T_ALU,0,P_RZ,0
    DB $C7,$C0,M_RET,10,P_CCY,0
    DB $CF,$C1,M_POP,0,P_RP2,0
    DB $CF,$C5,M_PUSH,0,P_RP2,0
    DB $FF,$C9,M_RET,9,0,0
    DB $FF,$D9,M_EXX,0,0,0
    DB $FF,$E9,M_JP,12,R_HLI,0
    DB $FF,$F9,M_LD,0,R_SP,R_HL
    DB $C7,$C2,M_JP,2,P_CCY,K_I16
    DB $FF,$C3,M_JP,1,K_I16,0
    DB $FF,$D3,M_OUT,0,K_PORT,R_A
    DB $FF,$DB,M_IN,0,R_A,K_PORT
    DB $FF,$E3,M_EX,0,R_SPI,R_HL
    DB $FF,$EB,M_EX,0,R_DE,R_HL
    DB $FF,$F3,M_DI,0,0,0
    DB $FF,$FB,M_EI,0,0,0
    DB $C7,$C4,M_CALL,7,P_CCY,K_I16
    DB $FF,$CD,M_CALL,6,K_I16,0
    DB $F7,$C6,T_ALU,0,R_A,K_I8
    DB $FF,$DE,T_ALU,0,R_A,K_I8
    DB $C7,$C6,T_ALU,0,K_I8,0
    DB $C7,$C7,M_RST,8,K_RST,0
    DB 0

CBT:
    DB $C0,$00,T_ROT,0,P_RZ,0
    DB $C0,$40,M_BIT,0,K_NUM,P_RZ
    DB $C0,$80,M_RES,0,K_NUM,P_RZ
    DB $C0,$C0,M_SET,0,K_NUM,P_RZ
    DB 0

EDT:
    DB $FF,$70,M_IN,0,R_CI,0
    DB $FF,$71,M_OUT,0,R_CI,R_ZERO
    DB $C7,$40,M_IN,0,P_RY,R_CI
    DB $C7,$41,M_OUT,0,R_CI,P_RY
    DB $CF,$42,M_SBC,0,R_HL,P_RP
    DB $CF,$4A,M_ADC,0,R_HL,P_RP
    DB $F7,$63,0,0,0,0
    DB $CF,$43,M_LD,0,K_ADDR,P_RP
    DB $CF,$4B,M_LD,0,P_RP,K_ADDR
    DB $FF,$44,M_NEG,0,0,0
    DB $FF,$45,M_RETN,11,0,0
    DB $FF,$4D,M_RETI,11,0,0
    DB $FF,$46,M_IM,0,N_0,0
    DB $FF,$56,M_IM,0,N_1,0
    DB $FF,$5E,M_IM,0,N_2,0
    DB $FF,$47,M_LD,0,R_I,R_A
    DB $FF,$4F,M_LD,0,R_R,R_A
    DB $FF,$57,M_LD,0,R_A,R_I
    DB $FF,$5F,M_LD,0,R_A,R_R
    DB $FF,$67,M_RRD,0,0,0
    DB $FF,$6F,M_RLD,0,0,0
    DB $E4,$A0,T_BLK,0,0,0
    DB 0
