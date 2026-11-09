; String functions in expressions:
; LEN, ASC, CHR$, LEFT$, RIGHT$, MID$
; and STRING$, with INP, PEEK, FRE and
; POS, lowered at their closing
; bracket.

; Lower string function A with XPARN
; arguments on top. A wrong count is
; SYNTAX and a wrong type TYPE MISMATCH;
; Return
; status A as XPREDUCE does.

XPSFN:
  push ix        ; callback ABI
  push iy
  exx
  push bc        ; alternate bank
  push de
  push hl
  exx
  ex af,af'
  push af        ; alternate AF
  ex af,af'
  ld (XPGOP),a   ; the function
  cp $C4         ; STR$ or VAL
  jr z,XPSFALC
  cp $CE         ; INP allocates none
  jr z,XPSFOK
  cp $C7         ; CHR$ and later
  jr c,XPSFOK

XPSFALC:
  ld a,(FNMODE)
  or a           ; a DEF body may not
  ld a,2         ; allocate strings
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
  sub $C3        ; table index
  ld c,a
  ld b,0         ; index scaled
  ld hl,XPSFTAB
  add hl,bc
  add hl,bc      ; two bytes each
  ld a,(hl)      ; argument types
  ld (XPSFBIT),a
  inc hl         ; least count
  ld a,(hl)
  or a           ; STR$ or VAL?
  ld a,2         ; not yet implemented
  jp z,XPCBRET   ; status 2
  ld a,(XPARN)
  cp (hl)        ; fewest arguments
  jp c,XPSFBAD
  ld d,a         ; D = arguments
  ld a,(XPGOP)
  cp $CA         ; MID$ allows three
  ld a,(hl)
  jr nz,XPSFMAX
  inc a          ; one more allowed

XPSFMAX:
  cp d           ; most arguments
  jp c,XPSFBAD

; Bit k of XPSFBIT is 1 when argument k
; is a string.

  ld a,(XPDEPTH)
  sub d          ; first argument
  ld (XPSFS),a
  ld c,a         ; its index
  ld b,d         ; B = to check

XPSFTY:
  push bc
  ld a,c         ; argument index
  call XPTYGET   ; its type
  ld c,a
  ld a,(XPSFBIT)
  ld b,a         ; remaining bits
  and 1          ; the type wanted
  cp c
  jp nz,TYPERR
  ld a,b
  rrca           ; next type bit
  ld (XPSFBIT),a
  pop bc         ; loop state
  inc c          ; next argument
  djnz XPSFTY
  ld a,1         ; strings selected
  ld (MODSTR),a
  ld (MODGO),a   ; errors use transfer

; XPARGCV has already made each numeric
; argument a checked byte.

  ld a,(XPGOP)
  cp $C4         ; STR$
  jp z,XPSFSTR
  cp $C5         ; VAL
  jp z,XPSFVAL
  ld a,(XPSFS)
  call XPSLOT    ; first argument
  ld (XPVALADR),de
  ld a,$21       ; LD HL,first slot
  call EMIT
  call WORDOUT
  ld a,(XPGOP)
  cp $C8         ; LEFT$ or later?
  jr c,XPSFONE
  ld a,$11       ; LD DE,second slot
  call EMIT
  ld de,(XPVALADR)
  ld hl,5        ; one slot on
  add hl,de      ; the next slot
  ex de,hl       ; DE = next slot
  call WORDOUT
  ld a,$3E       ; LD A,mode
  call EMIT
  ld a,(XPGOP)
  sub $C8        ; LEFT$ 0, RIGHT$ 1
  cp 2           ; MID$?
  jr c,XPSFMD
  ld a,(XPARN)   ; given count
  cp 3           ; with a length?
  ld a,2
  jr z,XPSFMD
  inc a          ; MID$ to the end

XPSFMD:
  call EMIT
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

XPSFCALL:
  ld a,$CD       ; CALL the entry
  call EMIT
  ld hl,(NOUTSTR)
  add hl,de      ; relocated entry
  ex de,hl       ; DE = the entry
  call WORDOUT

XPSFRES:
  ld a,(XPSFS)
  call XPSLOT    ; the result's slot
  ld (XPVALADR),de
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
  xor a          ; success
  jp XPCBRET

XPSFBAD:
  ld a,1         ; SYNTAX
  jp XPCBRET

; STRING$(n,c): a count, then a code or
; a string. Both bytes are already
; checked.

XPSFSTG:
  ld a,2         ; two arguments
  call XPSFARG   ; A = the count's type
  jp nz,TYPERR
  ld a,(XPSFS)
  inc a          ; the character
  call XPTYGET   ; a string or a code
  push af
  ld a,(XPSFS)
  call XPSLOT    ; DE = the count
  ld a,$21       ; LD HL,count
  call EMIT
  call WORDOUT
  ld hl,5        ; one slot on
  add hl,de      ; the character
  ex de,hl
  ld a,$11       ; LD DE,character
  call EMIT
  call WORDOUT
  ld a,$3E       ; LD A,its type
  call EMIT
  pop af
  call EMIT      ; 1 for a string
  ld de,SR_STG
  jp XPSFCALL

; INP(p): the byte at Z80 port p.

XPSFINP:
  ld a,1         ; one argument
  call XPSFARG
  jp nz,TYPERR
  ld a,(XPSFS)
  call XPSLOT    ; DE = the port
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld a,$4E       ; LD C,(HL)
  call EMIT
  ld a,$ED       ; IN A,(C)
  call EMIT
  ld a,$78       ; second byte
  call EMIT
  ld de,SR_BYT   ; the byte as f32
  jp XPSFCALL

; PEEK(a): the byte at address a.

XPSFPEK:
  ld a,1         ; one argument
  call XPSFARG
  jp nz,TYPERR
  ld a,64+8      ; the conversions
  call XPSELECT
  ld a,(XPSFS)
  call XPSLOT    ; DE = the address
  push de
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld a,$54       ; LD D,H
  call EMIT
  ld a,$5D       ; LD E,L
  call EMIT
  ld a,$CD       ; CALL F32ADR
  call EMIT
  ld hl,(NOUTI16)
  ld de,I6_ADR
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  pop de
  ld a,$2A       ; LD HL,(slot)
  call EMIT
  call WORDOUT
  ld a,$7E       ; LD A,(HL)
  call EMIT
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld de,SR_BYT   ; the byte as f32
  jp XPSFCALL

; POS(x): PRINT's column. x is ignored.

XPSFPOS:
  ld a,1         ; one argument
  call XPSFARG
  ld a,$3A       ; LD A,(column)
  call EMIT
  ld de,RT_COL
  call RTWORD
  ld a,(XPSFS)
  call XPSLOT    ; DE = its slot
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld de,SR_BYT   ; the column as f32
  jp XPSFCALL

; FRE(x): the free bytes between the
; arrays and the strings. x is ignored.

XPSFFRE:
  ld a,1         ; one argument
  call XPSFARG
  ld a,$2A       ; LD HL,(string low)
  call EMIT
  ld de,RT_CTX+12
  call RTWORD
  ld a,$ED       ; LD DE,(array end)
  call EMIT
  ld a,$5B       ; second byte
  call EMIT
  ld de,RT_CTX+10
  call RTWORD
  ld a,$B7       ; OR A
  call EMIT
  ld a,$ED       ; SBC HL,DE
  call EMIT
  ld a,$52       ; second byte
  call EMIT
  ld a,(XPSFS)
  call XPSLOT    ; DE = its slot
  ld a,$11       ; LD DE,slot
  call EMIT
  call WORDOUT
  ld a,$CD       ; CALL GOWORDF
  call EMIT
  ld de,GOWRDF
  call GOWORD
  jp XPSFRES

; Require A arguments, the first at
; XPSFS. Select the strings module and
; return the first one's type, Z for a
; number. Main registers change.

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
  ld a,1         ; strings selected
  ld (MODSTR),a
  ld (MODGO),a   ; errors use transfer
  ld a,(XPSFS)
  call XPTYGET
  or a           ; Z: a number
  ret

; STR$: format the number as PRINT does,
; without the trailing space, and make
; it a string.

XPSFSTR:
  ld a,1         ; the formatter
  ld (MODNUM),a
  ld a,(XPSFS)
  call XPSLOT    ; DE = the slot
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld a,$CD       ; CALL the formatter
  call EMIT
  push de        ; the slot
  ld de,(NOUTFMT)
  call WORDOUT
  pop de
  ld a,$11       ; LD DE,slot
  call EMIT
  call WORDOUT
  ld a,$CD       ; CALL ST_MAKE
  call EMIT
  ld hl,(NOUTSTR)
  ld de,SR_MAKE
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  jp XPSFRES

; VAL: parse the string's bytes into the
; same slot.

XPSFVAL:
  ld a,1         ; the parser module
  ld (MODVAL),a
  ld a,(XPSFS)
  call XPSLOT    ; DE = the slot
  ld a,$2A       ; LD HL,(slot+1)
  call EMIT
  inc de         ; its address field
  call WORDOUT
  dec de
  ld a,$3A       ; LD A,(slot)
  call EMIT
  call WORDOUT
  ld a,$47       ; LD B,A
  call EMIT
  ld a,$11       ; LD DE,slot
  call EMIT
  call WORDOUT
  ld a,$0E       ; LD C,0: ASCII signs
  call EMIT
  xor a
  call EMIT
  ld a,$CD       ; CALL F32DEC
  call EMIT
  ld hl,(NOUTVAL)
  ld de,DV_DEC
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  jp XPSFRES

; Each function's argument type bits and
; least argument count, LEN to MID$.

XPSFTAB:
  DB 1,1,0,1,1,1,1,1,0,1,1,2,1,2,1,2

; Parser callback at each argument's end
; in a string function A: a numeric
; argument other than STR$'s becomes a
; checked byte at once, before the next
; argument is evaluated, as the
; reference does. Return status A as
; XPREDUCE does.

XPARGCV:
  push ix        ; callback ABI
  push iy
  exx
  push bc        ; alternate bank
  push de
  push hl
  exx
  ex af,af'
  push af        ; alternate AF
  ex af,af'
  cp $C4         ; STR$ keeps its f32
  jr z,XPACVOK
  cp $C3         ; so do PEEK, FRE, POS
  jr c,XPACVOK
  ld a,(XPDEPTH)
  dec a          ; the argument
  push af
  call XPTYGET
  or a           ; numeric?
  jr nz,XPACVS
  ld a,64+8      ; byte conversions
  call XPSELECT
  pop af
  call XPBYTE    ; to a checked byte
  jr XPACVOK

XPACVS:
  pop af         ; a string stays

XPACVOK:
  xor a          ; success
  jp XPCBRET

; Emit the checked byte conversion of
; slot A: F32I16 in place, then ILLEGAL
; QUANTITY unless its high byte is 0.
; Main registers change.

XPBYTE:
  call XPSLOT    ; DE = its payload
  ld a,$21       ; LD HL,slot
  call EMIT
  call WORDOUT
  ld a,$54       ; LD D,H
  call EMIT
  ld a,$5D       ; LD E,L
  call EMIT
  ld a,$CD       ; CALL F32I16
  call EMIT
  push de        ; slot
  ld hl,(NOUTI16)
  ld de,I6_TOI
  add hl,de      ; conversion entry
  ex de,hl
  call WORDOUT
  pop de
  ld a,$3A       ; LD A,(slot+1)
  call EMIT
  inc de         ; its high byte
  call WORDOUT
  ld a,$B7       ; OR A
  call EMIT
  ld a,$C2       ; JP NZ,quantity error
  call EMIT
  ld de,(NOUTERR)
  jp WORDOUT

; Return carry when token A starts a
; function call: FN, INKEY$, ERR, ERL,
; SGN, INT and ABS, LEN to MID$, INP,
; STRING$, PEEK, FRE or POS. A
; survives.

ISFUNC:
  cp $A5         ; FN
  jr z,ISFYES
  cp $CD         ; INKEY$
  jr z,ISFYES
  cp $D3         ; ERR
  jr z,ISFYES
  cp $D4         ; ERL
  jr z,ISFYES
  cp $C2         ; PEEK
  jr z,ISFYES
  cp $B8         ; FRE
  jr z,ISFYES
  cp $B9         ; POS
  jr z,ISFYES
  call ISUNFN    ; a unary function?
  ret c
  cp $C3         ; before LEN
  jr c,ISFNO
  cp $CB         ; LEN to MID$
  ret c
  cp $CE         ; INP
  jr z,ISFYES
  cp $D1         ; STRING$
  jr z,ISFYES
  or a           ; no carry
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
