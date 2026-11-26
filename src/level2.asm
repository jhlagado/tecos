; The Level II statements: CLS, OUT,
; RANDOMIZE, RANDOM, defInt, DEFSNG,
; DEFSTR, ON error and RESUME, with V2's
; POKE and PRINT's TAB( and SPC(.

; A byte argument is an expression that
; outArg floors at run time. A value
; outside 0 to 255 is ILLEGAL QUANTITY,
; raised through the transfer module.

; Compile CLS. The code clears the
; screen and homes the cursor with ESC
; [2J ESC [H, which the TEC-OS video
; terminal and a serial terminal both
; obey, then puts PRINT's column back to
; 0. Jumps on to the next statement.
; Main registers change.

tryCls:
  push hl        ; popNxt takes it back
  ld hl,Clsseq   ; the sequence
  ld (LITPTR),hl
  ld a,CLSLEN    ; its length
  ld (LITLEN),a
  call genLit    ; printed as text

; XOR A then LD (column),A.

  rst $18
  DB 2,175,$32
  ld de,RT_COL
  call rtWord    ; the console's column
  jp popNxt      ; next statement

; Compile OUT port,value with HL after
; OUT, each a byte argument. The code
; writes the value to the port, with
; the port on the high address lines
; too. A missing comma is SYNTAX. Jumps
; on to the next statement. Main
; registers change.

tryOut:
  call outArg    ; A = the port
  ld a,$F5       ; PUSH AF
  rst $08
  call expect    ; then the value
  DB ','
  call outArg    ; A = the value

; POP BC puts the port in B. LD C,B,
; then OUT (C),A.

  rst $18
  DB 4,$C1,$48,$ED,$79
  jp nextStmt

; Compile WAIT port,mask or WAIT
; port,mask,flip with HL after WAIT,
; each a byte argument. The code reads
; the port, exclusive-ORs the byte with
; flip, zero if it is not given, ANDs
; it with mask, and does so again until
; the result is not zero. Nothing
; breaks into the wait. A missing comma
; is SYNTAX. Jumps on to the next
; statement. Main registers change.

tryWait:
  call outArg    ; A = the port
  ld a,$F5       ; PUSH AF
  rst $08
  call expect    ; then the mask
  DB ','
  call outArg    ; A = the mask
  ld a,$F5       ; PUSH AF
  rst $08
  rst $20
  cp ','         ; a flip byte too?
  jr nz,waitNone
  inc hl         ; past the comma
  call outArg    ; A = the flip byte
  jr waitLoop

waitNone:
  ld a,175       ; XOR A: no flip
  rst $08

; LD D,A, POP AF, LD E,A and POP BC put
; flip in D, mask in E and the port in
; B. LD C,B, then IN A,(C), XOR D, AND
; E and JR Z back to the IN.

waitLoop:
  rst $18
  DB 5,$57,$F1,$5F,$C1,$48
  rst $18
  DB 6,$ED,$78,$AA,$A3,$28,$FA
  jp nextStmt

; Compile SWAP a,b with HL after SWAP.
; Each is a variable or an array
; element, and the two must be of one
; kind, or it is TYPE MISMATCH. The
; code has both addresses on the stack
; and exchanges the values a byte at a
; time: four bytes for an f32, two for
; an integer and three for a string's
; descriptor. Jumps on to the next
; statement. Main registers change.

trySwap:
  xor a
  ld (INTT),a    ; no element yet
  call swapOper  ; A = the first's kind
  push af
  call expect    ; then the second
  DB ','
  call swapOper
  pop bc         ; B = the first's kind
  cp b           ; the same kind?
  jp nz,typErr
  ld c,4         ; an f32's bytes
  or a
  jr z,swapSize
  ld c,2         ; an integer's
  dec a
  jr z,swapSize
  ld c,3         ; a descriptor's

; POP DE, POP HL and LD B,size, then
; LD A,(DE), LD C,(HL), LD (HL),A, LD
; A,C, LD (DE),A, INC HL, INC DE and
; DJNZ for each byte.

swapSize:
  rst $18
  DB 3,$D1,$E1,$06
  ld a,c
  rst $08        ; the size
  rst $18
  DB 5,$1A,$4E,$77,$79,$12
  rst $18
  DB 4,$23,$13,$10,$F7
  ld a,(INTT)
  or a           ; an element was used?
  jp z,nextStmt
  push hl        ; the source cursor
  jp xpEmpnx     ; free its slots

; Compile one of SWAP's operands at HL:
; code that pushes the address of the
; variable or element. Returns A its
; kind and HL after it. A name that
; cannot be one is SYNTAX. Main
; registers change.

swapOper:
  rst $20
  ld (ARSTART),hl
  call nameKs    ; A = its kind
  ld (TARGTYPE),a
  ld c,a
  ld a,(hl)
  cp '('         ; an element?
  jr z,swapElem
  ld a,c
  push af        ; the kind
  call vCell     ; DE = its cell
  rst $28        ; LD HL,cell
  ld a,$E5       ; PUSH HL
  rst $08
  pop af
  ret

swapElem:
  push bc        ; the kind
  ld a,1
  ld (INTT),a    ; slots are in use
  call arParse   ; pushes its address
  pop bc
  ld a,c
  ret

; Compile the expression at HL into
; code that leaves it in A as a byte
; argument. A string is TYPE MISMATCH.
; An integer operand alone, with no
; operator after it, is loaded by
; intByte's code with no f32
; arithmetic. Return HL after it. Main
; registers change.

outArg:
  push hl        ; the argument's start
  call intOper   ; an integer operand?
  jr c,outExpr
  call xpHasOp   ; with more to come?
  jr nz,outExpr
  pop af         ; drop the start
  push hl        ; the source cursor
  call intByte   ; the byte in A
  pop hl
  ret

outExpr:
  pop hl         ; from the start
  call fXpr      ; to slot 0
  push hl        ; the source cursor
  call setGo     ; for the error
  call selCv     ; the conversions
  xor a          ; slot 0
  call xpByte    ; checked in place
  ld a,$3A       ; LD A,(slot)
  rst $08
  xor a          ; slot 0
  call xpSlot    ; DE = its value
  rst $10

; The slot top's reset, RST 5, leaves
; A alone.

  call xpEmpty
  pop hl
  ret

; Compile RANDOMIZE with HL after its
; token. RANDOMIZE n seeds RND from the
; bits of n's magnitude, as RND(-ABS(n))
; does. RANDOMIZE alone goes on to
; RANDOM. Jumps on to the next
; statement. Main registers change.

tryRandZ:
  call spendSt   ; statement end?
  jr z,tryRand
  call fXpr      ; the seed to slot 0
  push hl        ; the source cursor
  push de        ; the slot's value
  call rndUse    ; RND alone
  pop de
  ld a,$21       ; LD HL,slot+3
  rst $08
  push de        ; the slot's value
  inc de
  inc de
  inc de         ; sign and exponent
  rst $10
  pop de

; SET 7,(HL) makes the seed negative,
; then LD HL,slot.

  rst $18
  DB 3,$CB,$FE,$21
  rst $10        ; the slot

; LD A,1 selects RND for MF_FN, then
; CALL MF_FN.

  rst $18
  DB 3,$3E,1,$CD
  ld hl,(NOUTRND)
  ld de,RN_ENT
  add hl,de      ; MF_FN, relocated
  ex de,hl
  rst $10
  jp xpEmpnx     ; next statement

; Compile RANDOM, or RANDOMIZE alone,
; with HL after it. The code mixes the
; R register into the top byte of RND's
; state, as RND(0) does. Jumps on to
; the next statement. Main registers
; change.

tryRand:
  push hl        ; popNxt takes it back

; LD A,R then LD HL,state+3.

  rst $18
  DB 3,$ED,$5F,$21
  ld de,RT_CTX+27
  call rtWord    ; the state's top byte

; XOR (HL) then LD (HL),A.

  rst $18
  DB 2,$AE,$77
  jp popNxt      ; next statement

; defInt, DEFSNG and DEFSTR, from
; tryDef with HL at INT or the S after
; DEF, then letters and ranges such as
; A-C. Names later in the source take
; the kind given their first letter, and
; nothing is emitted. A bad spelling,
; letter or range is SYNTAX. Jumps on
; to the next statement. Main registers
; change.

defInt:
  ld c,1         ; integer
  jr defNext

; S then TR or NG. DE holds the second
; letter in E and the third in D.

defS:
  inc hl         ; past the S
  ld c,2         ; STR: a string
  ld de,$5254    ; R and T
  ld a,(hl)
  cp e           ; T?
  jr z,defS2
  ld c,0         ; SNG: f32
  ld de,$474E    ; G and N
  cp e           ; N?
  jp nz,synErr

defS2:
  inc hl
  ld a,(hl)
  cp d           ; R or G?
  jp nz,synErr

defNext:
  inc hl         ; past the spelling

; C is the kind for each range: 0 f32,
; 1 integer and 2 string.

defList:
  call defLet    ; A = first letter
  ld b,a
  ld e,a         ; the last, so far
  rst $20
  cp $AB         ; a minus: a range?
  jr nz,defSet
  inc hl         ; past the minus
  call defLet    ; A = its last letter
  ld e,a
  cp b           ; in order?
  jp c,synErr

defSet:
  push hl        ; the source cursor
  ld a,e
  sub b          ; letters in it
  inc a
  ld e,b
  ld d,0         ; first letter
  ld hl,DEFTAB
  add hl,de      ; its entry
  ld b,a         ; letters to set

defFill:
  ld (hl),c      ; the kind
  inc hl
  djnz defFill
  pop hl
  rst $20
  cp ','         ; another range?
  jp nz,nextStmt
  inc hl         ; past the comma
  jr defList

; Return A, 0 to 25, for the letter at
; HL after spaces, and HL past it.
; Anything else is SYNTAX. A and HL
; change.

defLet:
  rst $20
  sub 'A'        ; a letter?
  jp c,synErr
  cp 26
  jp nc,synErr
  inc hl         ; past it
  ret

; Compile ON error GOTO line, from tryOn
; with HL at the ERR token: the source's
; error is ERR then OR. The code stores
; the handler's address in GOTRAP, and
; line 0 stores zero, which disarms the
; trap. In pass 2 any other line must
; exist, or it is UNDEF'D STATEMENT. The
; slot arena's base goes in GOEVL, so
; the trap can empty the arena. Jumps on
; to the next statement. Main registers
; change.

tryOnErr:
  inc hl         ; past ERR
  call expect    ; OR
  DB $B0
  call expect    ; GOTO
  DB $89
  call erLine    ; DE = the line
  ld a,d
  or e           ; line 0?
  call nz,onDLook
  rst $28        ; LD HL,handler
  ld a,$22       ; LD (GOTRAP),HL
  ld de,GOTRAP
  call emitGo
  ld de,(NOUTEVL)
  rst $28        ; LD HL,arena base
  ld a,$22       ; LD (GOEVL),HL
  ld de,GOTRAP+2
  call emitGo
  jp nextStmt

; Compile RESUME line with HL after its
; token, as GOTO line. RESUME alone and
; RESUME NEXT are SYNTAX. Main registers
; change.

tryResum:
  push hl        ; at the number
  call erLine    ; one is required
  pop hl         ; tryGoto reads it
  jp tryGoto

; Return DE, the line number at HL after
; spaces, and HL after it, and select
; the transfer module. No digits, or a
; number of 64000 or more, is SYNTAX.
; Main registers change.

erLine:
  call setGo     ; transfer selected
  rst $20
  cp '0'         ; a digit?
  jp c,synErr
  cp '9'+1
  jp nc,synErr
  call edLine    ; DE = the line
  jp c,synErr
  ret

; Compile POKE address,value with HL
; after POKE. The code floors the
; address, which must be -32768 to
; 65535, so -1 is FFFFh, or it is
; ILLEGAL QUANTITY. The value is a byte
; argument. A missing comma is SYNTAX.
; A whole number or an integer operand
; alone is loaded by intAddr's code.
; Jumps on to the next statement. Main
; registers change.

tryPoke:
  call intAddr   ; the address in HL?
  jr c,pkExpr
  ld a,$E5       ; PUSH HL
  rst $08
  jr pkValue

pkExpr:
  call fXpr      ; the address
  push hl
  call setGo     ; for the error
  call selCv     ; the conversions
  xor a          ; slot 0
  call xpSlot    ; DE = its value
  push de
  rst $28        ; LD HL,slot

; LD D,H and LD E,L, so F32ADR writes
; the word over the slot, then CALL
; F32ADR.

  rst $18
  DB 3,$54,$5D,$CD
  ld de,I6_ADR
  call i16Word   ; its address
  pop de
  ld a,$2A       ; LD HL,(slot)
  call emitW

; The address waits on the stack while
; the value is computed.

  ld a,$E5       ; PUSH HL
  rst $08
  call xpEmpty   ; reset the slot top
  pop hl

pkValue:
  call expect    ; then the value
  DB ','
  call outArg    ; A = the value

; POP HL then LD (HL),A.

  rst $18
  DB 2,$E1,$77
  jp nextStmt

; Compile TAB(n) or SPC(n) in a PRINT
; list, with HL at the token and A the
; token. n is a byte argument. TAB moves
; to column n and prints nothing when
; PRINT is there or past it. SPC prints
; n spaces. A semicolon is implied after
; either. A missing bracket, or more
; than one expression inside it, is
; SYNTAX. Goes on to the rest of the
; PRINT list. Main registers change.

prTab:
  push af        ; TAB or SPC
  inc hl         ; past the token
  push hl        ; the argument
  ld b,1         ; its bracket open

; Find the matching bracket, skipping
; any in string literals, and cut the
; source there so outArg takes only n.

ptScan:
  ld a,(hl)
  or a           ; no closing bracket?
  jp z,synErr
  inc hl
  cp 34          ; a quoted string
  jr z,ptQuote
  cp '('         ; one deeper
  jr nz,ptClose
  inc b
  jr ptScan

ptQuote:
  ld a,(hl)
  or a           ; open at the line end?
  jp z,synErr
  inc hl
  cp 34          ; the closing quote?
  jr nz,ptQuote
  jr ptScan

ptClose:
  cp ')'         ; one shallower
  jr nz,ptScan
  djnz ptScan    ; until balanced
  dec hl         ; at the bracket
  ld (hl),0      ; cut the source
  ld (PTCUT),hl
  pop hl         ; the argument
  call outArg    ; A = n at run time
  ld a,(hl)
  or a           ; the whole of it?
  jp nz,synErr
  ld hl,(PTCUT)
  ld (hl),')'    ; put the bracket back
  inc hl         ; past it
  pop af         ; TAB or SPC
  push hl        ; the source cursor
  push af

; The spaces PRINT shares, emitted the
; first time with a JP over them, which
; keeps A.

  call spRun
  ld a,$47       ; LD B,A: n
  rst $08
  pop af
  cp $A6         ; SPC?
  jr z,ptspc
  ld a,$3A       ; LD A,(column)
  ld de,RT_COL
  call emitRt    ; the console's column

; SUB B, then JR NC over the 15 bytes
; to the loop's end when the column is
; at or past n. Otherwise NEG and LD B,A
; give the spaces wanted.

  rst $18
  DB 6,$90,$30,15,$ED,$44,$47
  jr ptLoop      ; the loop follows

; OR A, then JR Z over the 12 bytes of
; the loop when n is zero.

ptspc:
  rst $18        ; no spaces?
  DB 3,$B7,$28,12

; Print B spaces, one at a time: PUSH
; BC, LD HL,a space.

ptLoop:
  rst $18
  DB 2,$C5,$21
  ld de,(PRSPACE)
  rst $10        ; the space

; LD B,1, then CALL RT_PRINT, which
; prints B bytes from HL.

  rst $18
  DB 3,$06,1,$CD
  ld de,RT_PRINT
  call rtWord    ; the console's entry

; POP BC, then DJNZ back to the PUSH.

  rst $18
  DB 3,$C1,$10,$F4
  pop hl         ; the source cursor
  jp semiaft     ; as after a semicolon
Clsseq:   DB    27,"[2J",27,"[H"
CLSLEN    EQU   $-Clsseq
