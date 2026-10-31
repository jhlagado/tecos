; The instruction table. Each entry is the name with bit 7 on its last byte, a
; count of forms, or 80h plus a directive's number, then three bytes a form: the
; first class with its place in bits 5-6 and CB in bit 7, the second class with
; its place and ED in bit 7, and the opcode. Forms are tried in order, so a
; form must follow any it overlaps. Within a letter the likeliest come first.

; The first entry for each letter.
MNIDX:
	DW	MNLA		; Names starting A.
	DW	MNLB		; Names starting B.
	DW	MNLC		; Names starting C.
	DW	MNLD		; Names starting D.
	DW	MNLE		; Names starting E.
	DW	MNLH		; Names starting F.
	DW	MNLH		; Names starting G.
	DW	MNLH		; Names starting H.
	DW	MNLI		; Names starting I.
	DW	MNLJ		; Names starting J.
	DW	MNLL		; Names starting K.
	DW	MNLL		; Names starting L.
	DW	MNLN		; Names starting M.
	DW	MNLN		; Names starting N.
	DW	MNLO		; Names starting O.
	DW	MNLP		; Names starting P.
	DW	MNLR		; Names starting Q.
	DW	MNLR		; Names starting R.
	DW	MNLS		; Names starting S.
	DW	MNLX		; Names starting T.
	DW	MNLX		; Names starting U.
	DW	MNLX		; Names starting V.
	DW	MNLX		; Names starting W.
	DW	MNLX		; Names starting X.
	DW	MNLZ		; Names starting Y.
	DW	MNLZ		; Names starting Z.

; The entries.
MNTAB:
MNLA:	ISTR	"ADD"
	DB	3		; 3 forms.
	DB	$02,$21,$80	; ADD A,r
	DB	$02,$15,$C6	; ADD A,n
	DB	$03,$64,$09	; ADD HL,rr
	ISTR	"AND"
	DB	4		; 4 forms.
	DB	$02,$21,$A0	; AND A,r
	DB	$21,$00,$A0	; AND r
	DB	$02,$15,$E6	; AND A,n
	DB	$15,$00,$E6	; AND n
	ISTR	"ADC"
	DB	3		; 3 forms.
	DB	$02,$21,$88	; ADC A,r
	DB	$02,$15,$CE	; ADC A,n
	DB	$0F,$E4,$4A	; ADC HL,rr
	ISTR	"ALIGN"
	DB	$85		; A directive, number 5.
MNLB:	ISTR	"BIT"
	DB	1
	DB	$DA,$21,$40	; BIT b,r
MNLC:	ISTR	"CALL"
	DB	2		; 2 forms.
	DB	$16,$00,$CD	; CALL nn
	DB	$51,$16,$C4	; CALL cc,nn
	ISTR	"CP"
	DB	4		; 4 forms.
	DB	$02,$21,$B8	; CP A,r
	DB	$21,$00,$B8	; CP r
	DB	$02,$15,$FE	; CP A,n
	DB	$15,$00,$FE	; CP n
	ISTR	"CCF"
	DB	1
	DB	$00,$00,$3F	; CCF
	ISTR	"CPD"
	DB	1
	DB	$00,$80,$A9	; CPD
	ISTR	"CPDR"
	DB	1
	DB	$00,$80,$B9	; CPDR
	ISTR	"CPI"
	DB	1
	DB	$00,$80,$A1	; CPI
	ISTR	"CPIR"
	DB	1
	DB	$00,$80,$B1	; CPIR
	ISTR	"CPL"
	DB	1
	DB	$00,$00,$2F	; CPL
	ISTR	"CSTR"
	DB	$86		; A directive, number 6.
MNLD:	ISTR	"DEC"
	DB	2		; 2 forms.
	DB	$41,$00,$05	; DEC r
	DB	$64,$00,$0B	; DEC rr
	ISTR	"DB"
	DB	$82		; A directive, number 2.
	ISTR	"DW"
	DB	$83		; A directive, number 3.
	ISTR	"DS"
	DB	$84		; A directive, number 4.
	ISTR	"DAA"
	DB	1
	DB	$00,$00,$27	; DAA
	ISTR	"DI"
	DB	1
	DB	$00,$00,$F3	; DI
	ISTR	"DJNZ"
	DB	1
	DB	$19,$00,$10	; DJNZ e
MNLE:	ISTR	"EI"
	DB	1
	DB	$00,$00,$FB	; EI
	ISTR	"EQU"
	DB	$80		; A directive, number 0.
	ISTR	"EX"
	DB	3		; 3 forms.
	DB	$06,$0F,$EB	; EX DE,HL
	DB	$0B,$0C,$08	; EX AF,AF'
	DB	$09,$03,$E3	; EX (SP),HL
	ISTR	"EXX"
	DB	1
	DB	$00,$00,$D9	; EXX
MNLH:	ISTR	"HALT"
	DB	1
	DB	$00,$00,$76	; HALT
MNLI:	ISTR	"INC"
	DB	2		; 2 forms.
	DB	$41,$00,$04	; INC r
	DB	$64,$00,$03	; INC rr
	ISTR	"IM"
	DB	3		; 3 forms.
	DB	$1C,$80,$46	; IM 0
	DB	$1D,$80,$56	; IM 1
	DB	$1E,$80,$5E	; IM 2
	ISTR	"IN"
	DB	2		; 2 forms.
	DB	$02,$18,$DB	; IN A,(n)
	DB	$54,$8A,$40	; IN r,(C)
	ISTR	"INCBIN"
	DB	$89		; A directive, number 9.
	ISTR	"IND"
	DB	1
	DB	$00,$80,$AA	; IND
	ISTR	"INDR"
	DB	1
	DB	$00,$80,$BA	; INDR
	ISTR	"INI"
	DB	1
	DB	$00,$80,$A2	; INI
	ISTR	"INIR"
	DB	1
	DB	$00,$80,$B2	; INIR
	ISTR	"ISTR"
	DB	$88		; A directive, number 8.
MNLJ:	ISTR	"JP"
	DB	3		; 3 forms.
	DB	$13,$00,$E9	; JP (HL)
	DB	$16,$00,$C3	; JP nn
	DB	$51,$16,$C2	; JP cc,nn
	ISTR	"JR"
	DB	2		; 2 forms.
	DB	$19,$00,$18	; JR e
	DB	$52,$19,$20	; JR cc,e
MNLL:	ISTR	"LD"
	DB	18		; 18 forms.
	DB	$41,$21,$40	; LD r,r
	DB	$41,$15,$06	; LD r,n
	DB	$02,$07,$0A	; LD A,(BC)
	DB	$02,$08,$1A	; LD A,(DE)
	DB	$02,$17,$3A	; LD A,(nn)
	DB	$07,$02,$02	; LD (BC),A
	DB	$08,$02,$12	; LD (DE),A
	DB	$17,$02,$32	; LD (nn),A
	DB	$02,$8D,$57	; LD A,I
	DB	$02,$8E,$5F	; LD A,R
	DB	$0D,$82,$47	; LD I,A
	DB	$0E,$82,$4F	; LD R,A
	DB	$64,$16,$01	; LD rr,nn
	DB	$03,$17,$2A	; LD HL,(nn)
	DB	$17,$03,$22	; LD (nn),HL
	DB	$64,$97,$4B	; LD rr,(nn)
	DB	$17,$E4,$43	; LD (nn),rr
	DB	$05,$03,$F9	; LD SP,HL
	ISTR	"LDD"
	DB	1
	DB	$00,$80,$A8	; LDD
	ISTR	"LDDR"
	DB	1
	DB	$00,$80,$B8	; LDDR
	ISTR	"LDI"
	DB	1
	DB	$00,$80,$A0	; LDI
	ISTR	"LDIR"
	DB	1
	DB	$00,$80,$B0	; LDIR
MNLN:	ISTR	"NEG"
	DB	1
	DB	$00,$80,$44	; NEG
	ISTR	"NOP"
	DB	1
	DB	$00,$00,$00	; NOP
MNLO:	ISTR	"OR"
	DB	4		; 4 forms.
	DB	$02,$21,$B0	; OR A,r
	DB	$21,$00,$B0	; OR r
	DB	$02,$15,$F6	; OR A,n
	DB	$15,$00,$F6	; OR n
	ISTR	"ORG"
	DB	$81		; A directive, number 1.
	ISTR	"OTDR"
	DB	1
	DB	$00,$80,$BB	; OTDR
	ISTR	"OTIR"
	DB	1
	DB	$00,$80,$B3	; OTIR
	ISTR	"OUT"
	DB	2		; 2 forms.
	DB	$18,$02,$D3	; OUT (n),A
	DB	$0A,$D4,$41	; OUT (C),r
	ISTR	"OUTD"
	DB	1
	DB	$00,$80,$AB	; OUTD
	ISTR	"OUTI"
	DB	1
	DB	$00,$80,$A3	; OUTI
MNLP:	ISTR	"PUSH"
	DB	1
	DB	$70,$00,$C5	; PUSH qq
	ISTR	"POP"
	DB	1
	DB	$70,$00,$C1	; POP qq
	ISTR	"PSTR"
	DB	$87		; A directive, number 7.
MNLR:	ISTR	"RET"
	DB	2		; 2 forms.
	DB	$00,$00,$C9	; RET
	DB	$51,$00,$C0	; RET cc
	ISTR	"RES"
	DB	1
	DB	$DA,$21,$80	; RES b,r
	ISTR	"RETI"
	DB	1
	DB	$00,$80,$4D	; RETI
	ISTR	"RETN"
	DB	1
	DB	$00,$80,$45	; RETN
	ISTR	"RL"
	DB	1
	DB	$A1,$00,$10	; RL r
	ISTR	"RLA"
	DB	1
	DB	$00,$00,$17	; RLA
	ISTR	"RLC"
	DB	1
	DB	$A1,$00,$00	; RLC r
	ISTR	"RLCA"
	DB	1
	DB	$00,$00,$07	; RLCA
	ISTR	"RLD"
	DB	1
	DB	$00,$80,$6F	; RLD
	ISTR	"RR"
	DB	1
	DB	$A1,$00,$18	; RR r
	ISTR	"RRA"
	DB	1
	DB	$00,$00,$1F	; RRA
	ISTR	"RRC"
	DB	1
	DB	$A1,$00,$08	; RRC r
	ISTR	"RRCA"
	DB	1
	DB	$00,$00,$0F	; RRCA
	ISTR	"RRD"
	DB	1
	DB	$00,$80,$67	; RRD
	ISTR	"RST"
	DB	1
	DB	$5B,$00,$C7	; RST p
MNLS:	ISTR	"SUB"
	DB	4		; 4 forms.
	DB	$02,$21,$90	; SUB A,r
	DB	$21,$00,$90	; SUB r
	DB	$02,$15,$D6	; SUB A,n
	DB	$15,$00,$D6	; SUB n
	ISTR	"SBC"
	DB	3		; 3 forms.
	DB	$02,$21,$98	; SBC A,r
	DB	$02,$15,$DE	; SBC A,n
	DB	$0F,$E4,$42	; SBC HL,rr
	ISTR	"SCF"
	DB	1
	DB	$00,$00,$37	; SCF
	ISTR	"SET"
	DB	1
	DB	$DA,$21,$C0	; SET b,r
	ISTR	"SLA"
	DB	1
	DB	$A1,$00,$20	; SLA r
	ISTR	"SRA"
	DB	1
	DB	$A1,$00,$28	; SRA r
	ISTR	"SRL"
	DB	1
	DB	$A1,$00,$38	; SRL r
MNLX:	ISTR	"XOR"
	DB	4		; 4 forms.
	DB	$02,$21,$A8	; XOR A,r
	DB	$21,$00,$A8	; XOR r
	DB	$02,$15,$EE	; XOR A,n
	DB	$15,$00,$EE	; XOR n
MNLZ:	DB	0		; No name starts Z, and the search ends.

; For classes below C_HL: the operand's kind, and its code, or FFh for any.
CLSTAB:
	DB	K_NONE,$FF	; C_NONE
	DB	K_R8,$FF	; C_R8
	DB	K_R8,7		; C_A
	DB	K_RR,2		; C_HLX
	DB	K_RR,$FF	; C_RR
	DB	K_RR,3		; C_SP
	DB	K_RR,1		; C_DE
	DB	K_MBC,$FF	; C_MBC
	DB	K_MDE,$FF	; C_MDE
	DB	K_MSP,$FF	; C_MSP
	DB	K_MC,$FF	; C_MC
	DB	K_AF,$FF	; C_AF
	DB	K_AFP,$FF	; C_AFP
	DB	K_I,$FF		; C_I
	DB	K_R,$FF		; C_R

; Operand words, likeliest first: two characters, 0 if one, and the value
; that OPER takes apart, kind in the high half.
WORDTAB:
	DB	'A',0,K_R8*16+7	; The word A.
	DB	'H','L',W_HL	; The word HL.
	DB	'D','E',W_DE	; The word DE.
	DB	'B',0,K_R8*16+0	; The word B.
	DB	'C',0,W_C	; The word C.
	DB	'B','C',W_BC	; The word BC.
	DB	'D',0,K_R8*16+2	; The word D.
	DB	'E',0,K_R8*16+3	; The word E.
	DB	'H',0,K_R8*16+4	; The word H.
	DB	'L',0,K_R8*16+5	; The word L.
	DB	'N','Z',$50	; The word NZ.
	DB	'Z',0,K_CC*16+1	; The word Z.
	DB	'N','C',$52	; The word NC.
	DB	'I','X',W_IX	; The word IX.
	DB	'I','Y',W_IY	; The word IY.
	DB	'S','P',W_SP	; The word SP.
	DB	'A','F',K_AF*16	; The word AF.
	DB	'I',0,K_I*16	; The word I.
	DB	'R',0,K_R*16	; The word R.
	DB	'M',0,K_CC*16+7	; The word M.
	DB	'P',0,K_CC*16+6	; The word P.
	DB	'P','O',$54	; The word PO.
	DB	'P','E',$55	; The word PE.
