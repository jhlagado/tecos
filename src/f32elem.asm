; F32LET.ASM's code, continued: which
; records end a subscript or a byte
; argument, and an element's count,
; size and use.

; Mark in RGPAR each record that ends
; an element's subscript, 1, or a
; string function's byte argument, 2,
; else 0, from the operands each record
; takes, with a stack of record numbers
; in RGFACT. Main registers change.

fMarks:
  ld c,0         ; the record
  ld de,RGFACT   ; the empty stack

.fmlp:
  ld a,(RGCOUNT)    ; all done?
  cp c
  ret z
  ld a,c         ; its mark
  ld hl,RGPAR
  call rgIdx
  ld (hl),0      ; none yet
  push de        ; the stack
  ld a,c         ; its operands
  call rgArity
  pop de
  ld b,a         ; how many
  or a           ; a leaf?
  jr z,.fmpu     ; pushed
  ld a,c         ; its operation
  call rgOp
  cp RG_ELEM     ; subscripts?
  jr z,.fmsb
  cp RG_ELG
  jr nc,.fmsb
  cp RG_SFN      ; a function's?
  jr z,.fmfn

.fmpo:
  dec de         ; popped
  djnz .fmpo
  jr .fmpu

.fmsb:
  dec de         ; pop a subscript
  ld a,(de)      ; its record
  ld hl,RGPAR    ; marked 1
  call rgIdx
  ld (hl),1
  djnz .fmsb     ; each one
  jr .fmpu

.fmfn:
  inc hl         ; the token
  ld a,(hl)
  ld (RGOPER),a  ; kept

.fmfa:
  dec de         ; pop argument B - 1
  ld a,(de)      ; its record
  push bc
  push de
  call fByteA    ; A = its mark
  pop de
  pop bc
  push af        ; the mark
  ld a,(de)      ; its record
  ld hl,RGPAR
  call rgIdx
  pop af
  ld (hl),a      ; marked
  djnz .fmfa     ; each one

.fmpu:
  ld a,c         ; this record
  ld (de),a      ; pushed
  inc de
  inc c          ; the next
  jr .fmlp

; A = 2 when argument B - 1, whose root
; is record A, of the function whose
; token is RGOPER is a byte, else 0:
; CHR$'s and INP's first, LEFT$'s and
; RIGHT$'s second, MID$'s second and
; third, STRING$'s count and its
; character when that is a number. BC,
; DE and HL change.

fByteA:
  ld c,a         ; the root
  ld a,(RGOPER)  ; the token
  dec b          ; the argument's index
  cp $C7         ; CHR$: the first
  jr z,.ba0
  cp $CE         ; INP: the first
  jr z,.ba0
  cp $D1         ; STRING$: the first
  jr nz,.bas
  inc b          ; the first?
  dec b
  jr z,.bay
  ld a,c         ; a number?
  call rgType
  or a
  jr z,.bay
  jr .ban

.bas:
  cp $C8         ; LEFT$ to MID$:
  jr c,.ban      ; any but the first
  cp $CB
  jr nc,.ban
  inc b          ; the first?
  dec b
  jr nz,.bay     ; no: a byte
  jr .ban

.ba0:
  inc b          ; the first?
  dec b
  jr z,.bay

.ban:
  xor a          ; not a byte
  ret

.bay:
  ld a,2         ; a byte
  ret

; The value at the top of the stack
; ends a subscript: put it in its
; place's temporary and floor it to a
; word there, LD HL,Tk and CALL AR_SUB,
; as the expression path does after
; each subscript, or store a literal,
; a word not negative, as one: LD
; HL,n, LD (Tk),HL. Main registers
; change.

fSubX:
  cp 2           ; a byte argument?
  jp z,fByteX    ; STREMIT.ASM's
  call fPop      ; the entry, RGPOS
  bit 7,a        ; its place
  jr nz,.fsxv    ; a temporary
  push af        ; the record
  call rgOp      ; its operation
  cp RG_CONST    ; a literal word?
  pop bc         ; B = the record
  ld a,b
  jr nz,.fsxv    ; no
  call rgValA    ; DE = it
  ld a,$21       ; LD HL,n
  call emitW
  ld a,(RGPOS)   ; Tk
  call fTAddr    ; DE = Tk
  ld a,$22       ; LD (Tk),HL
  call emitW
  jr .fsxp       ; a temporary now

.fsxv:
  call fLeft     ; into Tk, A = k
  call fLdHl     ; LD HL,Tk
  ld hl,(NOUTARR)   ; CALL AR_SUB
  ld de,AR_SBS
  call callRel

.fsxp:
  ld a,(RGPOS)   ; k
  or $80         ; a temporary
  jp fPush       ; at its place

; B = the subscript count and C the
; element size of element record RGI:
; RG_ELEM's one, of 2 bytes, or
; RG_ELG's from its operation. A and HL
; change.

fElArgs:
  ld a,(RGI)     ; this record
  call rgOp      ; its operation
  ld bc,$0102    ; RG_ELEM's
  cp RG_ELEM
  ret z
  ld b,a         ; the count
  ld a,b
  and $0F        ; in bits 0-3
  ld c,a
  ld a,b         ; the kind
  and $30        ; 0 f32, 10h integer,
  ld b,c         ; 20h string
  ld c,4         ; an f32's size
  ret z
  ld c,2         ; an integer's
  cp $10
  ret z
  inc c          ; a string's, 3
  ret

; For the element step RGI: Z for DIM,
; F32MD 6, at the root; carry for an
; address, a target's, F32MD 5, at the
; root, or VARPTR's argument; else NC,
; NZ, a value. A and HL change.

fElRoot:
  ld a,(RGI)     ; VARPTR next?
  inc a
  call rgOp
  cp RG_SFN      ; a function?
  jr nz,.ernv
  inc hl         ; its token
  ld a,(hl)
  cp $DB         ; VARPTR's?
  jr z,.erad     ; its address

.ernv:
  ld a,(RGCOUNT)    ; the root?
  dec a
  ld hl,RGI
  cp (hl)
  jr nz,.ervl    ; no: a value
  ld a,(F32MD)   ; DIM?
  cp 6
  ret z          ; Z
  cp 5           ; an address?
  jr nz,.ervl    ; no: a value

.erad:
  or 1           ; NZ, and carry
  scf
  ret

.ervl:
  or 1           ; NZ, no carry
  ret

; Emit CALL to the array module's entry
; at offset DE. BC survives; A, DE and
; HL change.

fArCall:
  ld hl,(NOUTARR)   ; the module
  jp callRel     ; relocated
