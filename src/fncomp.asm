; DEF FN and FN, in the one-argument
; numeric form of the reference. DEF
; compiles its body as a subroutine
; that the code jumps over, with
; evaluation slots of its own above
; those of the main program, so a call
; from inside any expression clobbers
; nothing. Running DEF stores the body
; address in the function's cell.

; DEF FN name(param)=expression with HL
; after DEF. The body saves the
; parameter variable, takes the
; argument, evaluates into its slots,
; restores the parameter and copies the
; result to the caller's slot. Main
; registers change.

TRYDEF:
  call SPACES    ; to the FN token
  cp $B5         ; DEFINT
  jp z,DEFINT
  cp 'S'         ; DEFSNG or DEFSTR
  jp z,DEFS
  cp $A5         ; FN
  jp nz,SYNERR
  inc hl         ; past FN
  call SPACES
  call NAMEKEY   ; the function's name
  jp c,SYNERR
  cp 2           ; numeric only
  jp nc,SYNERR
  ld (FNKEY),de  ; its key, to find
  ld a,4         ; its row again
  ld (FNKEYNS),a
  call FCELL     ; DE = its cell
  ld (FNCELL),de
  ld a,(hl)
  cp '('         ; the parameter list
  jp nz,SYNERR
  inc hl         ; past the bracket
  call SPACES
  call NAMEKEY   ; the parameter
  jp c,SYNERR
  cp 2           ; a string is
  jp z,TYPERR    ; TYPE MISMATCH
  or a           ; an f32 scalar
  jp nz,SYNERR
  ld a,(hl)
  cp '('         ; not an element
  jp z,SYNERR
  xor a          ; f32 kind
  call VCELL     ; DE = its cell
  ld (FNPCELL),de
  call SPACES
  cp ')'         ; list end
  jp nz,SYNERR
  inc hl         ; past it
  call SPACES
  cp $B2         ; tokenized equals
  jp nz,SYNERR
  inc hl         ; past equals
  ld (FNSRC),hl  ; the body expression
  ld a,1         ; the FN module
  ld (MODFN),a
  ld (MODGO),a   ; errors use transfer
  ld a,4         ; the slot arena
  call XPSELECT

; DEF itself: LD HL,body, LD (cell),HL
; and JP past the body, whose end pass1
; left in the symbol row.

  ld a,$21       ; LD HL,body
  call EMIT
  ld hl,(POS)    ; after the opcode
  ld de,8        ; after these 3 words
  add hl,de
  ex de,hl       ; DE = the body
  call WORDOUT
  ld a,$22       ; LD (cell),HL
  call EMIT
  ld de,(FNCELL)
  call WORDOUT
  ld a,$C3       ; JP past the body
  call EMIT
  call FNEND     ; DE = recorded end
  call WORDOUT

; The body's entry: DE is the caller's
; argument slot.

  ld a,$D5       ; PUSH DE: result slot
  call EMIT
  ld de,(FNPCELL)
  ld a,$2A       ; LD HL,(param)
  call FNWORD
  ld a,$E5       ; PUSH HL
  call EMIT
  inc de         ; DE = param+2
  inc de         ; its high word
  ld a,$2A       ; LD HL,(param+2)
  call FNWORD
  ld a,$E5       ; PUSH HL
  call EMIT
  ld a,$EB       ; EX DE,HL: argument
  call EMIT
  ld de,(FNPCELL)
  ld a,$11       ; LD DE,param
  call FNWORD
  call FNLDIR4   ; argument to param

; The expression, in this function's own
; slots.

  ld a,(XPMAXALL)
  ld hl,FNACC    ; regions used
  add a,(hl)     ; the region's base
  jp c,CAPACITY
  ld (XPSBASE),a
  ld a,1         ; body mode on
  ld (FNMODE),a
  ld hl,(FNSRC)  ; the expression
  ld (XPSOURCE),hl
  call XPRUN     ; result in its slot
  push af        ; parser status
  xor a          ; back to main slots
  ld (FNMODE),a
  ld (XPSBASE),a
  pop af
  cp 4           ; overflow
  jp z,OVERR     ; literal overflow wins
  cp 1           ; syntax
  jp z,SYNERR
  cp 3           ; capacity
  jp z,CAPACITY  ; bounded parser
  or a           ; other failure
  jp nz,SLICE    ; unimplemented form
  ld a,(XPRTYPE)
  or a           ; a number?
  jp nz,TYPERR
  ld (FNRES),de  ; the result slot
  push hl        ; source cursor
  ld a,(FNACC)
  ld b,a         ; regions so far
  ld a,(FNPEAK)  ; this one
  add a,b        ; this region is used
  jp c,CAPACITY
  ld (FNACC),a

; Restore the parameter, copy the
; result and return.

  ld a,$E1       ; POP HL
  call EMIT
  ld de,(FNPCELL)
  inc de         ; DE = param+2
  inc de         ; its high word
  ld a,$22       ; LD (param+2),HL
  call FNWORD
  ld a,$E1       ; POP HL
  call EMIT
  ld de,(FNPCELL)
  ld a,$22       ; LD (param),HL
  call FNWORD
  ld a,$D1       ; POP DE: result slot
  call EMIT
  ld de,(FNRES)  ; its slot
  ld a,$21       ; LD HL,result
  call FNWORD
  call FNLDIR4   ; result to the caller
  ld a,$C9       ; RET
  call EMIT
  call FNSETEND  ; record the end
  pop hl         ; source cursor
  jp NEXTSTMT

; Emit opcode A then the word DE. DE
; survives.

FNWORD:
  call EMIT
  jp WORDOUT

; Emit LD BC,4 then LDIR.

FNLDIR4:
  ld a,$01       ; LD BC,4
  call EMIT
  ld a,4         ; one f32 value
  call EMIT
  xor a          ; high byte
  call EMIT
  ld a,$ED       ; LDIR
  call EMIT
  ld a,$B0       ; LDIR second byte
  jp EMIT

; Find the row of FNKEY in namespace
; FNKEYNS again: rows move whenever a
; symbol is inserted, so a pointer kept
; across the statement would be stale.
; FNROW is set; HL survives.

FNREROW:
  push de
  ld de,(FNKEY)
  ld a,(FNKEYNS)
  cp 5           ; an INPUT statement?
  push af
  call z,ICELL
  pop af
  call nz,FCELL  ; else a function
  ld de,(CVROW)
  ld (FNROW),de
  pop de
  ret

; Return DE, the body end the symbol
; row holds: zero in pass1 before it is
; known. HL survives.

FNEND:
  push hl
  call FNREROW   ; the row, found again
  ld hl,(FNROW)  ; the symbol row
  ld de,6        ; its auxiliary word
  add hl,de      ; aux word
  ld e,(hl)
  inc hl         ; high byte
  ld d,(hl)      ; the recorded end
  pop hl
  ret

; Record POS as the body's end. In
; pass1 a second DEF of the same name is
; refused; in pass2 the end must not
; have moved. Main registers change.

FNSETEND:
  call FNEND     ; DE = recorded end
                 ; and FNROW fresh
  ld a,(PASS)    ; this pass
  cp 1           ; recording?
  jr nz,FNSCHK
  ld a,d         ; recorded end
  or e           ; defined already?
  jp nz,SLICE    ; one DEF per name
  ld hl,(FNROW)
  ld de,6        ; its auxiliary word
  add hl,de
  ld de,(POS)    ; the end now
  ld (hl),e      ; the end
  inc hl
  ld (hl),d
  ret

FNSCHK:
  ld hl,(POS)    ; the end now
  or a           ; clear borrow
  sbc hl,de      ; the same end?
  jp nz,CHANGED
  ret

; Parser callback at FN's closing
; bracket: one numeric argument on top
; of the values, the function's cell in
; XPARCEL. Return status A as XPREDUCE
; does.

XPFNCALL:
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
  ld a,(XPDEPTH)
  dec a          ; the argument
  push af
  call XPTYGET   ; argument type
  or a           ; a number?
  jp nz,TYPERR
  ld a,1         ; the FN module
  ld (MODFN),a
  ld (MODGO),a   ; errors use transfer
  pop af         ; argument index
  call XPSLOT    ; DE = its payload
  ld (XPVALADR),de
  ld a,$21       ; LD HL,cell
  call EMIT
  push de        ; the slot
  ld de,(XPARCEL)
  call WORDOUT
  pop de         ; DE = the slot
  ld a,$11       ; LD DE,argument
  call FNWORD
  ld a,$CD       ; CALL FN_CALL
  call EMIT
  ld hl,(NOUTFN)
  ld de,FN_ENT   ; its offset
  add hl,de      ; relocated entry
  ex de,hl       ; DE = the entry
  call WORDOUT
  call XPPUBL    ; the result, a number
  xor a          ; success
  jp XPCBRET
