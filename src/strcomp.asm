; Literal-backed scalar string lowering.
; Descriptors and literal data live in
; the image; no heap/GC consumer exists.
; Other expression forms stay pending.

; Parse a quoted literal at HL. Store
; its source pointer/byte length and
; leave HL after quote or physical end.
; Open quotes end at the source zero.
; Main regs change; source unchanged.

QLIT:
  inc hl         ; past opening quote

; source literal bytes

  ld (LITPTR),hl
  ld b,0         ; physical body <=255

QLSCAN:
  ld a,(hl)      ; next source byte
  or a           ; kind/status boundary
  jr z,QLEND
  cp 34          ; closing quote
  jr z,QLCLOSE
  inc hl         ; next source byte
  inc b
  jr QLSCAN

QLCLOSE:
  inc hl         ; following source byte

QLEND:
  ld a,b         ; literal byte count
  ld (LITLEN),a  ; counted source length
  ret

; Parse LET or assignment at name HL.
; Simple scalar paths remain compact.
; Numeric operators use image slots;
; other forms refuse the slice. Source
; context is already recorded. Resolve
; target first; preserve it across RHS.
; Main registers change, no allocation.

TRYLET:
  ld (ARSTART),hl
  call NAMEKEY   ; canonical name/kind
  jp c,SYNERR
  ld (TARGTYPE),a
  ld a,(hl)      ; arrays dispatch
                 ; before
                 ; reserved scalar names
  cp '('
  jp z,TRYARLET
  ld a,(TARGTYPE)
  call NISST     ; read-only float
                 ; status
  jp z,SYNERR
  ld a,(hl)
  cp $B2         ; tokenized equals
  jp nz,SLICE
  ld a,(TARGTYPE)
  call VCELL     ; resolve target first
  ld (TARGCELL),de
  inc hl         ; past equals token
  call SPACES

; original expression source

  ld (XPSOURCE),hl
  cp 34          ; string literal RHS
  jp z,VASSLIT

; An integer target takes the floored
; value of the expression path.

  ld a,(TARGTYPE)
  cp 1
  jp z,EXPRLET
  call NGETLIT   ; numeric literal/unary
  cp 2
  jr z,VASSNAME
  or a           ; kind/status boundary
  jp nz,OVERR
  call XPHASOP   ; preserve full
                 ; precedence
  jp nz,EXPRLET
  call VBOUND    ; complete simple RHS
  ld a,(TARGTYPE)
  or a           ; kind/status boundary
  jp nz,TYPERR
  call NGENVAL   ; canonical f32 stores
  jp NEXTSTMT    ; continue compiler
                 ; scan

VASSNAME:
  ld a,(NUNARY)  ; deferred sign prefix
  or a
  jp nz,EXPRLET
  ld a,(hl)
  cp '('         ; grouped numeric RHS
  jp z,EXPRLET
  cp $A8         ; NOT expression
  jp z,EXPRLET
  call ISFUNC    ; a function?
  jp c,EXPRLET

VANOFUNC:
  call NAMEKEY   ; scalar RHS only
  jp c,SLICE
  ld (RHSTYPE),a
  ld a,(hl)
  cp '('         ; array element
  jp z,EXPRLET
  ld a,(RHSTYPE)
  cp 1           ; integers convert
  jp z,EXPRLET
  call VCELL     ; bind scalar source
  ld (SRCCELL),de
  call XPHASOP   ; numeric operator tail
  jp nz,EXPRLET
  call VBOUND    ; complete simple RHS
  ld a,(RHSTYPE)
  ld c,a         ; RHS value kind
  ld a,(TARGTYPE)
  cp c           ; both simple values
                 ; now
  jp nz,TYPERR
  or a           ; kind/status boundary
  jr z,VASSNUM
  call GENCOPY   ; immutable descriptor
  jp NEXTSTMT    ; continue compiler
                 ; scan

VASSNUM:
  call NCOPYVAL  ; canonical f32
                 ; invariant
  jp NEXTSTMT    ; continue compiler
                 ; scan

VASSLIT:
  call QLIT      ; count quoted bytes
  push hl
  call XPHASOP   ; an operator follows?
  pop hl
  jp nz,EXPRLET
  call VBOUND    ; complete simple RHS
  ld a,(TARGTYPE)
  cp 2
  jp nz,TYPERR
  push hl        ; preserve source
                 ; cursor
  call GENSTORE
  pop hl         ; resume source
                 ; boundary
  jp NEXTSTMT    ; continue compiler
                 ; scan

; Require current RHS ends at zero or
; colon after whitespace. Return source
; boundary HL. Other forms still await
; full expressions/deferred grammar.
; AF/HL change; no writes or effects.

VBOUND:
  call SPACES    ; selected whitespace
  or a           ; kind/status boundary
  ret z
  cp ':'         ; statement delimiter
  ret z
  jp SLICE

; Print string scalar at source HL.
; Return through PRINTEND with source
; after name. Source ctx is already set.
; Emits ten bytes loading its three-byte
; descriptor and counted console call.
; Main registers change; no allocation.

VPRINT:
  call NAMEKEY   ; canonical name/kind
  jp c,SLICE
  ld (RHSTYPE),a
  cp 1           ; integers convert
  jp z,EXPRPNT
  ld a,(hl)
  cp '('         ; array element
  jp z,EXPRPNT

VPSCAL:
  ld a,(RHSTYPE)
  call VCELL     ; resolve scalar cell
  call XPHASOP   ; complete expression
  jp nz,EXPRPNT
  ld a,(RHSTYPE)
  or a           ; kind/status boundary
  jp z,NPRINTC
  inc de         ; pointer after length
  ld a,$2A       ; LD HL,(cell+1)
  call EMIT
  call WORDOUT
  ld a,$3A       ; LD A,(cell)
  call EMIT
  dec de         ; original length cell
  call WORDOUT
  ld a,$47       ; LD B,A
  call EMIT
  ld a,$CD       ; CALL counted console
  call EMIT

; counted console helper

  ld de,RT_PRINT
  call RTWORD
  jp PRINTEND

; Copy SRCCELL descriptor to TARGCELL.
; Twelve bytes, no allocating helper.
; Preserve source HL; main AF/DE change.
; Shared immutable literal bytes remain
; valid through both descriptor aliases.

GENCOPY:
  ld a,$3A       ; LD A,(source len)
  call EMIT

; source descriptor

  ld de,(SRCCELL)
  call WORDOUT
  ld a,$32       ; LD (target len),A
  call EMIT

; target descriptor

  ld de,(TARGCELL)
  call WORDOUT
  ld a,$2A       ; LD HL,(source ptr)
  call EMIT

; source descriptor

  ld de,(SRCCELL)
  inc de         ; pointer after length
  call WORDOUT
  ld a,$22       ; LD (target ptr),HL
  call EMIT

; target descriptor

  ld de,(TARGCELL)
  inc de         ; pointer after length
  call WORDOUT
  ret

; Emit fourteen bytes plus literal data.
; Store len/pointer then skip bytes.
; TARGCELL is fixed after pass2 binding;
; LITPTR/LITLEN remain compiler-owned.
; Main registers change. No runtime heap
; allocation; no compiler ptr emitted.

GENSTORE:
  ld hl,(POS)    ; native prefix start
  ld de,14       ; descriptor store+skip
  add hl,de
  jp c,CAPACITY
  ld (STRADDR),hl
  ld a,$3E       ; LD A,literal length
  call EMIT
  ld a,(LITLEN)  ; literal byte count
  call EMIT
  ld a,$32       ; LD (target len),A
  call EMIT

; target descriptor

  ld de,(TARGCELL)
  call WORDOUT
  ld a,$21       ; LD HL,literal address
  call EMIT

; native literal pointer

  ld de,(STRADDR)
  ld a,(LITLEN)  ; empty pointer check
  or a           ; kind/status boundary
  jr nz,VSTRPTR
  ld de,0        ; empty value uses ptr0

VSTRPTR:
  call WORDOUT
  ld a,$22       ; LD (target ptr),HL
  call EMIT

; target descriptor

  ld de,(TARGCELL)
  inc de         ; pointer after length
  call WORDOUT
  ld a,$C3       ; JP after literal
  call EMIT

; native literal address

  ld hl,(STRADDR)
  ld a,(LITLEN)  ; literal byte count
  ld e,a         ; unsigned byte length
  ld d,0         ; zero high length
  add hl,de
  jp c,CAPACITY
  ex de,hl
  call WORDOUT
  ld a,(LITLEN)  ; literal byte count
  or a           ; kind/status boundary
  ret z
  ld b,a

; compiler source bytes

  ld hl,(LITPTR)

VSTRBYTE:
  ld a,(hl)      ; next source byte
  call EMIT
  inc hl         ; next source byte
  djnz VSTRBYTE
  ret
