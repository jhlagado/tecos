; DEF FN and FN, in the one-argument
; numeric form of the reference. DEF
; compiles its body as a subroutine
; that the code jumps over, with
; evaluation slots of its own above
; those of the main program and of
; earlier DEFs, so a call from inside
; any expression clobbers nothing.
; Running DEF stores the body's address
; in the function's cell. A self call
; is OUT OF MEMORY at run time, in
; fncall.asm.

; The word at offset 6 of a symbol row
; records an address for later code.
; For a function it is where its body
; ends. The statement keys of INPUT and
; IF...ELSE use it too, through FNEND
; and FNSETEND. Pass 1 records it, so
; pass 2 can use it before the code
; that sets it.

; Compile DEF with HL after its token:
; DEFINT, DEFSNG and DEFSTR go on to
; level2.asm. For DEF FN name(param)=
; expression the body saves the
; parameter, takes the argument,
; evaluates into its own slots, puts
; the parameter back and copies the
; result to the caller's slot. A string
; name, or another form, is SYNTAX and a
; string parameter or body TYPE
; MISMATCH. Jumps on to the next
; statement. Main registers change.

TRYDEF:
  rst $20        ; to the FN token
  cp $B5         ; DEFINT
  jp z,DEFINT
  cp $D8         ; DEF CALL
  jp z,TRYDCALL
  cp 'S'         ; DEFSNG or DEFSTR
  jp z,DEFS
  cp $A5         ; FN
  jp nz,SYNERR
  inc hl         ; past FN
  rst $20
  call NAMEKS    ; A = the kind
  cp 2           ; a string name?
  jp nc,SYNERR

; FNREROW finds the row again by this
; key in the function namespace, 4.

  ld (FNKEY),de
  ld a,4
  ld (FNKEYNS),a
  call FCELL     ; DE = its cell
  ld (FNCELL),de
  ld a,(hl)
  cp '('         ; the parameter list
  jp nz,SYNERR
  inc hl         ; past the bracket
  rst $20
  call NAMEKS    ; A = the kind
  cp 2           ; a string is
  jp z,TYPERR    ; TYPE MISMATCH
  or a           ; an integer is
  jp nz,SYNERR   ; SYNTAX
  ld a,(hl)
  cp '('         ; not an element
  jp z,SYNERR
  xor a          ; f32 kind
  call VCELL     ; DE = its cell
  ld (FNPCELL),de
  call EXPECT    ; the list's end
  DB ')'
  call EXPECT    ; the = token
  DB $B2
  ld (FNSRC),hl  ; the body expression
  call SETGO     ; transfer for errors
  ld (MODFN),a   ; and this one
  ld a,4         ; the slot arena
  call XPSELECT

; DEF itself: LD HL,body, LD (cell),HL
; and JP past the body, to the end pass
; 1 left in the symbol row.

  ld a,$21       ; LD HL,body
  rst $08

; The body follows the rest of the LD,
; the 3-byte store and the 3-byte JP.

  ld a,8
  call POSFWD    ; DE = the body
  rst $10
  ld a,$22       ; LD (cell),HL
  ld de,(FNCELL)
  call EMITW
  ld a,$C3       ; JP past the body
  rst $08
  call FNEND     ; DE = recorded end
  rst $10

; The body's entry: DE is the caller's
; argument slot, which also takes the
; result. The parameter's old value is
; pushed in two words.

  ld a,$D5       ; PUSH DE: result slot
  rst $08
  ld de,(FNPCELL)
  ld a,$2A       ; LD HL,(param)
  call EMITW
  ld a,$E5       ; PUSH HL
  rst $08
  inc de         ; DE = param+2
  inc de         ; its high word
  ld a,$2A       ; LD HL,(param+2)
  call EMITW

; PUSH HL, then EX DE,HL puts the
; argument slot in HL for the copy.

  rst $18
  DB 2,$E5,$EB
  ld de,(FNPCELL)
  call LDDEW     ; LD DE,param
  call FNLDIR4   ; argument to param

; The expression goes in this body's own
; region of slots, past the main
; program's deepest expression and the
; regions of earlier DEFs. FNMODE keeps
; XPRUN from resetting the slot top, so
; the caller's slots stay live.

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
  call XPSTAT    ; its errors
  ld a,(XPRTYPE)
  or a           ; a number?
  jp nz,TYPERR
  ld (FNRES),de  ; the result slot
  push hl        ; the source cursor
  ld a,(FNACC)
  ld b,a         ; regions so far
  ld a,(FNPEAK)  ; this body's slots
  add a,b        ; now in use
  jp c,CAPACITY
  ld (FNACC),a

; Restore the parameter, copy the
; result and return.

  ld a,$E1       ; POP HL
  rst $08
  ld de,(FNPCELL)
  inc de         ; DE = param+2
  inc de         ; its high word
  ld a,$22       ; LD (param+2),HL
  call EMITW
  ld a,$E1       ; POP HL
  rst $08
  ld de,(FNPCELL)
  ld a,$22       ; LD (param),HL
  call EMITW
  ld a,$D1       ; POP DE: result slot
  rst $08
  ld de,(FNRES)  ; its slot
  rst $28        ; LD HL,result
  call FNLDIR4   ; result to the caller
  ld a,$C9       ; RET
  rst $08

FNSETNX:
  call FNSETEND  ; record the end
  jp POPNXT      ; next statement

; Emit LD BC,4 and LDIR, which copy one
; f32 value from HL to DE. A changes.

FNLDIR4:
  ld a,4         ; one f32 value

; Emit LD BC,n and LDIR, n the byte in
; A, which copy n bytes from HL to DE.
; A changes.

LDIRA:
  push af        ; n
  ld a,$01       ; LD BC,n
  rst $08
  pop af
  rst $08        ; its low byte
  rst $18        ; then 0 and LDIR
  DB 3,0,$ED,$B0
  ret

; Find the row of FNKEY in namespace
; FNKEYNS again and leave it in FNROW.
; Rows move whenever a symbol is
; inserted, so a pointer kept across
; the statement would be stale. In pass
; 1 the row is made if it is new. DE and
; HL survive, A and BC change.

FNREROW:
  push de
  ld de,(FNKEY)
  ld a,(FNKEYNS)
  cp 5           ; a statement key?
  push af
  call z,ICELL
  pop af
  call nz,FCELL  ; else a function
  ld de,(CVROW)
  ld (FNROW),de
  pop de
  ret

; Return DE, the address the row of
; FNKEY records: zero in pass 1 until
; FNSETEND has run for it. HL survives.
; A and BC change.

FNEND:
  push hl
  call FNREROW   ; the row, found again
  ld hl,(FNROW)
  ld de,6        ; its recorded word
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the recorded address
  pop hl
  ret

; Record POS in the row of FNKEY. In
; pass 1 a row that already holds one,
; a second DEF of the same name, is
; refused with SLICE's "Not
; implemented". In pass 2 POS must
; match it, or it is CHANGED. Main
; registers change.

FNSETEND:
  call FNEND     ; DE = recorded word
  ld a,(PASS)    ; FNROW is current
  cp 1           ; recording?
  jr nz,FNSCHK
  ld a,d
  or e           ; recorded already?
  jp nz,SLICE    ; one DEF per name
  ld hl,(FNROW)
  ld de,6        ; its recorded word
  add hl,de
  ld de,(POS)
  ld (hl),e      ; the address now
  inc hl
  ld (hl),d
  ret

FNSCHK:
  ld hl,(POS)    ; the address now
  jp CHKSAME     ; HL = DE or CHANGED

; Parser callback at FN's closing
; bracket, with the argument on top of
; the values and the function's cell in
; XPARCEL. A string argument is TYPE
; MISMATCH. The code calls FN_CALL with
; the argument's slot, and the result
; replaces the argument there. Return
; status A as XPREDUCE does.

XPFNCALL:
  call XSAVE     ; callback ABI
  ld a,(XPDEPTH)
  dec a          ; the argument
  push af
  call XPTYGETF  ; argument type
  or a           ; a number?
  jp nz,TYPERR
  call SETGO     ; transfer for errors
  ld (MODFN),a   ; and this one
  pop af         ; argument index
  call XPSLOTV   ; its slot
  ld a,$21       ; LD HL,cell
  rst $08
  push de        ; the slot
  ld de,(XPARCEL)
  rst $10
  pop de         ; DE = the slot
  call LDDEW     ; LD DE,argument
  ld hl,(NOUTFN)
  ld de,FN_ENT
  call CALLREL   ; CALL FN_CALL
  call XPPUBL    ; the result, a number
  jp XPCBOK      ; success
