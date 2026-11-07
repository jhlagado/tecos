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
  or a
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
; Only scalar strings and literal/name
; RHS are supported here. Other forms
; refuse the incomplete slice. Source
; context is already recorded. Resolve
; target first; preserve it across RHS.
; Main registers change, no allocation.

TRYLET:
  call NAMEKEY   ; canonical name/kind
  jp c,DEFSYNT
  push af        ; keep kind across =
  ld a,(hl)      ; next source byte
  cp $B2         ; tokenized equals
  jp nz,SLICE
  pop af
  call VCELL     ; resolve scalar cell

; target survives RHS

  ld (TARGCELL),de
  inc hl         ; past '=' token
  call SPACES    ; selected whitespace
  cp 34          ; literal RHS
  jr z,VASSLIT
  call NAMEKEY   ; canonical name/kind
  jp c,SLICE
  call VCELL     ; resolve scalar cell
  ld (SRCCELL),de
  call VBOUND    ; no pending expression
  call GENCOPY   ; copy descriptor only
  jp NEXTSTMT

VASSLIT:
  call QLIT      ; count quoted bytes
  call VBOUND    ; complete RHS boundary
  push hl        ; source boundary
  call GENSTORE  ; inline literal store
  pop hl
  jp NEXTSTMT

; Require current RHS ends at zero or
; colon after whitespace. Return source
; boundary HL. Other forms still await
; full expressions/deferred grammar.
; AF/HL change; no writes or effects.

VBOUND:
  call SPACES    ; selected whitespace
  or a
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
  call VCELL     ; resolve scalar cell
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
  call WORDOUT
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
  or a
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
  or a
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
