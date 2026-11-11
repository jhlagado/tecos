; Layout and emission of the runtime
; that follows the numeric display
; group when a program computes: the
; DIVISION BY ZERO and OVERFLOW hooks,
; the modules MODTAB selects, the
; evaluation slots and the startup code
; that runs before the application.
; MLAYOUT places them and MPREF emits
; them, in the same order. A slot is
; five bytes, a tag and its payload.

; Lay out the arithmetic from HL: the
; two hooks when the binary core is
; selected, the MODTAB modules, then
; the slots, each address in its NOUT
; word. NOUTAPP gets the address after
; them, where MPREF's startup code
; goes. With no arithmetic only NOUTAPP
; is set. CAPACITY if they pass the top
; of memory. Main registers and IX
; change.

MLAYOUT:
  ld a,(MODMATH)
  or a           ; no arithmetic?
  jp z,MLDONE
  call MHOOKS    ; the two hooks?
  jr z,MLLOAD
  ld (NOUTDIV),hl
  ld de,11+NDIVLEN
  call MADD      ; DIVISION BY ZERO
  ld (NOUTOV),hl
  ld de,11+NOVLEN
  call MADD      ; OVERFLOW

MLLOAD:
  call MLRUN     ; the modules in order

MLSLOTS:
  ld (NOUTEVL),hl
  push hl        ; the slots' base
  call MSLOTLEN  ; BC = their bytes
  ld d,b
  ld e,c
  pop hl
  call MADD      ; past the slots

MLDONE:
  ld (NOUTAPP),hl
  ret

; Return NZ when the DIVISION BY ZERO
; and OVERFLOW hooks are wanted: with
; the binary core, bit 0 of MODMATH in
; A, or for an integer division. A and
; B change.

MHOOKS:
  and 1          ; the binary core?
  ld b,a
  ld a,(MODIDIV)
  or b           ; or an integer /
  ret

; HL = HL plus DE, an address in the
; program, or CAPACITY if it passes the
; top of memory. Only HL and the flags
; change.

MADD:
  add hl,de
  jp c,CAPACITY  ; past 64K
  ret

; BC = the slots' size: five bytes for
; each slot of the deepest expression
; and of every DEF body's region.
; CAPACITY past 255 slots. Main
; registers change.

MSLOTLEN:
  ld a,(XPMAXALL)
  ld hl,FNACC    ; and the DEF regions
  add a,(hl)
  jp c,CAPACITY
  ld l,a
  ld h,0         ; HL = the slots
  ld e,l
  ld d,h         ; times five
  add hl,hl
  add hl,hl
  add hl,de      ; five bytes each
  ld b,h
  ld c,l
  ret

; Emit what MLAYOUT placed: the hooks,
; which report the running line, the
; modules, the zeroed slots, then the
; startup code. It empties the slots,
; hands the string collector its roots
; and links the DATA blocks when those
; are used, then jumps on. Main
; registers, IX and IY change.

MPREF:
  ld a,(MODMATH)
  or a           ; no arithmetic?
  ret z
  call MHOOKS    ; the two hooks?
  jr z,MPLOAD
  ld hl,NDIVMSG
  ld b,NDIVLEN
  ld a,$2A       ; LD HL,(running line)
  ld de,RT_CTX   ; in the context
  call NGENHED
  ld hl,NOVMSG
  ld b,NOVLEN
  ld a,$2A       ; and for OVERFLOW
  ld de,RT_CTX
  call NGENHED

MPLOAD:
  call MPRUN     ; the modules in order

MPZERO:
  call MSLOTLEN
  call NMZERO    ; the slots, zeroed

; The startup code, at NOUTAPP.

  call XPEMPTY   ; no live slots
  ld a,(MODSTR)
  or a           ; strings used?
  jr z,MPJUMP

; Hand the collector its roots.

  ld de,(STRCELL0)
  rst $28        ; LD HL,string cells
  ld de,(STRCLEN)
  call LDDEW     ; LD DE,their bytes
  ld a,$01       ; LD BC,the slots
  ld de,(NOUTEVL)
  rst $30
  ld hl,(NOUTSTR)
  ld de,SR_INIT  ; its offset
  call CALLREL   ; relocated entry

MPJUMP:
  ld a,(MODDATA)
  or a           ; READ used?
  jr z,MPJMPAPP

; Link the DATA blocks.

  ld de,(LASTDT)
  rst $28        ; LD HL,last block
  ld hl,(NOUTDT)
  ld de,DT_INIT
  call CALLREL   ; relocated entry

MPJMPAPP:

; The entry runs this initialisation
; first, then control's boot if it is
; selected, then the application.

  ld a,$C3       ; JP next startup step
  rst $08
  ld a,(MODCTRL)
  or a
  ld de,$0103    ; application entry
  jp z,WORDOUT
  ld de,CT_BOOT  ; control boot
  jp CTWORD

; HL = HL less DE, as a class's delta.
; Only HL and the flags change.

MDIFF:
  or a           ; no borrow in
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
  ex de,hl
  ld (hl),e      ; gets its address
  inc hl
  ld (hl),d
  ex de,hl       ; HL = the address
  call MLEN      ; DE = its length
  call MADD

MLRSKIP:
  call MNEXT
  jr MLRLOOP

; Emit the selected modules of MODTAB in
; the same order: a module is copied
; from the library with its class
; deltas, a work area is zeroed. A
; module has at least one class. Main
; registers, IX and IY change.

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
  ld c,e         ; a work area's bytes
  call NMZERO
  jr MPRDONE

; Fill NDELTAS with the delta of each
; class the record lists, in order.

MPRMOD:
  ld l,(ix+5)
  ld h,(ix+6)    ; its library entry
  push hl
  ld b,(ix+7)    ; its classes
  ld de,NDELTAS

MPRCLS:
  push de        ; the next delta
  ld a,(ix+8)    ; the next class
  inc ix
  call MCLASS    ; HL = its delta
  pop de
  ex de,hl
  ld (hl),e      ; into NDELTAS
  inc hl
  ld (hl),d
  inc hl         ; the next delta
  ex de,hl       ; B is the count
  djnz MPRCLS
  pop hl         ; the library entry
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
  ld e,(ix+0)
  ld d,(ix+1)    ; its flag's address
  ld a,d
  or e           ; zero ends the table
  scf
  ret z
  ld a,(de)      ; the flag
  and (ix+2)     ; its mask
  ret            ; carry clear

; Move IX past the record: eight bytes
; and its class list. DE changes.

MNEXT:
  ld e,(ix+7)    ; its classes
  ld d,0
  add ix,de      ; one byte each
  ld de,8        ; the fixed part
  add ix,de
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
  ld de,4        ; the length alone
  add hl,de      ; is the third word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = its length
  pop hl
  or a           ; carry clear
  ret

; HL = the delta of class A: its word
; less its base, from MCLTAB. A, DE and
; HL change. BC survives.

MCLASS:
  add a,a
  add a,a        ; four bytes each
  ld e,a
  ld d,0
  ld hl,MCLTAB
  add hl,de      ; its entry
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = word address
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; HL = its base
  ex de,hl
  ld a,(hl)      ; the word's value
  inc hl
  ld h,(hl)
  ld l,a
  jp MDIFF       ; less the base
