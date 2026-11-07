; Numeric literal/scalar fast paths and
; selected expression/display prefixes.
; General typed expressions stay open.

; Bind selected output addresses before
; emitting each prefix. Control keeps
; its fixed template and enters through
; a three-byte app trampoline. No input;
; main regs/flags scratch, no IO.

NLAYOUT:
  ld a,(MODNUM)  ; display dependency
  ld b,a

; expression dependency

; selected numeric groups

  ld a,(MODMATH)
  or b           ; merged dependency
                 ; flags
  ret z
  ld hl,GOAPP    ; shared diagnostic
                 ; core

; selected control group

  ld a,(MODCTRL)
  or a
  jr z,NLBASE

; preserve control entry

  ld hl,CT_APP+3

NLBASE:
  ld (NOUTERR),hl
  ld de,11+NIQLEN
  call MADD      ; checked prefix extent
  ld a,(MODNUM)
  or a
  jp z,MLAYOUT   ; omit display group
  ld (NOUTWID),hl
  ld de,147      ; shared wide helpers
  call MADD      ; checked layout extent
  ld (NOUTFMT),hl
  ld de,769      ; display
                 ; code/constants
  call MADD      ; checked layout extent
  ld (NOUTWRK),hl
  ld de,128      ; private display work
  call MADD      ; checked layout extent
  jp MLAYOUT     ; optional math/slots

; Emit selected display/expression
; prefix through the checked writer.
; Source arithmetic/parser work is never
; copied into the generated image.
; Main registers/flags scratch.

NUMPREF:
  ld a,(MODNUM)
  ld b,a

; selected math groups

; selected numeric groups

  ld a,(MODMATH)
  or b           ; merged dependency
                 ; flags
  ret z

; selected control group

  ld a,(MODCTRL)
  or a
  jr z,NPERROR
  ld a,$C3       ; control app
                 ; trampoline
  call EMIT
  ld de,(NOUTAPP)
  call WORDOUT

NPERROR:
  ld hl,NIQMSG   ; live source-line hook
  ld b,NIQLEN
  ld a,$2A       ; LD HL,(current line)
  ld de,RT_CTX   ; source-context line
                 ; word
  call NGENHED
  ld a,(MODNUM)
  or a
  jp z,MPREF     ; omit formatter/work
  ld hl,(NOUTFMT)
  ld de,NFBASE   ; resident formatter
                 ; base
  or a           ; establish test/borrow
  sbc hl,de      ; formatter self delta

; current class0 delta

  ld (NDELTAS),hl
  ld hl,(NOUTWID)
  ld de,NWBASE   ; resident helper base
  or a           ; establish test/borrow
  sbc hl,de      ; shared wide delta

; current class1 delta

  ld (NDELTAS+2),hl
  ld (NWDELTA),hl
  ld hl,(NOUTWRK)
  ld de,NUMWORK  ; resident private work
  or a           ; establish test/borrow
  sbc hl,de      ; private work delta

; current class2 delta

  ld (NDELTAS+4),hl

; actual quantity hook

  ld hl,(NOUTERR)
  ld de,TRAP_IQ  ; resident fatal hook
  or a           ; establish test/borrow
  sbc hl,de      ; runtime fatal binding

; current class3 delta

  ld (NDELTAS+6),hl
  ld hl,NWBASE   ; immutable helper
                 ; bytes
  ld bc,147
  ld ix,NW_FIX
  ld iy,NWDELTA
  call NMSTREAM  ; bind only selected
                 ; bytes
  ld hl,NFBASE   ; immutable display
                 ; code
  ld bc,769
  ld ix,NF_FIX
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call NMSTREAM  ; bind only selected
                 ; bytes
  ld bc,128      ; no compiler data leak
  call NMZERO
  jp MPREF

; Adapt EMIT's main-register promise to
; the binder callback ABI. BDOS may
; clobber index/alternate registers at a
; record flush. Preserve all those
; banks including AF' around each byte.
; Main regs/flags retain EMIT's promise.
; The saved frame is twelve bytes.

NM_BYTE:
  push ix        ; live fixup cursor
  push iy        ; live class directory
  exx            ; caller alternate bank
  push bc        ; save alternate BC
  push de        ; save alternate DE
  push hl        ; save source or
                 ; alternate
  exx            ; switch alternate bank
  ex af,af'      ; retain original byte
  push af        ; caller alternate
                 ; flags
  ex af,af'      ; switch alternate AF
  call EMIT      ; may flush via real
                 ; BDOS
  ex af,af'      ; switch alternate AF
  pop af         ; restore alternate AF
  ex af,af'      ; restore original byte
  exx            ; switch alternate bank
  pop hl         ; restore saved HL
  pop de         ; restore alternate DE
  pop bc         ; restore alternate BC
  exx            ; switch alternate bank
  pop iy         ; restore callback
                 ; index
  pop ix         ; restore callback
                 ; index
  ret

; Parse a signed numeric literal only.
; Unary sign chains are folded only
; after a numeric primary is proven.
; A0=value,1=overflow,2=notliteral;
; HL is exact tail, or original on A2.
; Other primaries return A2 untouched;
; the caller routes their expressions.
; Main regs/flags scratch; no IO.

NGETLIT:
  push hl        ; original primary
                 ; cursor
  xor a          ; clear status or sign
  ld (NSIGN),a
  ld (NUNARY),a

NGSIGN:
  call SPACES
  cp $AA         ; unary plus token
  jr z,NGPLUS
  cp $AB         ; unary minus token
  jr nz,NGCOUNT
  ld a,(NSIGN)
  xor $80        ; numeric sign parity
  ld (NSIGN),a

NGPLUS:
  ld a,1         ; unary entry seen
  ld (NUNARY),a
  inc hl
  jr NGSIGN

NGCOUNT:
  push hl        ; count transient body
  ld b,0         ; empty token count

NGCLOOP:
  ld a,(hl)      ; next immutable byte
  or a           ; owned zero terminator
  jr z,NGCONV
  inc hl
  inc b          ; one more source byte
  jr NGCLOOP

NGCONV:
  pop hl         ; restore saved HL
  call NLPARSE   ; exact shared kernel
  cp 2           ; not a numeric literal
  jr nz,NGVALUE
  pop hl         ; restore saved HL
  ld a,2
  ret

NGVALUE:
  pop de         ; original cursor dead
  or a           ; establish test/borrow
  ret nz         ; deferred OVERFLOW
  ld a,(NSIGN)
  or a           ; establish test/borrow
  ret z
  ld a,(NLVALUE)
  ld c,a         ; retain zero-test bits
  ld a,(NLVALUE+1)
  or c           ; canonical zero test
  ld c,a         ; retain zero-test bits
  ld a,(NLVALUE+2)
  or c           ; canonical zero test
  ld c,a         ; retain zero-test bits
  ld a,(NLVALUE+3)
  or c           ; negative zero
                 ; forbidden
  ret z
  ld a,(NLVALUE+3)
  xor $80
  ld (NLVALUE+3),a
  xor a          ; success status0
  ret

; Compile a PRINT primary at source HL.
; Numeric literals use f32 data; other
; supported primaries go to scalar
; dispatch. Operator tails use bounded
; numeric expression lowering.
; Main regs/flags scratch.

NPRINT:
  ld (XPSOURCE),hl
  call NGETLIT
  cp 2           ; not a numeric literal
  jp z,NPNAME
  or a           ; establish test/borrow
  jp nz,NOVFLOW
  call XPHASOP
  jp nz,EXPRPNT
  push hl        ; exact source boundary
  call NGENLIT
  pop hl         ; restore saved HL
  jp PRINTEND

NPNAME:
  ld a,(NUNARY)  ; nonliteral sign
                 ; prefix
  or a           ; nonliteral sign
                 ; prefix
  jp nz,EXPRPNT
  ld a,(hl)      ; owned source byte
  cp '('
  jp z,EXPRPNT
  cp $B4         ; unary functions
  jr c,NPNOFUNC
  cp $B7
  jp c,EXPRPNT

NPNOFUNC:
  jp VPRINT

; Emit numeric scalar display at DE.
; Preserve source HL while generating
; its sixteen-byte counted-print form.
; Main AF/BC/DE change; no allocation.

NPRINTC:
  push hl        ; save source or
                 ; alternate
  call NGENDISP
  pop hl         ; restore saved HL
  jp PRINTEND

; Emit display of four readable bytes
; at DE. Select only required display
; dependencies. Main regs/flags scratch.
; Counted printing leaves HL at NUL;
; reuse that owned work byte as blank.

NGENDISP:
  ld a,1
  ld (MODNUM),a
  ld (MODGO),a   ; fatal formatter hook
  ld a,$21       ; LD HL,value address
  call EMIT
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$CD       ; CALL native formatter
  call EMIT
  ld de,(NOUTFMT)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$CD       ; CALL counted console
  call EMIT

; standalone console

  ld de,RT_PRINT
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$36       ; LD (HL),space
  call EMIT
  ld a,32
  call EMIT
  ld a,$06       ; LD B,1
  call EMIT
  ld a,1
  call EMIT
  ld a,$CD       ; trailing numeric
                 ; blank
  call EMIT

; standalone console

  ld de,RT_PRINT
  jp WORDOUT

; Emit sixteen display bytes, a three
; byte skip and four-byte f32 constant.
; No compiler address enters output.
; Main regs/flags scratch.

NGENLIT:
  ld hl,(POS)    ; current output
                 ; address
  ld de,19       ; inline value after
                 ; code
  add hl,de      ; finish five-byte
                 ; offset
  jp c,CAPACITY
  ld (NVALADR),hl
  ex de,hl       ; inline value pointer
  call NGENDISP
  ld a,$C3       ; skip immutable
                 ; constant
  call EMIT
  ld hl,(NVALADR)
  ld de,4        ; one stored f32 value
  add hl,de      ; finish five-byte
                 ; offset
  jp c,CAPACITY
  ex de,hl
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld hl,NLVALUE
  ld b,4         ; complete f32 payload

NGLBYTES:
  ld a,(hl)      ; native-rounded
                 ; literal
  call EMIT
  inc hl
  djnz NGLBYTES
  ret

; Emit a terminal error with prefix HL,
; B=nonzero count. Line from NUMBER.
; inline message follows eleven bytes
; of native code, reached only on fault.
; Main regs/flags scratch; no heap.

NGENERR:
  ld a,$21       ; LD HL,immediate line
  ld de,(NUMBER)

; HL text/B count, A line-load opcode,
; DE its operand. Both entry forms emit
; eleven code bytes plus text. Main
; registers/flags scratch, no heap.

NGENHED:

; line load instruction

  ld (NERRCOD),a

; line load operand

  ld (NERRLIN),de

; immutable error text

  ld (NERRTXT),hl
  ld a,b

; counted error text

  ld (NERRLEN),a
  ld a,1
  ld (MODGO),a   ; common error
                 ; formatter
  ld hl,(POS)    ; current output
                 ; address
  ld de,11       ; native error body
                 ; size
  add hl,de      ; finish five-byte
                 ; offset
  jp c,CAPACITY
  ld (NERRADR),hl

; direct or live line

  ld a,(NERRCOD)
  call EMIT
  ld de,(NERRLIN)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$11       ; LD DE,error text
  call EMIT
  ld de,(NERRADR)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$06       ; LD B,prefix count
  call EMIT
  ld a,(NERRLEN)
  call EMIT
  ld a,$C3       ; JP terminal error
  call EMIT
  ld de,GORAIS   ; terminal error helper
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld hl,(NERRTXT)
  ld a,(NERRLEN)
  ld b,a

NERRLOOP:
  ld a,(hl)      ; next immutable byte
  call EMIT
  inc hl
  djnz NERRLOOP
  ret

; Literal overflow stops evaluation at
; this point. Retain earlier effects;
; compile later physical lines normally.
; Does not return to source expression.

NOVFLOW:
  ld hl,NOVMSG
  ld b,NOVLEN
  call NGENERR
  jp SCAN        ; runtime cannot resume

; Emit TYPE MISMATCH after a completed
; simple RHS, preserving source HL for
; continued compiler scans. No runtime
; storage mutation precedes this fault.

NTYPE:
  push hl        ; save source or
                 ; alternate
  ld hl,NTYMSG
  ld b,NTYLEN
  call NGENERR
  pop hl         ; restore saved HL
  jp NEXTSTMT

; Store canonical NLVALUE at TARGCELL.
; Twelve bytes of immediate word stores.
; Preserve source HL; main AF/DE change.

NGENVAL:
  push hl        ; save source or
                 ; alternate
  ld a,$21       ; LD HL,value low word
  call EMIT
  ld de,(NLVALUE)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$22       ; LD (target),HL
  call EMIT
  ld de,(TARGCELL)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$21       ; LD HL,value high word
  call EMIT
  ld de,(NLVALUE+2)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$22       ; LD (target+2),HL
  call EMIT
  ld de,(TARGCELL)
  inc de         ; advance stored-word
                 ; ptr
  inc de         ; advance stored-word
                 ; ptr
  call WORDOUT   ; fixed two-byte
                 ; operand
  pop hl         ; restore saved HL
  ret

; Copy canonical scalar f32 between
; SRCCELL/TARGCELL with twelve bytes.
; The current subset has no raw-memory
; writers; require load normalization
; before enabling POKE/SYS consumers.
; Preserve source HL; main AF/DE change.

NCOPYVAL:
  push hl        ; save source or
                 ; alternate
  ld a,$2A       ; LD HL,(source low)
  call EMIT

; bound scalar address

  ld de,(SRCCELL)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$22       ; LD (target low),HL
  call EMIT
  ld de,(TARGCELL)
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$2A       ; LD HL,(source high)
  call EMIT

; bound scalar address

  ld de,(SRCCELL)
  inc de         ; advance stored-word
                 ; ptr
  inc de         ; advance stored-word
                 ; ptr
  call WORDOUT   ; fixed two-byte
                 ; operand
  ld a,$22       ; LD (target high),HL
  call EMIT
  ld de,(TARGCELL)
  inc de         ; advance stored-word
                 ; ptr
  inc de         ; advance stored-word
                 ; ptr
  call WORDOUT   ; fixed two-byte
                 ; operand
  pop hl         ; restore saved HL
  ret

; A=kind, DE=canonical name. Return Z
; only for default float ST. Namekey
; already consumed full spelling. AF
; changes; all other registers survive.

NISST:
  or a           ; establish test/borrow
  jr nz,NSTNO
  ld a,e
  cp 'S'         ; canonical first char
  ret nz
  ld a,d
  cp 'T'         ; canonical second char
  ret

NSTNO:
  or 1           ; force NZ for
                 ; otherkind
  ret
