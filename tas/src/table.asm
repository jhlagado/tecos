; The instruction table. Each entry is
; the name with bit 7 on its last byte,
; a count of forms, or 80h plus a
; directive's number, then three bytes a
; form. The first class byte holds its
; opcode bit position in bits 5-6 and
; the CB flag in bit 7. The second holds
; its position and the ED flag. The
; third byte is the opcode. The first
; matching form is used. Narrower forms
; precede overlapping alternatives.
; Within each initial-letter group,
; common mnemonics come first.

; The first entry for each letter.

MnIdx:
  DW MNLA        ; Names starting A.
  DW MNLB        ; Names starting B.
  DW MNLC        ; Names starting C.
  DW MNLD        ; Names starting D.
  DW MNLE        ; Names starting E.
  DW MNLH        ; Names starting F.
  DW MNLH        ; Names starting G.
  DW MNLH        ; Names starting H.
  DW MNLI        ; Names starting I.
  DW MNLJ        ; Names starting J.
  DW MNLL        ; Names starting K.
  DW MNLL        ; Names starting L.
  DW MNLN        ; Names starting M.
  DW MNLN        ; Names starting N.
  DW MNLO        ; Names starting O.
  DW MNLP        ; Names starting P.
  DW MNLR        ; Names starting Q.
  DW MNLR        ; Names starting R.
  DW MNLS        ; Names starting S.
  DW MNLX        ; Names starting T.
  DW MNLX        ; Names starting U.
  DW MNLX        ; Names starting V.
  DW MNLX        ; Names starting W.
  DW MNLX        ; Names starting X.
  DW MNLZ        ; Names starting Y.
  DW MNLZ        ; Names starting Z.

; The entries.

MnTab:
MNLA:     ISTR  "ADD"
  DB 3           ; 3 forms.

; ADD A,r

  DB $02,$21,$80

; ADD A,n

  DB $02,$15,$C6

; ADD HL,rr

  DB $03,$64,$09
  ISTR "AND"
  DB 4           ; 4 forms.

; AND A,r

  DB $02,$21,$A0

; AND r

  DB $21,$00,$A0

; AND A,n

  DB $02,$15,$E6

; AND n

  DB $15,$00,$E6
  ISTR "ADC"
  DB 3           ; 3 forms.

; ADC A,r

  DB $02,$21,$88

; ADC A,n

  DB $02,$15,$CE

; ADC HL,rr

  DB $0F,$E4,$4A
  ISTR "ALIGN"
  DB $85         ; A directive, number
                 ; 5.
MNLB:     ISTR  "BIT"
  DB 1

; BIT b,r

  DB $DA,$21,$40
MNLC:     ISTR  "CALL"
  DB 2           ; 2 forms.

; CALL nn

  DB $16,$00,$CD

; CALL cc,nn

  DB $51,$16,$C4
  ISTR "CP"
  DB 4           ; 4 forms.

; CP A,r

  DB $02,$21,$B8

; CP r

  DB $21,$00,$B8

; CP A,n

  DB $02,$15,$FE

; CP n

  DB $15,$00,$FE
  ISTR "CCF"
  DB 1

; CCF

  DB $00,$00,$3F
  ISTR "CPD"
  DB 1

; CPD

  DB $00,$80,$A9
  ISTR "CPDR"
  DB 1

; CPDR

  DB $00,$80,$B9
  ISTR "CPI"
  DB 1

; CPI

  DB $00,$80,$A1
  ISTR "CPIR"
  DB 1

; CPIR

  DB $00,$80,$B1
  ISTR "CPL"
  DB 1

; CPL

  DB $00,$00,$2F
  ISTR "CSTR"
  DB $86         ; A directive, number
                 ; 6.
MNLD:     ISTR  "DEC"
  DB 2           ; 2 forms.

; DEC r

  DB $41,$00,$05

; DEC rr

  DB $64,$00,$0B
  ISTR "DB"
  DB $82         ; A directive, number
                 ; 2.
  ISTR "DW"
  DB $83         ; A directive, number
                 ; 3.
  ISTR "DS"
  DB $84         ; A directive, number
                 ; 4.
  ISTR "DAA"
  DB 1

; DAA

  DB $00,$00,$27
  ISTR "DI"
  DB 1

; DI

  DB $00,$00,$F3
  ISTR "DJNZ"
  DB 1

; DJNZ e

  DB $19,$00,$10
MNLE:     ISTR  "EI"
  DB 1

; EI

  DB $00,$00,$FB
  ISTR "END"
  DB $8A         ; Directive 10: no-op.
  ISTR "EQU"
  DB $80         ; A directive, number
                 ; 0.
  ISTR "EX"
  DB 3           ; 3 forms.

; EX DE,HL

  DB $06,$0F,$EB

; EX AF,AF'

  DB $0B,$0C,$08

; EX (SP),HL

  DB $09,$03,$E3
  ISTR "EXX"
  DB 1

; EXX

  DB $00,$00,$D9
MNLH:     ISTR  "HALT"
  DB 1

; HALT

  DB $00,$00,$76
MNLI:     ISTR  "INC"
  DB 2           ; 2 forms.

; INC r

  DB $41,$00,$04

; INC rr

  DB $64,$00,$03
  ISTR "IM"
  DB 3           ; 3 forms.

; IM 0

  DB $1C,$80,$46

; IM 1

  DB $1D,$80,$56

; IM 2

  DB $1E,$80,$5E
  ISTR "IN"
  DB 2           ; 2 forms.

; IN A,(n)

  DB $02,$18,$DB

; IN r,(C)

  DB $54,$8A,$40
  ISTR "INCBIN"
  DB $89         ; A directive, number
                 ; 9.
  ISTR "IND"
  DB 1

; IND

  DB $00,$80,$AA
  ISTR "INDR"
  DB 1

; INDR

  DB $00,$80,$BA
  ISTR "INI"
  DB 1

; INI

  DB $00,$80,$A2
  ISTR "INIR"
  DB 1

; INIR

  DB $00,$80,$B2
  ISTR "ISTR"
  DB $88         ; A directive, number
                 ; 8.
MNLJ:     ISTR  "JP"
  DB 3           ; 3 forms.

; JP (HL)

  DB $13,$00,$E9

; JP nn

  DB $16,$00,$C3

; JP cc,nn

  DB $51,$16,$C2
  ISTR "JR"
  DB 2           ; 2 forms.

; JR e

  DB $19,$00,$18

; JR cc,e

  DB $52,$19,$20
MNLL:     ISTR  "LD"
  DB 18          ; 18 forms.

; LD r,r

  DB $41,$21,$40

; LD r,n

  DB $41,$15,$06

; LD A,(BC)

  DB $02,$07,$0A

; LD A,(DE)

  DB $02,$08,$1A

; LD A,(nn)

  DB $02,$17,$3A

; LD (BC),A

  DB $07,$02,$02

; LD (DE),A

  DB $08,$02,$12

; LD (nn),A

  DB $17,$02,$32

; LD A,I

  DB $02,$8D,$57

; LD A,R

  DB $02,$8E,$5F

; LD I,A

  DB $0D,$82,$47

; LD R,A

  DB $0E,$82,$4F

; LD rr,nn

  DB $64,$16,$01

; LD HL,(nn)

  DB $03,$17,$2A

; LD (nn),HL

  DB $17,$03,$22

; LD rr,(nn)

  DB $64,$97,$4B

; LD (nn),rr

  DB $17,$E4,$43

; LD SP,HL

  DB $05,$03,$F9
  ISTR "LDD"
  DB 1

; LDD

  DB $00,$80,$A8
  ISTR "LDDR"
  DB 1

; LDDR

  DB $00,$80,$B8
  ISTR "LDI"
  DB 1

; LDI

  DB $00,$80,$A0
  ISTR "LDIR"
  DB 1

; LDIR

  DB $00,$80,$B0
MNLN:     ISTR  "NEG"
  DB 1

; NEG

  DB $00,$80,$44
  ISTR "NOP"
  DB 1

; NOP

  DB $00,$00,$00
MNLO:     ISTR  "OR"
  DB 4           ; 4 forms.

; OR A,r

  DB $02,$21,$B0

; OR r

  DB $21,$00,$B0

; OR A,n

  DB $02,$15,$F6

; OR n

  DB $15,$00,$F6
  ISTR "ORG"
  DB $81         ; A directive, number
                 ; 1.
  ISTR "OTDR"
  DB 1

; OTDR

  DB $00,$80,$BB
  ISTR "OTIR"
  DB 1

; OTIR

  DB $00,$80,$B3
  ISTR "OUT"
  DB 2           ; 2 forms.

; OUT (n),A

  DB $18,$02,$D3

; OUT (C),r

  DB $0A,$D4,$41
  ISTR "OUTD"
  DB 1

; OUTD

  DB $00,$80,$AB
  ISTR "OUTI"
  DB 1

; OUTI

  DB $00,$80,$A3
MNLP:     ISTR  "PUSH"
  DB 1

; PUSH qq

  DB $70,$00,$C5
  ISTR "POP"
  DB 1

; POP qq

  DB $70,$00,$C1
  ISTR "PSTR"
  DB $87         ; A directive, number
                 ; 7.
MNLR:     ISTR  "RET"
  DB 2           ; 2 forms.

; RET

  DB $00,$00,$C9

; RET cc

  DB $51,$00,$C0
  ISTR "RES"
  DB 1

; RES b,r

  DB $DA,$21,$80
  ISTR "RETI"
  DB 1

; RETI

  DB $00,$80,$4D
  ISTR "RETN"
  DB 1

; RETN

  DB $00,$80,$45
  ISTR "RL"
  DB 1

; RL r

  DB $A1,$00,$10
  ISTR "RLA"
  DB 1

; RLA

  DB $00,$00,$17
  ISTR "RLC"
  DB 1

; RLC r

  DB $A1,$00,$00
  ISTR "RLCA"
  DB 1

; RLCA

  DB $00,$00,$07
  ISTR "RLD"
  DB 1

; RLD

  DB $00,$80,$6F
  ISTR "RR"
  DB 1

; RR r

  DB $A1,$00,$18
  ISTR "RRA"
  DB 1

; RRA

  DB $00,$00,$1F
  ISTR "RRC"
  DB 1

; RRC r

  DB $A1,$00,$08
  ISTR "RRCA"
  DB 1

; RRCA

  DB $00,$00,$0F
  ISTR "RRD"
  DB 1

; RRD

  DB $00,$80,$67
  ISTR "RST"
  DB 1

; RST p

  DB $5B,$00,$C7
MNLS:     ISTR  "SUB"
  DB 4           ; 4 forms.

; SUB A,r

  DB $02,$21,$90

; SUB r

  DB $21,$00,$90

; SUB A,n

  DB $02,$15,$D6

; SUB n

  DB $15,$00,$D6
  ISTR "SBC"
  DB 3           ; 3 forms.

; SBC A,r

  DB $02,$21,$98

; SBC A,n

  DB $02,$15,$DE

; SBC HL,rr

  DB $0F,$E4,$42
  ISTR "SCF"
  DB 1

; SCF

  DB $00,$00,$37
  ISTR "SET"
  DB 1

; SET b,r

  DB $DA,$21,$C0
  ISTR "SLA"
  DB 1

; SLA r

  DB $A1,$00,$20
  ISTR "SRA"
  DB 1

; SRA r

  DB $A1,$00,$28
  ISTR "SRL"
  DB 1

; SRL r

  DB $A1,$00,$38
MNLX:     ISTR  "XOR"
  DB 4           ; 4 forms.

; XOR A,r

  DB $02,$21,$A8

; XOR r

  DB $21,$00,$A8

; XOR A,n

  DB $02,$15,$EE

; XOR n

  DB $15,$00,$EE

; No name starts Z, and the search ends.

MNLZ:     DB    0

; For classes below C_HL: the operand's
; kind, and its code, or FFh for any.

ClsTab:
  DB K_NONE,$FF  ; C_NONE
  DB K_R8,$FF    ; C_R8
  DB K_R8,7      ; C_A
  DB K_RR,2      ; C_HLX
  DB K_RR,$FF    ; C_RR
  DB K_RR,3      ; C_SP
  DB K_RR,1      ; C_DE
  DB K_MBC,$FF   ; C_MBC
  DB K_MDE,$FF   ; C_MDE
  DB K_MSP,$FF   ; C_MSP
  DB K_MC,$FF    ; C_MC
  DB K_AF,$FF    ; C_AF
  DB K_AFP,$FF   ; C_AFP
  DB K_I,$FF     ; C_I
  DB K_R,$FF     ; C_R

; Operand words, likeliest first: two
; characters, 0 if one, and the value
; that oper takes apart, kind in the
; high half.

WordTab:

; The word A.

  DB 'A',0,K_R8*16+7

; The word HL.

  DB 'H','L',W_HL

; The word DE.

  DB 'D','E',W_DE

; The word B.

  DB 'B',0,K_R8*16+0
  DB 'C',0,W_C   ; The word C.

; The word BC.

  DB 'B','C',W_BC

; The word D.

  DB 'D',0,K_R8*16+2

; The word E.

  DB 'E',0,K_R8*16+3

; The word H.

  DB 'H',0,K_R8*16+4

; The word L.

  DB 'L',0,K_R8*16+5

; The word NZ.

  DB 'N','Z',$50

; The word Z.

  DB 'Z',0,K_CC*16+1

; The word NC.

  DB 'N','C',$52

; The word IX.

  DB 'I','X',W_IX

; The word IY.

  DB 'I','Y',W_IY

; The word SP.

  DB 'S','P',W_SP

; The word AF.

  DB 'A','F',K_AF*16

; The word I.

  DB 'I',0,K_I*16

; The word R.

  DB 'R',0,K_R*16

; The word M.

  DB 'M',0,K_CC*16+7

; The word P.

  DB 'P',0,K_CC*16+6

; The word PO.

  DB 'P','O',$54

; The word PE.

  DB 'P','E',$55
