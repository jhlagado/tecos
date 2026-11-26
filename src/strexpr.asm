; The functions the expression parser
; lowers at their closing bracket: LEN,
; STR$, VAL, ASC, CHR$, LEFT$, RIGHT$,
; MID$, STRING$, INP, PEEK, FRE and
; POS. Each argument is a value in an
; evaluation slot, and the result
; replaces the first argument. Each
; selects the strings module, which
; holds most of their helpers. A numeric
; argument that must be a byte is made
; a checked one as it ends, by XPARGCV.

; Their tokens: B8h FRE, B9h POS, C2h
; PEEK, C3h LEN, C4h STR$, C5h VAL, C6h
; ASC, C7h CHR$, C8h LEFT$, C9h RIGHT$,
; CAh MID$, CEh INP and D1h STRING$.

; The parser's callback for function A
; at its closing bracket, with XPARN
; arguments in the top slots. Status A
; as XPREDUCE gives it: 0 done, 1 the
; wrong count (SYNTAX) or 2 a string
; made in a DEF body (not implemented).
; A wrong type is TYPE MISMATCH, which
; ends compiling. IX, IY and the
; alternates survive.

XPSFN:
  call XSAVE     ; callback ABI
  ld (XPGOP),a   ; the function
  cp $DB         ; VARPTR
  jp z,XPSFVAR
  cp $C4         ; STR$ makes a string
  jr z,XPSFALC
  cp $CE         ; INP makes none
  jr z,XPSFOK
  cp $C7         ; nor any below CHR$
  jr c,XPSFOK

XPSFALC:
  ld a,(FNMODE)
  or a           ; a DEF body may not
  ld a,2         ; make strings
  jp nz,XPCBRET

XPSFOK:
  ld a,(XPGOP)
  cp $CE         ; INP
  jp z,XPSFINP
  cp $C2         ; PEEK
  jp z,XPSFPEK
  cp $B8         ; FRE
  jp z,XPSFFRE
  cp $B9         ; POS
  jp z,XPSFPOS
  cp $D1         ; STRING$
  jp z,XPSFSTG
  cp 222         ; HEX$, DEh
  jp z,XPSFHEX

; LEN to MID$ take their rules from
; XPSFTAB.

  sub $C3        ; from LEN
  ld c,a
  ld b,0
  ld hl,XPSFTAB
  add hl,bc
  add hl,bc      ; two bytes each
  ld a,(hl)      ; argument types
  ld (XPSFBIT),a
  inc hl         ; least count
  ld a,(XPARN)
  cp (hl)        ; too few?
  jp c,XPSFBAD
  ld d,a         ; D = arguments
  ld a,(XPGOP)
  cp $CA         ; MID$ allows one more
  ld a,(hl)
  jr nz,XPSFMAX
  inc a

XPSFMAX:
  cp d           ; too many?
  jp c,XPSFBAD

; Bit k of XPSFBIT is 1 when argument k
; must be a string.

  ld a,(XPDEPTH)
  sub d          ; the first argument
  ld (XPSFS),a
  ld c,a         ; C = its slot
  ld b,d         ; B = to check

XPSFTY:
  push bc
  ld a,c
  call xpTyGetF  ; its type
  ld c,a
  ld a,(XPSFBIT)
  ld b,a
  and 1          ; the type wanted
  cp c
  jp nz,TYPERR
  ld a,b
  rrca           ; the next bit
  ld (XPSFBIT),a
  pop bc
  inc c          ; the next argument
  djnz XPSFTY
  call SETGO     ; transfer for errors
  ld (MODSTR),a  ; and this one

; XPARGCV has already made each numeric
; argument a checked byte.

  ld a,(XPGOP)
  cp $C4         ; STR$
  jp z,XPSFSTR
  cp $C5         ; VAL
  jp z,XPSFVAL
  ld a,(XPSFS)
  call XPSLOTV   ; its slot
  rst $28        ; LD HL,first slot
  ld a,(XPGOP)
  cp $C8         ; LEN, ASC or CHR$?
  jr c,XPSFONE

; LEFT$, RIGHT$ and MID$: DE is the next
; slot and A the mode SR_SUB takes.

  ld a,$11       ; LD DE,second slot
  rst $08
  ld de,(XPVALADR)
  ld hl,5        ; one slot on
  add hl,de
  ex de,hl
  rst $10
  ld a,$3E       ; LD A,mode
  rst $08
  ld a,(XPGOP)
  sub $C8        ; LEFT$ 0, RIGHT$ 1
  cp 2           ; MID$?
  jr c,XPSFMD
  ld a,(XPARN)
  cp 3           ; with a length: 2
  ld a,2
  jr z,XPSFMD
  inc a          ; to the end: 3

XPSFMD:
  rst $08
  ld de,SR_SUB
  jr XPSFCALL

XPSFONE:
  ld de,SR_SLN
  cp $C3         ; LEN
  jr z,XPSFCALL
  ld de,SR_ASC
  cp $C6         ; ASC
  jr z,XPSFCALL
  ld de,SR_CHR   ; CHR$

; CALL entry DE of the strings module.

XPSFCALL:
  ld hl,(NOUTSTR)
  call CALLREL   ; relocated entry

; Publish the first slot as the result,
; with its type.

XPSFRES:
  ld a,(XPSFS)
  call XPSLOTV   ; its slot
  ld a,(XPGOP)
  cp $C3         ; LEN is a number
  jr z,XPSFNUM
  cp $C5         ; so is VAL
  jr z,XPSFNUM
  cp $C6         ; and ASC
  jr z,XPSFNUM
  cp $CE         ; and INP
  jr z,XPSFNUM
  cp $C3         ; PEEK, FRE, POS
  jr c,XPSFNUM
  ld a,1         ; the rest are strings
  jr XPSFPUB

XPSFNUM:
  xor a

XPSFPUB:
  call XPPUBT    ; publish the result
  jp XPCBOK      ; success

XPSFBAD:
  jp XPCBSYN     ; status 1, SYNTAX

; STRING$(n,c): a count, then a code or
; a string. A numeric count or code is
; already a checked byte.

XPSFSTG:
  ld a,2         ; two arguments
  call XPSFARG   ; A = the count's type
  jp nz,TYPERR
  ld a,(XPSFS)
  inc a          ; the character
  call xpTyGetF  ; a string or a code
  push af
  ld a,(XPSFS)
  call XPSLOT    ; DE = the count
  rst $28        ; LD HL,count
  ld hl,5        ; one slot on
  add hl,de      ; the character
  ex de,hl
  call LDDEW     ; LD DE,character
  ld a,$3E       ; LD A,its type
  rst $08
  pop af
  rst $08        ; 1 for a string
  ld de,SR_STG
  jr XPSFCALL

; INP(p): the byte at Z80 port p.

XPSFINP:
  ld a,1         ; one argument
  call XPSFARG
  jp nz,TYPERR
  ld a,(XPSFS)
  call XPSLOT    ; DE = the port
  rst $28        ; LD HL,slot

; Emit LD C,(HL) and IN A,(C).

  rst $18
  DB 3,$4E,$ED,$78

XPSFBYT:
  ld de,SR_BYT   ; the byte as f32
  jp XPSFCALL

; PEEK(a): the byte at address a.

XPSFPEK:
  ld a,1         ; one argument
  call XPSFARG
  jp nz,TYPERR
  call SELCV     ; the conversions
  ld a,(XPSFS)
  call XPSLOT    ; DE = the address
  push de
  rst $28        ; LD HL,slot

; Emit LD D,H, LD E,L and CALL F32ADR,
; which makes the slot an address word.

  rst $18
  DB 3,$54,$5D,$CD
  ld de,I6_ADR
  call I16WORD   ; its address
  pop de
  ld a,$2A       ; LD HL,(slot)
  call EMITW

; Emit LD A,(HL), LD HL,slot.

  rst $18
  DB 2,$7E,$21
  rst $10
  jp XPSFBYT     ; the byte functions

; POS(x): PRINT's column. x is ignored.

XPSFPOS:
  ld a,1         ; one argument
  call XPSFARG
  ld a,$3A       ; LD A,(column)
  ld de,RT_COL
  call EMITRT
  ld a,(XPSFS)
  call XPSLOT    ; DE = its slot
  rst $28        ; LD HL,slot
  jp XPSFBYT     ; the byte functions

; FRE(x): the free bytes between the
; arrays and the strings. x is ignored.

XPSFFRE:
  ld a,1         ; one argument
  call XPSFARG
  ld a,$2A       ; LD HL,(string low)
  ld de,RT_CTX+12
  call EMITRT

; Emit LD DE,(array end), a two-byte
; opcode.

  rst $18
  DB 2,$ED,$5B
  ld de,RT_CTX+10
  call RTWORD    ; the array end

; Emit OR A, SBC HL,DE.

  rst $18
  DB 3,$B7,$ED,$52
  ld a,(XPSFS)
  call XPSLOT    ; DE = its slot
  call LDDEW     ; LD DE,slot
  ld a,$CD       ; CALL GOWORDF, the
  ld de,GOWRDF   ; word HL as f32
  call EMITGO
  jp XPSFRES

; Require A arguments, the first at
; XPDEPTH less A, which goes in XPSFS.
; Select the strings module and return
; the first one's type, Z for a number.
; A wrong count drops this return and
; gives the parser status 1 from XPSFN.
; Main registers change.

XPSFARG:
  ld b,a         ; arguments wanted
  ld a,(XPARN)
  cp b           ; the right count?
  jr z,XPSFAOK
  pop af         ; drop the return
  jp XPSFBAD

XPSFAOK:
  ld a,(XPDEPTH)
  sub b          ; the first
  ld (XPSFS),a
  call SETGO     ; transfer for errors
  ld (MODSTR),a  ; and this one
  ld a,(XPSFS)
  call xpTyGetF
  or a           ; Z: a number
  ret

; STR$: format the number as PRINT does,
; without the trailing space, and make
; it a string. The text stays in the
; formatter's work, outside string
; space, as SR_MAKE requires.

XPSFSTR:
  ld a,1         ; the formatter
  ld (MODNUM),a
  ld a,(XPSFS)
  call XPSLOT    ; DE = the slot
  rst $28        ; LD HL,slot
  ld a,$CD       ; CALL the formatter
  rst $08
  push de        ; the slot
  ld de,(NOUTFMT)
  rst $10

; LD DE,slot and CALL ST_MAKE make the
; digits a string. HEX$ shares this.

XPSFMK:
  pop de
  call LDDEW     ; LD DE,slot
  ld hl,(NOUTSTR)
  ld de,SR_MAKE
  call CALLREL   ; relocated entry
  jp XPSFRES

; HEX$(n): CALL F32HEX with HL at the
; slot, which gives the digits and
; their count, then LD DE,slot and CALL
; ST_MAKE, as STR$ does.

XPSFHEX:
  ld a,1         ; one argument
  call XPSFARG   ; Z: it is a number
  jp nz,TYPERR
  ld a,64+8+4    ; the conversions
  call XPSELECT
  ld a,(XPSFS)
  call XPSLOT    ; DE = the slot
  rst $28        ; LD HL,slot
  push de
  ld hl,(NOUTI16)
  ld de,I6_HEX
  call CALLREL   ; CALL F32HEX
  jr XPSFMK      ; then as STR$

; VAL: parse the string's bytes into the
; same slot, with the program's copy of
; the decimal kernel.

XPSFVAL:
  ld a,1         ; the parser module
  ld (MODVAL),a
  ld a,(XPSFS)
  call XPSLOT    ; DE = the slot
  ld a,$2A       ; LD HL,(slot+1)
  rst $08
  inc de         ; its address field
  rst $10
  dec de
  ld a,$3A       ; LD A,(slot)
  call EMITW

; Emit LD B,A, LD DE,slot.

  rst $18
  DB 2,$47,$11
  rst $10
  ld a,$0E       ; LD C,0: ASCII signs
  rst $08
  xor a          ; its operand
  rst $08
  ld hl,(NOUTVAL)
  ld de,DV_DEC
  call CALLREL   ; relocated entry
  jp XPSFRES

; LEN to MID$: the argument type bits
; and least argument count of each.

XPSFTAB:
  DB 1,1,0,1,1,1,1,1,0,1,1,2,1,2,1,2

; The parser's callback at each
; argument's end in function A. A
; numeric argument of any but STR$,
; PEEK, FRE and POS becomes a checked
; byte at once, before the next
; argument is evaluated, as the
; reference does. Status A as XPREDUCE
; gives it. IX, IY and the alternates
; survive.

XPARGCV:
  call XSAVE     ; callback ABI
  cp $C4         ; STR$ keeps its f32
  jr z,XPACVOK
  cp $DB         ; as VARPTR does
  jr z,XPACVOK
  cp 222         ; and HEX$, DEh
  jr z,XPACVOK
  cp $C3         ; so do PEEK, FRE, POS
  jr c,XPACVOK
  ld a,(XPDEPTH)
  dec a          ; the argument
  push af
  call xpTyGetF
  or a           ; numeric?
  jr nz,XPACVS
  call SELCV     ; the conversions
  pop af
  call XPBYTE    ; to a checked byte
  jr XPACVOK

XPACVS:
  pop af         ; a string stays

XPACVOK:
  jp XPCBOK      ; success

; Emit the checked byte conversion of
; slot A: F32I16 in place, then ILLEGAL
; QUANTITY unless its high byte is 0.
; The caller selects the conversions.
; Main registers change.

XPBYTE:
  call XPSLOT    ; DE = its payload
  rst $28        ; LD HL,slot

; Emit LD D,H, LD E,L, CALL F32I16.

  rst $18
  DB 3,$54,$5D,$CD
  push de        ; slot
  ld de,I6_TOI
  call I16WORD   ; its address
  pop de
  ld a,$3A       ; LD A,(slot+1)
  rst $08
  inc de         ; its high byte
  rst $10

; Emit OR A, JP NZ,quantity error.

  rst $18
  DB 2,$B7,$C2
  ld de,(NOUTERR)
  jp WORDOUT

; Return carry when token A starts a
; function call: FN, INKEY$, ERR, ERL,
; a unary numeric function, LEN to
; MID$, INP, STRING$, PEEK, FRE or POS.
; A survives.

ISFUNC:
  call INSET     ; FN, INKEY$, ERR, ERL
  DB 5,$A5,$CD,$D3,$D4,$D9
  jr z,ISFYES    ; or REG
  call ISUNFN    ; a unary function?
  ret c

; Return carry when token A is a
; function whose arguments XPSFUNC
; takes: LEN to MID$, PEEK, VARPTR, FRE,
; POS, INP, STRING$ or HEX$. A
; survives.

ISSFN:
  call INSET     ; PEEK, VARPTR, FRE,
  DB 7,$C2,$DB,$B8,$B9,$CE,$D1,222
  jr z,ISFYES    ; POS, INP, STRING$
  cp $C3         ; before LEN
  jr c,ISFNO
  cp $CB         ; carry: LEN to MID$
  ret

; Return Z when A is one of the bytes
; listed after the CALL: a count, then
; the bytes. Returns past the list. A,
; BC, DE and HL survive.

INSET:
  ex (sp),hl     ; HL = the list
  push bc
  ld c,(hl)      ; its count
  ld b,0
  inc hl
  push hl        ; its first byte
  add hl,bc      ; past it
  ex (sp),hl     ; the return address
  cpir           ; Z: found
  pop hl         ; the return
  pop bc
  ex (sp),hl     ; HL as it was
  ret

ISFNO:
  or a           ; no carry
  ret

; Return carry when token A is a unary
; numeric function: SGN, INT and ABS, or
; SQR to ATN. A survives.

ISUNFN:
  cp $B4         ; before SGN
  jr c,ISFNO
  cp $B7         ; SGN, INT or ABS
  jr c,ISFYES
  cp $BA         ; before SQR
  jr c,ISFNO
  cp $C2         ; SQR to ATN
  ret

ISFYES:
  scf            ; a function
  ret
