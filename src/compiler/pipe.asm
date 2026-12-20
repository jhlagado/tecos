; The expression pipeline's front end.
; Every numeric value an assignment,
; IF, PRINT or a statement's argument
; takes is recorded once, by pRec, in
; reverse Polish order: integer and f32
; values and literals, integer
; elements, the operators and the
; functions of one f32. Then:
;
; - all integer: the range pipeline's
;   rewrites, analysis and checks, and
;   code in HL or C:HL;
; - else, or when that cannot prove
;   it, F32LET.ASM's code on the
;   values, the recording taken again
;   without rewrites, which are exact
;   for integers alone.
;
; A value too long for RGRECS is
; FORMULA TOO COMPLEX. PCTX says how
; the value is used, as F32LET.ASM
; lists.

; Record the value at XPSOURCE, with HL
; and B after it and Z. A parser
; failure is its error, as xpStat
; gives it. Main registers change.

pRec:
  xor a          ; zero
  ld (RGCOUNT),a    ; no records yet
  ld (RGK),a     ; no f32 literals
  ld (RGADR),a   ; values, not places
  call xpSpan    ; HL, B = the rest
  call xpParse   ; A = its status
  ld c,a         ; the status
  ld a,c         ; the status
  or a           ; Z: accepted
  ret z          ; with HL and B
  jp xpStat      ; else its error

; Z when every record is an integer
; step, an integer element of two
; subscripts among them, else NZ. A, B
; and HL change.

pInts:
  ld a,(RGCOUNT)    ; the count
  ld b,a         ; records

.inlp:
  ld a,b         ; the next one down
  dec a          ; its index
  call rgOp      ; its operation
  cp RG_E2       ; two subscripts?
  jr z,.innx     ; an integer's
  cp RG_FVAR     ; an f32 step?
  jr nc,.inno    ; yes

.innx:
  djnz .inlp     ; the rest
  xor a          ; Z: integers alone
  ret

.inno:
  or a           ; NZ, as RG_FVAR > 0
  ret

; Z when the value's type is the
; target's: a string for PCTX 7, else a
; number. A changes.

pTyOk:
  push hl        ; kept
  ld a,(RGCOUNT)    ; the root
  dec a
  call rgType    ; 1 a string
  ld l,a
  ld a,(PCTX)    ; a string target?
  cp 7
  ld a,1
  jr z,.tyc
  xor a          ; a number

.tyc:
  cp l           ; the same?
  pop hl
  ret

; For an integer target: a root / of
; integers becomes RG_IFDV, I16DIV's,
; which rounds down as the store rounds
; the f32 quotient. A, B and HL change.

pFdiv:
  ld a,(RGCOUNT)    ; the root
  dec a
  call rgOp      ; HL at its record
  cp RG_FDIV     ; /?
  ret nz         ; no
  ld (hl),RG_IFDV   ; rounded down
  call pInts     ; integers alone?
  ret z          ; yes: kept
  ld a,(RGCOUNT)    ; else / again
  dec a
  call rgRec     ; HL at the root
  ld (hl),RG_FDIV
  ret

; Prove an integer value whose root is
; not narrowed: a word, as IF, PRINT,
; an f32 target and fXpr take it.
; Carry when it is not one. Then mark
; it, ready for rgEmit. Main
; registers change.

pWord:
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  ret c          ; not provable
  ld a,1         ; the root is not
  ld (RGCOND),a  ; narrowed
  ld a,(RGCOUNT)    ; the count
  dec a          ; the root
  call rgFits    ; a word?
  call nc,rgAdmit   ; the checks
  ld a,0         ; RGCOND cleared,
  ld (RGCOND),a  ; carry kept
  ret c          ; not provable
  jp rgMark      ; truths in A

; Emit the store of HL as an f32 at DE:
; LD (DE),HL, LD HL,DE, LD D,H, LD E,L
; and CALL I16F32, which reads the word
; first, so it works in place. Main
; registers change.

pToF:
  call intHooks  ; the conversions
  push de        ; the place
  ld a,$22       ; LD (place),HL
  call emitW     ; emitted
  pop de         ; the place
  rst $28        ; LD HL,place
  rst $18        ; LD D,H: LD E,L
  DB 2,$54,$5D
  ld de,I6_TOF   ; CALL I16F32
  jp i16Call     ; relocated

; When the value is one integer
; variable, constant or f32 literal,
; emit its f32 at DE with Z: LD HL,cell,
; LD DE,place and CALL I16F32 for a
; variable; a literal's f32 bytes, LD
; HL, LD (DE),HL, LD HL and LD
; (DE+2),HL.
; Else NZ with nothing emitted. Main
; registers change.

pConst:
  ld a,(RGCOUNT)    ; one record?
  dec a
  ret nz         ; no
  push de        ; the place
  call rgOp      ; record 0's operation
  cp RG_LOAD     ; a variable?
  jr z,.pcv      ; yes
  cp RG_FLIT     ; an f32 literal?
  jr z,.pcf
  cp RG_CONST    ; a constant?
  pop hl         ; the place
  ret nz         ; no
  push hl        ; the place
  xor a          ; record 0
  call rgValA    ; DE = its word
  call rgWtoF    ; DE:HL = its f32

; Its f32 DE:HL stored at the place on
; the stack.

.pcst:
  ex de,hl       ; DE = the low word
  ex (sp),hl     ; the high one kept
  push hl        ; the place
  ld a,$21       ; LD HL,low word
  call emitW
  pop de         ; the place
  push de
  ld a,$22       ; LD (place),HL
  call emitW
  pop hl         ; the place
  inc hl         ; plus 2
  inc hl
  ex (sp),hl     ; HL = the high word
  ex de,hl       ; into DE
  ld a,$21       ; LD HL,high word
  call emitW
  pop de         ; the place plus 2
  ld a,$22       ; LD (place+2),HL
  call emitW
  xor a          ; Z: stored
  ret

; An f32 literal: its bytes from RGPOOL.

.pcf:
  xor a          ; record 0
  call rgValA    ; E = its number
  ld a,e         ; 4 bytes each
  add a,a
  add a,a
  ld hl,RGPOOL   ; its bytes
  call rgIdx
  ld e,(hl)      ; the low word
  inc hl
  ld d,(hl)
  inc hl
  ld a,(hl)      ; the high word
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl       ; DE:HL
  jr .pcst       ; stored

.pcv:
  call intHooks  ; the conversions
  xor a          ; record 0
  call rgCell    ; DE = its cell
  ld a,$21       ; LD HL,cell
  call emitW
  pop de         ; the place
  ld a,$11       ; LD DE,place
  call emitW
  ld de,I6_TOF   ; CALL I16F32
  call i16Call   ; relocated
  xor a          ; Z: stored
  ret

; Compile V = value with V's kind in
; TARGTYPE, its cell in TARGCELL and
; the value at XPSOURCE, then jump to
; the next statement. Text after the
; value is slice's; a value of the
; other type, TYPE MISMATCH. Main
; registers change.

pLet:
  ld a,(TARGTYPE)   ; 0 f32, 1 integer,
  cp 2           ; 2 string: PCTX 7
  jr nz,.lk
  ld a,7

.lk:
  ld (PCTX),a    ; how it is stored
  call pRec      ; recorded
  call spendSt   ; nothing after it?
  jp nz,slice    ; more follows
  call pLetS     ; stored
  jp nextStmt    ; done

; Emit V = the value pLetR recorded,
; as pLet, and return with HL kept.
; Main registers change.

pLetS:
  call pTyOk     ; the target's type?
  jp nz,typErr   ; no
  push hl        ; the source cursor
  ld a,(PCTX)    ; a string?
  cp 7
  jr z,.lstr
  or a           ; an integer target?
  jr z,.lint     ; no: an f32 one
  call pFdiv     ; / rounded down?

.lint:
  call pInts     ; integers alone?
  jr nz,.lf32    ; no: f32 code
  ld a,(PCTX)    ; an integer target?
  or a           ; an integer target?
  jr z,.lfw      ; no: an f32 one
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  call nc,rgAdmit   ; the checks
  jr c,.lre      ; not provable
  call rgMark    ; truths in A
  call rgEmit    ; the value in HL
  ld a,$22       ; LD (target),HL
  ld de,(TARGCELL)  ; the target
  call emitW     ; the store
  jr .ldone      ; done

; An integer value for an f32 target,
; a word computed in HL and promoted
; in place.

.lfw:
  call pWord     ; a proven word?
  jr c,.lre      ; no
  ld de,(TARGCELL)  ; the target
  call pConst    ; a constant?
  jr z,.ldone    ; stored
  call rgEmit    ; the value in HL
  ld de,(TARGCELL)  ; the target
  call pToF      ; promoted
  jr .ldone      ; done

.lre:
  call pRec      ; again, unrewritten

.lf32:
  ld a,(PCTX)    ; an f32 target?
  or a
  jr nz,.lfe     ; no
  ld de,(TARGCELL)  ; a literal alone
  call pConst    ; stored?
  jr z,.ldone

.lfe:
  call f32Emit   ; the code
  jr .ldone

; A string: a variable or literal alone
; stored straight to the target, else
; its descriptor from T0 to the target,
; LD HL,T0, LD DE,cell, LD BC,3, LDIR.

.lstr:
  ld a,(RGCOUNT)    ; one record?
  dec a
  jr nz,.lsx     ; no
  call rgOp      ; of record 0
  cp RG_SVAR     ; a variable?
  jr z,.lsl
  cp RG_SLIT     ; a literal?
  jr nz,.lsx

.lsl:
  xor a          ; record 0
  ld de,(TARGCELL)  ; to the target
  call fSLeaf    ; stored
  jr .ldone

.lsx:
  call f32Emit   ; the value in T0
  xor a          ; LD HL,T0
  call fTAddr
  rst $28
  ld de,(TARGCELL)  ; LD DE,cell
  ld a,$11
  call emitW
  rst $18        ; LD BC,3: LDIR
  DB 5,$01,3,0,$ED,$B0

.ldone:
  pop hl         ; the cursor
  ret

; Compile IF's condition at HL with its
; jump to the false branch, then jump
; on to ifAfter for THEN or GOTO. A
; word in HL is tested by its
; relation's flags or its truth, as
; RGLOGIC.ASM marks it; an f32 in T0 by
; LD A,(T0+3) and OR A for a relation's
; -1 or 0, else by its exponent's bits.
; A string is TYPE MISMATCH, and no
; THEN or GOTO after it SYNTAX. Main
; registers change.

pIf:
  rst $20        ; past spaces
  ld (XPSOURCE),hl  ; its start
  push hl        ; kept
  ld a,2         ; a condition
  ld (PCTX),a
  call pRec      ; recorded
  call pTyOk     ; a number?
  jp nz,typErr   ; no
  rst $20        ; the next byte
  cp $A7         ; THEN?
  jr z,.ifk
  cp $89         ; or GOTO?
  jp nz,synErr   ; else SYNTAX

.ifk:
  push hl        ; after it
  call pInts     ; integers alone?
  jr nz,.iff     ; no: f32 code
  ld a,1         ; a condition: its
  ld (RGCOND),a  ; root jumps
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  jr c,.ifr      ; not provable
  ld a,(RGCOUNT)    ; the count
  dec a          ; the condition
  call rgFits    ; a word?
  call nc,rgAdmit   ; the checks
  jr c,.ifr      ; not provable
  call rgMark    ; truths and jumps
  call pFalse    ; RGF, the false one
  call rgEmit    ; the condition
  xor a          ; zero
  ld (RGCOND),a  ; done
  jr .ifdone     ; on to ifAfter

.ifr:
  xor a          ; zero
  ld (RGCOND),a  ; done
  call pRec      ; again, unrewritten

.iff:
  call f32Emit   ; the value in T0
  call pFalse    ; RGF, the false one
  ld a,(RGCOUNT)    ; the last record
  dec a
  call rgOp      ; its operation
  cp RG_REL      ; a relation's -1/0?
  jr z,.ifrl
  cp RG_SREL     ; or a string one's?

.ifrl:
  push af        ; Z if so
  xor a          ; T0
  call fTAddr    ; DE = T0
  inc de         ; its sign and
  inc de         ; exponent bytes
  inc de         ; byte 3
  ld a,$3A       ; LD A,(T0+3)
  call emitW
  pop af         ; a relation?
  jr nz,.ifx     ; no
  ld a,$B7       ; OR A
  rst $08
  jr .ifj

; AND 7Fh, LD B,A, LD A,(T0+2), AND 80h,
; OR B: zero when the exponent is, as
; tryIf tests.

.ifx:
  rst $18        ; AND 7Fh: LD B,A
  DB 3,$E6,$7F,$47
  dec de         ; byte 2
  ld a,$3A       ; LD A,(T0+2)
  call emitW
  rst $18        ; AND 80h: OR B
  DB 3,$E6,$80,$B0

.ifj:
  ld a,$CA       ; JP Z,false
  ld de,(RGF)
  call emitW

.ifdone:
  pop hl         ; after it
  pop af         ; drop the start
  jp ifAfter     ; THEN or GOTO

; RGF = the IF's false branch, as
; ifJump finds it, with the condition's
; end two levels up the stack. Main
; registers change.

pFalse:
  pop bc         ; our return
  pop hl         ; after it
  push hl        ; kept
  push bc        ; back
  call elMatch   ; an ELSE of its own?
  call z,elPush  ; DE = its code
  call nz,nextLine
  ld (RGF),de    ; the false branch
  ret

; PRINT of the item at XPSOURCE. A
; word, or a value within 24 bits, goes
; to the integer printer; an f32 value
; is computed in T0 and shown as
; nGenDisp shows a number. Then on
; through printEnd at the tail. Main
; registers change.

pPrint:
  ld a,4         ; printed
  ld (PCTX),a
  call pRec      ; recorded
  push hl        ; the tail
  call pInts     ; integers alone?
  jr nz,.pf32    ; no: f32 code
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  jr c,.pre      ; not provable
  ld a,(RGCOUNT)    ; the count
  dec a          ; the value
  call rgFits    ; a word?
  ld de,0        ; the word entry
  jr nc,.padm    ; a word
  ld a,(RGCOUNT)    ; the count
  dec a          ; the value
  call rgWide    ; within 24 bits?
  jr c,.pre      ; no
  ld a,1         ; the value is not
  ld (RGCOND),a  ; narrowed
  ld de,4        ; the C:HL entry

.padm:
  push de        ; the entry
  call rgAdmit   ; the checks
  ld a,0         ; RGCOND cleared,
  ld (RGCOND),a  ; carry kept
  pop de         ; the entry
  jr c,.pre      ; not provable
  push de        ; the entry
  call rgMark    ; truths in A
  call rgEmit    ; HL, or C:HL
  ld a,1         ; the printer
  ld (MODIPR),a  ; is linked
  ld hl,(NOUTIPR)   ; its address
  pop de         ; the entry
  call callRel   ; CALL it
  ld a,$CD       ; CALL RT_PRINT
  rst $08        ; emitted
  ld de,RT_PRINT    ; the console's
  call rtWord    ; relocated
  jr .pdone      ; done

.pre:
  call pRec      ; again, unrewritten

.pf32:
  ld a,(RGCOUNT)    ; one record?
  dec a          ; one record?
  jr nz,.pfe     ; no
  call rgOp      ; record 0's
  cp RG_FVAR     ; a variable?
  jr z,.pfv      ; shown from its cell
  cp RG_SVAR     ; a string's?
  jr z,.psv      ; printed from it
  cp RG_FLIT     ; a literal?
  jr z,.pfl      ; a copy shown
  cp RG_SLIT     ; a string?
  jr z,.psl      ; printed as written

.pfe:
  call f32Emit   ; the value in T0
  xor a          ; T0
  call fTAddr    ; DE = T0
  push de        ; T0
  ld a,(RGCOUNT)    ; a string?
  dec a
  call rgType    ; its type
  pop de
  or a           ; a string?
  jr nz,.pstr
  call nGenDisp  ; a number shown
  jr .pdone

; A string: LD A,(T0), LD B,A, LD
; HL,(T0+1), CALL RT_PRINT.

.pstr:
  ld a,$3A       ; LD A,(T0)
  call emitW
  ld a,$47       ; LD B,A
  rst $08
  inc de         ; LD HL,(T0+1)
  ld a,$2A
  call emitW
  ld a,$CD       ; CALL RT_PRINT
  rst $08
  ld de,RT_PRINT
  call rtWord

.pdone:
  pop hl         ; the tail
  jp printEnd    ; the next item

; A lone variable is shown from its
; cell, a literal from a copy of its
; f32 after the code or, a string, its
; bytes inline after RST 3.

.pfv:
  xor a          ; record 0
  call rgCell    ; DE = its cell
  call nGenDisp  ; shown
  jr .pdone      ; done

.psv:
  xor a          ; record 0
  call rgCell    ; DE = its cell
  jr .pstr       ; printed

.pfl:
  xor a          ; record 0
  call rgValA    ; E = its number
  ld a,e         ; 4 bytes each
  add a,a        ; 4 bytes each
  add a,a        ; 4 bytes each
  ld hl,RGPOOL   ; its bytes
  call rgIdx     ; HL = them
  ld de,NlValue  ; for nGenLit
  ld bc,4        ; the f32
  ldir           ; copied
  call nGenLit   ; shown
  jr .pdone      ; done

.psl:
  xor a          ; record 0
  call rgValA    ; DE = its quote
  ex de,hl       ; HL = it
  call qLit      ; LITPTR, LITLEN
  call genLit    ; printed
  jr .pdone      ; done

; For fXpr's callers: the value at
; XPSOURCE left in T0, slot 0, as an
; f32, or a string's descriptor, with
; Z, A = 0, DE at T0, HL and B after
; the value and its type in XPRTYPE. A
; word computed in HL is promoted
; there. Main registers change.

pXpr:
  ld a,3         ; a value for fXpr
  ld (PCTX),a
  call pRec      ; recorded
  ld (XPTAIL),hl    ; the tail
  ld a,b
  ld (XPREST),a
  push hl        ; after it
  push bc
  call pInts     ; integers alone?
  jr nz,.xf32    ; no: f32 code
  call pWord     ; a proven word?
  jr c,.xre      ; no
  call pXSel     ; slots, errors
  xor a          ; T0
  call fTAddr    ; DE = T0
  call pConst    ; a constant?
  jr z,.xdone    ; stored
  call rgEmit    ; the value in HL
  xor a          ; T0
  call fTAddr    ; DE = T0
  call pToF      ; promoted there
  jr .xdone      ; done

.xre:
  call pRec      ; again, unrewritten

.xf32:
  call pXSel     ; slots, errors
  xor a          ; a literal alone
  call fTAddr    ; to T0?
  call pConst
  jr z,.xdone
  call f32Emit   ; the value in T0
  ld a,(RGCOUNT)    ; its type, 1 a
  dec a          ; string
  call rgType
  jr .xty

.xdone:
  xor a          ; a number

.xty:
  ld (XPRTYPE),a
  xor a          ; T0
  call fTAddr    ; DE = T0, slot 0's
  pop bc         ; B, HL after it
  pop hl
  xor a          ; Z, status 0
  ret

; A number at XPSOURCE for a statement
; that takes a word, A = 8, an address
; from -32768 to 65535 left in HL, or a
; byte, A = 9, left in A. A whole
; number alone is LD HL,n or, to 255,
; LD A,n. A word the range pipeline
; proves one is computed in HL. A byte
; is computed as an integer store
; computes its value, checked to fit a
; word, then LD A,H, OR A, JP NZ to
; ILLEGAL QUANTITY, unless it is proved
; a byte, and LD A,L. Else the f32
; code puts it in T0, made
; a word by F32ADR, LD HL,(T0), or a
; checked byte by F32I16, LD A,(T0). Z
; with HL after it; NZ, nothing
; emitted, when it is not recorded. A
; string is TYPE MISMATCH. Main
; registers change.

pArg:
  ld (PCTX),a    ; how it is taken
  ld hl,(XPSOURCE)  ; a whole number
  call intNum    ; alone?
  jr c,.agex     ; no
  call spendSt   ; the statement's end
  jr z,.agn      ; or a comma after it?
  cp ','
  jr nz,.agex    ; no

.agn:
  ld a,(PCTX)    ; a byte?
  cp 9
  jr z,.agnb
  rst $28        ; LD HL,n
  xor a          ; Z
  ret

.agnb:
  ld a,d         ; to 255?
  or a
  jr nz,.agex    ; no: checked
  ld a,$3E       ; LD A,n
  rst $08
  ld a,e
  rst $08
  xor a          ; Z
  ret

.agex:
  call pRec      ; recorded
  push hl        ; after it
  ld a,(RGCOUNT)    ; a string?
  dec a
  call rgType
  or a
  jp nz,typErr   ; refused
  ld a,4         ; the slots
  call xpSelect
  call setGo     ; errors, no reset yet
  call pInts     ; integers alone?
  jr nz,.agf     ; no: f32 code
  ld a,(PCTX)    ; a byte?
  cp 9
  jr z,.agb      ; yes: checked
  call pWord     ; a proven word?
  jr c,.agre     ; no
  jr .agw        ; in HL

.agb:
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  call nc,rgAdmit   ; the checks
  jr c,.agre     ; not provable
  call rgMark    ; truths in A
  ld a,(RGCOUNT)    ; the root's
  dec a          ; descriptor
  call rgFct
  ld a,(hl)      ; width and sign
  and $7F
  push af        ; to 8 bits unsigned?
  call rgEmit    ; the value in HL
  pop af
  cp 9
  jr c,.agl      ; a byte: LD A,L
  rst $18        ; LD A,H: OR A: JP NZ
  DB 3,$7C,$B7,$C2
  ld de,(NOUTERR)   ; ILLEGAL QUANTITY
  call wordOut

.agl:
  ld a,$7D       ; LD A,L
  rst $08
  jr .agok

.agw:
  call rgEmit    ; the value in HL
  jr .agok

.agre:
  call pRec      ; again, unrewritten

.agf:
  ld a,(FNMODE)  ; a DEF body keeps
  or a           ; the caller's
  call z,xpEmpty    ; else RST 5
  call f32Emit   ; the value in T0
  call intHooks  ; the conversions
  xor a          ; LD HL,T0
  call fLdHl
  rst $18        ; LD D,H: LD E,L
  DB 2,$54,$5D
  ld a,(PCTX)    ; a byte?
  cp 9
  ld de,I6_ADR   ; a word: F32ADR
  jr nz,.agfw
  ld de,I6_TOI   ; a byte: F32I16
  call i16Call
  xor a          ; LD A,(T0+1)
  call fTAddr
  inc de
  ld a,$3A
  call emitW
  rst $18        ; OR A: JP NZ,hook
  DB 2,$B7,$C2
  ld de,(NOUTERR)
  call wordOut
  xor a          ; LD A,(T0)
  call fTAddr
  ld a,$3A
  call emitW
  jr .agok

.agfw:
  call i16Call   ; CALL F32ADR
  xor a          ; LD HL,(T0)
  call fTAddr
  ld a,$2A
  call emitW

.agok:
  pop hl         ; after it
  xor a          ; Z
  ret

; The evaluation slots, which hold the
; temporaries, errors, and the slot
; top reset, RST 5. Main registers
; change.

pXSel:
  ld a,4         ; the slots
  call xpSelect
  call setGo     ; errors
  ld a,(FNMODE)  ; a DEF body keeps
  or a           ; the caller's
  ret nz
  jp xpEmpty     ; RST 5

; An assignment's target or a DIM item,
; the array's name at XPSOURCE and the
; source cut after its bracket: XPAMODE
; 1 pushes the element's address, 2
; makes the array. An integer array's
; one integer subscript is computed in
; HL, or loaded into DE when it is a
; literal or a variable, and AR_ONE
; gives the address. Two integer
; subscripts are emitted as the value
; of the element, with RGADR set, so
; AR_TWO's address is left in HL. Else
; F32LET.ASM's element code, which ends
; with AR_ADR or AR_DIM. Z with A = 0.
; Main registers change.

pArr:
  call pRec      ; recorded
  ld a,(XPAMODE)    ; DIM?
  dec a
  jp nz,.arf     ; DIM: the f32 code
  ld a,(RGCOUNT)    ; the root
  dec a
  call rgOp      ; its operation
  cp RG_E2       ; two int subscripts?
  jr z,.ar2
  cp RG_ELEM     ; one int subscript?
  jp nz,.arf     ; no
  ld a,(RGCOUNT)    ; the root
  dec a
  ld (RGCOUNT),a    ; dropped
  call rgValA    ; DE = the cell
  push de        ; kept
  call pInts     ; integers alone?
  jr nz,.arre    ; no
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  call nc,rgAdmit   ; narrowed
  jr c,.arre     ; not provable
  call rgMark    ; truths in A
  ld a,(RGCOUNT)    ; one record?
  dec a
  jr nz,.arc     ; no: computed
  call rgOp      ; record 0's operation
  cp RG_CONST    ; a literal?
  jr nz,.arv     ; no: a variable
  xor a          ; record 0
  call rgValA    ; DE = it
  ld a,$11       ; LD DE,n
  call emitW
  jr .arcl       ; then the cell

.arv:
  xor a          ; record 0
  call rgCell    ; DE = its cell
  ld a,$ED       ; LD DE,(cell)
  rst $08
  ld a,$5B
  call emitW
  jr .arcl       ; then the cell

.arc:
  call rgEmit    ; the subscript in HL
  ld a,$EB       ; EX DE,HL
  rst $08

.arcl:
  pop de         ; the cell
  ld a,$21       ; LD HL,cell
  call emitW
  ld hl,(NOUTARR)   ; CALL AR_ONE
  ld de,AR_ONE
  call callRel
  ld a,$E5       ; PUSH HL
  rst $08
  xor a          ; Z, status 0
  ret

.ar2:
  call pInts     ; integers alone?
  jr nz,.arf     ; no: the f32 code
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  call nc,rgAdmit   ; narrowed
  jr c,.ar2re    ; not provable
  call rgMark    ; truths in A
  ld a,1         ; the root's address
  ld (RGADR),a
  call rgEmit    ; in HL
  xor a          ; values again
  ld (RGADR),a
  ld a,$E5       ; PUSH HL
  rst $08
  xor a          ; Z, status 0
  ret

.ar2re:
  call pRec      ; again, unrewritten
  jr .arf        ; the f32 code

.arre:
  pop de         ; drop the cell
  call pRec      ; again, unrewritten

.arf:
  ld a,(XPAMODE)    ; 1 or 2
  add a,4        ; F32MD 5 or 6
  ld (PCTX),a
  call f32Emit   ; the code
  xor a          ; Z, status 0
  ret

; The value of an assignment to an
; integer element, at HL after its =,
; the element's address pushed by the
; code: when it is an integer proven to
; fit, computed in HL and stored with
; POP DE, EX DE,HL, LD (HL),E, INC HL
; and LD (HL),D, then on to the next
; statement, dropping our return.
; Otherwise return with HL there and
; nothing emitted, for fXprAny. Main
; registers change.

pLetE:
  rst $20        ; past spaces
  ld (XPSOURCE),hl  ; its start
  push hl        ; kept
  ld a,1         ; an integer store
  ld (PCTX),a
  call pRec      ; recorded
  call spendSt   ; nothing after it?
  jr nz,.len     ; more follows
  push hl        ; the cursor
  call pFdiv     ; / rounded down?
  call pInts     ; integers alone?
  jr nz,.len2    ; no
  call rgRewr    ; keyhole rewrites
  call rgAnal    ; the descriptors
  call nc,rgAdmit   ; the checks
  jr c,.len2     ; not provable
  call rgMark    ; truths in A
  call rgEmit    ; the value in HL
  rst $18        ; POP DE: EX DE,HL and
  DB 5,$D1,$EB,$73,$23,$72
  pop hl         ; the cursor
  pop af         ; drop the start
  pop af         ; and our return
  jp nextStmt    ; done

.len2:
  pop hl         ; drop the cursor

.len:
  pop hl         ; the start
  ret            ; the other path
