; Optional arithmetic layout/emission.
; Modules are native source templates,
; bound through the checked byte writer.

; HL=end of optional display prefix.
; Bind selected math groups and5D zero
; slots. Main regs/flags scratch. Calls
; never execute resident arithmetic.

MLAYOUT:

; selected math groups

  ld a,(MODMATH)
  or a           ; no expression prefix
  jr z,MLDONE
  and 1          ; binary error hooks
  jr z,MLLOAD

; bind division hook

  ld (NOUTDIV),hl
  ld de,11+NDIVLEN
  call MADD      ; checked layout extent

; bind overflow hook

  ld (NOUTOV),hl
  ld de,11+NOVLEN
  call MADD      ; checked layout extent

MLLOAD:

; bind checked loader

  ld (NOUTLOAD),hl
  ld de,AL_LEN   ; common checked load
  call MADD      ; checked layout extent

; selected math groups

  ld a,(MODMATH)
  and 2          ; unary dependency
  jr z,MLCORE

; bind unary helper

  ld (NOUTUNA),hl
  ld de,AU_LEN
  call MADD      ; checked layout extent

MLCORE:

; selected math groups

  ld a,(MODMATH)
  and 1          ; binary dependency
  jr z,MLFLOOR

; bind arithmetic core

  ld (NOUTCORE),hl
  ld de,AC_LEN
  call MADD      ; checked layout extent

; bind binary adapter

  ld (NOUTBIN),hl
  ld de,AB_LEN
  call MADD      ; checked layout extent

; bind core scratch

  ld (NOUTMW),hl
  ld de,24       ; distinct core work
  call MADD      ; checked layout extent

MLFLOOR:
  ld a,(MODMATH)
  and 8          ; exact floor closure
  jr z,MLSLOTS
  ld (NOUTFLO),hl
  ld de,IF_LEN   ; no scratch needed
  call MADD      ; checked floor extent

MLSLOTS:

; bind tagged arena

  ld (NOUTEVL),hl
  push hl        ; retain slot base
  call MSLOTLEN  ; exact5D bytes in BC
  ld d,b
  ld e,c
  pop hl         ; restore source or
                 ; altHL
  call MADD      ; checked layout extent

MLDONE:

; bound application entry

  ld (NOUTAPP),hl
  ret

; Add admitted extent DE to HL. Reject
; wrap before using resulting addresses.
; Only HL/flags change; no IO.

MADD:
  add hl,de
  jp c,CAPACITY
  ret

; Return BC=5times frozen maximum value
; depth. Main registers/flags scratch.
; D derives from the counted parser,
; not an invented expression limit.

MSLOTLEN:

; frozen maximum depth

  ld a,(XPMAXALL)
  ld l,a
  ld h,0         ; unsigned depth
  ld e,l
  ld d,h
  add hl,hl
  add hl,hl
  add hl,de      ; five-byte tagged
                 ; slots
  ld b,h
  ld c,l
  ret

; Emit selected arithmetic/source-error
; hooks and canonical zero work/slots.
; NDELTAS is reused only after each
; stream returns. Main regs scratch;
; live binder registers use NM_BYTE.

MPREF:

; selected math groups

  ld a,(MODMATH)
  or a
  ret z
  and 1          ; binary fatal hooks
  jr z,MPLOAD
  ld hl,NDIVMSG
  ld b,NDIVLEN
  ld a,$2A       ; load current BASIC
                 ; line
  ld de,RT_CTX   ; source-context line
                 ; word
  call NGENHED
  ld hl,NOVMSG
  ld b,NOVLEN
  ld a,$2A
  ld de,RT_CTX   ; source-context line
                 ; word
  call NGENHED

MPLOAD:
  call MDQTY     ; loader class0 hook

; current class0 delta

  ld (NDELTAS),hl
  ld hl,NALBASE  ; immutable loader
                 ; bytes
  ld bc,AL_LEN   ; exact loader extent
  ld ix,AL_FIX   ; loader fixup cursor
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call NMSTREAM  ; bind only selected
                 ; bytes

; selected math groups

  ld a,(MODMATH)
  and 2          ; optional unary source
  jr z,MPCORE
  call MDLOAD    ; loader class delta

; current class0 delta

  ld (NDELTAS),hl
  call MDQTY     ; quantity class delta

; current class1 delta

  ld (NDELTAS+2),hl
  ld hl,NAUBASE  ; immutable unary bytes
  ld bc,AU_LEN   ; exact unary extent
  ld ix,AU_FIX   ; unary fixup cursor
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call NMSTREAM  ; bind only selected
                 ; bytes

MPCORE:

; selected math groups

  ld a,(MODMATH)
  and 1
  jp z,MPFLOOR
  call MDCORE    ; core self class delta

; current class0 delta

  ld (NDELTAS),hl

; actual core work

  ld hl,(NOUTMW)
  ld de,FP_VAR   ; source scratch alias
  call MDIFF     ; modular class delta

; current class1 delta

  ld (NDELTAS+2),hl

; actual division hook

  ld hl,(NOUTDIV)

; source division hook

  ld de,TRAP_DIV
  call MDIFF     ; modular class delta

; current class2 delta

  ld (NDELTAS+4),hl

; actual overflow hook

  ld hl,(NOUTOV)

; source overflow hook

  ld de,TRAP_FOV
  call MDIFF     ; modular class delta

; current class3 delta

  ld (NDELTAS+6),hl
  ld hl,NACBASE  ; immutable core bytes
  ld bc,AC_LEN   ; exact core extent
  ld ix,AC_FIX   ; core fixup cursor
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call NMSTREAM  ; bind only selected
                 ; bytes
  call MDLOAD    ; loader class delta

; current class0 delta

  ld (NDELTAS),hl
  call MDCORE    ; core self class delta

; current class1 delta

  ld (NDELTAS+2),hl
  call MDQTY     ; quantity class delta

; current class2 delta

  ld (NDELTAS+4),hl
  ld hl,NABBASE  ; immutable adapter
                 ; bytes
  ld bc,AB_LEN   ; exact adapter extent
  ld ix,AB_FIX   ; adapter fixup cursor
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call NMSTREAM  ; bind only selected
                 ; bytes
  ld bc,24       ; no resident scratch
  call NMZERO

MPFLOOR:
  ld a,(MODMATH)
  and 8          ; optional INT source
  jr z,MPZERO
  ld hl,(NOUTFLO)
  ld de,NAFBASE
  call MDIFF     ; floor self delta
  ld (NDELTAS),hl
  call MDQTY     ; quantity fatal hook
  ld (NDELTAS+2),hl
  ld hl,NAFBASE
  ld bc,IF_LEN   ; counted floor bytes
  ld ix,IF_FIX
  ld iy,NDELTAS
  call NMSTREAM  ; real checked writer

MPZERO:
  call MSLOTLEN
  call NMZERO    ; owned tagged slots
  call XPEMPTY   ; empty root frontier

; The entry runs this initialisation
; first, then control's boot if it is
; selected, then the application.

  ld a,$C3       ; JP next startup step
  call EMIT
  ld a,(MODCTRL)
  or a
  ld de,$0103    ; application entry
  jp z,WORDOUT
  ld de,CT_BOOT  ; control boot
  jp CTWORD

; Return loader binding delta in HL.
; Main DE/flags change; no allocation.

MDLOAD:

; actual loader base

  ld hl,(NOUTLOAD)
  ld de,NALBASE  ; source loader base
  jr MDIFF

; Return core binding delta in HL.
; Main DE/flags change; no allocation.

MDCORE:

; actual core base

  ld hl,(NOUTCORE)
  ld de,NACBASE  ; source core base
  jr MDIFF

; Return quantity-hook delta in HL.
; Main DE/flags change; no allocation.

MDQTY:

; actual quantity hook

  ld hl,(NOUTERR)
  ld de,TRAP_IQ  ; source quantity hook

; HL actual, DE source address. Return
; modular binding delta HL. AF scratch.

MDIFF:
  or a           ; clear compare borrow
  sbc hl,de
  ret
