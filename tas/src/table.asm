; The instruction table. Each entry is
; the name less its first letter, which
; MnIdx has chosen, bit 7 on its last
; byte; then a count of forms, or 80h
; plus a directive's number, or 40h plus
; the offset of a shared list in ShForms
; and the opcode added to its forms'.
; Then three bytes a form. The first
; class byte holds its opcode bit
; position in bits 5-6 and the CB flag
; in bit 7. The second holds its
; position and the ED flag. The third
; byte is the opcode. The first matching
; form is used. Narrower forms precede
; overlapping alternatives. Within each
; initial-letter group, common mnemonics
; come first, and a zero ends the group.

; The first entry for each letter.

MnIdx:
  DW MNLA        ; Names starting A.
  DW MNLB        ; Names starting B.
  DW MNLC        ; Names starting C.
  DW MNLD        ; Names starting D.
  DW MNLE        ; Names starting E.
  DW MNLZ        ; No name starts F.
  DW MNLZ        ; No name starts G.
  DW MNLH        ; Names starting H.
  DW MNLI        ; Names starting I.
  DW MNLJ        ; Names starting J.
  DW MNLZ        ; No name starts K.
  DW MNLL        ; Names starting L.
  DW MNLZ        ; No name starts M.
  DW MNLN        ; Names starting N.
  DW MNLO        ; Names starting O.
  DW MNLP        ; Names starting P.
  DW MNLZ        ; No name starts Q.
  DW MNLR        ; Names starting R.
  DW MNLS        ; Names starting S.
  DW MNLZ        ; No name starts T.
  DW MNLZ        ; No name starts U.
  DW MNLZ        ; No name starts V.
  DW MNLZ        ; No name starts W.
  DW MNLX        ; Names starting X.
  DW MNLZ        ; No name starts Y.
  DW MNLZ        ; No name starts Z.

; The entries.

MnTab:
MNLA:
  ISTR "DD"      ; ADD.
  DB 3           ; 3 forms.

; ADD A,r

  DB $02,$21,$80

; ADD A,n

  DB $02,$15,$C6

; ADD HL,rr

  DB $03,$64,$09
  ISTR "ND"      ; AND.
  DB $40+8,$20   ; Shared: ALU.
  ISTR "DC"      ; ADC.
  DB 3           ; 3 forms.

; ADC A,r

  DB $02,$21,$88

; ADC A,n

  DB $02,$15,$CE

; ADC HL,rr

  DB $0F,$E4,$4A
  ISTR "LIGN"    ; ALIGN.
  DB $85         ; A directive, number
                 ; 5.
  DB 0           ; The end of A's.

MNLB:
  ISTR "IT"      ; BIT.
  DB $40+25,$40  ; Shared: bit.
  DB 0           ; The end of B's.

MNLC:
  ISTR "ALL"     ; CALL.
  DB 2           ; 2 forms.

; CALL nn

  DB $16,$00,$CD

; CALL cc,nn

  DB $51,$16,$C4
  ISTR "P"       ; CP.
  DB $40+8,$38   ; Shared: ALU.
  ISTR "CF"      ; CCF.
  DB $40+0,$3F   ; Shared: plain.
  ISTR "PD"      ; CPD.
  DB $40+4,$A9   ; Shared: ED.
  ISTR "PDR"     ; CPDR.
  DB $40+4,$B9   ; Shared: ED.
  ISTR "PI"      ; CPI.
  DB $40+4,$A1   ; Shared: ED.
  ISTR "PIR"     ; CPIR.
  DB $40+4,$B1   ; Shared: ED.
  ISTR "PL"      ; CPL.
  DB $40+0,$2F   ; Shared: plain.
  ISTR "STR"     ; CSTR.
  DB $86         ; A directive, number
                 ; 6.
  DB 0           ; The end of C's.

MNLD:
  ISTR "EC"      ; DEC.
  DB 2           ; 2 forms.

; DEC r

  DB $41,$00,$05

; DEC rr

  DB $64,$00,$0B
  ISTR "B"       ; DB.
  DB $82         ; A directive, number
                 ; 2.
  ISTR "W"       ; DW.
  DB $83         ; A directive, number
                 ; 3.
  ISTR "S"       ; DS.
  DB $84         ; A directive, number
                 ; 4.
  ISTR "AA"      ; DAA.
  DB $40+0,$27   ; Shared: plain.
  ISTR "I"       ; DI.
  DB $40+0,$F3   ; Shared: plain.
  ISTR "JNZ"     ; DJNZ.
  DB 1           ; 1 form.

; DJNZ e

  DB $19,$00,$10
  DB 0           ; The end of D's.

MNLE:
  ISTR "I"       ; EI.
  DB $40+0,$FB   ; Shared: plain.
  ISTR "ND"      ; END.
  DB $8A         ; Directive 10: no-op.
  ISTR "QU"      ; EQU.
  DB $80         ; A directive, number
                 ; 0.
  ISTR "X"       ; EX.
  DB 3           ; 3 forms.

; EX DE,HL

  DB $06,$0F,$EB

; EX AF,AF'

  DB $0B,$0C,$08

; EX (SP),HL

  DB $09,$03,$E3
  ISTR "XX"      ; EXX.
  DB $40+0,$D9   ; Shared: plain.
  DB 0           ; The end of E's.

MNLH:
  ISTR "ALT"     ; HALT.
  DB $40+0,$76   ; Shared: plain.
  DB 0           ; The end of H's.

MNLI:
  ISTR "NC"      ; INC.
  DB 2           ; 2 forms.

; INC r

  DB $41,$00,$04

; INC rr

  DB $64,$00,$03
  ISTR "M"       ; IM.
  DB 3           ; 3 forms.

; IM 0

  DB $1C,$80,$46

; IM 1

  DB $1D,$80,$56

; IM 2

  DB $1E,$80,$5E
  ISTR "N"       ; IN.
  DB 2           ; 2 forms.

; IN A,(n)

  DB $02,$18,$DB

; IN r,(C)

  DB $54,$8A,$40
  ISTR "NCBIN"   ; INCBIN.
  DB $89         ; A directive, number
                 ; 9.
  ISTR "ND"      ; IND.
  DB $40+4,$AA   ; Shared: ED.
  ISTR "NDR"     ; INDR.
  DB $40+4,$BA   ; Shared: ED.
  ISTR "NI"      ; INI.
  DB $40+4,$A2   ; Shared: ED.
  ISTR "NIR"     ; INIR.
  DB $40+4,$B2   ; Shared: ED.
  ISTR "STR"     ; ISTR.
  DB $88         ; A directive, number
                 ; 8.
  DB 0           ; The end of I's.

MNLJ:
  ISTR "P"       ; JP.
  DB 3           ; 3 forms.

; JP (HL)

  DB $13,$00,$E9

; JP nn

  DB $16,$00,$C3

; JP cc,nn

  DB $51,$16,$C2
  ISTR "R"       ; JR.
  DB 2           ; 2 forms.

; JR e

  DB $19,$00,$18

; JR cc,e

  DB $52,$19,$20
  DB 0           ; The end of J's.

MNLL:
  ISTR "D"       ; LD.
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
  ISTR "DD"      ; LDD.
  DB $40+4,$A8   ; Shared: ED.
  ISTR "DDR"     ; LDDR.
  DB $40+4,$B8   ; Shared: ED.
  ISTR "DI"      ; LDI.
  DB $40+4,$A0   ; Shared: ED.
  ISTR "DIR"     ; LDIR.
  DB $40+4,$B0   ; Shared: ED.
  DB 0           ; The end of L's.

MNLN:
  ISTR "EG"      ; NEG.
  DB $40+4,$44   ; Shared: ED.
  ISTR "OP"      ; NOP.
  DB $40+0,$00   ; Shared: plain.
  DB 0           ; The end of N's.

MNLO:
  ISTR "R"       ; OR.
  DB $40+8,$30   ; Shared: ALU.
  ISTR "RG"      ; ORG.
  DB $81         ; A directive, number
                 ; 1.
  ISTR "TDR"     ; OTDR.
  DB $40+4,$BB   ; Shared: ED.
  ISTR "TIR"     ; OTIR.
  DB $40+4,$B3   ; Shared: ED.
  ISTR "UT"      ; OUT.
  DB 2           ; 2 forms.

; OUT (n),A

  DB $18,$02,$D3

; OUT (C),r

  DB $0A,$D4,$41
  ISTR "UTD"     ; OUTD.
  DB $40+4,$AB   ; Shared: ED.
  ISTR "UTI"     ; OUTI.
  DB $40+4,$A3   ; Shared: ED.
  DB 0           ; The end of O's.

MNLP:
  ISTR "USH"     ; PUSH.
  DB 1           ; 1 form.

; PUSH qq

  DB $70,$00,$C5
  ISTR "OP"      ; POP.
  DB 1           ; 1 form.

; POP qq

  DB $70,$00,$C1
  ISTR "STR"     ; PSTR.
  DB $87         ; A directive, number
                 ; 7.
  DB 0           ; The end of P's.

MNLR:
  ISTR "ET"      ; RET.
  DB 2           ; 2 forms.

; RET

  DB $00,$00,$C9

; RET cc

  DB $51,$00,$C0
  ISTR "ES"      ; RES.
  DB $40+25,$80  ; Shared: bit.
  ISTR "ETI"     ; RETI.
  DB $40+4,$4D   ; Shared: ED.
  ISTR "ETN"     ; RETN.
  DB $40+4,$45   ; Shared: ED.
  ISTR "L"       ; RL.
  DB $40+21,$10  ; Shared: shift.
  ISTR "LA"      ; RLA.
  DB $40+0,$17   ; Shared: plain.
  ISTR "LC"      ; RLC.
  DB $40+21,$00  ; Shared: shift.
  ISTR "LCA"     ; RLCA.
  DB $40+0,$07   ; Shared: plain.
  ISTR "LD"      ; RLD.
  DB $40+4,$6F   ; Shared: ED.
  ISTR "R"       ; RR.
  DB $40+21,$18  ; Shared: shift.
  ISTR "RA"      ; RRA.
  DB $40+0,$1F   ; Shared: plain.
  ISTR "RC"      ; RRC.
  DB $40+21,$08  ; Shared: shift.
  ISTR "RCA"     ; RRCA.
  DB $40+0,$0F   ; Shared: plain.
  ISTR "RD"      ; RRD.
  DB $40+4,$67   ; Shared: ED.
  ISTR "ST"      ; RST.
  DB 1           ; 1 form.

; RST p

  DB $5B,$00,$C7
  DB 0           ; The end of R's.

MNLS:
  ISTR "UB"      ; SUB.
  DB $40+8,$10   ; Shared: ALU.
  ISTR "BC"      ; SBC.
  DB 3           ; 3 forms.

; SBC A,r

  DB $02,$21,$98

; SBC A,n

  DB $02,$15,$DE

; SBC HL,rr

  DB $0F,$E4,$42
  ISTR "CF"      ; SCF.
  DB $40+0,$37   ; Shared: plain.
  ISTR "ET"      ; SET.
  DB $40+25,$C0  ; Shared: bit.
  ISTR "LA"      ; SLA.
  DB $40+21,$20  ; Shared: shift.
  ISTR "RA"      ; SRA.
  DB $40+21,$28  ; Shared: shift.
  ISTR "RL"      ; SRL.
  DB $40+21,$38  ; Shared: shift.
  DB 0           ; The end of S's.

MNLX:
  ISTR "OR"      ; XOR.
  DB $40+8,$28   ; Shared: ALU.

; The end of X's, and of the letters
; no name starts with.

MNLZ:     DB    0

; The shared lists, each a count and its
; forms, with the opcode's bits that
; vary left 0: added from the entry.

ShForms:

; 0, plain: no operand.

  DB 1
  DB $00,$00,$00

; 4, ED: no operand, ED.

  DB 1
  DB $00,$80,$00

; 8, ALU: the ALU's four.

  DB 4

; op A,r

  DB $02,$21,$80

; op r

  DB $21,$00,$80

; op A,n

  DB $02,$15,$C6

; op n

  DB $15,$00,$C6

; 21, shift: a rotate or shift.

  DB 1

; op r

  DB $A1,$00,$00

; 25, bit: BIT, RES and SET.

  DB 1

; op b,r

  DB $DA,$21,$00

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
