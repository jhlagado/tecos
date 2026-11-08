; Expressions, by precedence climbing. A
; value is 24 bits in C:DE, as Atom's
; working values are, with its kind in
; B: absolute, relocatable, a marked
; high byte, or something no page offset
; can correct. HL is the
; source throughout.

; EXPR evaluates a whole expression at
; HL and applies Atom's final checks: a
; known result must lie in -32768 to
; 65535, a forward addend in -128 to
; 127. Returns C:DE and B. For a forward
; value it also sets FSYM, FCOL
; and FADD.

EXPR:
  xor a          ; FSYM stays zero until
                 ; a forward symbol.
  ld (FSYM+1),a  ; Only its high byte
                 ; needs clearing.
  call EVAL      ; A is 0, the lowest
                 ; level: all operators.
  bit 7,b        ; Bit 7 of the kind
                 ; marks a forward
                 ; value.
  jr nz,.fwd
  ld a,c         ; A top byte of 0 is 0
                 ; to 65535.
  or a           ; Zero top byte: Z, and
                 ; the value stands.
  ret z
  inc a          ; FFh becomes zero if
                 ; it is a negative.
  jp nz,ERRNG
  bit 7,d        ; FFh on top needs bit
                 ; 15: down to -32768.
  ret nz
  jp ERRNG

.fwd:
  ld a,e         ; The pending entry
                 ; keeps one byte of
                 ; addend.
  ld (FADD),a
  rlca           ; The sign goes to
                 ; carry.
  sbc a,a        ; A is the sign, spread
                 ; over a byte.
  cp d
  jp nz,ERRNG    ; The middle byte must
                 ; be the sign.
  cp c
  jp nz,ERRNG
  ret

; EXPRCON evaluates an expression that
; must be known now, for ORG, DS, ALIGN
; and %IF. Returns as EXPR does.

EXPRCON:
  call EXPR
  bit 7,b        ; Forward values cannot
                 ; be used here.
  ret z
  jp ERKNOW

; GUARD rejects an expression nested
; deep enough to reach the stack's
; floor, below which the stack would run
; into the heap. Keeps HL and BC.
; Changes DE.

GUARD:
  push hl
  ld hl,0
  add hl,sp      ; HL now holds SP.
  ld de,(STKLIM)
  or a
  sbc hl,de      ; Carry: SP is under
                 ; STKLIM.
  pop hl
  ret nc
  jp ERDEEP

; EVAL0 evaluates inside brackets, where
; every operator counts.

EVAL0:
  xor a

; EVAL takes A, the precedence level
; already held, and evaluates operators
; above it: a value, then each such
; operator with its right side evaluated
; at that operator's level, so equal
; levels group to the left. Returns C:DE
; and B.

EVAL:
  push af        ; The level sits on the
                 ; stack over the loop.
  call GUARD
  call UNARY

.loop:
  call SKIPB     ; HL stops at an
                 ; operator or a
                 ; delimiter.
  call OPFIND    ; Z: none, and the
                 ; value is complete.
  jr z,.done
  pop af         ; Copy the held level
                 ; back to A.
  push af
  push hl
  ld hl,OPLV     ; The next operator's
                 ; precedence must
                 ; exceed the saved
                 ; level.
  cp (hl)
  pop hl
  jr nc,.done    ; Not higher: the
                 ; caller takes this
                 ; operator.
  ld a,(OPID)    ; Pass the operator:
                 ; shifts have two
                 ; bytes.
  inc hl         ; Past the first byte
                 ; of the operator.
  cp 3           ; Number 3 is <<.
  jr z,.two
  cp 4           ; Number 4 is >>.
  jr nz,.one

.two:
  inc hl

.one:
  push de        ; The left value waits
                 ; on the stack.
  push bc
  push af        ; The operator's number
                 ; waits on top.
  ld a,(OPLV)
  call EVAL      ; The right side, at
                 ; this operator's
                 ; level.
  pop af
  ld (OPX),a     ; ARITH works on these
                 ; fixed places.
  ld (VR),de     ; Right value, fixed
                 ; place.
  ld a,c
  ld (VR+2),a    ; Top byte, then kind.
  ld a,b
  ld (KR),a
  pop bc         ; Left kind and top
                 ; byte, as they were
                 ; pushed.
  pop de
  ld (VL),de
  ld a,c
  ld (VL+2),a    ; Left value, fixed
                 ; place.
  ld a,b
  ld (KL),a
  push hl        ; ARITH's routines use
                 ; HL.
  call ARITH
  pop hl
  ld de,(VR)     ; The result continues
                 ; as the left value.
  ld a,(VR+2)
  ld c,a
  ld a,(KR)      ; BC holds top byte and
                 ; kind as it does
                 ; always.
  ld b,a
  jr .loop       ; Look for a further
                 ; operator at this
                 ; level.

.done:
  pop af         ; Discard the level;
                 ; flags do not matter
                 ; here.
  ret

; OPFIND looks up the operator at HL,
; its first byte in A. Returns the level
; in A, with NZ, and sets OPLV and OPID;
; or Z if it is not an operator. The
; usual delimiters are tested first.
; Keeps BC, DE and HL.

OPFIND:
  cp ','         ; A comma ends most
                 ; expressions.
  jr z,.none     ; So it is tested
                 ; first.
  cp ')'         ; A closing bracket is
                 ; a delimiter too.
  jr z,.none
  cp ';'         ; So is the start of a
                 ; comment.
  jr z,.none
  cp '%'         ; Every operator sorts
                 ; at % or above.
  jr c,.none     ; Space, line end and
                 ; other low bytes.
  push hl        ; Everything else is
                 ; searched for in
                 ; OPTAB.
  push bc
  ld hl,OPTAB
  ld b,a         ; The source byte is
                 ; held in B for the
                 ; walk.

.next:
  ld a,(hl)
  or a           ; A zero first byte
                 ; ends the table.
  jr z,.out
  inc hl         ; Three bytes an entry:
                 ; byte, level, number.
  cp b
  jr z,.hit      ; Found: HL at its
                 ; level byte.
  inc hl
  inc hl         ; Skip level and
                 ; number.
  jr .next

.hit:
  ld a,(hl)
  ld (OPLV),a    ; Level kept for EVAL's
                 ; comparison.
  inc hl
  ld c,(hl)
  ld a,c
  ld (OPID),a    ; Number kept to pick
                 ; the routine.
  pop bc
  pop hl
  cp 3           ; Shifts are numbers 3
                 ; and 4.
  jr z,.shift    ; Both shifts need the
                 ; doubled-byte check.
  cp 4
  jr z,.shift
  cp 9           ; Number 9 is
                 ; remainder.
  jr nz,.lvl
  push hl        ; Atom's tokenizer
                 ; takes %0 or %1 as
                 ; binary.
  inc hl         ; Look at the byte
                 ; after the %.
  ld a,(hl)      ; That number after a
                 ; value is an error.
  pop hl
  and $FE        ; '0' and '1' differ
                 ; only in bit 0.
  cp '0'
  jp z,EREXPR    ; A binary digit
                 ; follows: an error.

.lvl:
  ld a,(OPLV)    ; Back to the level,
                 ; with NZ for found.
  or a
  ret

.shift:
  push hl        ; The second byte of <<
                 ; or >> must match.
  ld a,(hl)      ; Compare the
                 ; operator's byte with
                 ; the next.
  inc hl
  cp (hl)
  pop hl
  jp nz,EREXPR
  jr .lvl        ; Doubled: a shift
                 ; after all.

.out:
  pop bc         ; Restore what the
                 ; search borrowed.
  pop hl

.none:
  xor a          ; A of 0 and Z: no
                 ; operator.
  ret

; Plus: its level, then its number.

OPTAB:    DB    '+',5,5
  DB '-',5,6
  DB '*',6,7
  DB '|',1,0
  DB '&',3,2
  DB '/',6,8     ; Divide, binding as *
                 ; does.
  DB '%',6,9     ; Remainder, binding as
                 ; * does.
  DB '<',4,3     ; Left shift: two
                 ; bytes, checked in
                 ; OPFIND.
  DB '>',4,4     ; Right shift,
                 ; likewise.
  DB '^',2,1     ; Exclusive or, above
                 ; |.
  DB 0           ; A zero byte ends the
                 ; table.

; UNARY reads prefixes then a value.
; Minus and not recurse, so they guard
; the stack; plus does nothing and
; loops. Returns C:DE and B.

UNARY:
  call SKIPB
  cp '+'         ; Unary plus is passed
                 ; and has no effect.
  jr z,.plus
  cp '-'         ; Minus and complement
                 ; need their value
                 ; first.
  jr z,.minus
  cp '~'
  jr nz,PRIMARY  ; Anything else starts
                 ; a value.
  inc hl         ; Complement all 24
                 ; bits.
  call GUARD     ; Deep chains of ~
                 ; could reach the heap.
  call UNARY     ; Its value, itself
                 ; perhaps prefixed.
  call UNKIND    ; Kind first, as the
                 ; value does not affect
                 ; it.
  ld a,e
  cpl
  ld e,a
  ld a,d
  cpl            ; The middle byte, then
                 ; the top.
  ld d,a
  ld a,c
  cpl            ; All three bytes
                 ; flipped.
  ld c,a
  ret            ; C:DE now holds the
                 ; complement.

.plus:
  inc hl
  jr UNARY       ; Loop rather than
                 ; recurse: no stack is
                 ; used.

.minus:
  inc hl         ; Past the minus.
  call GUARD     ; Deep chains of -
                 ; could reach the heap.
  call UNARY
  call UNKIND    ; As for complement.
  xor a          ; Negate all 24 bits,
                 ; as Atom does.
  sub e          ; There is no overflow
                 ; test.
  ld e,a
  ld a,0         ; LD keeps the borrow
                 ; for the middle byte.
  sbc a,d
  ld d,a
  ld a,0         ; And again for the top
                 ; byte.
  sbc a,c
  ld c,a
  ret

; UNKIND sets a value's kind after unary
; minus or not. A forward value cannot
; take either, having no tree to keep
; them. A relocatable negated or
; complemented cannot be corrected by a
; page offset.

UNKIND:
  bit 7,b
  jp nz,ERFWD
  inc b
  dec b          ; Tests B for absolute.
  ret z
  ld b,VK_ERR    ; A kind that a driver
                 ; will refuse if used.
  ret

; PRIMARY reads one value, A its first
; byte: brackets, here or hexadecimal,
; binary, a character, a private name, a
; number, LOW or HIGH, or a symbol.

PRIMARY:
  ld (ERRP),hl   ; Errors in this value
                 ; point at its start.
  cp '('         ; Each form has a
                 ; branch of its own
                 ; below.
  jp z,.paren    ; Brackets, then the
                 ; literals by first
                 ; byte.
  cp '$'
  jp z,.dollar
  cp '%'
  jp z,.binary   ; Binary, with a
                 ; leading %.
  cp $27         ; The apostrophe, as a
                 ; number.
  jp z,CHARLIT
  cp '.'         ; A period: a private
                 ; name, with its dot.
  jp z,.priv

; Class 0 cannot start a value.

  ld d,HIGH(CLS)
  ld e,a
  ld a,(de)
  or a
  jp z,EREXPR
  cp 'A'         ; Digits sort below
                 ; letters.
  jp c,NUMBER
  xor a          ; A global name.
  ld (PRIVF),a   ; Select global-symbol
                 ; lookup.
  call GETNAME   ; Reads the name,
                 ; folded and hashed.
  ld a,(NAMLEN)  ; LOW and HIGH have
                 ; three and four
                 ; letters.
  cp 3           ; Without a bracket
                 ; they are plain
                 ; symbols.
  jr z,.low
  cp 4
  jp nz,SYMVAL   ; Other lengths must be
                 ; symbols.
  ld de,TXTHIGH  ; Length 4: only HIGH
                 ; can be a function.
  ld b,VK_HI     ; B carries the
                 ; transform to apply.
  jr .func

.low:
  ld de,TXTLOW   ; Length 3: only LOW
                 ; can be a function.
  ld b,VK_LOW

.func:
  ld c,a         ; C counts the name's
                 ; length.
  push hl
  ld hl,NAMBUF   ; Compare the name with
                 ; the function's text.

.cmp:
  ld a,(de)      ; One character at a
                 ; time.
  cp (hl)
  jr nz,.sym
  inc de
  inc l          ; NAMBUF does not cross
                 ; a page in this name.
  dec c          ; C ran out: it is the
                 ; function's name.
  jr nz,.cmp
  pop hl         ; Blanks are allowed
                 ; before the bracket.
  call SKIPB     ; An opening bracket
                 ; identifies a LOW or
                 ; HIGH function call.
  cp '('
  jp nz,SYMVAL
  inc hl         ; HL moves inside the
                 ; bracket.
  push bc        ; BC holds the
                 ; transform over the
                 ; argument.
  call EVAL0     ; Any expression may be
                 ; the argument.
  call CLOSEP    ; Its bracket must
                 ; close.
  pop af         ; A is the transform,
                 ; popped from B.
  bit 7,b        ; A forward argument
                 ; waits for the patch.
  jr nz,.pend    ; The transform goes in
                 ; its kind.
  cp VK_HI
  jr nz,.lowv    ; HIGH: the middle byte
                 ; becomes the value.
  ld e,d         ; HIGH of a value is
                 ; its bits 8 to 15.
  ld a,b
  cp VK_REL      ; High byte of a
                 ; relocatable: a marked
                 ; byte.
  ld b,VK_HIGH   ; This LD leaves the Z
                 ; of the compare.
  jr z,.top
  or a           ; Of an absolute:
                 ; absolute.
  jr nz,.bad
  ld b,a         ; Zero: absolute stays
                 ; absolute.
  jr .top        ; Either way the upper
                 ; bytes are cleared.

.lowv:
  ld a,b         ; LOW of a marked byte
                 ; means nothing here.
  cp VK_HIGH     ; Kinds 0 and 1 have a
                 ; sensible low byte.
  jr nc,.bad
  ld b,0         ; Low byte of an
                 ; address is absolute.

.top:
  ld d,0         ; LOW and HIGH both
                 ; clear the upper
                 ; bytes.
  ld c,0
  ret

.bad:
  ld b,VK_ERR    ; Keep the value, with
                 ; a kind a driver
                 ; refuses.
  jr .top        ; Rejoin so the value
                 ; is still cleared.

.pend:
  ld c,a
  ld a,b         ; One transform on a
                 ; plain forward value
                 ; only.
  and VK_LOW+VK_HI
  jp nz,ERFWD    ; LOW(HIGH(F)) cannot
                 ; be held in an entry.
  ld a,b
  or c           ; The transform joins
                 ; the kind.
  ld b,a
  ld c,0         ; The addend's sign is
                 ; worked out afresh.
  ld a,e         ; The transform left it
                 ; alone.
  rlca
  sbc a,a
  ld c,a
  ret

.sym:
  pop hl         ; Drop the source saved
                 ; at the compare.
  jr SYMVAL

.paren:
  inc hl         ; HL moves inside the
                 ; bracket.
  call EVAL0
  jr CLOSEP

.priv:
  inc hl         ; HL moves to the name
                 ; itself.
  call NAMEQ     ; The name after the
                 ; period must start
                 ; well.
  ld a,1
  ld (PRIVF),a   ; Select private-symbol
                 ; lookup.
  call GETNAME
  jr SYMVAL

.dollar:
  inc hl         ; Past the $.

; Is a name's character next?

  ld d,HIGH(CLS)
  ld e,(hl)
  ld a,(de)
  or a
  jr nz,.hex     ; A name byte: $ is a
                 ; hex prefix.
  call HERE      ; $ is relocatable.

; B of VK_REL, C of 0.

  ld bc,VK_REL*256
  ret

.hex:
  ld c,16        ; Hexadecimal digits
                 ; after the $.
  jr .digits

.binary:
  inc hl
  ld a,(hl)      ; A % where a value
                 ; goes must be binary.
  and $FE
  cp '0'
  jp nz,EREXPR
  ld c,2         ; Base 2 from here.

.digits:
  call DIGITS    ; Prefixed digits must
                 ; end the name run.

; BC is the class table entry for
; this byte.

  ld b,HIGH(CLS)
  ld c,(hl)
  ld a,(bc)
  or a           ; A letter after digits
                 ; is an error.
  jp nz,ERNUM
  ld bc,0        ; Absolute, top byte
                 ; zero.
  ret

; CLOSEP requires a closing bracket,
; then passes it.

CLOSEP:
  call SKIPB
  cp ')'
  jp nz,EREXPR   ; A missing bracket
                 ; fails here.
  inc hl
  ret
TXTLOW:   DB    "LOW"

TXTHIGH:
  DB "HIGH"

; SYMVAL returns the value of the name
; in NAMBUF. A defined symbol gives its
; value, kind and sign; an undefined one
; becomes the expression's forward
; symbol, of which there can be only
; one. Keeps HL.

SYMVAL:
  push hl
  call LOOKUP    ; Makes the record at
                 ; first mention.
  bit 7,a        ; Bit 7 of the flags:
                 ; defined.
  jr z,.fwd
  ld c,a         ; Keep the flags for
                 ; the sign below.
  inc hl
  inc hl
  ld e,(hl)      ; The value word, low
                 ; then high.
  inc hl
  ld d,(hl)
  rrca           ; Kind is in bits 4 and
                 ; 5 of the flags.
  rrca
  rrca
  rrca
  and 3
  ld b,a         ; B takes the two kind
                 ; bits.
  ld a,c         ; The sign last, for
                 ; the Z flag it leaves.
  and FLNEG      ; A negative equate
                 ; gets a top byte of
                 ; FFh.
  ld c,0
  pop hl         ; POP keeps Z for the
                 ; conditional return.
  ret z
  dec c          ; C goes from 0 to FFh.
  ret

.fwd:
  ld a,(FSYM+1)  ; Two forward symbols
                 ; can never combine.
  or a
  jp nz,ERFWD
  ld (FSYM),hl   ; Record the forward
                 ; symbol for this
                 ; expression.
  ld hl,(ERRP)   ; The column travels to
                 ; the pending entry.
  ld de,(LINEP)
  or a
  sbc hl,de      ; HL is the offset
                 ; within the line.
  inc l
  ld a,l         ; The column, from one,
                 ; in a byte.
  ld (FCOL),a
  ld de,0        ; The value so far is
                 ; an addend of zero.

; B of VK_FWD, C of 0.

  ld bc,VK_FWD*256
  pop hl
  ret

; HERE returns DE, the address of the
; cursor: memory less DELTA. Keeps
; BC, HL.

HERE:
  ld de,(PTR)
  push hl        ; HL must survive for
                 ; the parser.
  ld hl,(DELTA)
  ex de,hl
  or a
  sbc hl,de      ; Cursor less DELTA.
  ex de,hl
  pop hl
  ret
