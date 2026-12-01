; The expression compiler: the callbacks
; xpParse calls to emit code, and the
; PRINT and LET forms that use them.
; Generated code holds every value in a
; five-byte slot of the arena at
; NOUTEVL, never on the CPU stack: a tag
; byte, 0 for a number and 1 for a
; string, then a four-byte payload, an
; f32 value or a string's three-byte
; descriptor. Value n of a parse is in
; slot n, and XPTYPES holds each slot's
; type at compile time. A DEF body's
; slots are a region of their own, from
; slot XPSBASE.

; At run time evalTop, word 8 of the
; runtime context, points just past the
; last live slot. The string collector
; keeps the strings in the slots below
; it, so a slot is tagged and evalTop
; moved only once its payload is
; written.

; Code goes out through emit, wordOut,
; emits, ldHlw and emitW (RST 1, 2, 3, 5
; and 6). Each advances POS, and a full
; record is written through the BDOS,
; which may change IX, IY and the
; alternates. So every callback starts
; with xSave and leaves through xpCbRet,
; which restore them for the parser.

; A callback returns status A: 0 for
; success, 2 for a form not implemented
; and 4 for a literal out of range. A
; type mismatch is typErr, a full layout
; capacity and a module first needed
; after pass 1 changed, each jumped to
; at once.

; Select the 16-bit conversions and the
; floor they use, as xpSelect does.

selCv:
  ld a,64+8      ; conversions, floor
  jr xpSelect

; Select the runtime modules in mask A,
; MODMATH's bits: 1 arithmetic, 2 unary,
; 4 the loader and slots, 8 floor, 16
; compare, 32 logic and 64 the 16-bit
; conversions. Pass 1 adds them. Later
; passes have a fixed layout, so a new
; one is changed. A, B, C and F change.

xpSelect:
  ld b,a         ; the request
  ld a,(MODMATH)
  ld c,a
  or b           ; add it
  cp c           ; nothing new?
  ret z
  ld c,a         ; the new mask
  ld a,(PASS)
  cp 1           ; pass 1?
  jp nz,changed  ; no: too late
  ld a,c
  ld (MODMATH),a
  ret

; Return NZ when the next byte at HL,
; after spaces, is a binary operator or
; relation sign, + to <, \\, XOR or MOD,
; so a simple
; form must go to the parser, and Z
; otherwise. HL moves past the spaces.
; A changes.

xpHasOp:
  rst $20        ; A = the next byte
  cp $5C         ; the \ operator
  jr z,xpIsOp
  cp $DC         ; XOR
  jr z,xpIsOp
  cp $DD         ; MOD
  jr z,xpIsOp
  cp $AA         ; below +
  jr c,xpNoOp
  cp $B4         ; above <
  jr nc,xpNoOp

xpIsOp:

retNz1:
  ld a,1         ; NZ: an operator
  or a
  ret

xpNoOp:
  xor a          ; Z: none
  ret

; Compile the expression at XPSOURCE, up
; to the zero that ends the line. Return
; the parser's status A, but not in the
; flags, HL and B at the tail, DE at
; slot 0's payload, which holds the
; result, and its type in XPRTYPE. A DEF
; body, in FNMODE, records its peak in
; FNPEAK. Otherwise pass 1 reserves the
; peak in XPMAXALL, and a later pass
; needing more is changed. Main
; registers change.

xpRun:
  call xpSpan    ; HL, B = the span
  push bc        ; B = the length
  push hl
  ld a,4         ; the slots
  call xpSelect
  call setGo     ; it raises errors

; The main parse frees every slot first.
; A DEF body keeps the caller's.

  ld a,(FNMODE)  ; inside a DEF body?
  or a
  call z,xpEmpty
  pop hl
  pop bc         ; HL, B = the span
  call xpParse   ; A = the status
  ld (XPCALLST),a
  ld (XPTAIL),hl
  ld a,b
  ld (XPREST),a  ; the tail
  ld a,(FNMODE)
  or a           ; a DEF body?
  jr z,xpRMain
  ld a,c         ; its own peak
  ld (FNPEAK),a
  jr xpRReady

xpRMain:
  ld a,(XPMAXALL)
  cp c           ; peak reserved?
  jr nc,xpRReady
  ld a,(PASS)
  cp 1           ; pass 1?
  jp nz,changed  ; no: too late
  ld a,c         ; the new peak
  ld (XPMAXALL),a

; Slot 0 holds the result, in a DEF body
; the first of its region.

xpRReady:
  call xpRwEnd   ; a word made f32
  ld a,(XPTYPES)
  ld (XPRTYPE),a
  xor a          ; slot 0
  call xpSlot    ; DE = its payload
  ld hl,(XPTAIL)
  ld a,(XPREST)  ; the tail
  ld b,a
  ld a,(XPCALLST)
  ret

; HL = XPSOURCE and B the bytes from
; there to the zero that ends the line.
; A and F change.

xpSpan:
  ld hl,(XPSOURCE)
  push hl        ; the start
  ld b,0         ; its length

xpCountL:
  ld a,(hl)
  or a           ; the line's end?
  jr z,xpSpEnd
  inc hl
  inc b          ; one more byte
  jr xpCountL

xpSpEnd:
  pop hl         ; the start
  ret

; PRINT of an expression, entered by JP
; from PRINT's dispatch with the item at
; XPSOURCE. Emit the display of its
; value, a number's through nGenDisp and
; a string's through RT_PRINT, then free
; the slots and go on through printEnd
; at the tail. A parser failure is its
; error, through xpStat. Main registers
; change.

exprPnt:
  call xpRun     ; compile it
  call xpStat    ; its errors
  push hl        ; the tail
  ld a,(XPRTYPE)
  or a           ; a string?
  jr nz,exprPSt
  call nGenDisp  ; show the number

exprPEnd:
  call xpEmpty   ; free the slots

prPopEnd:
  pop hl         ; the tail
  jp printEnd

; Print the string whose descriptor is
; in slot DE: the length, then the
; address of its bytes.

exprPSt:
  ld a,$2A       ; LD HL,(slot+1)
  rst $08
  inc de         ; the address field
  rst $10
  dec de         ; the length byte
  ld a,$3A       ; LD A,(slot)
  call emitW

; LD B,A then CALL RT_PRINT, which
; prints B bytes from HL.

  rst $18
  DB 2,$47,$CD
  ld de,RT_PRINT
  call rtWord    ; with the console
  jr exprPEnd

; LET of a value that needs the parser,
; entered by JP from tryLet with the
; target's cell in TARGCELL, its kind in
; TARGTYPE and the value at XPSOURCE.
; The callbacks reuse TARGCELL, so the
; cell is kept in XPTARGET. A string's
; descriptor or a number's four bytes
; are copied to the cell, and an integer
; target goes to exprInt. A kind
; mismatch is typErr and anything after
; the value slice. Then free the slots
; and go on to the next statement. Main
; registers change.

exprLet:
  ld hl,(TARGCELL)
  ld (XPTARGET),hl
  ld a,(TARGTYPE)
  cp 1           ; an integer target
  ld a,1         ; takes a word
  jr z,exlKw
  xor a

exlKw:
  ld (XPKEEPW),a
  call xpRun     ; compile it
  call xpStat    ; its errors

; The result's slot.

  ld (SRCCELL),de
  call vBound    ; nothing after it
  ld a,(XPRTYPE)
  and 1          ; a word is a number
  ld c,a         ; the value's type
  ld a,(TARGTYPE)
  cp 2           ; a string target
  ld a,1         ; wants type 1
  jr z,exlType
  xor a          ; a number wants 0

exlType:
  cp c
  jp nz,typErr   ; the types differ
  or a           ; a string?
  jr z,exlNum
  push hl        ; for xpEmpnx
  ld de,(SRCCELL)
  rst $28        ; LD HL,slot
  ld de,(XPTARGET)
  ld (XPVALADR),de
  call xpCopy3   ; LD DE,cell: LDIR
  jp xpEmpnx     ; next statement

exlNum:
  ld a,(TARGTYPE)
  cp 1           ; an integer target?
  jp z,exprInt
  or a           ; only 0 is left
  jp nz,typErr

; nCopyVal copies SRCCELL to TARGCELL,
; which the callbacks changed.

  push hl        ; the tail
  ld hl,(XPTARGET)
  ld (TARGCELL),hl
  pop hl
  call nCopyVal  ; the four bytes
  push hl        ; for xpEmpnx
  jp xpEmpnx     ; next statement

; The parser's value callback, with HL
; and B at a number, string literal,
; variable, INKEY$, ERR, ERL, or an
; array or FN name. Emit code that puts
; it in the next free slot, at XpDepth,
; and publish it, then return status 0
; with HL and B after it. An array or FN
; returns status 5, its cell in XPARCEL,
; its marker in XPAMARK and HL and B at
; its bracket. A bad FN is 1, a literal
; out of range 4 and any other form 2.

xpAtom:
  call xSave     ; the callback ABI
  ld a,(RNGSTEP)    ; recording?
  or a
  jp nz,rngAtom  ; only a check
  ld a,(hl)
  cp 34          ; a string literal
  jp z,xpAStr
  cp $A5         ; FN
  jp z,xpAFn
  cp $CD         ; INKEY$
  jp z,xpAKey
  cp $D3         ; ERR
  jp z,xpAErr
  cp $D4         ; ERL
  jp z,xpAerl
  cp $D9         ; REG
  jp z,xpAReg

  call nlMark    ; a numeric literal?
  cp 1           ; out of range
  jp z,xpAtomOv
  cp 2           ; not a literal
  jr z,xpAName

; A literal: CALL NUMLIT puts its f32
; value in the slot and publishes it.

  ld (XPTAIL),hl
  ld a,b
  ld (XPREST),a  ; the tail
  call xpDVal    ; DE = the free slot
  call xpLWord   ; a word, or else the
  call c,nGenNum
  jr xpAtomOk

; A name. An integer is read through the
; 16-bit conversions, so they are
; selected first.

xpAName:
  call vpArg     ; inside VARPTR(?
  jp z,xpAVar
  call nameKey   ; A = its kind
  jp c,xpAunsUp  ; not a name
  ld (XPAKIND),a
  ld a,(hl)
  cp '('         ; an array element
  jp z,xpAOpen
  ld a,(XPAKIND)
  cp 1           ; an integer?
  jr nz,xpANum
  call selCv     ; its conversions
  ld a,1         ; selCv took A
  jr xpACell

xpANum:
  or a           ; a number?
  jp nz,xpAsVar  ; no: a string

xpACell:
  call vCell     ; DE = its cell
  ld (SRCCELL),de
  call xpATail   ; the tail after it
  call xpDVal    ; DE = the free slot
  ld a,(XPAKIND)
  or a           ; an integer?
  jp nz,xpAInt

; An f32 variable: LD HL,cell, then CALL
; the loader, which refuses an invalid
; value and returns it in HL and DE, and
; store both words in the slot.

  ld a,$21       ; LD HL,cell
  rst $08
  ld de,(SRCCELL)
  rst $10        ; the cell
  ld a,$CD       ; CALL the loader
  rst $08
  ld de,(NOUTLOAD)
  rst $10        ; its address
  ld a,$22       ; LD (slot),HL
  rst $08
  ld de,(XPVALADR)
  rst $10        ; the low word

; EX DE,HL, then LD (slot+2),HL for the
; high word.

  rst $18
  DB 2,$EB,$22
  inc de
  inc de         ; slot+2
  rst $10

xpAPub:
  call xpPubL    ; publish a number
  jr xpAtomOk

xpAPubT:
  call xpPubT    ; publish type A

xpAtomOk:
  ld hl,(XPTAIL)
  ld a,(XPREST)  ; the tail
  ld b,a
  jp xpCbOk      ; success

; A string literal: store its
; descriptor in the slot, then publish
; it as a string.

xpAStr:
  call qLit      ; HL after the literal
  call xpATail   ; its tail
  call xpDVal    ; DE = the free slot
  ld (TARGCELL),de
  call genStore  ; descriptor and bytes
  ld a,1         ; a string
  jr xpAPubT

; INKEY$: ST_KEY puts the key pressed,
; or "", in the slot. A DEF body may not
; allocate strings, so there it is
; status 2.

xpAKey:
  ld a,(FNMODE)
  or a           ; in a DEF body?
  jp nz,xpAunsUp
  inc hl         ; past the token
  call xpATail
  call xpDVal    ; DE = the free slot
  ld a,1         ; strings selected
  ld (MODSTR),a
  call ldDew     ; LD DE,slot
  ld hl,(NOUTSTR)
  ld de,SR_KEY
  call callRel   ; CALL ST_KEY
  ld a,1         ; a string
  jr xpAPubT

; ERR and ERL: the transfer module's
; entry puts the last trapped error's
; number or line in the slot as an f32
; value.

xpAErr:
  ld de,GOERRF   ; the number
  jr xpAerx

xpAerl:
  ld de,GOERLF   ; the line

xpAerx:
  push de        ; the entry
  inc hl         ; past the token
  call xpATail
  call setGo     ; the transfer module
  call xpDVal    ; DE = the free slot
  call ldDew     ; LD DE,slot
  ld a,$CD       ; CALL the entry
  rst $08
  pop de
  call goWord    ; relocated with it
  xor a          ; a number
  jp xpAPubT

; A string variable: copy its three-byte
; descriptor into the slot.

xpAsVar:
  ld a,2         ; a string
  call vCell     ; DE = its cell
  ld (SRCCELL),de
  call xpATail   ; the tail after it
  call xpDVal    ; DE = the free slot
  ld de,(SRCCELL)
  rst $28        ; LD HL,cell
  call xpCopy3   ; LD DE,slot: LDIR
  ld a,1         ; a string
  jp xpAPubT

; Emit LD DE,n, with n the address in
; XPVALADR, then LD BC,3 and LDIR, which
; copy a descriptor from HL to it. Main
; registers change.

xpCopy3:
  ld de,(XPVALADR)
  call ldDew     ; LD DE,n

  ld a,3         ; a descriptor's size
  jp lDirA       ; LD BC,3 and LDIR

; An array name: return status 5 with
; its cell in XPARCEL, marker F0h in
; XPAMARK and HL and B at its bracket,
; for the parser to push.

xpAOpen:
  ld a,$F0       ; an array's marker
  ld (XPAMARK),a
  ld a,(XPAKIND)
  call aCell     ; DE = the array's cell
  ld (XPARCEL),de

xpAOpen2:
  call xpATail   ; the tail at (
  ld hl,(XPTAIL)
  ld a,(XPREST)
  ld b,a         ; HL, B at it
  ld a,5         ; it opens
  jp xpCbRet

; FN name( opens as an array does, with
; the function's cell and marker F2h. A
; string name, or no bracket, is
; SYNTAX.

xpAFn:
  inc hl         ; past FN
  rst $20        ; spaces may follow
  call nameKey   ; the function's name
  jr c,xpAFnBad
  cp 2           ; numeric only
  jr nc,xpAFnBad
  ld a,(hl)
  cp '('         ; its argument
  jr nz,xpAFnBad
  call fCell     ; DE = its cell
  ld (XPARCEL),de
  ld a,$F2       ; FN's marker
  ld (XPAMARK),a
  jr xpAOpen2

xpAFnBad:

xpCbsyn:
  ld a,1         ; SYNTAX
  jp xpCbRet

; Record the tail at HL in XPTAIL, and
; in XPREST its count of bytes left,
; from the parser's cursor at this
; value. A tail outside the span is
; capacity. B survives; A, C, DE and HL
; change.

xpATail:
  ld (XPTAIL),hl
  ld de,(XpInput)
  or a
  sbc hl,de      ; bytes consumed
  ld a,h
  or a           ; over 255?
  jp nz,capacity
  ld c,l
  ld a,(XpLeft)  ; the span left
  sub c
  jp c,capacity  ; past its end
  ld (XPREST),a  ; the tail's count
  ret

xpAtomOv:
  ld a,4         ; out of range
  jp xpCbRet

xpAunsUp:
  ld a,2         ; not implemented
  jp xpCbRet

; The parser's operation callback, for
; operator A, with XpDepth already
; lowered for a binary one. Emit the
; operation on the top slots: the result
; replaces the left, or only, operand,
; and a binary one then frees the right
; slot. Numbers take every operator, and
; strings + and the relations, which
; give a number. Return status A, 2 for
; a form not implemented. A type
; mismatch is typErr.

xpReduce:
  ld (XPGOP),a   ; the operator
  call xSave     ; the callback ABI
  ld a,(RNGSTEP)    ; recording?
  or a
  jp nz,rngRed   ; only a check
  ld a,(XpDepth)
  dec a          ; left or only one
  call xpTyGet
  ld c,a         ; its type
  ld a,(XPGOP)
  call xpUnOp    ; unary?
  jr nz,xpRBin
  ld a,c
  cp 2           ; a word?
  jp z,xpRuWord
  or a           ; numbers only
  jp nz,typErr
  jr xpRDisp

xpRBin:
  ld a,(XpDepth)
  call xpTyGet   ; the right one's
  cp c           ; the same?
  jp nz,xpRMix
  or a           ; two numbers?
  jr z,xpRDisp
  cp 2           ; two words?
  jp z,xpRWord
  ld a,(XPGOP)
  cp $AA         ; + joins strings
  jp z,xpRCat
  cp $E1         ; relations compare
  jp nc,xpRSCmp
  jp typErr      ; nothing else does

xpRDisp:
  ld a,(XPGOP)
  cp $BA         ; below SQR
  jr c,xpRdsp1
  cp $C2         ; SQR to ATN
  jp c,xpRMath

xpRdsp1:
  cp $B5         ; INT
  jp z,xpRFloor
  cp $B4         ; SGN
  jr z,xpRNeg
  cp $B6         ; ABS
  jr z,xpRNeg
  cp $D0         ; unary minus
  jr z,xpRNeg
  cp $E1         ; a relation
  jp nc,xpRRel
  cp $A8         ; NOT
  jp z,xpRNot
  cp 175         ; AND, AFh
  jp z,xpRLog
  cp $B0         ; OR
  jp z,xpRLog
  cp $DC         ; XOR
  jp z,xpRLog
  cp $5C         ; the \ operator
  jp z,xpRidm
  cp $DD         ; MOD
  jp z,xpRidm

; + - * and / are left, and ^. The
; parser gives no other operator.

  cp $AA         ; below +
  jp c,xpAunsUp
  cp $AE         ; ^
  jp z,xpRpow
  jp nc,xpAunsUp

; LD HL,left, LD DE,right and LD A,n,
; n 0 to 3 for + - * /, then CALL the
; binary helper.

  ld a,1         ; arithmetic
  call xpSelect
  call xpPair    ; LD HL,l: LD DE,r
  ld a,$3E       ; LD A,n
  rst $08
  ld a,(XPGOP)
  sub $AA        ; n
  rst $08
  ld a,$CD       ; CALL the helper
  rst $08
  ld de,(NOUTBIN)
  rst $10
  jp xpSetOk     ; free the right slot

; Minus, ABS and SGN: LD HL,slot and LD
; A,n, then CALL the unary helper, with
; n 0 for minus, 1 ABS and 2 SGN.

xpRNeg:
  ld a,2         ; unary
  call xpSelect
  ld a,(XpDepth)
  dec a          ; the operand
  call xpSlot
  rst $28        ; LD HL,slot
  ld a,$3E       ; LD A,n
  rst $08
  ld a,(XPGOP)
  cp $B4         ; SGN is 2
  ld a,2
  jr z,xpRunId
  ld a,(XPGOP)
  cp $B6         ; ABS is 1
  ld a,1
  jr z,xpRunId
  xor a          ; minus is 0

xpRunId:
  rst $08        ; n
  ld a,$CD       ; CALL the helper
  rst $08
  ld de,(NOUTUNA)
  rst $10
  jp xpCbOk      ; the depth stays

; INT: CALL the floor helper on the
; slot, in place.

xpRFloor:
  ld a,8         ; the floor
  call xpSelect
  ld a,(XpDepth)
  dec a          ; the operand
  call xpSlot
  rst $28        ; LD HL,slot
  ld a,$CD       ; CALL the floor
  ld de,(NOUTFLO)
  call emitW
  jp xpCbOk      ; the depth stays

; A relation compares the two top values
; and leaves -1 or 0 in the left one;
; AND and OR combine them as signed
; 16-bit integers. Both release the
; right value as binary arithmetic does.

xpRRel:
  ld a,16        ; comparison
  call xpSelect
  ld a,(XPGOP)
  and 7          ; the relation mask
  ld hl,(NOUTCMP)
  jr xpRPair

xpRLog:
  ld a,32+8      ; logic and floor
  call xpSelect
  ld a,(XPGOP)
  ld b,1         ; AND is 1
  cp 175
  jr z,xpRLogOp
  inc b          ; OR is 2
  cp $B0
  jr z,xpRLogOp
  inc b          ; XOR is 3

xpRLogOp:
  ld a,b
  ld hl,(NOUTLOG)

xpRPair:
  ld (XPHELP),hl
  ld (XPHSEL),a  ; its selector
  call xpPair    ; left and right
  call xpRCall   ; LD A,n: CALL it
  jp xpSetOk     ; free the right slot

; Join two strings, or compare them
; into a number. Both leave the result
; in the left slot and release the
; right one. A DEF body may not allocate
; strings, so a join there is status 2.

xpRCat:
  ld a,(FNMODE)
  or a           ; a DEF body?
  ld a,2         ; not implemented
  jp nz,xpCbRet
  xor a          ; no relation mask
  ld de,SR_CAT   ; ST_CAT's offset
  jr xpRStr

xpRSCmp:
  and 7          ; the relation mask
  ld de,SR_CMP   ; ST_CMP's offset

xpRStr:
  ld (XPHSEL),a  ; the selector
  ld hl,(NOUTSTR)
  add hl,de      ; relocated entry
  ld (XPHELP),hl
  call setGo     ; transfer for errors
  ld (MODSTR),a  ; and this one
  call xpPair    ; left and right
  call xpRCall   ; LD A,n: CALL it
  ld a,(XPGOP)
  cp $AA         ; a join stays string
  ld a,1
  jr z,xpRstY
  xor a          ; a comparison is f32

xpRstY:
  call xpTySet   ; the result's type
  jp xpSetOk     ; free the right slot

; Return Z when operator A is unary:
; minus, NOT, SGN, INT, ABS or SQR to
; ATN. A survives a Z return and is FFh
; after NZ.

xpUnOp:
  cp $D0         ; minus
  ret z
  cp $A8         ; NOT
  ret z
  call isUnFn    ; a function?
  jr nc,xpUNo
  cp a           ; Z: a function
  ret

xpUNo:
  or $FF         ; NZ: binary
  ret

; Record type A for the slot xpSlot last
; named, by its index in this parse. A
; survives; HL and DE change.

xpTySet:
  ld hl,XPTYPES
  ld de,(XPLASTI)
  add hl,de      ; its type byte
  ld (hl),a
  ret

; Return in A the type of slot A, 0 for
; a number and 1 for a string. HL and
; DE change.

xpTyGet:
  ld hl,XPTYPES
  ld e,a
  ld d,0         ; slot index
  add hl,de      ; its type byte
  ld a,(hl)
  ret

; NOT: CALL the logic helper, selector
; 0, on the top value, in place.

xpRNot:
  ld a,32+8      ; logic and floor
  call xpSelect
  xor a          ; NOT is 0
  ld (XPHSEL),a  ; the selector
  ld hl,(NOUTLOG)
  ld (XPHELP),hl
  ld a,(XpDepth)
  dec a          ; the operand
  call xpSlot
  rst $28        ; LD HL,slot
  call xpRCall   ; LD A,0: CALL it
  jr xpCbOk      ; the depth stays

; Emit LD A,XPHSEL then CALL XPHELP.
; Main registers change.

xpRCall:
  ld a,$3E       ; LD A,n
  rst $08
  ld a,(XPHSEL)  ; n
  rst $08
  ld a,$CD       ; CALL the helper
  rst $08
  ld de,(XPHELP)
  jp wordOut     ; its address

; The callbacks' exits. xpSetOk first
; moves evalTop past the slot at
; XPVALADR, freeing any above it. xpCbOk
; returns success and xpCbRet status A.
; Each restores what xSave saved, with
; the stack as xSave left it, and
; returns to the parser.

xpSetOk:
  call xpSetTop

xpCbOk:
  xor a          ; success

xpCbRet:
  ex af,af'      ; keep the status
  pop af         ; the saved AF'
  ex af,af'      ; back in place

xRestore:
  exx
  pop hl         ; HL'
  pop de         ; DE'
  pop bc         ; BC'
  exx
  pop iy         ; the caller's IY
  pop ix         ; and IX
  ret

; DE = the payload of slot A of this
; parse, at NOUTEVL+5*(XPSBASE+A)+1,
; with XPLASTI = A for xpTySet. A slot
; past 255 or the top of memory is
; capacity. BC survives; AF, DE and HL
; change.

xpSlot:
  ld l,a
  ld h,0         ; HL = the index
  ld (XPLASTI),hl
  ld a,(XPSBASE)
  add a,l        ; a DEF body's region
  ld l,a
  jp c,capacity  ; past slot 255
  ld e,l
  ld d,h         ; DE = the index
  add hl,hl
  add hl,hl      ; times 4
  add hl,de      ; times 5
  ld de,(NOUTEVL)
  call mAdd      ; the slot's tag
  inc hl         ; its payload
  ex de,hl       ; DE = the payload
  ret

; DE = the payload of the next free
; slot, at XpDepth, where a new value
; goes, also kept in XPVALADR. xpSlotV
; does the same for slot A. BC survives.

xpDVal:
  ld a,(XpDepth)

xpSlotV:
  call xpSlot    ; DE = its payload
  ld (XPVALADR),de
  ret

; For the top two values, the right one
; at XpDepth: keep the right payload in
; XPRIGHT and the left one, which takes
; the result, in XPVALADR, then emit LD
; HL,left and LD DE,right. xpPairL stops
; after LD HL. BC survives.

xpPair:
  call xpPairL
  ld de,(XPRIGHT)
  jp ldDew       ; LD DE,right

xpPairL:
  ld a,(XpDepth)
  call xpSlot    ; the right value
  ld (XPRIGHT),de
  ld a,(XpDepth)
  dec a          ; the left one
  call xpSlotV   ; also the result
  jp ldHlw       ; LD HL,left

; Save IX, IY, BC', DE', HL' and AF' in
; the order xpCbRet restores them, above
; the callback's return to the parser.
; IX is left holding xSave's return
; address. AF and the main registers
; survive.

xSave:
  ex (sp),ix     ; IX = the return
  push iy        ; the caller's IY
  exx
  push bc        ; the alternates
  push de
  push hl
  exx
  ex af,af'
  push af        ; AF'
  ex af,af'
  jp (ix)        ; back to the callback

; Finish a value in the slot at
; XPVALADR: emit the store of its tag,
; then evalTop past it. xpPubL makes it
; a number and xpPubT type A, 1 for a
; string, also recorded in XPTYPES. A
; number is CALL PUBNUM and the tag's
; address, 5 bytes where the stores
; take 10. Main registers change.

xpPubL:
  xor a          ; a number

xpPubT:
  call xpTySet   ; its type in XPTYPES
  or a
  jr nz,xpPStr
  ld a,$CD       ; CALL PUBNUM
  ld de,RT_PUB
  call emitRt    ; with the console
  ld de,(XPVALADR)
  dec de         ; the tag byte
  rst $10
  ret

; A string: LD A,1, LD (tag),A, then
; evalTop.

xpPStr:
  ld a,$3E       ; LD A,1, tag 1
  rst $08
  ld a,1
  rst $08
  ld a,$32       ; LD (tag),A
  rst $08
  ld de,(XPVALADR)
  dec de         ; the tag byte
  rst $10

; Emit LD HL,n and LD (evalTop),HL with
; n just past the slot at XPVALADR, so
; that it is the last live one. Main
; registers change.

xpSetTop:
  ld hl,(XPVALADR)
  ld de,4        ; a payload's size
  call mAdd      ; the next slot's tag
  jr xpTopCd

; Emit RST 5, which sets evalTop to the
; arena's base and so frees every slot.
; A changes.

xpEmpty:
  ld a,$EF       ; RST 5
  rst $08
  ret

xpTopCd:
  ex de,hl
  rst $28        ; LD HL,n
  ld a,$22       ; LD (evalTop),HL
  ld de,RT_CTX+8
  jp emitRt      ; with the console

; An integer variable: CALL I16PUB, its
; cell and the slot, 7 bytes, which
; converts and publishes the value.

xpAInt:
  call xpAWord   ; a word, unless an
  jp nc,xpAtomOk

; xpAIntF is always the f32, as VARPTR
; wants, whose caller then records it a
; number.

xpAIntF:
  ld de,I6_PUB   ; CALL I16PUB
  call i16Call
  ld de,(SRCCELL)
  rst $10        ; the cell
  ld de,(XPVALADR)
  rst $10        ; the slot
  xor a          ; a number
  call xpTySet   ; in XPTYPES
  jp xpAtomOk

; LET into an integer, from exprLet with
; the value in the slot at SRCCELL, the
; cell in XPTARGET and HL at the tail.
; Emit a CALL of F32I16, which floors
; the value and raises ILLEGAL QUANTITY
; outside -32768..32767, then free the
; slots and go on to the next statement.

exprInt:
  push hl        ; for xpEmpnx
  call selCv     ; the conversions
  ld de,(SRCCELL)
  rst $28        ; LD HL,slot
  ld de,(XPTARGET)
  call ldDew     ; LD DE,cell
  ld a,(XPRTYPE)
  cp 2           ; a word?
  jr z,exprIw
  ld de,I6_TOI   ; F32I16
  call i16Call
  jp xpEmpnx     ; next statement

; A word, or an f32 after an overflow:
; CALL WD_INT stores either.

exprIw:
  ld de,WO_INT
  call wdCall    ; CALL WD_INT
  jp xpEmpnx     ; next statement

; Emit a CALL of the conversion module's
; entry at offset DE. BC survives; A, DE
; and HL change.

i16Call:
  ld hl,(NOUTI16)
  jp callRel     ; relocated entry
