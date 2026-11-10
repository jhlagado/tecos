; CALL, DEF CALL and REG: BASIC calling
; machine code. DEF CALL gives a name to
; a routine: a ROM service by number, an
; entry of a service in memory found by
; its name, or an address. CALL runs it
; with named registers loaded, and REG
; reads the registers it returned.
;
; A call name has a 3-byte cell, in the
; function namespace with kind 3.
; Running DEF CALL puts a JP to the
; routine in it, so CALL is a CALL of
; the cell. A cell with no JP yet is
; UNDEF'D FUNCTION.
;
; A program that uses any of these gets
; one support block, emitted after its
; code by CALLSUP. Its layout is below.
; The block's address is fixed in pass
; 1, so code in pass 2 refers to it.
; The routines here emit through EMIT,
; WORDOUT, EMITW and EMITS, so IX, IY
; and the alternates may change.

; The support block, by offset:
;
;   0  REGSAVE: keep AF, BC, DE and HL
;   17 ARRADR: HL from an array's block
;      to its first element
;   31 the UNDEF'D FUNCTION hook
;   69 the ILLEGAL QUANTITY hook
;   107 the registers returned, AF (F
;      first), BC, DE and HL
;   115 a word for REG's byte values
;   117 the argument A, then BC, DE, HL

CSREGS    EQU   0
CSARR     EQU   17
CSUF      EQU   31
CSIQ      EQU   69
CRAF      EQU   107
CRBC      EQU   109
CRDE      EQU   111
CRHL      EQU   113
CRTMP     EQU   115
CTA       EQU   117
CTBC      EQU   118
CTDE      EQU   120
CTHL      EQU   122
CSLEN     EQU   124

; Compile DEF CALL name=form, with HL
; after DEF and A the CALL token. The
; form is ROM n, a ROM service 0 to
; 255; "NAME",version,entry, entry
; number entry, from 0, of the service
; NAME of that version or later; or an
; expression, an address. A missing
; service is UNDEF'D FUNCTION when the
; DEF runs. Other forms are SYNTAX.
; Jumps on to the next statement. Main
; registers change.

TRYDCALL:
  inc hl         ; past CALL
  call CNAME     ; the name's cell
  call EXPECT    ; the = token
  DB $B2
  rst $20
  cp $DA         ; ROM
  jr z,DCROM
  cp 34          ; a service's name
  jr z,DCNAME

; An address: its value goes in the
; cell's word, then the JP.

  call FXPR      ; DE = the value
  push hl        ; the source cursor
  call SELCV     ; for F32ADR
  rst $28        ; LD HL,slot
  ld de,(CLCELL)
  inc de         ; the cell's word
  call LDDEW     ; LD DE,cell+1
  call CLADR     ; CALL F32ADR
  call DCJP      ; then the JP
  call XPEMPTY   ; reset the slot top
  jr DCEND

; ROM n: a stub LD C,n and JP ABICALL
; follows, jumped over. The cell jumps
; to the stub.

DCROM:
  inc hl         ; past ROM
  call CNUM      ; E = n, 0 to 255
  ld (CLNUM),a
  push hl        ; the source cursor
  ld hl,(POS)
  ld de,17       ; the stub follows
  add hl,de      ; 17 bytes of code
  ex de,hl
  rst $28        ; LD HL,stub
  ld de,(CLCELL)
  inc de         ; the cell's word
  ld a,$22       ; LD (cell+1),HL
  rst $30
  call DCJP      ; the cell's JP
  ld hl,(POS)
  ld de,8        ; past this JP and
  add hl,de      ; the 5-byte stub
  ex de,hl
  ld a,$C3       ; JP past the stub
  rst $30
  ld a,$0E       ; LD C,n
  rst $08
  ld a,(CLNUM)
  rst $08
  ld a,$C3       ; JP ABICALL
  ld de,$C008
  rst $30

DCEND:
  pop hl         ; the source cursor
  call SPENDST   ; nothing may follow
  jp nz,SYNERR
  jp NEXTSTMT

; "NAME",version,entry: TNFIND, ROM
; service 13, finds the record by its
; 8-byte name, padded with spaces, and
; returns its entry table. The cell
; jumps to the entry's address in it.
; The name follows the code, which
; jumps over it.

DCNAME:
  call QLIT      ; the name, 1 to 8
  ld a,(LITLEN)
  dec a          ; 0 to 7 is fine
  cp 8
  jp nc,SYNERR
  call EXPECT
  DB ','
  call CNUM      ; the least version
  ld (CLNUM),a
  call EXPECT
  DB ','
  call CNUM      ; the entry number
  cp 128         ; 0 to 127
  jp nc,SYNERR
  ld (CLENT),a
  push hl        ; the source cursor
  ld hl,(POS)
  ld de,35       ; the name follows
  add hl,de      ; 35 bytes of code
  ex de,hl
  call LDDEW     ; LD DE,name
  ld a,$06       ; LD B,version
  rst $08
  ld a,(CLNUM)
  rst $08

; LD C,13 then CALL ABICALL: TNFIND.

  rst $18        ; LD C,13: CALL C008h
  DB 5,$0E,13,$CD,$08,$C0
  ld c,CSUF      ; carry: none found
  ld a,$DA       ; JP C,the hook
  call CSEMW
  ld a,(CLENT)
  add a,a        ; its word's offset
  ld e,a
  ld d,0
  call LDDEW     ; LD DE,offset

; ADD HL,DE, then the word there into
; HL: LD E,(HL), INC HL, LD D,(HL) and
; EX DE,HL.

  rst $18
  DB 5,$19,$5E,$23,$56,$EB
  ld de,(CLCELL)
  inc de         ; the cell's word
  ld a,$22       ; LD (cell+1),HL
  rst $30
  call DCJP      ; the cell's JP
  ld hl,(POS)
  ld de,11       ; past this JP and
  add hl,de      ; the 8-byte name
  ex de,hl
  ld a,$C3       ; JP past the name
  rst $30

; The name's bytes, then spaces to
; eight.

  ld hl,(LITPTR)
  ld a,(LITLEN)
  ld b,a         ; its length
  call EMITHB
  ld a,(LITLEN)
  sub 8          ; A = minus the pad
  jp z,DCEND     ; eight: none
  ld b,a

DCPAD:
  ld a,' '       ; a padding space
  rst $08
  inc b          ; up to eight
  jr nz,DCPAD
  jp DCEND

; Emit LD A,C3h then LD (cell),A: the
; cell's JP, and the same C3h into
; context byte 19, the mark that DEF
; CALL ran. A and DE change.

DCJP:
  rst $18        ; LD A,C3h
  DB 2,$3E,$C3
  ld de,(CLCELL)
  ld a,$32       ; LD (cell),A
  rst $30

; LD (context byte 19),A: the program
; may claim the display now, so a fatal
; error gives it back before printing.

  ld a,$32
  ld de,RT_COL+1
  jp EMITRT

; Compile CALL name with HL after CALL.
; Each argument, after a comma, sets a
; register: A, B, C, D, E, H or L to a
; byte, BC, DE or HL to a word. A word
; register also takes the address of a
; string's bytes, S$, or of an integer
; or f32 array's first element, T%().
; Other registers are undefined. The
; code checks the cell, loads the
; registers, calls the routine and
; keeps what it returns for REG. Jumps
; on to the next statement. Main
; registers change.

TRYCALL:
  call CNAME     ; the name's cell
  xor a          ; nothing set yet
  ld (CLMASK),a
  ld (CLNADR),a
  ld (CLXPR),a

CLLOOP:
  call SPENDST   ; the statement's end?
  jp z,CLEMIT
  call EXPECT    ; then an argument
  DB ','
  rst $20
  call CLREG     ; its register
  ld a,(CLRKND)
  or a           ; a byte register?
  jr z,CLEXPR
  rst $20
  push hl        ; the value's start
  call NAMEKEY   ; a name?
  jr c,CLNOTA
  ld (CLANAME),de
  cp 2           ; a string?
  jr nz,CLARR
  call SPENDST   ; S$ alone, at the
  jr z,CLSTR     ; statement's end
  cp ','         ; or before a comma
  jr nz,CLNOTA

CLSTR:
  pop de         ; drop the start
  ld a,2
  ld de,(CLANAME)
  call VCELL     ; DE = its descriptor
  xor a          ; a string's bytes
  jr CLADDR

; T%() or T(): an array's elements.

CLARR:
  ld (CLAKIND),a
  ld a,(hl)
  cp '('         ; a bracket next?
  jr nz,CLNOTA
  inc hl         ; past the bracket
  rst $20
  cp ')'         ; nothing inside?
  jr nz,CLNOTA
  inc hl         ; past it
  pop de         ; drop the start
  ld a,(CLAKIND)
  ld de,(CLANAME)
  call ACELL     ; DE = its cell
  ld a,1         ; an array's elements

; Record an address argument: kind A,
; cell DE, for the register just read.
; Its value is loaded just before the
; call, after every other argument, so
; nothing can move it.

CLADDR:
  push hl        ; the source cursor
  push de        ; the cell
  ld hl,CLNADR
  ld e,a         ; the kind
  ld a,(hl)
  cp 3           ; room for three
  jp nc,SYNERR
  ld a,e
  ld e,(hl)      ; entries so far
  inc (hl)       ; one more
  ld d,0
  ld hl,CLATAB   ; the entry's place:
  add hl,de      ; four bytes each
  add hl,de
  add hl,de
  add hl,de
  ld (hl),a      ; the kind
  inc hl
  ld a,(CLROFF)
  ld (hl),a      ; the register's word
  inc hl
  pop de
  ld (hl),e      ; the cell
  inc hl
  ld (hl),d
  pop hl         ; the source cursor
  jr CLLOOP

CLNOTA:
  pop hl         ; back to its start

; A plain whole number is stored as a
; constant, with no arithmetic when the
; program runs: LD HL,n, then LD
; (word),HL for a word, or LD A,L and
; LD (byte),A for a byte.

CLEXPR:
  call CLLIT     ; DE = a whole number?
  jr c,CLINT
  push hl        ; the source cursor
  rst $28        ; LD HL,n
  ld a,(CLRKND)
  or a           ; a word?
  ld a,$22       ; LD (word),HL
  jr nz,CLCPUT
  ld a,$7D       ; LD A,L
  rst $08
  ld a,$32       ; LD (byte),A

CLCPUT:
  push af        ; the store's opcode
  ld a,(CLROFF)
  ld c,a         ; the argument's place
  pop af
  call CSEMW
  pop hl
  jp CLLOOP

; An integer scalar or element alone is
; loaded by INTLOAD's code, with no f32
; arithmetic. For a byte register, LD
; A,H, OR A and JP NZ to the ILLEGAL
; QUANTITY hook refuse a value past
; 255, a negative one too.

CLINT:
  push hl        ; the value's start
  call INTOPER   ; an integer operand?
  jr c,CLINTNOT
  call SPENDST   ; the statement's end?
  jr z,CLINTYES
  cp ','         ; or a comma?
  jr nz,CLINTNOT

CLINTYES:
  pop af         ; drop the start
  push hl        ; the source cursor
  ld hl,INTT
  ld bc,0        ; into HL, as it is
  call INTLOAD
  ld a,(CLRKND)
  or a           ; a word?
  ld a,$22       ; LD (word),HL
  jr nz,CLCPUT
  rst $18
  DB 3,$7C,$B7,$C2
  ld a,64+8+4
  call XPSELECT  ; brings the hook
  ld de,(NOUTERR)
  rst $10        ; the hook's address
  ld a,$7D       ; LD A,L
  rst $08
  ld a,$32       ; LD (byte),A
  jr CLCPUT

CLINTNOT:
  pop hl         ; back to the start

; An expression: a word through F32ADR,
; -32768 to 65535, or a byte, 0 to 255,
; into the register's argument word.

CLVALUE:
  ld a,1         ; slots were used
  ld (CLXPR),a
  ld a,(CLRKND)
  or a           ; a byte?
  jr z,CLBYTE
  call FXPR      ; DE = the value
  push hl        ; the source cursor
  call SELCV     ; for F32ADR
  rst $28        ; LD HL,slot
  ld a,(CLROFF)
  call CSADDR    ; DE = the word
  call LDDEW     ; LD DE,word
  call CLADR     ; CALL F32ADR
  pop hl
  jp CLLOOP

CLBYTE:
  call OUTARG    ; A = the byte
  push hl        ; the source cursor
  ld a,(CLROFF)
  ld c,a         ; its argument byte
  ld a,$32       ; LD (byte),A
  call CSEMW
  pop hl
  jp CLLOOP

; Read a whole number at HL, after
; spaces: digits alone, up to 65535, or
; 255 for a byte register, followed by
; a comma or the statement's end.
; Returns carry clear, DE the number
; and HL after it, or carry set and HL
; at the value's start when it is
; anything else. AF, BC and DE change.

CLLIT:
  rst $20
  push hl        ; the value's start
  call INTNUM    ; DE = the number
  jr c,CLLNOT
  call SPENDST   ; the statement's end?
  jr z,CLLSIZE
  cp ','         ; or a comma?
  jr nz,CLLNOT

CLLSIZE:
  ld a,(CLRKND)
  or a           ; a word takes it all
  jr nz,CLLGOOD
  or d           ; a byte past 255 goes
  jr z,CLLGOOD   ; to the checked path

CLLNOT:
  pop hl         ; back to the start
  scf
  ret

CLLGOOD:
  pop af         ; drop the start
  or a           ; carry clear
  ret

; Emit the call itself.

CLEMIT:
  push hl        ; the source cursor
  ld de,(CLCELL)
  ld a,$3A       ; LD A,(cell)
  rst $30
  rst $18        ; CP C3h: a JP there?
  DB 2,$FE,$C3
  ld c,CSUF      ; else UNDEF'D
  ld a,$C2       ; JP NZ,the hook
  call CSEMW

; The address arguments, in order.

  ld hl,CLATAB
  ld a,(CLNADR)
  or a           ; any?
  jr z,CLLOADS
  ld b,a

CLALOOP:
  push bc        ; entries left
  ld a,(hl)      ; the kind
  inc hl
  ld c,(hl)      ; the register's word
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; the cell
  inc hl
  push hl        ; the next entry
  push bc        ; the word
  or a           ; a string?
  jr nz,CLAARR
  inc de         ; its bytes' pointer
  ld a,$2A       ; LD HL,(pointer)
  rst $30
  jr CLASTO

CLAARR:
  ld a,$2A       ; LD HL,(cell)
  rst $30
  ld c,CSARR     ; HL to its elements
  ld a,$CD       ; CALL ARRADR
  call CSEMW

CLASTO:
  pop bc         ; C = the word
  ld a,$22       ; LD (word),HL
  call CSEMW
  pop hl         ; the next entry
  pop bc
  djnz CLALOOP

; The registers set, from their words:
; mask bit 0 A, 1 BC, 2 DE and 3 HL.

CLLOADS:
  ld a,(CLMASK)
  rra            ; A set?
  push af
  ld c,CTA
  ld a,$3A       ; LD A,(argument A)
  call c,CSEMW
  pop af
  rra            ; B or C set?
  push af
  ld c,CTBC      ; LD BC,(argument BC)
  ld a,$4B
  call c,CSEMED
  pop af
  rra            ; D or E set?
  push af
  ld c,CTDE      ; LD DE,(argument DE)
  ld a,$5B
  call c,CSEMED
  pop af
  rra            ; H or L set?
  ld c,CTHL
  ld a,$2A       ; LD HL,(argument HL)
  call c,CSEMW
  ld de,(CLCELL)
  ld a,$CD       ; CALL the cell
  rst $30
  ld c,CSREGS    ; then keep the result
  ld a,$CD       ; CALL REGSAVE
  call CSEMW
  ld a,(CLXPR)
  or a           ; were slots used?
  call nz,XPEMPTY
  pop hl         ; the source cursor
  jp NEXTSTMT

; Read a call name at HL, after spaces,
; and find its cell: CLCELL. A string
; name, or a bracket after it, is
; SYNTAX. Marks the support block as
; needed. HL ends after the name. Main
; registers change.

CNAME:
  rst $20
  call NAMEKS    ; DE = the name
  cp 2           ; a string?
  jp z,SYNERR
  call CCELL     ; DE = its cell
  ld (CLCELL),de
  ld a,(hl)
  cp '('         ; not an array
  jp z,SYNERR
  ld a,1         ; the support block
  ld (CALLON),a
  jp SETGO       ; and the error raise

; Read a whole number 0 to 255 at HL:
; A and E hold it, HL is after it. No
; number, or a larger one, is SYNTAX.
; Main registers change.

CNUM:
  call EDLINE    ; DE = the number
  jp c,SYNERR
  ld a,d
  or a           ; above 255?
  jp nz,SYNERR
  ld a,e         ; the number
  ret

; Read a register name at HL and the =
; after it. CLROFF is its argument's
; offset in the block, CLRKND 0 for a
; byte and 1 for a word, and its bit is
; set in CLMASK. HL ends after =.
; Anything else is SYNTAX. Main
; registers change.

CLREG:
  ld d,(hl)      ; the first letter
  inc hl
  ld a,(hl)
  cp 'A'         ; a second letter?
  jr c,CLRONE
  cp 'Z'+1
  jr nc,CLRONE
  ld e,a
  inc hl         ; past it
  jr CLRFIND

CLRONE:
  ld e,' '       ; one letter only

CLRFIND:
  push hl        ; the source cursor
  ld hl,CARGTAB  ; the argument names
  call REGFIND   ; HL at its entry
  jp nz,SYNERR
  ld a,(hl)
  ld (CLROFF),a  ; its offset
  inc hl
  ld a,(hl)
  ld (CLRKND),a  ; byte or word
  inc hl
  ld a,(CLMASK)
  or (hl)        ; its mask bit
  ld (CLMASK),a
  pop hl
  call EXPECT    ; then =
  DB $B2
  ret

; Find the name D, E in the table at HL,
; five bytes an entry, two of them the
; name, ended by a zero. Z and HL at
; the entry's third byte when found, NZ
; when not. A and HL change.

REGFIND:
  ld a,(hl)
  or a           ; the table's end?
  jr z,REGNONE
  cp d           ; the first letter?
  inc hl
  jr nz,REGNEXT
  ld a,(hl)
  cp e           ; and the second?
  inc hl
  ret z          ; found

  dec hl         ; back to the second

REGNEXT:
  inc hl         ; the next entry is
  inc hl         ; four bytes on
  inc hl
  inc hl
  jr REGFIND

REGNONE:
  inc a          ; NZ: not found
  ret

; Emit EDh, then opcode A and the
; support block's address plus C, as
; CSEMW does. A and DE change.

CSEMED:
  push af
  ld a,$ED       ; the prefix
  rst $08
  pop af

; Emit opcode A then the support block's
; address plus C. A and DE change.

CSEMW:
  push af        ; the opcode
  ld a,c
  call CSADDR    ; DE = the address
  pop af
  rst $30        ; opcode and word
  ret

; DE = the support block's address plus
; A. Only DE changes.

CSADDR:
  push hl
  ld hl,(CSBASE)
  ld e,a         ; the offset
  ld d,0
  add hl,de      ; the address
  ex de,hl
  pop hl         ; HL as it was
  ret

; Emit CALL F32ADR, which turns the f32
; at HL into a word at DE. Main
; registers change.

CLADR:
  ld a,$CD       ; CALL
  rst $08
  ld hl,(NOUTI16)
  ld de,I6_ADR
  add hl,de      ; F32ADR, relocated
  ex de,hl
  rst $10
  ret

; REG("name") in an expression, with HL
; at the token: the value the last CALL
; returned in that register. A, F, B,
; C, D, E, H and L give 0 to 255, AF,
; BC, DE and HL a signed word, and CY
; the carry, 0 or 1. Any other name is
; SYNTAX. It is published as a number,
; as an integer variable is.

XPAREG:
  inc hl         ; past REG
  call EXPECT
  DB '('
  rst $20
  cp 34          ; a string literal
  jp nz,SYNERR
  call QLIT
  call EXPECT
  DB ')'
  call XPATAIL   ; the tail after it
  call SELCV     ; the conversions
  ld a,(LITLEN)
  dec a          ; one or two letters
  cp 2
  jp nc,SYNERR
  ld hl,(LITPTR)
  ld a,(hl)
  and $DF        ; as a capital
  ld d,a
  ld e,' '
  ld a,(LITLEN)
  dec a          ; a second letter?
  jr z,XPRGONE
  inc hl
  ld a,(hl)
  and $DF        ; as a capital
  ld e,a

XPRGONE:
  ld hl,CREGTAB  ; the result names
  call REGFIND
  jp nz,SYNERR
  ld c,(hl)      ; its offset
  inc hl
  ld b,(hl)      ; its kind
  ld a,1         ; the support block
  ld (CALLON),a
  ld a,b
  dec a          ; a word?
  jr z,XPRGWRD

; A byte, or the carry: zero-extend it
; into the spare word, LD A,(byte),
; AND 1 for the carry, LD L,A, LD H,0
; and LD (word),HL.

  push bc
  ld a,$3A       ; LD A,(byte)
  call CSEMW
  pop bc
  ld a,b
  cp 2           ; the carry?
  jr nz,XPRGBYT
  rst $18        ; AND 1
  DB 2,$E6,1

XPRGBYT:
  rst $18        ; LD L,A and LD H,0
  DB 3,$6F,$26,0
  ld c,CRTMP
  ld a,$22       ; LD (word),HL
  call CSEMW

XPRGWRD:
  ld a,c         ; the word's offset
  call CSADDR    ; DE = its address
  ld (SRCCELL),de
  call XPDVAL    ; the free slot
  jp XPAINT      ; convert and publish

; Emit the support block, before the
; runtime, if anything used it. Pass 1
; fixes its address and pass 2 must find
; it there, else CHANGED, as must its
; size. Main registers change.

CALLSUP:
  ld a,(CALLON)
  or a           ; anything to emit?
  ret z
  ld hl,(POS)
  ld a,(PASS)
  cp 1           ; pass 1 fixes it
  jr nz,CSCHK
  ld (CSBASE),hl
  jr CSGO

CSCHK:

; Pass 1's address.

  ld de,(CSBASE)
  or a
  sbc hl,de      ; the same address?
  jp nz,CHANGED

; REGSAVE: LD (HL word),HL, PUSH AF, POP
; HL, LD (AF word),HL, LD (BC word),BC,
; LD (DE word),DE and RET.

CSGO:
  ld c,CRHL
  ld a,$22       ; LD (HL word),HL
  call CSEMW
  rst $18        ; PUSH AF, POP HL
  DB 2,$F5,$E1
  ld c,CRAF
  ld a,$22       ; LD (AF word),HL
  call CSEMW
  ld c,CRBC
  ld a,$43       ; LD (BC word),BC
  call CSEMED
  ld c,CRDE
  ld a,$53       ; LD (DE word),DE
  call CSEMED
  ld a,$C9       ; RET
  rst $08

; ARRADR: a zero block is not yet
; dimensioned, ILLEGAL QUANTITY. Else
; skip the count, the size and the n
; bound words: LD A,H, OR L, JP Z,the
; hook, LD A,(HL), ADD A,A, ADD A,2,
; LD E,A, LD D,0, ADD HL,DE and RET.

  rst $18
  DB 2,$7C,$B5
  ld c,CSIQ
  ld a,$CA       ; JP Z,the hook
  call CSEMW
  rst $18
  DB 9,$7E,$87,$C6,2,$5F,$16,0,$19,$C9

; The two error hooks, at the line
; running.

  ld a,$2A       ; LD HL,(line)
  ld de,RT_CTX
  ld hl,CUFMSG   ; UNDEF'D FUNCTION
  ld b,CUFLEN
  call NGENHED
  ld a,$2A       ; LD HL,(line)
  ld de,RT_CTX
  ld hl,NIQMSG   ; ILLEGAL QUANTITY
  ld b,NIQLEN
  call NGENHED

; The register and argument words.

  ld b,CSLEN-CRAF

CSZERO:
  xor a          ; a zero byte
  rst $08
  djnz CSZERO
  ld hl,(POS)    ; the block's end
  ld de,(CSBASE)
  or a
  sbc hl,de      ; its whole size
  ld de,CSLEN
  sbc hl,de      ; as laid out above?
  ret z
  jp CHANGED

; The argument registers: the name, the
; offset of its word or byte, the kind,
; 0 byte and 1 word, and its mask bit.

CARGTAB:  DB    "A ",CTA,0,1
          DB    "B ",CTBC+1,0,2
          DB    "C ",CTBC,0,2
          DB    "D ",CTDE+1,0,4
          DB    "E ",CTDE,0,4
          DB    "H ",CTHL+1,0,8
          DB    "L ",CTHL,0,8
          DB    "BC",CTBC,1,2
          DB    "DE",CTDE,1,4
          DB    "HL",CTHL,1,8
          DB    0

; The result registers: the name, the
; offset, the kind, 0 byte, 1 word and
; 2 the carry, and a spare byte.

CREGTAB:  DB    "A ",CRAF+1,0,0
          DB    "F ",CRAF,0,0
          DB    "B ",CRBC+1,0,0
          DB    "C ",CRBC,0,0
          DB    "D ",CRDE+1,0,0
          DB    "E ",CRDE,0,0
          DB    "H ",CRHL+1,0,0
          DB    "L ",CRHL,0,0
          DB    "AF",CRAF,1,0
          DB    "BC",CRBC,1,0
          DB    "DE",CRDE,1,0
          DB    "HL",CRHL,1,0
          DB    "CY",CRAF,2,0
          DB    0

; VARPTR(v): the address of variable v,
; or of an array element, as a signed
; number, -32768 to 32767, as Level II
; gives it. The parser opens VARPTR( as
; a function; a name directly inside it
; comes to XPAVAR, and an array's
; element to XPARVP. VPDONE says one
; did, so XPSFVAR can refuse any other
; argument.

; Z when the name at HL is the first
; thing inside VARPTR(, looking back
; past spaces for ( and the token. Only
; A changes.

VPARG:
  push hl
  dec hl         ; before the name

VPBACK:
  ld a,(hl)
  dec hl
  cp ' '         ; spaces between
  jr z,VPBACK
  cp '('         ; the bracket?
  jr nz,VPDONEX
  ld a,(hl)
  cp ' '         ; spaces before it
  jr nz,VPTOK
  dec hl
  jr VPARG2

VPTOK:
  cp $DB         ; VARPTR's token?

VPDONEX:
  pop hl
  ret

VPARG2:
  ld a,(hl)
  cp ' '         ; more spaces
  jr z,VPARG3
  cp $DB         ; then the token?
  pop hl
  ret

VPARG3:
  dec hl
  jr VPARG2

; A name inside VARPTR(: a scalar must
; be all there is, so ) follows, and its
; cell's address is published. An array
; opens as usual with its kind marked,
; for XPARRAY. Anything else is SYNTAX,
; status 1.

XPAVAR:
  call NAMEKEY   ; A = its kind
  jr c,XPAVBAD
  ld (XPAKIND),a
  ld a,(hl)
  cp '('         ; an element?
  jr z,XPAVARR
  cp ')'         ; the bracket's end
  jr nz,XPAVBAD
  ld a,(XPAKIND)
  call VCELL     ; DE = its cell
  push de
  call XPATAIL   ; the tail at )
  call SELCV     ; the conversions
  call XPDVAL    ; DE = the free slot
  pop de
  rst $28        ; LD HL,cell

; Then LD (slot+2),HL: the address as an
; integer, which XPAINT converts.

XPAVPUB:
  ld de,(XPVALADR)
  inc de
  inc de         ; the payload's top
  ld (SRCCELL),de
  ld a,$22       ; LD (slot+2),HL
  rst $30
  ld a,1         ; an address is given
  ld (VPDONE),a
  jp XPAINT      ; convert and publish

XPAVARR:
  ld a,(XPAKIND)
  call ACELL     ; DE = the array's cell
  ld (XPARCEL),de
  ld a,(XPAKIND)
  or $80         ; the address is wanted
  ld (XPAKIND),a
  ld a,$F0       ; an array's marker
  ld (XPAMARK),a
  jp XPAOPEN2

XPAVBAD:
  ld a,1         ; SYNTAX
  jp XPCBRET

; An array element inside VARPTR(:
; AR_ADR left its address in HL. Publish
; it in the first subscript's slot, as
; XPAVAR does a scalar's.

XPARVP:
  xor a          ; this array is done
  ld (VPFLAG),a
  jr XPAVPUB

; VARPTR's closing bracket: the address
; is already its one argument's value.
; Another argument, or one that was not
; a variable, is SYNTAX, status 1.

XPSFVAR:
  ld a,(XPARN)
  dec a          ; one argument?
  jr nz,XPSFVBD
  ld a,(VPDONE)
  or a           ; a variable's address?
  jr z,XPSFVBD
  xor a          ; taken
  ld (VPDONE),a
  ld a,(XPDEPTH)
  dec a          ; its slot
  call XPSLOTV
  xor a          ; a number
  call XPPUBT
  jp XPCBOK

XPSFVBD:
  xor a
  ld (VPDONE),a
  ld a,1         ; SYNTAX
  jp XPCBRET

