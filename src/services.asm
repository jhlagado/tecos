; Numbered services: CALL TEC_SVC with
; C=number and B/DE/HL=arguments. See
; docs/rom-services.md and abi.inc.
; Hardware 0-8, hook 12 and glyphs 17
; are here. Volume and registry calls
; have their own results and effects.
; Hardware/font/hook use resident state
; and caller stack in the classic bank.
; No BDOS call. IX/IY, alternates and
; caller maskable-interrupt state stay.
; No console interrupt re-entry.
; Success: A=0, Z, NC. Failure: nonzero
; status, carry.
; No NMI exclusion.

; Dispatch C through SVTAB, preserving
; B/C/DE/HL. C>=TN_COUNT returns
; TN_EBAD with those registers unchanged.
; An outer call replaces its return word with HKAPIRET; nested calls
; inherit that context. Dispatch still uses four temporary caller bytes.
; Changes AF and service-defined regs.
; TN_GLYPH goes straight to FNTGLY, never
; a housekeeping point: it touches no
; disk or cache, and a driver drawing
; at depth 0 must not have the worker
; print through it mid-draw.

SVCDSP:
  ld a,c
  cp TN_GLYPH
  jp z,FNTGLY    ; no maintenance here
  cp TN_PARSE
  jp z,PARSEFCB  ; nor here: no I/O
  cp TN_ASCII
  jr z,keyAscii  ; no console or disk
  ld a,(HKDEP)
  or a
  jr nz,SVGO
  ld a,(HKBUSY)
  or a
  jr nz,SVGO
  call HKENTER
  ex (sp),hl
  ld (APIRTPC),hl
  ld hl,HKAPIRET
  ex (sp),hl
SVGO:
  ld a,c
  cp TN_COUNT
  jr nc,HWBAD
  push hl
  push de
  ld a,c
  add a,a
  ld e,a
  ld d,0
  ld hl,SVTAB
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  pop de

; Put the target on the stack and
; restore the caller's HL before RET.

  ex (sp),hl
  ret

; Translate a printable key using the
; console's mapping and Caps Lock.

keyAscii:
  ld a,e
  cp $0D        ; space is first
  jr c,HWBAD
  cp $21        ; through equals
  jr c,.shift
  cp $24        ; before A: gaps
  jr c,HWBAD
  cp $3E        ; through Z
  jr c,.shift
  cp $3F        ; backslash
  jr nz,HWBAD
.shift:
  ld a,d
  cp 2
  jr nc,HWBAD
  dec d         ; FFh plain, 0 Shift
  call KBASCII
  or a          ; all accepted keys are printable
  ret

; FRESH: the next STARTED prints no
; new row. Sets STPOS bit 4, which
; STARTED clears. Changes AF only.

svFresh:
  push hl
  ld hl,STPOS
  set 4,(hl)     ; one prompt only
  pop hl
  xor a
  ret

; A bad argument, a bad service number
; or a retired service, TN_FONT (15)
; among them: TN_EBAD through the failure
; exit.

HWSNO:
HWBAD:
  ld a,TN_EBAD

; Failure exit: A must be nonzero.
; Returns the same A, NZ and carry set.
; Other registers stay. No rollback.

HWERR:
  or a
  scf
  ret

; INFO: B=CONDEV OR VCLAIM, DE=ROMVER,
; L=columns, H=rows. Reads resident
; state.
; No device I/O.
; Changes AF. Other registers stay.

HWSINFO:
  ld a,(CONDEV)
  ld hl,VCLAIM
  or (hl)
  ld b,a
  ld de,ROMVER
  ld hl,(VWID)
  xor a
  ret

; DIGIT: HL -> six segment bytes,
; leftmost first. First latch assumes
; digits off.
; One scan, about 0.8 ms per digit at
; 4 MHz, then digits and speaker off.
; LCD: B=row 0-3, HL -> 20 raw bytes.
; B>=4 returns TN_EBAD before effects.
; All 20 bytes, including zero, are sent
; after bounded busy polling, including
; a timeout. No device acknowledgement.
; Returns HL past 20. Changes AF/B/DE.
; C stays.

HWSLCD:
  ld a,b
  cp 4
  jr nc,HWBAD
  push hl
  ld hl,LCDROWS
  ld e,b
  ld d,0
  add hl,de
  ld a,(hl)
  call LCDC
  pop hl
  ld b,20

HWSLC:
  call LCDWAIT
  ld a,(hl)
  out (LCDDAT),a
  inc hl
  djnz HWSLC
  xor a
  ret

; VIDEO: B=1 claims VDP, B=0 releases.
; Other B: TN_EBAD before effects.
; No detected VDP: TN_ENODV. Claim hides
; the cursor only when CRT is current
; then sets VCLAIM. Output, cursor and
; page flips stop on that current VDP.
; UC1 remains usable. No owner identity.
; Release behaviour is HWVREL's below.
; Changes AF/DE/HL and callee registers,
; including BC during restoration.

HWSVID:
  ld a,b
  cp 2
  jr nc,HWBAD
  ld a,(CONDEV)
  and CDTMS
  ld a,TN_ENODV
  jr z,HWERR
  ld a,b
  or a
  jr z,HWVREL
  ld a,(CONMOD)
  cp CMCRT
  call z,CURHIDE
  ld a,CDCLM
  ld (VCLAIM),a
  xor a
  ret

; Release VDP. Real warm boot calls
; VIDICLR before reaching this entry.
; No claim: no display action. Otherwise
; clear VCLAIM first. No VDVEC: no VDP
; restore. Else VREST restores mode/font
; and latest drawn page, even under UC1.
; Only current CRT is cleared and
; cursor homed. Supported v4 restore
; preserves tracked IE; ordinary release
; does not end the interrupt session.
; Returns A=0, Z, NC. Changes AF/DE/HL
; and restore/clear clobbers, including
; BC. Uses the caller stack.

HWVREL:
  ld a,(VCLAIM)
  or a
  ret z          ; A=0, no carry
  xor a
  ld (VCLAIM),a
  ld hl,(VDVEC)
  ld a,h
  or l
  ret z
  ld de,6        ; VREST table offset
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  call VHLJP
  ld a,(CONMOD)
  cp CMCRT
  jr nz,HWVRX
  call VTCLS
  call VTHOME    ; cursor home

HWVRX:
  xor a
  ret

; KEYS: HL -> eight output bytes.
; Sample FEFEh then rotate the low row
; select bit through all eight rows.
; Set result bits mean keys down.
; Returns HL past eight. Changes AF/BC.

HWSKEYS:
  ld bc,$FEFE

HWSKL:
  in a,(c)
  cpl
  ld (hl),a
  inc hl
  rlc b
  jr c,HWSKL
  xor a
  ret

; TN_GLYPH (17): glyph B's eight rows at
; HL, top first, HL advanced eight. Bit
; 7 of B complements them; low bits
; below 20h give a space. FONT holds two
; rows a byte, the upper in the high
; nibble. FONTW lists the glyphs with a
; fifth column, then the rows that have
; it, bit 0 the bottom. The VDP's
; pattern load uses it too. Returns A=0,
; Z, NC. Keeps DE. Changes BC. Pushes 4
; bytes; reached from TEC_SVC with no
; dispatch bytes of its own.

FNTGLY:
  push de
  ex de,hl       ; DE: the destination
  ld a,b
  rla            ; bit 7 into carry
  sbc a,a        ; FFh complements
  ld c,a
  ld a,b
  and $7F
  push af        ; the code, for FONTW
  sub $20
  jr nc,FNTG1    ; 20h..7Fh
  xor a          ; controls: a space

FNTG1:
  ld l,a
  ld h,0
  add hl,hl
  add hl,hl      ; four bytes a glyph
  ld a,l
  add a,LOW(FONT)
  ld l,a
  ld a,h
  adc a,HIGH(FONT)
  ld h,a         ; HL at its bytes
  ld b,4         ; two rows a byte

FNTG2:
  ld a,(hl)
  and $F0        ; the upper row
  xor c
  ld (de),a
  inc de
  ld a,(hl)
  add a,a
  add a,a
  add a,a
  add a,a        ; the lower row
  xor c
  ld (de),a
  inc de
  inc hl
  djnz FNTG2
  pop af
  ld hl,FONTW
  ld bc,4        ; four wide glyphs
  cpir
  jr nz,FNTG5    ; not one of them
  inc hl
  inc hl
  inc hl         ; to its rows
  ld c,(hl)
  ld h,d
  ld l,e         ; past the rows
  ld b,8

FNTG3:
  dec hl         ; up from the bottom
  srl c          ; this row's fifth?
  jr nc,FNTG4
  ld a,(hl)
  xor 8          ; the fifth column
  ld (hl),a

FNTG4:
  djnz FNTG3

FNTG5:
  ex de,hl       ; HL past the rows
  pop de
  xor a
  ret

; TN_DRVR: B=1 (CRT) or 3 (UC1), HL=
; eight-word table or 0 to drop. Other
; B: TN_EBAD. UC1 with no table is the
; ROM's LCD. Drop bypasses startup
; rejection. Startup + nonzero HL while
; another display's table is the
; console and CON: asks for that one,
; not B: TN_ENODV before the hook
; (KE-200), saving service stack room,
; so the first display line keeps the
; console. Otherwise VIDHOOK requires a
; matrix and an empty slot, else
; TN_EBAD. Accepted: HL=LINEBUF.
; Table/code stay live until removal.
; Drop may defer console reselection.
; AF/DE may change, also HL on drop.

SVDRV:
  ld a,b
  or 2
  cp CMUC1
  jp nz,HWBAD    ; any B but CRT, UC1
  ld a,h
  or l
  jr z,SVDRV2
  ld a,(STFLAG)  ; FFh in a startup
  or a           ; line
  jr z,SVDRV2
  ld a,(CONDEV)
  and CDGLC+CDVDC
  jr z,SVDRV2    ; the LCD or serial
  ld a,(IOBYTE)  ; the CON: field
  and 3
  cp b
  ld a,TN_ENODV
  scf
  ret nz         ; another's: pass

SVDRV2:
  ld a,b
  call VIDHOOK
  ld a,TN_EBAD
  ret c
  xor a
  ret

; TN_ROW: B cells from HL to row D from
; column E, as they are: no controls, no
; wrap, cut at the right edge, bit 7 a
; reversed cell. The cursor goes after
; the last cell, hidden until the next
; key wait. Serial or a claimed VDP:
; TN_ENODV. Off the screen: TN_EBAD.
; B=0 writes nothing and puts the
; cursor at D,E. Changes AF/BC/DE/HL
; and driver registers.

SVROW:
  ld a,(CONMOD)
  rra            ; odd modes: a display
  jr nc,SVROWN
  call VTOWN     ; a program's VDP?
  jr nz,SVROWN
  ld a,(VHGT)
  dec a
  cp d
  jp c,HWBAD     ; past the last row
  ld a,(VWID)
  sub e          ; cells to the edge
  jp z,HWBAD
  jp c,HWBAD
  cp b
  jr nc,SVROW1
  ld b,a         ; cut at the edge

SVROW1:
  push hl        ; the text
  push de        ; row, column
  push bc        ; count
  call CURHIDE
  pop bc
  pop de
  ld a,e
  add a,b
  ld h,a         ; column after the run
  ld l,d
  ld (VROW),hl   ; the cursor there
  pop hl
  ld a,b
  or a
  ret z          ; B=0: A=0, NC
  push hl
  push de
  push bc
  ld b,d
  call VRDROW    ; the row to LINEBUF
  pop bc
  pop de
  ld a,e
  call LBADR     ; HL=LINEBUF+E
  ex de,hl       ; DE: the cells, H=row
  ld a,h
  pop hl         ; HL: the text
  ld c,b
  ld b,0
  ldir
  ld b,a         ; the row
  call VWRROW    ; LINEBUF to the row
  xor a
  ret

SVROWN:
  ld a,TN_ENODV
  jp HWERR

; Character LCD commands and streams use the bounded busy check.
HWSLCM:
  ld a,b
  or a
  jr z,HWSLCE
  and $E0
  cp $20        ; Do not change the bus width and function mode.
  jr z,HWSLCE
  call LCDWAIT
  jr c,HWSLCE
  ld a,b
  out (LCDCMD),a
  call LCDREC
  xor a
  ret
HWSLWT:
  call LCDWAIT
  jr c,HWSLCE
  xor a
  ret
HWSLCH:
  call LCDWAIT
  jr c,HWSLCE
  ld a,b
  out (LCDDAT),a
  xor a
  ret
HWSLST:
  ld a,(hl)
  or a
  ret z
  call LCDWAIT
  jr c,HWSLCE
  ld a,(hl)
  out (LCDDAT),a
  inc hl
  jr HWSLST
HWSLCE:
  xor a
  inc a          ; TN_EBAD, NZ.
  scf
  ret

; LCD state for a debugger, HL at 81
; bytes. B=0 saves the four rows and the
; address, then leaves the panel with
; incrementing writes, the display on,
; the cursor off and no shift, sent
; directly so LCDEN, LCDCT and LCDSH
; keep the program's modes. B=1 writes
; the rows back, then those modes, the
; shift and the address. Waits are
; bounded, as LCDC's are. HL ends past
; the 81 bytes. With the LCD the
; console, B=0 also lends the panel:
; console output changes only LCTEXT
; until B=1, which sets the panel up as
; VREST does and writes the rows from
; LCTEXT in place of the saved ones and
; modes.

HWSLSV:
  ld a,b
  cp 2
  jp nc,HWBAD
  push de
  ld c,b         ; C: 1 restoring
  call LCDWAIT
  in a,(LCDCMD)  ; the address
  push af
  dec c          ; Z: restoring
  jr z,.give
  call LCDMINE
  jr nz,.lend    ; not the console
  inc a
  ld (LCLENT),a  ; lent

.lend:
  ld a,6
  call LCDC      ; incrementing,
  ld a,$0C
  call LCDC      ; display on,
  ld a,2
  call LCDC      ; unshifted (home)
  jr .rows

.give:
  ld a,(LCLENT)
  or a
  jr z,.rows     ; a program's rows
  pop af         ; its address unused
  push hl
  call LCRST     ; the console's text
  pop hl
  ld de,80
  add hl,de      ; past the rows
  jr .end

.rows:
  ld de,LCDROWS
  ld a,4

.row:
  push af        ; rows left
  ld a,(de)
  call LCDC
  inc de
  ld b,20

.byte:
  call LCDWAIT
  bit 0,c
  jr z,.out
  in a,(LCDDAT)
  ld (hl),a
  jr .next

.out:
  ld a,(hl)
  out (LCDDAT),a

.next:
  inc hl
  djnz .byte
  pop af
  dec a
  jr nz,.row

.addr:
  pop af         ; the address
  bit 0,c
  jr z,.back
  and $7F
  ld (hl),a      ; saved
  jr .end

.back:
  ld a,(LCDEN)
  call LCDC
  ld a,(LCDCT)
  call LCDC
  ld a,(LCDSH)
  or a
  jr z,.at
  ld b,a

.shift:
  ld a,$1C       ; right, once each
  call LCDC
  djnz .shift

.at:
  ld a,(hl)      ; the saved address
  or $80
  call LCDC

.end:
  inc hl
  pop de
  xor a
  ret
