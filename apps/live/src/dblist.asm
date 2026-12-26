; Add A to HL.
; In A, HL. Out HL. Keeps BC, DE.

addA:
  add a,l        ; Low.
  ld l,a         ; Kept.
  ret nc         ; No carry.
  inc h          ; Carry.
  ret            ; Return.

; Format the instruction at LsAt through
; putc, or one DB byte when it is no
; instruction. Code and its detail send
; putc into an LCD row.

stCode:
  ld hl,(LsAt)   ; Its first byte.
  ld a,(hl)      ; Only after DD, ED
  and $CF        ; or FD may bytes be
  cp $CD         ; no instruction;
  jr nz,.is      ; CD passes too.
  call tDecode   ; Is it one?
  jr c,stDb1     ; Not one.
  ld hl,(LsAt)   ; Again.

.is:
  xor a          ; Printed:
  call decode    ; its length in A.
  jr stPast      ; On.

; DB of the one byte at LsAt.

stDb1:
  call say
  ISTR "DB "
  ld hl,(LsAt)   ; The byte.
  ld a,(hl)      ; It.
  call hex2      ; As xx.
  ld a,1         ; One byte.

; Move LsAt past A bytes.
; In A.

stPast:
  ld hl,(LsAt)   ; The address.
  call addA      ; Plus A.
  ld (LsAt),hl   ; Kept.
  ret            ; Return.

; The listing's operand values: labels
; by value, distances and numbers; and
; the tables of names and of operands
; by y.

; Print the 16-bit value DE, which
; DecVal holds too, of an operand of the
; statement at LsAt, unless QUIET: a
; value that a global label has prints
; as the label, whether an immediate,
; (nn) or a target; anything else as a
; number. A jump or call target with no
; label and within a JR's reach of the
; instruction, -126 to +129, shows that
; distance in decimal from $: JR $-2,
; DJNZ $-8, JP $-1 or CALL $+44. A
; distance of 0 is $.
; In B, DE. Keeps BC, HL.

; The operand's word in HL. Carry when
; the instruction can go there: flows
; 1 to 8 have a target.

decTo:
  ld hl,(DecVal)
  ld a,(DecFlow)
  dec a
  cp 8
  ret

wide:
  bit 4,b        ; QUIET?
  ret nz         ; Yes.
  push hl        ; Keep the bytes.
  ex de,hl       ; The value:
  call fldName
  jr nc,.done    ; Named.
  call decTo
  jr nc,.num     ; Not one.
  push hl        ; Keep it.
  ld de,(LsAt)

; The carry from the test takes one
; more.

  sbc hl,de      ; Its distance, less 1,
  ld de,127      ; from 126
  add hl,de      ; behind.
  ld a,h         ; Past a JR's
  or a           ; reach?
  ld a,l         ; The distance.
  pop hl         ; The value.
  jr nz,.hex     ; Past it.
  sub 126        ; Carry: behind.
  push af        ; Keep both.
  ld a,'$'       ; From $.
  call putc
  pop af         ; The distance.
  pop hl         ; The bytes.
  ret z          ; $ itself.
  jp sgn         ; Sign and size.

.num:
  ld a,(DecKind)
  cp K_NN        ; Only nn can be
  scf            ; decimal.
  jr nz,.hex
  call numOut
  jr .done

.hex:
  call hex4      ; As xxxx.

.done:
  pop hl         ; The bytes.
  ret            ; Return.

; Print string A, from 1, of the table
; at HL: each ends with bit 7 set. B is
; its length. istr prints the string at
; HL, adding its length to B, and HL
; ends past it.
; In A, HL. Out B.

tabStr:
  ld b,a         ; The number.

; This one?

.find:
  dec b          ; Counted.
  jr z,istr      ; Yes.

; Past one.

.skip:
  bit 7,(hl)     ; Its last?
  inc hl         ; Next.
  jr z,.skip     ; No.
  jr .find       ; The next.

; Print it.

istr:
  ld a,(hl)      ; One character.
  inc hl         ; Next.
  push af        ; Keep it.
  and $7F        ; Without the mark.
  call putc      ; Printed.
  pop af         ; The mark?
  rla            ; In carry.
  jr nc,istr     ; Not the last.
  ret            ; Done.

; Lists indexed by y, which give fixed
; operand numbers. The origin, Area, is
; four bytes before the condition list,
; which JR reads from y = 4. A value of
; 37 or more gives no operand, so LAluA
; (the tail of Lx) runs on into MnTab,
; whose characters are all above 37.
; Two codes may name one list from
; different y.

; NZ Z NC C PO PE P M

LCc:      DB    27,28,29,3,30,31,32,33
Area      EQU   LCc-4

; B C D E H L (HL) A

Lr:       DB    2,3,4,5,6,7,15,1

; BC DE HL SP, by y

LRp:      DB    19,19,18,18,12,12,20,20

; BC DE HL AF, by even y; 0 for OUT

LRp2:     DB    19,36,18,0,12,0,21

; I R, by y 0-1 and 2-3

LIr:      DB    34,35

; (BC) (DE) HL, by y; A A from LAluA

Lx:       DB    25,25,26,26,12,12

; A for ADD ADC SBC; 37 up is none.
; MnTab follows.

LAluA:    DB    1,1,37,1

; Mnemonics, 1 to 68, each ending with
; bit 7 set, the commonest first, since
; tabStr passes those before one to
; reach it. ADD to CP and the names from
; RLC on are runs an opcode's y picks
; from, in y's order.

MnTab:
  ISTR "LD"      ; 1.
  ISTR "JP"      ; 2.
  ISTR "CALL"    ; 3.
  ISTR "JR"      ; 4.
  ISTR "RET"     ; 5.
  ISTR "PUSH"    ; 6.
  ISTR "POP"     ; 7.
  ISTR "INC"     ; 8.
  ISTR "DEC"     ; 9.
  ISTR "ADD"     ; 10.
  ISTR "ADC"     ; 11.
  ISTR "SUB"     ; 12.
  ISTR "SBC"     ; 13.
  ISTR "AND"     ; 14.
  ISTR "XOR"     ; 15.
  ISTR "OR"      ; 16.
  ISTR "CP"      ; 17.
  ISTR "DJNZ"    ; 18.
  ISTR "EX"      ; 19.
  ISTR "IN"      ; 20.
  ISTR "OUT"     ; 21.
  ISTR "RST"     ; 22.
  ISTR "NOP"     ; 23.
  ISTR "HALT"    ; 24.
  ISTR "EXX"     ; 25.
  ISTR "DI"      ; 26.
  ISTR "EI"      ; 27.
  ISTR "NEG"     ; 28.
  ISTR "IM"      ; 29.
  ISTR "BIT"     ; 30.
  ISTR "RES"     ; 31.
  ISTR "SET"     ; 32.
  ISTR "RLC"     ; 33.
  ISTR "RRC"     ; 34.
  ISTR "RL"      ; 35.
  ISTR "RR"      ; 36.
  ISTR "SLA"     ; 37.
  ISTR "SRA"     ; 38.
  ISTR "SLL"     ; 39.
  ISTR "SRL"     ; 40.
  ISTR "RLCA"    ; 41.
  ISTR "RRCA"    ; 42.
  ISTR "RLA"     ; 43.
  ISTR "RRA"     ; 44.
  ISTR "DAA"     ; 45.
  ISTR "CPL"     ; 46.
  ISTR "SCF"     ; 47.
  ISTR "CCF"     ; 48.
  ISTR "RETN"    ; 49.
  ISTR "RETI"    ; 50.
  ISTR "RRD"     ; 51.
  ISTR "RLD"     ; 52.
  ISTR "LDI"     ; 53.
  ISTR "LDD"     ; 54.
  ISTR "LDIR"    ; 55.
  ISTR "LDDR"    ; 56.
  ISTR "CPI"     ; 57.
  ISTR "CPD"     ; 58.
  ISTR "CPIR"    ; 59.
  ISTR "CPDR"    ; 60.
  ISTR "INI"     ; 61.
  ISTR "IND"     ; 62.
  ISTR "INIR"    ; 63.
  ISTR "INDR"    ; 64.
  ISTR "OUTI"    ; 65.
  ISTR "OUTD"    ; 66.
  ISTR "OTIR"    ; 67.
  ISTR "OTDR"    ; 68.

; Fixed operands, 1 to 36, each ending
; with bit 7 set. The index forms of H,
; L, HL and (HL) follow them, IX's then
; IY's.

FxTab:
  ISTR "A"       ; 1.
  ISTR "B"       ; 2.
  ISTR "C"       ; 3.
  ISTR "D"       ; 4.
  ISTR "E"       ; 5.
  ISTR "H"       ; 6.
  ISTR "L"       ; 7.
  ISTR "IXH"     ; 8.
  ISTR "IXL"     ; 9.
  ISTR "IYH"     ; 10.
  ISTR "IYL"     ; 11.
  ISTR "HL"      ; 12.
  ISTR "IX"      ; 13.
  ISTR "IY"      ; 14.
  ISTR "(HL)"    ; 15.
  ISTR "(IX)"    ; 16.
  ISTR "(IY)"    ; 17.
  ISTR "DE"      ; 18.
  ISTR "BC"      ; 19.
  ISTR "SP"      ; 20.
  ISTR "AF"      ; 21.
  ISTR "AF'"     ; 22.
  ISTR "(SP)"    ; 23.
  ISTR "(C)"     ; 24.
  ISTR "(BC)"    ; 25.
  ISTR "(DE)"    ; 26.
  ISTR "NZ"      ; 27.
  ISTR "Z"       ; 28.
  ISTR "NC"      ; 29.
  ISTR "PO"      ; 30.
  ISTR "PE"      ; 31.
  ISTR "P"       ; 32.
  ISTR "M"       ; 33.
  ISTR "I"       ; 34.
  ISTR "R"       ; 35.
  ISTR "0"       ; 36.
