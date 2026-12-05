; VDP.SVC: the VDP's console, record
; version 4. 80 x 24 and 40 x 24 use
; 6-pixel cells. Graphics I is 32 x 24
; in 8-pixel cells. CON VDP selects the
; width. INIT needs a VDP that answered
; the ROM's cold probe and the matrix
; keyboard, and installs CRT's table at
; 40 columns. A startup line passes
; over it quietly while the GLCD is the
; console. Removal gives the console to
; the GLCD where there is one. ABI state
; offsets retain the v3 layout. Calls
; use the caller stack and classic bank
; mapping; the image, LINEBUF and the
; return stack must be mapped.
; Removable format-4 header, no deps.
; Writer fills REMOVE, size, relocation
; and INIT. Extra RAM is zero. Declared
; stack use: BDOS 2, BIOS 0, CCP 6.

%INCLUDE "../src/abi.inc"

IOBYTE EQU $0003
CMCRT EQU 1      ; IOBYTE CON: CRT
CMUC1 EQU 3      ; and UC1

  ORG $0100

HDR: DB 'D',SVCFMT,0,1
  DW 0,0,0,0
  DB 2,0,6
  DW 0
  DB "VDP     "

; CRT's table in PICO.SVC's version 3
; order: seven terminal words,
; columns/rows, four graphics words,
; VDPWID and the 13-byte record, then
; VDTIE at 39 and the page state.
; Offsets: width 14, VDPWID 24, record
; 26, version 36, drawn 41, shown 42.

VDDEFLT EQU 40   ; INIT's width

VDBLK: DW TMSPUT,TMSGET,TMSCLR,TMSSET,TMSRDR,TMSWRR,TMSFN
VDWID: DB VDDEFLT,24 ; Columns, rows.

; VDPREG, VDPFIL

  DW GFXREG,GFXFIL

; VDPWR, VDPRD

  DW GFXWR,GFXRD
  DW TMSWID      ; VDPWID
VDREC: DW 0      ; Record link = 0.
  DB "VDP     ",VDPVER
  DW VDBLK       ; Record table.
VDTIE: DB 0      ; tracked supported IE
  DB 0           ; pad: keeps shown at 42
VDTPD: DB 0      ; drawn: 0 or VDTPG
VDTPS: DB 0      ; shown: 0 or VDTPG
VDMV: DB 0       ; 1 builds hidden page
VDTPG: DB 0      ; page offset high byte
VDREGP: DW 0     ; width's ROM registers
LBUF: DW 0       ; the ROM's LINEBUF

; INIT: ABI 6, a VDP from the cold probe
; and the width, then CRT's hook through
; TN_DRVR, which wants the matrix and an
; empty slot and refuses in a startup
; line while the GLCD is the console.
; Success: A=0, NC, HL=VDREC, the one
; record; LBUF=LINEBUF. Selection is
; via SVCGO. Failure: carry, A=status.
; Changes AF/BC/DE/HL.

INIT:
  ld a,(ABIMAJ)
  cp 6
  ld a,TN_EBAD
  scf
  ret nz         ; no ABI 6 service jump
  ld c,TN_INFO
  call TEC_SVC   ; B: devices
  ld a,b
  and HWBVDP
  ld a,TN_ENODV
  scf
  ret z          ; no VDP answered
  ld a,VDDEFLT
  call TMSW
  ld b,CMCRT
  ld hl,VDBLK
  ld c,TN_DRVR
  call TEC_SVC
  ret c
  ld (LBUF),hl
  ld hl,VDREC
  xor a
  ret

; REMOVE: with the GLCD the console
; device and CRT requested, change only
; IOBYTE's CON field to UC1. Drop CRT's
; hook; the ROM reselects at the next
; console call, and CRT with no table
; falls back to TTY. No graphics reset.
; Returns A=0, Z, NC. Changes
; AF/BC/DE/HL.

REMOVE:
  ld c,TN_INFO
  call TEC_SVC   ; B: devices
  ld a,b
  and HWBGLCD
  jr z,REMOV1    ; no GLCD console
  ld hl,IOBYTE
  ld a,(hl)
  and 3
  cp CMCRT
  jr nz,REMOV1
  set 1,(hl)     ; CRT 1 -> UC1 3

REMOV1:
  ld b,CMCRT
  ld hl,0
  ld c,TN_DRVR
  jp TEC_SVC

; Graphics I's colour table in VRAM

COLOUR EQU $2000

; and its sprite attribute table

SPRITE EQU $1B00

; Set the VDP console width.
; VDPWID is the public table offset
; of TMSWID's address, at byte 24.
; A=80, 40 or 32. CF=1 for a
; claim or invalid width, with stored
; width/mode unchanged on normal return.
; CF=0 selects RAM geometry. Active CRT
; is reselected and cleared at the next
; console call. Other consoles stay
; selected. Changes AF, BC, DE and HL.

TMSWID:
  push af
  ld c,TN_INFO
  call TEC_SVC   ; B: devices and claim
  pop af
  bit 4,b        ; HWBCLM
  scf            ; CF=1 if claimed.
  ret nz
  call TMSW
  ret c
  ld a,(IOBYTE)
  and 3
  dec a          ; CRT: requested?
  ret nz
  ld b,CMCRT
  ld hl,0
  ld c,TN_DRVR
  call TEC_SVC   ; drop: CRT reselects
  ld b,CMCRT
  ld hl,VDBLK
  ld c,TN_DRVR
  jp TEC_SVC     ; and back

; Select RAM geometry for A=80, 40 or
; 32. CF=1 for invalid A before any
; store. Valid return: A=0, Z, CF=0.
; Build 24 row addresses at names + row
; * VDWID and reset drawn/shown pages
; and move state. TMSSET programs the
; VDP later. Changes AF, BC, DE and HL.

TMSW:
  ld hl,REGS80
  ld bc,$1010    ; Names/VDTPG high
                 ; bytes.
  cp 80
  jr z,TMSW1
  ld hl,REGS40
  ld bc,$0804    ; Names 0800h, page
                 ; 0400h.
  cp 40
  jr z,TMSW1
  ld hl,REGS32
  cp 32
  scf
  ret nz

TMSW1:
  ld (VDWID),a

  ld (VDREGP),hl
  ld e,a         ; width
  ld a,c
  ld (VDTPG),a
  ld c,e         ; C = width per row
  ld h,b         ; Row table base.
  ld l,0
  ld de,VDROWT
  ld b,24

TMSW2:
  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ex de,hl
  ld a,l
  add a,c
  ld l,a
  jr nc,TMSW3
  inc h

TMSW3:
  djnz TMSW2
  ld hl,VDTPD    ; VDTPD,VDTPS,VDMV
  xor a          ; Reset pages and move.
  ld (hl),a
  inc hl
  ld (hl),a
  inc hl
  ld (hl),a
  ret

; Page functions: A=0 shows the drawn
; page, 1 begins inclusive rows B..C, 2
; ends a move without flipping, 3 ends
; an IE session (VDICLR) at warm boot.
; Other values do nothing. Changes AF.
; Functions 0/1 inherit TMSFLIP/TMSMBEG
; clobbers.

TMSFN:
  or a
  jr z,TMSFLIP
  dec a
  jp z,TMSMBEG
  dec a
  jr z,TMSFN2
  dec a
  jp z,VDICLR
  ret

TMSFN2:
  ld (VDMV),a
  ret

; Show the drawn page if not already
; shown. Keeps BC/DE. Changes AF/HL.

TMSFLIP:
  ld a,(VDTPD)
  ld hl,VDTPS
  cp (hl)
  ret z
  ld (hl),a

; Select the shown name page in R2: this
; width's base plus VDTPS's offset.
; VDTPS holds high-byte offset 00h, 04h
; or 10h. Keeps BC/DE. Changes AF/HL.

TMSR2:
  ld a,(VDTPS)   ; VDTPS / 4: R2 units.
  rrca
  rrca

  ld hl,(VDREGP)
  inc hl
  inc hl
  add a,(hl)     ; Add selected R2 base.
  ld l,a
  ld h,$82
  jp VPAIR

; Restore mode, font and latest drawn
; page after a program. End any row
; move. Name bytes stay, but
; mode/font/page can change the picture.
; Write 256 eight-byte patterns at
; 0000h..07FFh. R1 combines mode bits
; with the supported IE shadow VDTIE.
; Raw R1 writes do not update VDTIE.
; Keeps E. Uses LINEBUF's first eight.
; Changes AF, BC, D and HL. Maskable
; interrupts are excluded only within
; each control pair.

TMSSET:

  ld hl,(VDREGP)
  ld b,8
  ld c,$80       ; R0, write flag.

TMSR:
  ld a,c         ; only R1 carries the
  cp $81         ; tracked IE bit
  ld a,(hl)
  jr nz,TMSRI
  ld a,(VDTIE)   ; keep this session's
  or (hl)        ; supported IE setting

TMSRI:
  push hl
  ld l,a
  ld h,c
  call VPAIR
  pop hl
  inc hl
  inc c
  djnz TMSR
  xor a          ; End move, show VDTPD.
  ld (VDMV),a
  ld a,(VDTPD)
  ld (VDTPS),a
  call TMSR2
  ld hl,0        ; Pattern base 0000h.
  call TMSWA
  ld d,0         ; Character code.

; Each code's glyph goes through
; LINEBUF: TN_GLYPH maps controls to a
; space and complements 80h..FFh.

TMSPAT:
  ld b,d         ; Character code.
  ld hl,(LBUF)
  push hl
  ld c,TN_GLYPH
  call TEC_SVC   ; Keeps D.
  pop hl
  ld bc,8*256+VDPDAT
  otir           ; Its eight rows.
  inc d
  jr nz,TMSPAT
  ld a,(VDWID)
  cp 32
  ret nz         ; 32 only below.
  ld hl,COLOUR
  call TMSWA
  ld b,32        ; 32 groups of 8 codes.

TMSCOL:
  ld a,$31       ; Light green on black.
  out (VDPDAT),a
  djnz TMSCOL
  ld hl,SPRITE
  call TMSWA
  ld a,$D0       ; D0h terminator only.
  out (VDPDAT),a
  ret

; Graphics entries require the caller's
; VDP claim and valid
; register/address/buffer ranges and
; visibility. No local checks. Each may
; change AF, BC, DE and HL. With zero
; count, fill/copy entries program the
; VRAM address but transfer no payload.

; Write A to VDP register B. For B=1,
; save A bit 5 in VDTIE before writing
; the original value. Other registers
; leave VDTIE alone; raw port writes
; never update it. Claim and register
; range are the caller's responsibility.
; Changes AF/BC/DE/HL. No flag result.

GFXREG:
  ld l,a
  ld a,b
  dec a          ; R1?
  jr nz,GFXRG1   ; non-R1: no tracking
  ld a,l
  and $20
  ld (VDTIE),a

GFXRG1:
  ld a,b
  or $80         ; register-write pair
  ld h,a
  jr VPAIR

; End the transient's supported VDP
; interrupt-enable session before real
; boot removes its handler: page
; function 3, from the ROM's VIDICLR.
; Clear VDTIE and write IE-off R1 from
; the current mode. No ownership change
; or restoration of arbitrary transient
; mode bits. Keep BC/DE; change AF/HL,
; no flags result.

VDICLR:
  xor a
  ld (VDTIE),a
  ld hl,(VDREGP)
  inc hl
  ld l,(hl)      ; mode table's R1
  ld h,$81       ; R1 write selector
  jr VPAIR

; Fill DE bytes at VRAM HL with A. No
; software wrap/range guard.

GFXFIL:
  ld c,a         ; Fill byte, past
                 ; TMSWA.
  call TMSWA

GFXFL:
  ld a,d
  or e
  ret z
  ld a,c
  out (VDPDAT),a
  dec de
  jr GFXFL

; Copy BC bytes from CPU source DE to
; VRAM destination HL. Keep source RAM
; visible and readable throughout.

GFXWR:
  call TMSWA
  ex de,hl

GFXWL:
  ld a,b
  or c
  ret z
  ld a,(hl)
  out (VDPDAT),a
  inc hl
  dec bc
  jr GFXWL

; Copy BC bytes from VRAM source HL to
; CPU destination DE, writable
; throughout. No explicit dummy read.

GFXRD:
  call TMSRA
  ex de,hl

GFXRL:
  ld a,b
  or c
  ret z
  in a,(VDPDAT)
  ld (hl),a
  inc hl
  dec bc
  jr GFXRL

; Set VRAM write address HL,
; 0000h..3FFFh. Higher bits are masked.
; Keeps BC/DE/L. Changes AF/H.

TMSWA:
  set 6,h        ; write flag
  jr TMSA7

; Set VRAM read address HL,
; 0000h..3FFFh, with the write flag
; clear. Higher bits are masked. Keeps
; BC/DE/L. Changes AF/H.

TMSRA:
  res 6,h        ; read: flag clear

TMSA7:
  res 7,h        ; 14-bit address

; Write L then H to VDPCTL without a
; maskable handler splitting the pair.
; IFFGET samples IFF2 with its NMOS
; workaround. Restore that sampled
; state. No NMI exclusion or
; payload-wide mask. Keeps BC/DE/HL and
; I. Changes AF.

VPAIR:
  call IFFGET
  push af
  di
  ld a,l
  out (VDPCTL),a
  ld a,h
  out (VDPCTL),a
  pop af
  ret po
  ei
  ret

; HL = drawn-page cell at valid row B
; (0..23), column C. Requires the
; width's VDROWT and page state. No
; bounds check. Keeps BC. Changes AF/DE.

TMSCELL:
  ld a,b
  add a,a
  ld e,a
  ld d,0
  ld hl,VDROWT
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld a,(VDTPD)
  add a,h
  ld h,a
  ld e,c
  add hl,de
  ret

; Read valid row B into LINEBUF: VDWID
; bytes at width 32, 40 or 80. During a
; move, read the shown page through
; temporary VDTPD substitution, restored
; on normal return. Otherwise read the
; drawn page. Shared state/buffer.
; Changes AF, BC, DE and HL. No
; whole-row mask.

TMSRDR:
  ld a,(VDMV)
  or a
  jr z,TMSRD1
  ld a,(VDTPD)   ; Save drawn page.
  push af
  ld a,(VDTPS)
  ld (VDTPD),a
  call TMSRD1
  pop af         ; Restore drawn page.
  ld (VDTPD),a
  ret

TMSRD1:
  ld c,0
  call TMSCELL
  call TMSRA
  ld a,(VDWID)
  ld b,a
  ld c,VDPDAT
  ld hl,(LBUF)
  inir
  ret

; Write LINEBUF to valid row B of the
; drawn page: VDWID bytes at width 32,
; 40 or 80. Keep the buffer visible.
; Changes AF, BC, DE and HL. No
; whole-row mask.

TMSWRR:
  ld c,0
  call TMSCELL
  call TMSWA
  ld a,(VDWID)
  ld b,a
  ld c,VDPDAT
  ld hl,(LBUF)
  otir
  ret

; Put character A at valid row B, column
; C of the drawn page. Keeps BC. Changes
; AF, DE and HL.

TMSPUT:
  push af
  call TMSCELL
  call TMSWA
  pop af

  out (VDPDAT),a
  ret

; A = character at valid row B, column C
; of the drawn page, including during a
; move. Keeps BC. Changes F, DE and HL.

TMSGET:
  call TMSCELL
  call TMSRA
  in a,(VDPDAT)
  ret

; Clear valid row B of the drawn page
; from C to its edge. C at/past width
; returns before addressing or writing,
; including pending wrap. Keeps C.
; Changes AF, B, DE and HL.

TMSCLR:
  ld a,(VDWID)
  cp c
  ret c
  ret z
  call TMSCELL
  call TMSWA
  ld a,(VDWID)
  sub c
  ld b,a

TMSCLL:
  ld a,' '
  out (VDPDAT),a
  djnz TMSCLL
  ret

; Begin a move of valid inclusive rows
; B..C within 0..23. Show any pending
; page first, then draw the other page.
; Copy rows outside B..C from shown to
; hidden. The caller writes the
; interval, ends the move with TMSFN 2
; and polling later flips it. Keeps
; BC/E. Changes AF, D, HL and LINEBUF.

TMSMBEG:
  call TMSFLIP   ; Show pending page.
  ld hl,VDTPG
  ld a,(VDTPS)   ; Shown XOR VDTPG.
  xor (hl)
  ld (VDTPD),a
  ld a,1         ; Reads use shown page.
  ld (VDMV),a
  ld d,0

TMSMBL:
  ld a,d
  cp b
  jr c,TMSMBC    ; Outside: copy across.
  cp c
  jr c,TMSMBN    ; Inside: caller
                 ; writes.
  jr z,TMSMBN

TMSMBC:
  push bc
  push de
  ld b,d
  call TMSRDR
  pop de
  push de
  ld b,d
  call TMSWRR
  pop de
  pop bc

TMSMBN:
  inc d
  ld a,d
  cp 24
  jr nz,TMSMBL
  ret

; Registers 0-7.
; - 80 columns (VDP TEXT80, also
; the F18A T80 mode): R0 bit 2 with
; text mode, names at a 4 KiB boundary
; (R2 low bits set), patterns at
; 0000h, light green on black. No unlock
; is needed. R1 is D0h: bit 7, the
; TMS9918A's 4/16K bit, set for 16K
; VRAM, like the 40 and 32-column sets.
; - 40 columns: text mode, the same
; colours.
; - Graphics I: patterns 0000h, colours
; 2000h, sprites 1B00h/3800h.

REGS80: DB $04,VDR180,$1000/$400+3,$00,$00,$00,$00,$31
REGS40: DB $00,VDR140,$0800/$400,$00,$00,$00,$00,$31
REGS32: DB $00,VDR132,$0800/$400,COLOUR/$40,$00,SPRITE/$80,$07,$31

; Sample IFF2 into P/V: PE for enabled.
; The second LD A,I covers the NMOS Z80
; reading PO when an interrupt lands
; during the first. Changes AF.

IFFGET:
  ld a,i
  ret pe
  ld a,i
  ret

; 24 little-endian row addresses for the
; width, set by TMSW.

VDROWT: DS 48

IMGEND:
