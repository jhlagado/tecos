; String steps for F32LET.ASM's code.
; A string's temporary, like a
; number's, is its stack place's slot
; payload, marked C0h plus the place on
; the compile-time stack. The string
; module's entries take slot payloads,
; and any of them that makes a string
; may run the collector, whose roots are
; the slots below the slot top tagged 1.
; So before such a call fTags tags each
; live place, 1 for a string temporary
; and 2, a word, for anything else, as
; its slot may hold any bytes, and moves
; the slot top past them; F32LET.ASM
; resets it, RST 5, after the value.

; Tag each place below RGPOS for the
; collector and set the slot top to
; slot RGPOS: LD A,1 or LD A,2 when the
; tag changes, LD (tag),A, then LD HL,
; LD (evalTop),HL. Main registers
; change.

fTags:
  ld a,(FNMODE)  ; a DEF body may not
  or a           ; make strings
  jp nz,slice
  inc a          ; a string was made
  ld (PSMADE),a
  ld bc,$00FF    ; place 0, A unknown

.tglp:
  ld a,(RGPOS)   ; all tagged?
  cp b
  jr z,.tgtop
  ld a,b         ; this place's entry
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)
  and $C0        ; a string temporary?
  cp $C0
  ld a,1         ; tag 1
  jr z,.tgv
  inc a          ; else 2

.tgv:
  cp c           ; A holds it?
  jr z,.tgst     ; yes
  ld c,a         ; now it will
  rst $18        ; LD A,tag
  DB 1,$3E
  ld a,c         ; the tag
  rst $08        ; emitted

.tgst:
  push bc        ; place and tag
  ld a,b         ; its slot's tag
  call fTAddr    ; DE = its payload
  dec de         ; its tag
  ld a,$32       ; LD (tag),A
  call emitW
  pop bc
  inc b          ; the next place
  jr .tglp

.tgtop:
  call fTAddr    ; slot RGPOS's payload
  dec de         ; its start
  rst $28        ; LD HL,slot
  ld a,$22       ; LD (evalTop),HL
  ld de,RT_CTX+8
  jp emitRt      ; with the console

; A string step, operation A, for
; f32Emit: a variable or literal waits
; on the stack as a record, INKEY$ is
; made at once, and +, a relation and
; a function work on their operands'
; temporaries. Main registers change.

fStr:
  ld e,a         ; the operation
  call setGo     ; transfer for errors
  ld a,e
  cp RG_SKEY     ; INKEY$?
  jr z,fsKey
  cp RG_SCAT     ; +?
  jr z,fsCat
  cp RG_SREL     ; a relation?
  jp z,fsRel
  cp RG_SFN      ; a function?
  jp z,fsFn
  cp RG_FN       ; FN?
  jp z,fsFnc
  ld a,(RGI)     ; a variable or a
  jp fPush       ; literal, as itself

; INKEY$ into its place's temporary, LD
; DE,Tk, CALL ST_KEY.

fsKey:
  call fTags     ; the live places
  ld a,(RGPOS)   ; Tk
  call fTAddr
  ld a,$11       ; LD DE,Tk
  call emitW
  ld de,SR_KEY   ; CALL ST_KEY
  call fsCall

; Push the string temporary at place
; RGPOS. Main registers but BC change.

fsPush:
  ld a,(RGPOS)   ; k
  or $C0         ; a string
  jp fPush

; + : the left in Tk, the right by its
; address, a variable's cell, else in
; T(k+1), the places tagged, then LD
; HL,Tk, LD DE,right, CALL ST_CAT.

fsCat:
  call fsTwo     ; HL = Tk, DE = right
  push de        ; kept
  push hl
  call fTags     ; the live places
  pop de         ; LD HL,Tk
  rst $28
  pop de         ; LD DE,right
  ld a,$11
  call emitW
  call fsPop2    ; RGPOS = k
  ld de,SR_CAT   ; CALL ST_CAT
  call fsCall
  jr fsPush      ; a string at k

; A relation: as +, but ST_CMP, with LD
; A,mask, makes no string: the left
; slot becomes the number -1 or 0.

fsRel:
  call fsTwo     ; HL = Tk, DE = right
  push de
  ex de,hl
  rst $28        ; LD HL,Tk
  pop de
  ld a,$11       ; LD DE,right
  call emitW
  call fsPop2    ; RGPOS = k
  ld a,(RGI)     ; this record
  call rgValA    ; E = its mask
  ld a,$3E       ; LD A,mask
  rst $08
  ld a,e
  rst $08
  ld de,SR_CMP   ; CALL ST_CMP
  call fsCall
  ld a,(RGPOS)   ; a number at k
  or $80
  jp fPush

; The two operands of + or a relation:
; the left put in Tk and pushed back as
; a string; the right pushed back as a
; record when it is a variable, else in
; T(k+1) as a string. HL = Tk and DE
; the right's address. Main registers
; change.

fsTwo:
  call fPop      ; the right
  push af
  call fPop      ; the left
  call fLeft     ; into Tk
  call fsPush    ; a string at k
  pop af         ; the right
  bit 7,a        ; a temporary?
  jr nz,.twt     ; as it is
  push af
  call rgOp      ; a variable?
  cp RG_SVAR
  pop bc
  ld a,b
  jr z,.twv      ; by its cell
  ld a,(RGPOS)   ; else into T(k+1)
  ld c,a
  ld a,b
  call fMat
  call fsPush    ; a string at k+1
  jr .twa

.twv:
  call fPush     ; the record again
  ld a,(RGPOS)   ; its place
  dec a
  push af
  ld a,b         ; the record
  call rgCell    ; DE = its cell
  pop af
  jr .twl

.twt:
  call fPush     ; the temporary again

.twa:
  ld a,(RGPOS)   ; T(k+1)
  dec a
  call fTAddr    ; DE = it

.twl:
  push de        ; the right's address
  ld a,(RGPOS)   ; Tk
  sub 2
  call fTAddr
  ex de,hl       ; HL = Tk
  pop de
  ret

; Drop the two operands: RGPOS less 2.
; A and HL change.

fsPop2:
  ld hl,RGPOS
  dec (hl)
  dec (hl)
  ret

; CALL the string module's entry at
; offset DE, the module selected. A, DE
; and HL change.

fsCall:
  ld a,1         ; the string module
  ld (MODSTR),a
  ld hl,(NOUTSTR)
  jp callRel

; A function, its n arguments at places
; p to p + n - 1, a byte argument
; already a checked word in its
; temporary, as fSubX left it.

fsFn:
  ld a,(RGI)     ; this record
  call rgValA    ; E token, D count
  ld a,(RGPOS)   ; p
  sub d
  ld (RGPOS),a
  ld a,e         ; the token
  cp $C3         ; LEN?
  jp z,fsLen
  cp $C6         ; ASC?
  jp z,fsLen
  cp $C5         ; VAL?
  jp z,fsVal
  cp $C7         ; CHR$?
  jp z,fsChr
  cp $C4         ; STR$?
  jp z,fsStr
  cp 222         ; HEX$?
  jp z,fsHex
  cp $D1         ; STRING$?
  jp z,fsStg
  cp $C2         ; PEEK?
  jp z,fsPeek
  cp $CE         ; INP?
  jp z,fsInp
  cp $B9         ; POS?
  jp z,fsPos
  cp $B8         ; FRE?
  jp z,fsFre
  cp $D3         ; ERR?
  jp z,fsErr
  cp $D4         ; ERL?
  jp z,fsErr
  cp $DB         ; VARPTR?
  jp z,fsVar

; LEFT$, RIGHT$ and MID$: the string in
; Tp, then LD HL,Tp, LD DE,T(p+1), LD
; A,mode, CALL ST_SUB: 0 LEFT$, 1
; RIGHT$, 2 MID$ with a length, 3
; without.

  push de        ; token and count
  call fsArg0    ; Tp, a string
  pop de
  push de
  ld a,(RGPOS)   ; past the arguments
  add a,d
  ld (RGPOS),a
  call fTags     ; the live places
  pop de         ; token and count
  ld a,(RGPOS)   ; back to p
  sub d
  ld (RGPOS),a
  ld a,e
  sub $C8        ; 0 LEFT$, 1 RIGHT$
  cp 2           ; MID$?
  jr c,.ssa      ; no
  ld a,d         ; three arguments?
  cp 3
  ld a,2         ; with a length: 2
  jr z,.ssa
  inc a          ; without: 3

.ssa:
  push af        ; the mode
  call fsHlP     ; LD HL,Tp
  ld a,(RGPOS)   ; LD DE,T(p+1)
  inc a
  call fTAddr
  ld a,$11
  call emitW
  pop af         ; LD A,mode
  ld e,a         ; the mode
  ld a,$3E       ; LD A,n
  rst $08
  ld a,e         ; n
  rst $08
  ld de,SR_SUB   ; CALL ST_SUB
  call fsCall
  jp fsPush      ; a string at p

; LEN and ASC: LD HL,Tp, CALL ST_LEN or
; ST_ASC: a number at p.

fsLen:
  push de        ; the token
  call fsArg0    ; Tp, a string
  call fsHlP     ; LD HL,Tp
  pop de
  ld a,e
  ld de,SR_SLN   ; ST_LEN
  cp $C3
  jr z,.lnc
  ld de,SR_ASC   ; ST_ASC

.lnc:
  call fsCall

; Push the number temporary at place
; RGPOS. Main registers but BC change.

fsNum:
  ld a,(RGPOS)   ; k
  or $80         ; a number
  jp fPush

; VAL: LD HL,(Tp+1), LD A,(Tp), LD B,A,
; LD DE,Tp, LD C,0, CALL F32DEC, as the
; expression path does.

fsVal:
  call fsArg0    ; Tp, a string
  ld a,1         ; the parser module
  ld (MODVAL),a
  ld a,(RGPOS)   ; Tp
  call fTAddr
  inc de         ; its address field
  ld a,$2A       ; LD HL,(Tp+1)
  call emitW
  dec de
  ld a,$3A       ; LD A,(Tp)
  call emitW
  rst $18        ; LD B,A: LD DE,Tp
  DB 2,$47,$11
  rst $10
  rst $18        ; LD C,0
  DB 2,$0E,0
  ld hl,(NOUTVAL)   ; CALL F32DEC
  ld de,DV_DEC
  call callRel
  jr fsNum       ; a number at p

; CHR$: the byte in Tp, LD HL,Tp, CALL
; ST_CHR.

fsChr:
  call fTags     ; the places below p
  call fsHlP     ; LD HL,Tp
  ld de,SR_CHR   ; CALL ST_CHR
  call fsCall
  jp fsPush      ; a string at p

; STRING$: the count in Tp, the
; character in T(p+1), a checked byte
; or a string, then LD HL,Tp, LD
; DE,T(p+1), LD A,0 or 1, CALL ST_STG.

fsStg:
  ld a,(RGPOS)   ; the character's
  inc a          ; entry
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)
  ld c,0         ; a byte: A = 0
  and $C0        ; a number's
  cp $80         ; temporary?
  jr z,.sgb      ; yes
  ld a,(hl)      ; else a string
  push af
  ld a,(RGPOS)   ; at place p + 1
  inc a
  ld (RGPOS),a
  pop af
  call fLeft     ; into T(p+1)
  call fsPush    ; a string
  ld hl,RGPOS    ; back to p
  dec (hl)
  dec (hl)
  ld c,1         ; A = 1

.sgb:
  push bc        ; A's value
  ld hl,RGPOS    ; both places live
  inc (hl)
  inc (hl)
  call fTags
  ld hl,RGPOS    ; back to p
  dec (hl)
  dec (hl)
  call fsHlP     ; LD HL,Tp
  ld a,(RGPOS)   ; LD DE,T(p+1)
  inc a
  call fTAddr
  ld a,$11
  call emitW
  pop bc         ; LD A,0 or 1
  ld a,$3E
  rst $08
  ld a,c
  rst $08
  ld de,SR_STG   ; CALL ST_STG
  call fsCall
  jp fsPush      ; a string at p

; STR$: an integer variable is shown by
; the integer printer, LD HL,(cell),
; CALL it, DEC B; else the f32 in Tp
; by the formatter, LD HL,Tp, CALL it;
; then LD DE,Tp and CALL ST_MAKE. The
; places are tagged first, as the text
; comes back in HL.

fsStr:
  call fTags     ; the places below p
  ld a,(RGPOS)   ; the argument
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)
  bit 7,a        ; a temporary?
  jr nz,.srf
  push af
  call rgOp      ; an integer variable?
  cp RG_LOAD
  pop bc
  jr nz,.srf2
  ld a,b         ; its cell
  call rgCell
  ld a,$2A       ; LD HL,(cell)
  call emitW
  ld a,1         ; the printer
  ld (MODIPR),a
  ld de,(NOUTIPR)   ; CALL it
  ld a,$CD
  call emitW
  ld a,$05       ; DEC B
  rst $08
  jr fsMake

.srf2:
  ld a,b         ; the record

.srf:
  call fLeft     ; the f32 in Tp
  call fsHlP     ; LD HL,Tp
  ld a,1         ; the formatter
  ld (MODNUM),a
  ld de,(NOUTFMT)   ; CALL it
  ld a,$CD
  call emitW

; The text at HL, B bytes, made the
; string at p, the places tagged: LD
; DE,Tp, CALL ST_MAKE.

fsMake:
  ld a,(RGPOS)   ; LD DE,Tp
  call fTAddr
  ld a,$11
  call emitW
  ld de,SR_MAKE  ; CALL ST_MAKE
  call fsCall
  jp fsPush      ; a string at p

; HEX$: the f32 in Tp, LD HL,Tp, CALL
; F32HEX, then ST_MAKE as STR$.

fsHex:
  call fsNArg    ; into Tp
  call fTags     ; the places below p
  call fsHlP     ; LD HL,Tp
  call intHooks  ; the conversions
  ld hl,(NOUTI16)   ; CALL F32HEX
  ld de,I6_HEX
  call callRel
  jr fsMake

; PEEK: the address in Tp made a word,
; LD HL,Tp, LD D,H, LD E,L, CALL
; F32ADR, then LD HL,(Tp), LD A,(HL)
; and the byte made the number at p.

fsPeek:
  call fsNArg    ; into Tp
  call intHooks  ; the conversions
  call fsHlP     ; LD HL,Tp
  rst $18        ; LD D,H: LD E,L
  DB 2,$54,$5D
  ld de,I6_ADR   ; CALL F32ADR
  call i16Call
  ld a,(RGPOS)   ; LD HL,(Tp)
  call fTAddr
  ld a,$2A
  call emitW
  ld a,$7E       ; LD A,(HL)
  rst $08

; The byte in A made the number at p:
; LD HL,Tp, CALL ST_BYT.

fsByte:
  call fsHlP     ; LD HL,Tp

; The byte in A made the f32 at HL, Tp:
; CALL ST_BYT.

fsByHl:
  ld de,SR_BYT   ; CALL ST_BYT
  call fsCall
  jp fsNum       ; a number at p

; INP: the port a checked byte in Tp,
; LD HL,Tp, LD C,(HL), IN A,(C).

fsInp:
  call fsHlP     ; LD HL,Tp
  rst $18        ; LD C,(HL): IN A,(C)
  DB 3,$4E,$ED,$78
  jr fsByHl      ; the byte

; POS: PRINT's column, LD A,(column);
; its argument is not used.

fsPos:
  ld a,$3A       ; LD A,(column)
  ld de,RT_COL
  call emitRt
  jr fsByte      ; the byte

; FRE: the bytes between the arrays and
; the strings, LD HL,(low), LD
; DE,(end), OR A, SBC HL,DE, LD DE,Tp,
; CALL GOWRDF; its argument is not
; used.

fsFre:
  ld a,$2A       ; LD HL,(string low)
  ld de,RT_CTX+12
  call emitRt
  rst $18        ; LD DE,(array end)
  DB 2,$ED,$5B
  ld de,RT_CTX+10
  call rtWord
  rst $18        ; OR A: SBC HL,DE
  DB 3,$B7,$ED,$52
  ld de,GOWRDF   ; the word as f32

; LD DE,Tp, then CALL the transfer
; module's entry DE: a number at p.

fsGoDe:
  push de        ; the entry
  ld a,(RGPOS)   ; LD DE,Tp
  call fTAddr
  ld a,$11
  call emitW
  pop de         ; CALL the entry
  ld a,$CD
  call emitGo
  jp fsNum       ; a number at p

; ERR and ERL, token E: the last
; trapped error's number or line.

fsErr:
  ld a,e         ; the token
  ld de,GOERRF   ; ERR's
  cp $D3
  jr z,fsGoDe
  ld de,GOERLF   ; ERL's
  jr fsGoDe

; VARPTR: a variable's cell, LD
; HL,cell, LD (Tp+2),HL, or an
; element's address already there,
; then the word made the number at p,
; LD HL,Tp+2, LD DE,Tp, CALL I16F32.

fsVar:
  ld a,(RGPOS)   ; its entry
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)
  push af        ; the entry
  ld a,(RGPOS)   ; Tp + 2
  call fTAddr
  inc de
  inc de
  pop af
  push de        ; Tp + 2
  bit 7,a        ; an element's?
  jr nz,.vpw     ; there already
  call rgCell    ; DE = its cell
  ld a,$21       ; LD HL,cell
  call emitW
  pop de         ; LD (Tp+2),HL
  push de
  ld a,$22
  call emitW

.vpw:
  call intHooks  ; the conversions
  pop de         ; LD HL,Tp+2
  ld a,$21
  call emitW
  ld a,(RGPOS)   ; LD DE,Tp
  call fTAddr
  ld a,$11
  call emitW
  ld de,I6_TOF   ; CALL I16F32
  call i16Call
  jp fsNum       ; a number at p

; FN: the argument in Tp, LD HL,cell,
; LD DE,Tp, CALL FN_CALL, which leaves
; the result there.

fsFnc:
  ld a,(RGI)     ; this record
  call rgValA    ; DE = the cell
  push de
  ld hl,RGPOS    ; the argument's
  dec (hl)       ; place, p
  call fsNArg    ; into Tp
  pop de         ; LD HL,cell
  ld a,$21
  call emitW
  ld a,(RGPOS)   ; LD DE,Tp
  call fTAddr
  ld a,$11
  call emitW
  ld a,1         ; the FN module
  ld (MODFN),a
  ld hl,(NOUTFN)    ; CALL FN_CALL
  ld de,FN_ENT
  call callRel
  jp fsNum       ; a number at p

; The number argument at place p put in
; Tp. Main registers change.

fsNArg:
  ld a,(RGPOS)   ; its entry
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)
  jp fLeft       ; into Tp

; The string argument at place p put in
; Tp. Main registers change.

fsArg0:
  ld a,(RGPOS)   ; its entry
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)
  push hl        ; its place
  call fLeft     ; into Tp
  pop hl
  or $C0         ; a string there now
  ld (hl),a
  ret

; Emit LD HL,Tp. Main registers change.

fsHlP:
  ld a,(RGPOS)   ; Tp
  jp fLdHl

; A byte argument ends: the value at the
; top of the stack made a checked word
; in its place's temporary: a literal
; to 255 stored as one, LD HL,n, LD
; (Tk),HL; else F32I16 on Tk, LD HL,Tk,
; LD D,H, LD E,L, CALL F32I16, then LD
; A,(Tk+1), OR A, JP NZ to ILLEGAL
; QUANTITY, as the expression path
; does. Main registers change.

fByteX:
  call fPop      ; the entry, RGPOS
  bit 7,a        ; a temporary?
  jr nz,.bxv
  push af        ; the record
  call rgOp      ; a literal?
  cp RG_CONST
  pop bc
  ld a,b
  jr nz,.bxv     ; no
  call rgValA    ; DE = it
  ld a,d         ; to 255?
  or a
  ld a,b
  jr nz,.bxv     ; no: checked
  ld a,$21       ; LD HL,n
  call emitW
  ld a,(RGPOS)   ; LD (Tk),HL
  call fTAddr
  ld a,$22
  call emitW
  jp fsNum       ; a number at k

.bxv:
  call fLeft     ; the f32 in Tk
  call intHooks  ; the conversions
  call fsHlP     ; LD HL,Tk
  rst $18        ; LD D,H: LD E,L
  DB 2,$54,$5D
  ld de,I6_TOI   ; CALL F32I16
  call i16Call
  ld a,(RGPOS)   ; LD A,(Tk+1)
  call fTAddr
  inc de
  ld a,$3A
  call emitW
  rst $18        ; OR A: JP NZ,hook
  DB 2,$B7,$C2
  ld de,(NOUTERR)
  call wordOut
  jp fsNum       ; a number at k
