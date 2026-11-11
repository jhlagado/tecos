; The precedence parser. It reads one
; expression's tokens once, left to
; right, and calls back into the
; compiler to emit code: XPATOM for each
; value and XPREDUCE for each operation,
; as soon as precedence settles it.
; There is no syntax tree. Operators
; wait on a stack of 256 bytes at XPOPS.
; The callback ABI is described in
; docs/expression-parser-abi.md.

; Operator stack entries, one byte each:
;   0       a bracket's barrier
;   AA..B0  + - * / ^ AND OR
;   A8, D0  NOT and unary minus
;   E1..E7  a relation mask, > 1, = 2
;           and < 4
;   B4..B6, BA..C1  a numeric function,
;           under its barrier
; A string function is three entries:
; its token, its comma count and F1h. An
; array is five: its cell's low and high
; bytes, its kind, its comma count and
; F0h. FN is the same with F2h, its kind
; byte unused. Each has its barrier on
; top until its closing bracket.

; Status A: 0 accepted, 1 SYNTAX, 3 a
; full stack or a callback breaking its
; contract, and any other value a
; callback's own error, passed back
; unchanged. XPATOM's status 5 is not an
; error: an array or FN opens, its cell
; in XPARCEL and its marker in XPAMARK.
; XPDEPTH counts the values the
; generated code holds, XPMAX its peak.

; Brackets have their own callbacks:
; XPSUBCV after each subscript, XPARRAY
; at an array's closing bracket, XPARGCV
; after each string function argument,
; XPSFN at its closing bracket and
; XPFNCALL at FN's. Each returns a
; status as XPREDUCE does.

; Parse the B token bytes at HL as one
; expression. Return status A, with HL
; and B at the first byte not consumed
; and C the peak value depth, which
; counts a partial expression after a
; failure. The flags are not the status.
; Main registers change. IX, IY and the
; alternates survive when the callbacks
; keep them. Not reentrant: the XP state
; serves one parse at a time.

XPPARSE:
  ld (XPINPUT),hl
  ld a,b         ; bytes in the span
  ld (XPLEFT),a  ; all of them unread
  xor a          ; no values yet
  ld (XPDEPTH),a
  ld (XPMAX),a   ; nor a peak
  ld h,a         ; an empty stack
  ld l,a
  ld (XPCOUNT),hl
  inc a          ; a value comes first
  ld (XPWANT),a

; Each pass reads one byte. XPWANT says
; whether a value or an operator is due.
; Where a value is due, the span's end,
; a closing bracket or a delimiter is
; SYNTAX.

XPLOOP:
  call XPCHAR    ; A = next, 0 at end
  ld c,a         ; kept for XPOPER
  ld a,(XPWANT)  ; a value due?
  or a
  jp z,XPOPER    ; no: an operator
  ld a,c
  or a           ; the span's end
  jp z,XPSYNT
  cp ')'         ; a closing bracket
  jp z,XPSYNT
  cp ':'         ; a statement's end
  jp z,XPSYNT
  cp ';'         ; a PRINT separator
  jp z,XPSYNT
  cp ','         ; a list separator
  jp z,XPSYNT
  cp $A3         ; TAB( and SPC( belong
  jp z,XPSYNT
  cp $A6         ; to PRINT alone
  jp z,XPSYNT
  call ISUNFN    ; a numeric function?
  jp c,XPFUNC

; String functions, and PEEK, FRE, POS
; and INP, take their arguments through
; XPSFUNC.

  cp $C2         ; PEEK
  jp z,XPSFUNC
  cp $DB         ; VARPTR
  jp z,XPSFUNC
  cp $B8         ; FRE
  jp z,XPSFUNC
  cp $B9         ; POS
  jp z,XPSFUNC
  cp $C3         ; below LEN
  jr c,XPNOFUN
  cp $CB         ; LEN to MID$
  jp c,XPSFUNC
  cp $CE         ; INP
  jp z,XPSFUNC
  cp $D1         ; STRING$
  jp z,XPSFUNC
  cp 222         ; HEX$, DEh
  jp z,XPSFUNC

XPNOFUN:
  cp '('         ; a group
  jr z,XPOPEN
  cp $AA         ; unary plus does
  jr z,XPPLUS    ; nothing
  cp $AB         ; unary minus has
  jr z,XPMINUS   ; its own priority
  cp $A8         ; NOT waits for its
  jr z,XPPREFIX  ; value

; Anything else is a value for XPATOM,
; which is given the whole unread span.

  ld hl,(XPINPUT)
  ld a,(XPLEFT)  ; the bytes left
  ld b,a
  call XPATOM    ; emit the value
  or a
  jr z,XPATOK    ; it is done
  cp 5           ; an array or FN
  jp z,XPARROPN  ; opens its bracket
  jp XPRESULT    ; the callback's error

; Check the callback's contract before
; trusting it: it consumed at least one
; byte, B fell by exactly the bytes HL
; moved and the value count still fits
; a byte. A breach is status 3.

XPATOK:
  ld a,(XPLEFT)  ; bytes before it
  cp b           ; success must consume
  jp z,XPCAP     ; none consumed
  jp c,XPCAP     ; or B grew
  sub b          ; bytes consumed
  ld e,a
  ld d,0         ; DE = that count
  push hl        ; the callback's tail
  ld hl,(XPINPUT)
  add hl,de      ; where it should be
  ex de,hl
  pop hl
  push hl
  or a           ; no borrow
  sbc hl,de      ; the same place?
  pop hl
  jp nz,XPCAP    ; no: a breach
  ld (XPINPUT),hl
  ld a,b         ; accept the tail
  ld (XPLEFT),a
  ld a,(XPDEPTH)
  inc a          ; one more value
  jp z,XPCAP     ; more than 255
  ld (XPDEPTH),a
  ld c,a
  ld a,(XPMAX)   ; a new peak?
  cp c
  jr nc,XPGOT
  ld a,c
  ld (XPMAX),a   ; record it

XPGOT:
  xor a          ; an operator is due
  ld (XPWANT),a
  jp XPLOOP

; A numeric function: push its token,
; then its bracket's barrier, so its own
; closing bracket applies it.

XPFUNC:
  call XPPUSH    ; the function
  or a           ; the stack full?
  jp nz,XPRESULT
  call XPTAKE    ; past the token
  call XPCHAR
  cp '('         ; its bracket must
  jp nz,XPSYNT   ; follow
  xor a          ; the barrier
  jr XPPREFIX

XPOPEN:
  xor a          ; a group's barrier
  jr XPPREFIX

XPMINUS:
  ld a,$D0       ; no token uses D0h

; Push a prefix or a barrier, then
; consume its byte. Nothing is reduced,
; since no value precedes it.

XPPREFIX:
  call XPPUSH
  or a           ; the stack full?
  jp nz,XPRESULT

XPPLUS:
  call XPTAKE    ; past its byte
  jp XPLOOP      ; a value is still due

; An operator is due. A bracket closes a
; group and a comma may end a subscript
; or argument. Adjacent >, = and < join
; into one relation mask.

XPOPER:
  ld a,c         ; the byte
  cp ')'
  jp z,XPCLOSE
  cp ','         ; between arguments?
  jp z,XPCOMMA
  cp $B1         ; below >
  jr c,XPNORMAL
  cp $B4         ; above <
  jr nc,XPNORMAL
  xor a          ; no sign yet
  ld (XPREL),a

XPRELOOP:
  ld a,c         ; >, = or <
  sub $B1        ; 0, 1 or 2
  ld b,a
  ld a,1         ; > is bit 0
  dec b
  jp m,XPRELBIT
  add a,a        ; = is bit 1
  dec b
  jp m,XPRELBIT
  add a,a        ; < is bit 2

XPRELBIT:
  ld b,a         ; this sign's bit
  ld a,(XPREL)   ; the signs so far
  and b          ; a sign repeated,
  jp nz,XPSYNT   ; as in <<, is SYNTAX
  ld a,(XPREL)
  or b           ; add this one
  ld (XPREL),a
  call XPTAKE    ; past the sign
  call XPCHAR    ; spaces may part the
  ld c,a         ; signs, as in < =
  cp $B1
  jr c,XPREND    ; no further sign
  cp $B4
  jr c,XPRELOOP  ; another sign

XPREND:
  ld a,(XPREL)
  or $E0         ; operator E1..E7
  jr XPIN

; + to OR are binary operators. Any
; other byte ends the expression, and
; the caller takes it.

XPNORMAL:
  cp $5C         ; the \ of 7 \ 2
  jr z,XPBINARY
  cp $DC         ; XOR
  jr z,XPBINARY
  cp $DD         ; MOD
  jr z,XPBINARY
  cp $AA         ; below +
  jp c,XPFINISH
  cp $B1         ; above OR
  jr nc,XPFINISH

XPBINARY:
  ld (XPOP),a    ; kept over XPTAKE
  call XPTAKE    ; past the operator
  ld a,(XPOP)

; Emit every pending operator that binds
; at least as tightly as the incoming
; one, so that equal priority is left
; associative, then push it. A barrier
; stops the search.

XPIN:
  ld (XPOP),a    ; the incoming one
  call XPPREC
  ld (XPPRIOR),a

XPREDLP:
  call XPTOP
  jr c,XPINSERT  ; nothing pending
  or a           ; a barrier
  jr z,XPINSERT
  call XPPREC
  ld b,a         ; the top's priority
  ld a,(XPPRIOR)
  cp b           ; against the incoming
  jr c,XPREDNOW  ; top is tighter
  jr nz,XPINSERT

XPREDNOW:
  call XPDROP    ; emit the top one
  or a
  jr nz,XPRESULT
  jr XPREDLP

XPINSERT:
  ld a,(XPOP)    ; then push it
  call XPPUSH
  or a           ; the stack full?
  jr nz,XPRESULT
  ld a,1         ; its value is due
  ld (XPWANT),a
  jp XPLOOP

; A closing bracket emits the operators
; back to its barrier. With no bracket
; open it ends the expression, and the
; caller takes it.

XPCLOSE:
  call XPTOP
  jr c,XPFINISH  ; no bracket open
  or a           ; its barrier?
  jr z,XPCLOSED
  call XPDROP    ; emit what it holds
  or a
  jr nz,XPRESULT
  jr XPCLOSE

; Drop the barrier and consume the
; bracket. What is now on top says whose
; bracket it was.

XPCLOSED:
  call XPPOP     ; the barrier
  call XPTAKE    ; past the bracket
  call XPTOP
  jp c,XPLOOP    ; a group's
  cp $F0         ; an array's
  jp z,XPARRCL
  cp $F2         ; FN's
  jp z,XPFNCLS
  cp $F1         ; a string function's
  jp z,XPFNCL
  call ISUNFN    ; a numeric function?
  jp nc,XPLOOP   ; no: a group's
  call XPDROP    ; apply it before
  or a           ; what follows
  jr nz,XPRESULT
  jp XPLOOP

; The expression ends: emit every
; pending operator. A barrier left means
; a bracket was never closed.

XPFINISH:
  call XPTOP
  jr c,XPDONE    ; all emitted
  or a           ; a bracket open
  jr z,XPSYNT    ; is SYNTAX
  call XPDROP    ; emit the top one
  or a
  jr nz,XPRESULT
  jr XPFINISH

XPDONE:
  ld a,(XPDEPTH)
  dec a          ; exactly one value,
  jr nz,XPSYNT   ; the result
  xor a          ; accepted
  jr XPRESULT

XPSYNT:
  ld a,1         ; SYNTAX
  jr XPRESULT

XPCAP:
  ld a,3         ; a breach or full

; Every exit: the status in A, the
; unread tail in HL and B and the peak
; in C.

XPRESULT:
  push af        ; the status
  ld hl,(XPINPUT)
  ld a,(XPLEFT)
  ld b,a         ; the tail
  ld a,(XPMAX)
  ld c,a         ; the peak
  pop af
  ret

; XPATOM's status 5: an array or FN
; opens, with HL and B at its bracket.
; Push its five entries, then its
; barrier, which consumes the bracket.
; A full stack ends the parse.

XPARROPN:
  ld (XPINPUT),hl
  ld a,b
  ld (XPLEFT),a  ; at the bracket
  ld a,(XPARCEL)
  call XPPUSHC   ; cell low byte
  ld a,(XPARCEL+1)
  call XPPUSHC   ; cell high byte
  ld a,(XPAKIND)
  call XPPUSHC   ; element kind
  xor a
  call XPPUSHC   ; no commas yet
  ld a,(XPAMARK)
  call XPPUSHC   ; F0h or F2h
  xor a          ; the barrier
  jp XPPREFIX    ; consumes the bracket

; A string function, or PEEK, FRE, POS
; or INP: push its token, a zero comma
; count and F1h, then its barrier.

XPSFUNC:
  call XPPUSHC   ; the function
  xor a
  call XPPUSHC   ; no commas yet
  ld a,$F1
  call XPPUSHC   ; its marker
  call XPTAKE    ; past the token
  call XPCHAR
  cp '('         ; its bracket must
  jr nz,XPSYNT   ; follow
  xor a          ; the barrier
  jp XPPREFIX

; A string function's closing bracket.
; XPARGCV takes its last argument, then
; XPSFN makes its arguments one value.

XPFNCL:
  call XPTOP     ; HL at its F1h
  dec hl
  dec hl
  ld a,(hl)      ; the function
  call XPARGCV   ; the last argument
  or a
  jr nz,XPRESULT
  call XPPOP     ; F1h
  call XPPOP     ; the comma count
  inc a
  ld (XPARN),a   ; the argument count
  call XPPOP     ; A = the function
  call XPSFN     ; emit it
  or a
  jr nz,XPRESULT
  jp XPARRDN     ; one value remains

; Push A, or end the whole parse with
; its status, leaving the caller's
; frame.

XPPUSHC:
  call XPPUSH
  or a
  ret z          ; pushed
  pop hl         ; not to the caller
  jr XPRESULT

; A comma. Inside an array's or a string
; function's brackets it ends a
; subscript or an argument. Outside any
; bracket it ends the expression, and
; inside any other bracket it is SYNTAX.

XPCOMMA:
  call XPTOP
  jp c,XPFINISH  ; outside brackets
  or a           ; a barrier?
  jr z,XPCOMMB
  call XPDROP    ; emit the top one
  or a
  jp nz,XPRESULT
  jr XPCOMMA

XPCOMMB:
  ld de,XPOPS    ; the stack's base
  push hl        ; the barrier's entry
  or a
  sbc hl,de      ; at the bottom?
  pop hl
  jp z,XPFINISH  ; then a group's
  dec hl
  ld a,(hl)      ; the entry below it
  cp $F1         ; a string function?
  jr z,XPCOMMF
  cp $F0         ; an array?
  jp nz,XPFINISH
  push hl        ; at its F0h
  call XPSUBCV   ; a subscript ends
  pop hl
  or a
  jp nz,XPRESULT
  jr XPCOMMN     ; count it

XPCOMMF:
  push hl        ; at its F1h
  dec hl
  dec hl
  ld a,(hl)      ; the function
  call XPARGCV   ; an argument ends
  pop hl
  or a
  jp nz,XPRESULT

XPCOMMN:
  dec hl         ; the comma count
  inc (hl)
  call XPTAKE    ; past the comma
  ld a,1         ; the next one is due
  ld (XPWANT),a
  jp XPLOOP

; FN's closing bracket: pop its entry.
; XPFNCALL makes its one argument the
; function's value, so the value count
; is unchanged.

XPFNCLS:
  call XPPOP     ; F2h
  call XPPOP     ; commas, always none
  call XPPOP     ; kind, unused
  call XPPOP     ; cell high byte
  ld (XPARCEL+1),a
  call XPPOP     ; cell low byte
  ld (XPARCEL),a
  call XPFNCALL  ; emit the call
  or a
  jp nz,XPRESULT
  jp XPLOOP

; An array's closing bracket. XPSUBCV
; takes the last subscript. The entry is
; popped before XPARRAY is called, so it
; can tell the outermost array by an
; empty stack.

XPARRCL:
  call XPSUBCV   ; the last subscript
  or a
  jp nz,XPRESULT
  call XPPOP     ; F0h
  call XPPOP     ; the comma count
  inc a
  ld (XPARN),a   ; subscripts
  call XPPOP     ; element kind
  ld (XPARKND),a
  call XPPOP     ; cell high byte
  ld (XPARCEL+1),a
  call XPPOP     ; cell low byte
  ld (XPARCEL),a
  call XPARRAY   ; emit the element
  or a
  jp nz,XPRESULT

XPARRDN:
  ld a,(XPARN)   ; n values
  dec a
  ld b,a         ; become one
  ld a,(XPDEPTH)
  sub b          ; n-1 fewer
  ld (XPDEPTH),a
  jp XPLOOP

; Skip the spaces and tabs in the span,
; and return A = the next byte, still
; unread, with HL at it. At the span's
; end A is 0 and HL has no meaning.
; Nothing past the span is read. BC and
; DE survive.

XPCHAR:
  ld a,(XPLEFT)  ; the bytes left
  or a
  ret z          ; none: A = 0
  ld hl,(XPINPUT)
  ld a,(hl)      ; the next byte
  cp 32          ; a space
  jr z,XPSPACE
  cp 9           ; a tab
  ret nz

XPSPACE:
  call XPTAKE    ; skip it
  jr XPCHAR

; Consume the byte at XPINPUT, which the
; caller knows is in the span. AF and HL
; change.

XPTAKE:
  ld hl,(XPINPUT)
  inc hl         ; past it
  ld (XPINPUT),hl
  ld a,(XPLEFT)  ; one byte fewer
  dec a
  ld (XPLEFT),a
  ret

; Push byte A on the operator stack.
; Return A = 0, or 3 when all 256
; entries are in use. B survives; C, DE
; and HL change.

XPPUSH:
  ld c,a         ; the byte
  ld hl,(XPCOUNT)
  ld a,h         ; 256 entries
  or a           ; already?
  jr nz,XPPFULL
  ld de,XPOPS    ; the stack's base
  add hl,de      ; the free entry
  ld (hl),c
  ld hl,(XPCOUNT)
  inc hl         ; one more
  ld (XPCOUNT),hl
  xor a          ; pushed
  ret

XPPFULL:
  ld a,3         ; the stack is full
  ret

; Look at the top entry. Carry set means
; the stack is empty, with A = 0.
; Otherwise carry is clear, A is the
; entry, Z is set for a barrier and HL
; holds its address. BC survives; DE
; may change.

XPTOP:
  ld hl,(XPCOUNT)
  ld a,h
  or l           ; empty?
  scf
  ret z          ; carry: empty
  dec hl         ; the top's index
  ld de,XPOPS
  add hl,de      ; its address
  ld a,(hl)
  or a           ; NC, Z: a barrier
  ret

; Pop the top entry into A. The stack
; must not be empty. BC survives; DE and
; HL change.

XPPOP:
  call XPTOP     ; A = the entry
  ld hl,(XPCOUNT)
  dec hl         ; one fewer
  ld (XPCOUNT),hl
  ret

; Pop the top operator and emit it
; through XPREDUCE, whose status A it
; returns. A binary one first lowers
; XPDEPTH by one, so XPREDUCE finds its
; right operand at XPDEPTH. Too few
; values is status 1. Main registers
; change.

XPDROP:
  call XPPOP
  ld c,a         ; the operator
  call ISUNFN    ; a function is unary
  jr c,XPUNARY
  cp $D0         ; so is minus
  jr z,XPUNARY
  cp $A8         ; and NOT
  jr z,XPUNARY
  ld a,(XPDEPTH)
  cp 2           ; two operands?
  jr c,XPBADDEP
  dec a          ; they become one
  ld (XPDEPTH),a
  jr XPCRED

XPUNARY:
  ld a,(XPDEPTH)
  or a           ; an operand?
  jr z,XPBADDEP

XPCRED:
  ld a,c         ; the operator
  jp XPREDUCE    ; its status is ours

XPBADDEP:
  ld a,1         ; SYNTAX
  ret

; Return in A the priority of operator
; A: ^ 127, unary minus 125, * and /
; 123, \ 122, MOD 121, + and - 119,
; relations 100, NOT 90, AND 80, OR 70
; and XOR 60. Only A and F change.

XPPREC:
  cp $5C         ; the \ operator
  jr z,XPPIDV
  cp $DD         ; MOD
  jr z,XPPMOD
  cp $DC         ; XOR
  jr z,XPPXOR
  cp $D0         ; unary minus
  jr z,XPPNEG
  cp $E0         ; a relation mask
  jr nc,XPPREL
  cp $A8         ; NOT
  jr z,XPPNOT
  cp $AE         ; ^
  jr z,XPPPOWER
  jr nc,XPPLOGIC
  cp $AC         ; * or /
  jr nc,XPPMUL
  ld a,119       ; + or -
  ret

XPPIDV:
  ld a,122       ; \
  ret

XPPMOD:
  ld a,121       ; MOD
  ret

XPPXOR:
  ld a,60        ; XOR
  ret

XPPNEG:
  ld a,125       ; unary minus
  ret

XPPREL:
  ld a,100       ; relations
  ret

XPPNOT:
  ld a,90        ; NOT
  ret

XPPPOWER:
  ld a,127       ; ^
  ret

XPPLOGIC:
  cp 175         ; AND, AFh
  ld a,80        ; AND
  ret z
  ld a,70        ; OR
  ret

XPPMUL:
  ld a,123       ; * and /
  ret

; The parser's state, 11 bytes, just
; after its code: XPCEND marks where the
; code ends. With XPOPS the parse uses
; 267 bytes.

XPCEND:
XPINPUT:
  DW 0           ; the next byte
XPLEFT:
  DB 0           ; bytes left in span
XPWANT:
  DB 0           ; 1: a value is due
XPDEPTH:
  DB 0           ; values held
XPMAX:
  DB 0           ; their peak
XPCOUNT:
  DW 0           ; stack entries
XPOP:
  DB 0           ; the incoming one
XPPRIOR:
  DB 0           ; its priority
XPREL:
  DB 0           ; relation signs seen
