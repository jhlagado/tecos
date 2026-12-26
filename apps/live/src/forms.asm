; The Z80 instruction forms, for the
; listing and the encoder.
;
; Prefix groups: none, CB, ED, DD, FD,
; DD CB, FD CB. A form is the opcode,
; the mnemonic, then two operands, 0 for
; none. The Editor uses G0Pool for ED
; too. The CB, DD CB and FD CB rows are
; made by rule (cbRow), from FMRLC,
; FMN0, FMN1 and CbRegs; so is all of
; the first (g0Row), and the DD and FD
; groups from it (grRow), FD's with IY's
; operands for IX's (opMap). Operand
; markers: 1 word, 2 byte, 3 relative, 4
; signed displacement. Texts end in a
; character with bit 7 set: strNth finds
; one by number.

FMMNN     EQU   67
FMOPN     EQU   53
FMIX      EQU   48
FMOPIX    EQU   50
FMOPIY    EQU   53
FMRST     EQU   29
FMIM      EQU   47
FMBIT     EQU   42
FMRES     EQU   43
FMSET     EQU   44
FMJP      EQU   26
FMCALL    EQU   27
FMRLC     EQU   35
FMN0      EQU   24
FMN1      EQU   38
FMLD      EQU   1
FMHALT    EQU   16
FMOPA     EQU   4
FMOPN8    EQU   6
FMHL      EQU   9
FMHLI     EQU   23
FMALU2    EQU   11  ; ALU ops with A,
                    ; first.

; Five families of eight operands by y:
; R, CC, RP, RP2 and RST. R is CbRegs,
; B C D E H L (HL) A.

G0Fam:

CbRegs:
  DB 5,10,14,15,18,20,23,4
  DB 16,19,21,10,29,32,34,36
  DB 1,1,12,12,9,9,22,22
  DB 1,1,12,12,9,9,7,7
  DB 24,25,27,28,31,33,35,37

AluMn:           ; ADD ADC SUB SBC AND
                 ; XOR OR CP
  DB 6,17,18,19,20,21,22,23

; x 0 then x 3, by z: the kind in the
; top two bits and the first row. Kind 0
; is one row for every y, 1 two rows by
; q, 2 eight rows by y and 3 a row for
; q 0 then four by p.

G0Slot:
  DB $80,$48,$8A,$52,$14,$15,$16,$97,$1F
  DB $E0,$25,$A6,$2E,$EF,$27,$34

G0Pool:          ; Mnemonic, two
                 ; operands.
  DB $00,$00,$00
  DB $05,$07,$08
  DB $08,$0B,$00
  DB $0A,$0B,$00
  DB $0A,$10,$0B
  DB $0A,$13,$0B
  DB $0A,$15,$0B
  DB $0A,$0A,$0B
  DB $01,$F2,$02
  DB $06,$09,$F2
  DB $01,$03,$04
  DB $01,$04,$03
  DB $01,$0D,$04
  DB $01,$04,$0D
  DB $01,$11,$09
  DB $01,$09,$11
  DB $01,$11,$04
  DB $01,$04,$11
  DB $02,$F2,$00
  DB $03,$F2,$00
  DB $02,$F0,$00
  DB $03,$F0,$00
  DB $01,$F0,$06
  DB $04,$00,$00
  DB $07,$00,$00
  DB $09,$00,$00
  DB $0B,$00,$00
  DB $0C,$00,$00
  DB $0D,$00,$00
  DB $0E,$00,$00
  DB $0F,$00,$00
  DB $18,$F1,$00
  DB $19,$F3,$00
  DB $18,$00,$00
  DB $1F,$00,$00
  DB $1A,$17,$00
  DB $01,$16,$09
  DB $1A,$F1,$02
  DB $1A,$02,$00
  DB $FF,$00,$00
  DB $1E,$1A,$04
  DB $20,$04,$1A
  DB $05,$1E,$09
  DB $05,$0C,$09
  DB $21,$00,$00
  DB $22,$00,$00
  DB $1B,$F1,$02
  DB $1C,$F3,$00
  DB $1B,$02,$00
  DB $FF,$00,$00
  DB $FF,$00,$00
  DB $FF,$00,$00
  DB $1D,$F4,$00

%IF LIVEX+SAVE

FMG2N     EQU   56  ; ED's rows, by
                    ; opcode.

FmG2:
  DB $40,$20,$05,$2D,$41,$1E,$2D,$05,$42
  DB $13,$09,$01,$43,$01,$11,$01
  DB $44,$2D,$00,$00,$45,$2E,$00,$00,$46
  DB $2F,$18,$00,$47,$01,$2E,$04
  DB $48,$20,$0A,$2D,$49,$1E,$2D,$0A,$4A
  DB $11,$09,$01,$4B,$01,$01,$11
  DB $4D,$30,$00,$00,$4F,$01,$2F,$04,$50
  DB $20,$0E,$2D,$51,$1E,$2D,$0E
  DB $52,$13,$09,$0C,$53,$01,$11,$0C,$56
  DB $2F,$26,$00,$57,$01,$04,$2E
  DB $58,$20,$0F,$2D,$59,$1E,$2D,$0F,$5A
  DB $11,$09,$0C,$5B,$01,$0C,$11
  DB $5E,$2F,$27,$00,$5F,$01,$04,$2F,$60
  DB $20,$12,$2D,$61,$1E,$2D,$12
  DB $62,$13,$09,$09,$67,$31,$00,$00,$68
  DB $20,$14,$2D,$69,$1E,$2D,$14
  DB $6A,$11,$09,$09,$6F,$32,$00,$00,$72
  DB $13,$09,$16,$73,$01,$11,$16
  DB $78,$20,$04,$2D,$79,$1E,$2D,$04,$7A
  DB $11,$09,$16,$7B,$01,$16,$11
  DB $A0,$33,$00,$00,$A1,$34,$00,$00,$A2
  DB $35,$00,$00,$A3,$36,$00,$00
  DB $A8,$37,$00,$00,$A9,$38,$00,$00,$AA
  DB $39,$00,$00,$AB,$3A,$00,$00
  DB $B0,$3B,$00,$00,$B1,$3C,$00,$00,$B2
  DB $3D,$00,$00,$B3,$3E,$00,$00
  DB $B8,$3F,$00,$00,$B9,$40,$00,$00,$BA
  DB $41,$00,$00,$BB,$42,$00,$00
%ELSE

  DB $20,$F0,$2D
  DB $1E,$2D,$F0
  DB $13,$09,$F2
  DB $01,$11,$F2
  DB $2D,$00,$00
  DB $2E,$00,$00
  DB $2F,$18,$00
  DB $01,$2E,$04
  DB $11,$09,$F2
  DB $01,$F2,$11
  DB $30,$00,$00
  DB $01,$2F,$04
  DB $2F,$26,$00
  DB $01,$04,$2E
  DB $2F,$27,$00
  DB $01,$04,$2F
  DB $31,$00,$00
  DB $32,$00,$00

EdSlot:
  DB 53,54,55,56,57,58,59,60,53,54,61,62
  DB 39,63,39,64
  DB 53,54,55,56,39,39,65,66,53,54,61,62
  DB 39,39,67,68
  DB 53,54,55,39,39,39,39,69,53,54,61,39
  DB 39,39,39,70
  DB 39,39,55,56,39,39,39,39,53,54,61,62
  DB 39,39,39,39
FMLDI     EQU   51
%ENDIF
%IF LIVEX+EDITOR

FmMnem:
  DB "NO",208
  DB "L",196
  DB "IN",195
  DB "DE",195
  DB "RLC",193
  DB "E",216
  DB "AD",196
  DB "RRC",193
  DB "DJN",218
  DB "RL",193
  DB "J",210
  DB "RR",193
  DB "DA",193
  DB "CP",204
  DB "SC",198
  DB "CC",198
  DB "HAL",212
  DB "AD",195
  DB "SU",194
  DB "SB",195
  DB "AN",196
  DB "XO",210
  DB "O",210
  DB "C",208
  DB "RE",212
  DB "PO",208
  DB "J",208
  DB "CAL",204
  DB "PUS",200
  DB "RS",212
  DB "OU",212
  DB "EX",216
  DB "I",206
  DB "D",201
  DB "E",201
  DB "RL",195
  DB "RR",195
  DB "R",204
  DB "R",210
  DB "SL",193
  DB "SR",193
  DB "SR",204
  DB "BI",212
  DB "RE",211
  DB "SE",212
  DB "NE",199
  DB "RET",206
  DB "I",205
  DB "RET",201
  DB "RR",196
  DB "RL",196
  DB "LD",201
  DB "CP",201
  DB "IN",201
  DB "OUT",201
  DB "LD",196
  DB "CP",196
  DB "IN",196
  DB "OUT",196
  DB "LDI",210
  DB "CPI",210
  DB "INI",210
  DB "OTI",210
  DB "LDD",210
  DB "CPD",210
  DB "IND",210
  DB "OTD",210
  DB "D",194
  DB "D",215
%ENDIF

FmOper:          ; Operand 1 is the
                 ; first.
  DB "B",195
  DB 129
  DB "(BC",169
  DB 193
  DB 194
  DB 130
  DB "A",198
  DB "AF",167
  DB "H",204
  DB 195
  DB 131
  DB "D",197
  DB "(DE",169
  DB 196
  DB 197
  DB "N",218
  DB "(",1,169
  DB 200
  DB 218
  DB 204
  DB "N",195
  DB "S",208
  DB "(HL",169
  DB 176
  DB 184
  DB "(",2,169
  DB "1",182
  DB "2",180
  DB "P",207
  DB "(SP",169
  DB "3",178
  DB "P",197
  DB "4",176
  DB 208
  DB "4",184
  DB 205
  DB "5",182
  DB 177
  DB 178
  DB 179
  DB 180
  DB 181
  DB 182
  DB 183
  DB "(C",169
  DB 201
  DB 210
  DB "I",216
  DB "(IX",4,169
  DB "(IX",169
  DB "I",217
  DB "(IY",4,169
  DB "(IY",169
%IF LIVEX+EDITOR

; The class of each operand: 1 keyword,
; 2 value, 3 (value), 4 (IX+d), 5
; (IY+d), 6 a number as a keyword.

FmOpCl:
  DB 1,2,1,1,1,2,1,1,1,1,2,1,1,1,1,1
  DB 3,1,1,1,1,1,1,6,6,3,6,6,1,1,6,1
  DB 6,1,6,1,6,6,6,6,6,6,6,6,1,1,1,1
  DB 4,1,1,5,1
%ENDIF
