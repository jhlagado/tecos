; Optional arithmetic layout/emission.
; Modules are native source templates,
; bound through the checked byte writer.

; HL=end of optional display prefix.
; Bind selected math groups and 5D zero
; slots. Main regs/flags scratch. Calls
; never execute resident arithmetic.

MLAYOUT:

; selected math groups

  ld a,(MODMATH)
  or a           ; no expression prefix
  jp z,MLDONE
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
  call MLRUN     ; the modules in order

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
  add hl,de      ; its entry
  jp c,CAPACITY
  ret

; Return BC=5times frozen maximum value
; depth. Main registers/flags scratch.
; D derives from the counted parser,
; not an invented expression limit.

MSLOTLEN:

; frozen maximum depth

  ld a,(XPMAXALL)
  ld hl,FNACC    ; and DEF regions
  add a,(hl)
  jp c,CAPACITY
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
  or a           ; none selected?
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
  call MPRUN     ; the modules in order

MPZERO:
  call MSLOTLEN
  call NMZERO    ; owned tagged slots
  call XPEMPTY   ; empty root frontier
  ld a,(MODSTR)  ; selection flag
  or a           ; strings used?
  jr z,MPJUMP

; Hand the collector its roots.

  ld de,(STRCELL0)
  call LDHLW     ; LD HL,string cells
  ld de,(STRCLEN)
  call LDDEW     ; LD DE,their bytes
  ld a,$01       ; LD BC,arena
  ld de,(NOUTEVL)
  call EMITW
  ld hl,(NOUTSTR)
  ld de,SR_INIT  ; its offset
  call CALLREL   ; relocated entry

MPJUMP:
  ld a,(MODDATA)
  or a           ; READ used?
  jr z,MPJMPAPP

; Link the DATA blocks.

  ld de,(LASTDT)
  call LDHLW     ; LD HL,last block
  ld hl,(NOUTDT)
  ld de,DT_INIT
  call CALLREL   ; relocated entry

MPJMPAPP:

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

; HL = HL - DE: a class delta. Main
; registers but BC change.

MDIFF:
  or a           ; clear compare borrow
  sbc hl,de
  ret

; Lay out the selected modules of MODTAB
; in order from HL: each one's address
; goes in its NOUT word and HL moves
; past it. Main registers and IX
; change.

MLRUN:
  ld ix,MODTAB

MLRLOOP:
  call MSEL      ; selected?
  ret c          ; the table's end
  jr z,MLRSKIP
  ld e,(ix+3)
  ld d,(ix+4)    ; its NOUT word
  ex de,hl       ; swap
  ld (hl),e      ; its address
  inc hl         ; its high byte
  ld (hl),d
  ex de,hl       ; swap
  call MLEN      ; DE = its length
  call MADD      ; checked layout extent

MLRSKIP:
  call MNEXT
  jr MLRLOOP

; Emit the selected modules of MODTAB in
; the same order: a module is copied
; from the library with its class
; deltas, a work area is zeroed. Main
; registers and IX change.

MPRUN:
  ld ix,MODTAB

MPRLOOP:
  call MSEL      ; selected?
  ret c          ; the table's end
  jr z,MPRSKIP
  push ix        ; the record
  call MLEN      ; DE = its length
  jr nc,MPRMOD   ; a library module?
  ld b,d
  ld c,e         ; its bytes
  call NMZERO
  jr MPRDONE

MPRMOD:
  ld l,(ix+5)
  ld h,(ix+6)    ; its library entry
  push hl
  ld b,(ix+7)    ; its classes
  ld de,NDELTAS

MPRCLS:
  push bc        ; loop count
  push de        ; next delta
  ld a,(ix+8)    ; the next class
  inc ix
  call MCLASS    ; HL = its delta
  pop de         ; next delta
  ex de,hl       ; swap
  ld (hl),e      ; in NDELTAS
  inc hl         ; its high byte
  ld (hl),d
  inc hl         ; its high byte
  ex de,hl       ; swap
  pop bc         ; loop count
  djnz MPRCLS
  pop hl         ; library entry
  ld iy,NDELTAS  ; the class deltas
  call LIBCOPY

MPRDONE:
  pop ix         ; the record

MPRSKIP:
  call MNEXT
  jr MPRLOOP

; Test the MODTAB record at IX: carry at
; the table's end, else Z when its flag
; AND its mask is zero. A, DE change.

MSEL:
  ld e,(ix+0)    ; flag low
  ld d,(ix+1)    ; its flag
  ld a,d         ; flag high
  or e           ; the end?
  scf            ; the end
  ret z
  ld a,(de)      ; the flag
  and (ix+2)     ; its mask
  ret            ; carry clear

; Move IX past the record: eight bytes
; and its class list. DE changes.

MNEXT:
  ld e,(ix+7)    ; its classes
  ld d,0         ; high byte
  add ix,de      ; past it
  ld de,8        ; the fixed part
  add ix,de      ; past it
  ret

; DE = the length of the record at IX:
; a work area's with carry set, else a
; module's from its directory entry,
; with carry clear. HL survives.

MLEN:
  ld e,(ix+5)
  ld d,(ix+6)    ; entry or length
  bit 7,d        ; a work area?
  jr z,MLENLIB
  res 7,d        ; its length
  scf
  ret

MLENLIB:
  push hl
  ex de,hl
  ld de,4        ; the module's bytes
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)      ; its length
  pop hl
  or a           ; carry clear
  ret

; HL = the delta of class A: its word
; less its base, from MCLTAB. Main
; registers but BC change.

MCLASS:
  add a,a        ; doubled
  add a,a        ; four bytes each
  ld e,a         ; scaled
  ld d,0         ; high byte
  ld hl,MCLTAB
  add hl,de      ; its entry
  ld e,(hl)      ; low byte
  inc hl         ; its high byte
  ld d,(hl)      ; DE = its word
  inc hl         ; its high byte
  ld a,(hl)      ; a byte
  inc hl         ; its high byte
  ld h,(hl)
  ld l,a         ; HL = its base
  ex de,hl       ; swap
  ld a,(hl)      ; the word's value
  inc hl         ; its high byte
  ld h,(hl)
  ld l,a
  jp MDIFF       ; less the base

