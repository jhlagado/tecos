; The precedence parser. It reads one
; expression's tokens once, left to
; right, and calls back into the
; compiler to emit code: xpAtom for each
; value and xpReduce for each operation,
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
; unchanged. xpAtom's status 5 is not an
; error: an array or FN opens, its cell
; in XPARCEL and its marker in XPAMARK.
; XpDepth counts the values the
; generated code holds, XpMax its peak.

; Brackets have their own callbacks:
; xpSubCv after each subscript, xpArray
; at an array's closing bracket, xpArgCv
; after each string function argument,
; xpSFn at its closing bracket and
; xpFncall at FN's. Each returns a
; status as xpReduce does.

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

xpParse:
  ld (XpInput),hl
  ld a,b         ; bytes in the span
  ld (XpLeft),a  ; all of them unread
  xor a          ; no values yet
  ld (XpDepth),a
  ld (XpMax),a   ; nor a peak
  ld h,a         ; an empty stack
  ld l,a
  ld (XpCount),hl
  inc a          ; a value comes first
  ld (XpWant),a

; Each pass reads one byte. XpWant says
; whether a value or an operator is due.
; Where a value is due, the span's end,
; a closing bracket or a delimiter is
; SYNTAX.

xpLoop:
  call xpChar    ; A = next, 0 at end
  ld c,a         ; kept for xpOper
  ld a,(XpWant)  ; a value due?
  or a
  jp z,xpOper    ; no: an operator

; The span's end, a closing bracket, a
; statement's end, a PRINT or list
; separator, and TAB( or SPC(, which
; belong to PRINT alone, are SYNTAX.

  ld a,c
  call inSet
  DB 7,0,41,58,59,44,$A3,$A6
  jp z,xpSynt
  call isUnFn    ; a numeric function?
  jp c,xpFunc

; String functions, and PEEK, FRE, POS
; and INP, take their arguments through
; xpSfunc.

  cp $C4         ; STR$ of a word may
  jp z,xpStrAt   ; be one value
  call isSFn
  jp c,xpSfunc

  cp '('         ; a group
  jr z,xpOpen
  cp $AA         ; unary plus does
  jr z,xpPlus    ; nothing
  cp $AB         ; unary minus has
  jr z,xpMinus   ; its own priority
  cp $A8         ; NOT waits for its
  jr z,xpPrefix  ; value

; Anything else is a value for xpAtom,
; which is given the whole unread span.

  ld hl,(XpInput)
  ld a,(XpLeft)  ; the bytes left
  ld b,a
  call xpAtom    ; emit the value

xpAtRes:
  or a
  jr z,xpATok    ; it is done
  cp 5           ; an array or FN
  jp z,xpArrOpn  ; opens its bracket
  jp xpResult    ; the callback's error

; Check the callback's contract before
; trusting it: it consumed at least one
; byte, B fell by exactly the bytes HL
; moved and the value count still fits
; a byte. A breach is status 3.

xpATok:
  ld a,(XpLeft)  ; bytes before it
  cp b           ; success must consume
  jp z,xpCap     ; none consumed
  jp c,xpCap     ; or B grew
  sub b          ; bytes consumed
  ld e,a
  ld d,0         ; DE = that count
  push hl        ; the callback's tail
  ld hl,(XpInput)
  add hl,de      ; where it should be
  ex de,hl
  pop hl
  push hl
  or a           ; no borrow
  sbc hl,de      ; the same place?
  pop hl
  jp nz,xpCap    ; no: a breach
  ld (XpInput),hl
  ld a,b         ; accept the tail
  ld (XpLeft),a
  ld a,(XpDepth)
  inc a          ; one more value
  jp z,xpCap     ; more than 255
  ld (XpDepth),a
  ld c,a
  ld a,(XpMax)   ; a new peak?
  cp c
  jr nc,xpGot
  ld a,c
  ld (XpMax),a   ; record it

xpGot:
  xor a          ; an operator is due

xpValue:
  ld (XpWant),a
  jp xpLoop

; A numeric function: push its token,
; then its bracket's barrier, so its own
; closing bracket applies it.

xpFunc:
  call xpPush    ; the function
  or a           ; the stack full?
  jp nz,xpResult
  call xpTake    ; past the token
  call xpChar
  cp '('         ; its bracket must
  jp nz,xpSynt   ; follow
  xor a          ; the barrier
  jr xpPrefix

xpOpen:
  xor a          ; a group's barrier
  jr xpPrefix

xpMinus:
  ld a,$D0       ; no token uses D0h

; Push a prefix or a barrier, then
; consume its byte. Nothing is reduced,
; since no value precedes it.

xpPrefix:
  call xpPush
  or a           ; the stack full?
  jp nz,xpResult

xpPlus:
  call xpTake    ; past its byte
  jp xpLoop      ; a value is still due

; An operator is due. A bracket closes a
; group and a comma may end a subscript
; or argument. Adjacent >, = and < join
; into one relation mask.

xpOper:
  ld a,c         ; the byte
  cp ')'
  jp z,xpClose
  cp ','         ; between arguments?
  jp z,xpComma
  cp $B1         ; below >
  jr c,xpNormal
  cp $B4         ; above <
  jr nc,xpNormal
  xor a          ; no sign yet
  ld (XpRel),a

xpReLoop:
  ld a,c         ; >, = or <
  sub $B1        ; 0, 1 or 2
  ld b,a
  ld a,1         ; > is bit 0
  dec b
  jp m,xpReLBit
  add a,a        ; = is bit 1
  dec b
  jp m,xpReLBit
  add a,a        ; < is bit 2

xpReLBit:
  ld b,a         ; this sign's bit
  ld a,(XpRel)   ; the signs so far
  and b          ; a sign repeated,
  jp nz,xpSynt   ; as in <<, is SYNTAX
  ld a,(XpRel)
  or b           ; add this one
  ld (XpRel),a
  call xpTake    ; past the sign
  call xpChar    ; spaces may part the
  ld c,a         ; signs, as in < =
  cp $B1
  jr c,xpREnd    ; no further sign
  cp $B4
  jr c,xpReLoop  ; another sign

xpREnd:
  ld a,(XpRel)
  or $E0         ; operator E1..E7
  jr xpIn

; + to OR are binary operators. Any
; other byte ends the expression, and
; the caller takes it.

xpNormal:
  cp $5C         ; the \ of 7 \ 2
  jr z,xpBinary
  cp $DC         ; XOR
  jr z,xpBinary
  cp $DD         ; MOD
  jr z,xpBinary
  cp $AA         ; below +
  jp c,xpFinish
  cp $B1         ; above OR
  jr nc,xpFinish

xpBinary:
  ld (XpOp),a    ; kept over xpTake
  call xpTake    ; past the operator
  ld a,(XpOp)

; Emit every pending operator that binds
; at least as tightly as the incoming
; one, so that equal priority is left
; associative, then push it. A barrier
; stops the search.

xpIn:
  ld (XpOp),a    ; the incoming one
  call xpPreC
  ld (XpPrior),a

xpRedLp:
  call xpTop
  jr c,xpInsert  ; nothing pending
  or a           ; a barrier
  jr z,xpInsert
  call xpPreC
  ld b,a         ; the top's priority
  ld a,(XpPrior)
  cp b           ; against the incoming
  jr c,xpRedNow  ; top is tighter
  jr nz,xpInsert

xpRedNow:
  call xpDrop    ; emit the top one
  or a
  jr nz,xpResult
  jr xpRedLp

xpInsert:
  ld a,(XpOp)    ; then push it
  call xpPush
  or a           ; the stack full?
  jr nz,xpResult
  ld a,1         ; its value is due
  jp xpValue     ; a value is due

; A closing bracket emits the operators
; back to its barrier. With no bracket
; open it ends the expression, and the
; caller takes it.

xpClose:
  call xpTop
  jr c,xpFinish  ; no bracket open
  or a           ; its barrier?
  jr z,xpClosed
  call xpDrop    ; emit what it holds
  or a
  jr nz,xpResult
  jr xpClose

; Drop the barrier and consume the
; bracket. What is now on top says whose
; bracket it was.

xpClosed:
  call xpPop     ; the barrier
  call xpTake    ; past the bracket
  call xpTop
  jp c,xpLoop    ; a group's
  cp $F0         ; an array's
  jp z,xpArrCl
  cp $F2         ; FN's
  jp z,xpFnCls
  cp $F1         ; a string function's
  jp z,xpFnCl
  call isUnFn    ; a numeric function?
  jp nc,xpLoop   ; no: a group's
  call xpDrop    ; apply it before
  or a           ; what follows
  jr nz,xpResult
  jp xpLoop

; The expression ends: emit every
; pending operator. A barrier left means
; a bracket was never closed.

xpFinish:
  call xpTop
  jr c,xpDone    ; all emitted
  or a           ; a bracket open
  jr z,xpSynt    ; is SYNTAX
  call xpDrop    ; emit the top one
  or a
  jr nz,xpResult
  jr xpFinish

xpDone:
  ld a,(XpDepth)
  dec a          ; exactly one value,
  jr nz,xpSynt   ; the result
  xor a          ; accepted
  jr xpResult

xpSynt:
  ld a,1         ; SYNTAX
  jr xpResult

xpCap:
  ld a,3         ; a breach or full

; Every exit: the status in A, the
; unread tail in HL and B and the peak
; in C.

xpResult:
  push af        ; the status
  ld hl,(XpInput)
  ld a,(XpLeft)
  ld b,a         ; the tail
  ld a,(XpMax)
  ld c,a         ; the peak
  pop af
  ret

; xpAtom's status 5: an array or FN
; opens, with HL and B at its bracket.
; Push its five entries, then its
; barrier, which consumes the bracket.
; A full stack ends the parse.

xpArrOpn:
  ld (XpInput),hl
  ld a,b
  ld (XpLeft),a  ; at the bracket
  ld a,(XPARCEL)
  call xpPushC   ; cell low byte
  ld a,(XPARCEL+1)
  call xpPushC   ; cell high byte
  ld a,(XPAKIND)
  call xpPushC   ; element kind
  xor a
  call xpPushC   ; no commas yet
  ld a,(XPAMARK)
  call xpPushC   ; F0h or F2h
  xor a          ; the barrier
  jp xpPrefix    ; consumes the bracket

; A string function, or PEEK, FRE, POS
; or INP: push its token, a zero comma
; count and F1h, then its barrier.

xpSfunc:
  call xpPushC   ; the function
  xor a
  call xpPushC   ; no commas yet
  ld a,$F1
  call xpPushC   ; its marker
  call xpTake    ; past the token
  call xpChar
  cp '('         ; its bracket must
  jr nz,xpSynt   ; follow
  xor a          ; the barrier
  jp xpPrefix

; A string function's closing bracket.
; xpArgCv takes its last argument, then
; xpSFn makes its arguments one value.

xpFnCl:
  call xpTop     ; HL at its F1h
  dec hl
  dec hl
  ld a,(hl)      ; the function
  call xpArgCv   ; the last argument
  or a
  jr nz,xpResult
  call xpPop     ; F1h
  call xpPop     ; the comma count
  inc a
  ld (XPARN),a   ; the argument count
  call xpPop     ; A = the function
  call xpSFn     ; emit it
  or a
  jr nz,xpResult
  jp xpArrDn     ; one value remains

; Push A, or end the whole parse with
; its status, leaving the caller's
; frame.

xpPushC:
  call xpPush
  or a
  ret z          ; pushed
  pop hl         ; not to the caller
  jr xpResult

; A comma. Inside an array's or a string
; function's brackets it ends a
; subscript or an argument. Outside any
; bracket it ends the expression, and
; inside any other bracket it is SYNTAX.

xpComma:
  call xpTop
  jp c,xpFinish  ; outside brackets
  or a           ; a barrier?
  jr z,xpComMb
  call xpDrop    ; emit the top one
  or a
  jp nz,xpResult
  jr xpComma

xpComMb:
  ld de,XPOPS    ; the stack's base
  push hl        ; the barrier's entry
  or a
  sbc hl,de      ; at the bottom?
  pop hl
  jp z,xpFinish  ; then a group's
  dec hl
  ld a,(hl)      ; the entry below it
  cp $F1         ; a string function?
  jr z,xpComMf
  cp $F0         ; an array?
  jp nz,xpFinish
  push hl        ; at its F0h
  call xpSubCv   ; a subscript ends
  pop hl
  or a
  jp nz,xpResult
  jr xpComMn     ; count it

xpComMf:
  push hl        ; at its F1h
  dec hl
  dec hl
  ld a,(hl)      ; the function
  call xpArgCv   ; an argument ends
  pop hl
  or a
  jp nz,xpResult

xpComMn:
  dec hl         ; the comma count
  inc (hl)
  call xpTake    ; past the comma
  ld a,1         ; the next one is due
  jp xpValue     ; a value is due

; FN's closing bracket: pop its entry.
; xpFncall makes its one argument the
; function's value, so the value count
; is unchanged.

xpFnCls:
  call xpPop     ; F2h
  call xpPop     ; commas, always none
  call xpPop     ; kind, unused
  call xpPop     ; cell high byte
  ld (XPARCEL+1),a
  call xpPop     ; cell low byte
  ld (XPARCEL),a
  call xpFncall  ; emit the call
  or a
  jp nz,xpResult
  jp xpLoop

; An array's closing bracket. xpSubCv
; takes the last subscript. The entry is
; popped before xpArray is called, so it
; can tell the outermost array by an
; empty stack.

xpArrCl:
  call xpSubCv   ; the last subscript
  or a
  jp nz,xpResult
  call xpPop     ; F0h
  call xpPop     ; the comma count
  inc a
  ld (XPARN),a   ; subscripts
  call xpPop     ; element kind
  ld (XPARKND),a
  call xpPop     ; cell high byte
  ld (XPARCEL+1),a
  call xpPop     ; cell low byte
  ld (XPARCEL),a
  call xpArray   ; emit the element
  or a
  jp nz,xpResult

xpArrDn:
  ld a,(XPARN)   ; n values
  dec a
  ld b,a         ; become one
  ld a,(XpDepth)
  sub b          ; n-1 fewer
  ld (XpDepth),a
  jp xpLoop

; Skip the spaces and tabs in the span,
; and return A = the next byte, still
; unread, with HL at it. At the span's
; end A is 0 and HL has no meaning.
; Nothing past the span is read. BC and
; DE survive.

xpChar:
  ld a,(XpLeft)  ; the bytes left
  or a
  ret z          ; none: A = 0
  ld hl,(XpInput)
  ld a,(hl)      ; the next byte
  cp 32          ; a space
  jr z,xpSpace
  cp 9           ; a tab
  ret nz

xpSpace:
  call xpTake    ; skip it
  jr xpChar

; Consume the byte at XpInput, which the
; caller knows is in the span. AF and HL
; change.

xpTake:
  ld hl,(XpInput)
  inc hl         ; past it
  ld (XpInput),hl
  ld a,(XpLeft)  ; one byte fewer
  dec a
  ld (XpLeft),a
  ret

; Push byte A on the operator stack.
; Return A = 0, or 3 when all 256
; entries are in use. B survives; C, DE
; and HL change.

xpPush:
  ld c,a         ; the byte
  ld hl,(XpCount)
  ld a,h         ; 256 entries
  or a           ; already?
  jr nz,xpPFull
  ld de,XPOPS    ; the stack's base
  add hl,de      ; the free entry
  ld (hl),c
  ld hl,(XpCount)
  inc hl         ; one more
  ld (XpCount),hl
  xor a          ; pushed
  ret

xpPFull:
  ld a,3         ; the stack is full
  ret

; Look at the top entry. Carry set means
; the stack is empty, with A = 0.
; Otherwise carry is clear, A is the
; entry, Z is set for a barrier and HL
; holds its address. BC survives; DE
; may change.

xpTop:
  ld hl,(XpCount)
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

xpPop:
  call xpTop     ; A = the entry
  ld hl,(XpCount)
  dec hl         ; one fewer
  ld (XpCount),hl
  ret

; Pop the top operator and emit it
; through xpReduce, whose status A it
; returns. A binary one first lowers
; XpDepth by one, so xpReduce finds its
; right operand at XpDepth. Too few
; values is status 1. Main registers
; change.

xpDrop:
  call xpPop
  ld c,a         ; the operator
  call isUnFn    ; a function is unary
  jr c,xpUnary
  cp $D0         ; so is minus
  jr z,xpUnary
  cp $A8         ; and NOT
  jr z,xpUnary
  ld a,(XpDepth)
  cp 2           ; two operands?
  jr c,xpBadDep
  dec a          ; they become one
  ld (XpDepth),a
  jr xpCred

xpUnary:
  ld a,(XpDepth)
  or a           ; an operand?
  jr z,xpBadDep

xpCred:
  ld a,c         ; the operator
  jp xpReduce    ; its status is ours

xpBadDep:
  ld a,1         ; SYNTAX
  ret

; Return in A the priority of operator
; A: ^ 127, unary minus 125, * and /
; 123, \ 122, MOD 121, + and - 119,
; relations 100, NOT 90, AND 80, OR 70
; and XOR 60. A, B and F change.

xpPreC:
  cp $E0         ; a relation mask?
  jr c,xpPLook
  ld a,$E0       ; all share one

xpPLook:
  push hl
  ld hl,XpPTab
  ld b,XPPTABN   ; the operators

xpPLoop:
  cp (hl)        ; this one?
  inc hl
  jr z,xpPHit
  inc hl         ; past its priority
  djnz xpPLoop
  ld a,119       ; + or -
  pop hl
  ret

xpPHit:
  ld a,(hl)      ; its priority
  pop hl
  ret

; Each operator and its priority.

XpPTab:
  DB $5C,122     ; \
  DB $DD,121     ; MOD
  DB $DC,60      ; XOR
  DB $D0,125     ; unary minus
  DB $E0,100     ; relations
  DB $A8,90      ; NOT
  DB $AE,127     ; ^
  DB 175,80      ; AND, AFh
  DB $B0,70      ; OR
  DB $AC,123     ; *
  DB $AD,123     ; /
XPPTABN   EQU   ($-XpPTab)/2

; The parser's state, 11 bytes, just
; after its code: XpCEnd marks where the
; code ends. With XPOPS the parse uses
; 267 bytes.

XpCEnd:
XpInput:
  DW 0           ; the next byte
XpLeft:
  DB 0           ; bytes left in span
XpWant:
  DB 0           ; 1: a value is due
XpDepth:
  DB 0           ; values held
XpMax:
  DB 0           ; their peak
XpCount:
  DW 0           ; stack entries
XpOp:
  DB 0           ; the incoming one
XpPrior:
  DB 0           ; its priority
XpRel:
  DB 0           ; relation signs seen

; STR$ goes to xpAtom first, which
; takes STR$(V%) of an integer as one
; value. Status 6 declines it, and it
; is a string function as before.

xpStrAt:
  ld hl,(XpInput)
  ld a,(XpLeft)  ; the bytes left
  ld b,a
  call xpAtom    ; STR$(V%)?
  cp 6           ; declined?
  jp nz,xpAtRes  ; no: its status
  ld a,$C4       ; STR$ as a function
  jp xpSfunc
