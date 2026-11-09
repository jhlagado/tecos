; String functions in expressions:
; LEN, ASC, CHR$, LEFT$, RIGHT$ and
; MID$, lowered at their closing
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
  cp $C7         ; CHR$ and later
  jr c,XPSFOK

XPSFALC:
  ld a,(FNMODE)
  or a           ; a DEF body may not
  ld a,2         ; allocate strings
  jp nz,XPCBRET

XPSFOK:
  ld a,(XPGOP)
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
; function call: FN, SGN, INT and ABS,
; or LEN to MID$. A survives.

ISFUNC:
  cp $A5         ; FN
  jr z,ISFYES
  call ISUNFN    ; a unary function?
  ret c
  cp $C3         ; before LEN
  jr c,ISFNO
  cp $CB         ; LEN to MID$
  ret            ; carry as wanted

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
