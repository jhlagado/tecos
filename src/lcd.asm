; HD44780 20 x 4 LCD: the console with
; the matrix keyboard, unless a display
; service's is, and the status display
; otherwise. Cold boot uses row 0 for
; the banner and rows 1/2 for A: and B:
; labels when it is not the console.


; Attempt LCDSEQ's four commands:
; 8-bit, two-line, display on, cursor
; off, incrementing writes, clear.
; Changes AF, B, HL; returns B=0 for
; cold boot's row-zero write.

LCDINIT:
  ld hl,LCDSEQ
  ld b,4

LCDI:
  ld a,(hl)
  call LCDC
  call LCDREC
  inc hl
  djnz LCDI
  ret

; Return after ready or 256 polls.
; Carry is the last busy bit (bit 7).
; Changes AF; keeps BC, DE and HL.

LCDWAIT:
  push bc
  ld b,0

LCDW:
  in a,(LCDCMD)
  rlca
  jr nc,LCDWX
  djnz LCDW

LCDWX:
  pop bc
  ret

; Output command A after the bounded
; wait, even if still busy. Keeps AF,
; BC, DE and HL. The wait is LCDWAIT's,
; in line: a console row written from
; the housekeeping worker's stack goes
; no deeper.

LCDC:
  push af
  push bc
  ld b,0

.wait:
  in a,(LCDCMD)
  rlca
  jr nc,.go
  djnz .wait

.go:
  pop bc
  pop af
  out (LCDCMD),a
  ret

; Record command A's effect on the modes
; the panel cannot report: entry mode,
; display control and display shift, in
; LCDEN, LCDCT and LCDSH. Clear and home
; end a shift; cursor moves, the
; function set and addresses are read
; back or kept. Changes AF only.

LCDREC:
  cp 4
  jr c,LCDRH     ; 1 to 3: clear, home
  cp 8
  jr c,LCDRE     ; 4 to 7: entry mode
  cp $10
  jr c,LCDRC     ; 8 to 15: display
  cp $18
  ret c          ; a cursor move
  cp $20
  ret nc         ; function, addresses
  and 4          ; a display shift:
  ld a,(LCDSH)   ; one right, or 39
  jr nz,LCDRR    ; right for one left,
  add a,39       ; of the 40 places a
  db $FE         ; line holds (CP n
LCDRR:           ; skips the INC)
  inc a
  cp 40
  jr c,LCDRS
  sub 40
  jr LCDRS
LCDRH:
  xor a
LCDRS:
  ld (LCDSH),a
  ret
LCDRE:
  ld (LCDEN),a
  ret
LCDRC:
  ld (LCDCT),a
  ret

; Mark row 3 ROM-owned (CDWRD), then
; attempt HL's zero-terminated text.
; Returns B=3; otherwise as LCDROW. With
; the LCD the console, nothing: Z.

LCDWRD:
  call LCDMINE
  ret z          ; the console's rows
  push hl
  ld hl,CONDEV
  set 7,(hl)
  pop hl

; Attempt recovery text at HL on row 3.
; It must end in zero; ownership stays
; unchanged. B=3; otherwise as LCDROW.

LCD3:
  ld b,3

; Requires row B=0..3, a readable
; zero-terminated string at HL.
; Starts at column 0; no 20-column
; clipping. Empty text sets the address.
; HL stops on zero; A=0, carry set, NZ.
; Keeps BC/DE; changes AF/HL.
; Bytes are attempted even if busy.

LCDROW:
  call LCDMINE
  ret z          ; the console's rows
  ld a,b
  push hl
  ld hl,LCDROWS
  add a,l
  ld l,a
  jr nc,LCDR1
  inc h          ; table page carry

LCDR1:
  ld a,(hl)
  pop hl
  call LCDC

LCDS:
  ld a,(hl)
  cp 1           ; zero: carry, NZ
  ret c
  call LCDWAIT
  ld a,(hl)      ; LCDWAIT took A

; the display steps to the next column

  out (LCDDAT),a
  inc hl
  jr LCDS

; Show A:/B: labels on LCD rows 1/2.
; A missing volume or descriptor-read
; failure leaves that row unchanged.
; LINEBUF is scroll scratch: no console
; call while its label text is live.
; Changes AF, BC, DE, HL, IX. A physical
; descriptor fill can also change I;
; completed fills leave I=0, but reuse
; and early failure need not.

LCDVOLS:
  ld c,0

LCDV:
  push bc
  call DRVDESC   ; Z: IX=descriptor
  pop bc
  jr nz,LCDVN    ; absent/read error
  ld hl,LINEBUF
  call DRVLAB
  push bc
  ld a,c
  inc a
  ld b,a
  ld hl,LINEBUF
  call LCDROW
  pop bc

LCDVN:
  inc c
  ld a,c
  cp 2
  jr c,LCDV
  ret

; Format C's drive letter, ": ", the
; 11 raw label bytes at IX+DLABEL and
; a zero into 15 writable bytes at HL.
; C=0..3; buffer must allow the forward
; copy. Keeps BC/IX; changes AF/DE/HL.
; DE ends on zero; HL just past label.
; LCDVOLS uses LINEBUF; SHOWVOL uses
; CMDTXT because PUTS can scroll.

DRVLAB:
  ld a,c
  push bc
  add a,'A'
  ld (hl),a
  inc hl
  ld (hl),':'
  inc hl
  ld (hl),' '
  inc hl
  push ix
  pop de
  ex de,hl       ; DE=buffer+3, HL=IX
  ld bc,DLABEL
  add hl,bc
  ld bc,11
  ldir
  xor a
  ld (de),a
  pop bc
  ret

; ---- The LCD console

; UC1's display unless GLCD.SVC's table
; is installed and CON LCD has not
; chosen the LCD: the 20 x 4 LCD as
; text, kept in LCTEXT. A character
; written over the same one sends
; nothing; a clear sends every cell it
; clears, so it also takes off what a
; program wrote there. Bit 7 of a cell
; is the terminal's reverse image: the
; panel has none, so it puts the
; controller's underline cursor on that
; cell. While TN_LSAV lends the panel
; to a debugger, LCLENT is nonzero and
; output changes only the text.

LCTPL: DW LCPUT,LCGET,LCCLR,LCRST,LCRDR,LCWRR
  DW 0
  DB LCCOLS,LCROWS

; Cold CONINIT tail. With the matrix
; keyboard make UC1 the IOBYTE console.
; CONMOD stays CMTTY, so the first
; console call selects it and clears
; the LCD. Changes AF.

LCCINIT:
  ld a,(CONDEV)
  rrca           ; CDMTX
  ret nc
  ld a,CMUC1
  ld (IOBYTE),a
  ret

; Z: the LCD is the console in effect,
; so the ROM's status rows keep off it.
; Changes AF.

LCDMINE:
  ld a,(CONDEV)
  cpl
  and CDLCD
  ret

; Z: the cursor at column 0 of a blank
; row, so a prompt there needs no new
; line. Changes AF/BC/HL.

LCFRESH:
  ld bc,(VROW)   ; C=row, B=column
  ld a,b
  or a
  ret nz         ; off column 0
  ld b,c
  ld c,a
  call LCADR
  ld b,LCCOLS

.loop:
  ld a,(hl)
  cp ' '
  ret nz         ; a cell in use
  inc hl
  djnz .loop
  ret            ; Z: blank

; Console command A, or none while
; lent. Keeps AF/BC/DE/HL.

LCCMD:
  push af
  ld a,(LCLENT)
  or a
  jr nz,LCKEEP   ; the debugger's
  pop af
  jp LCDC

; Console data A after the bounded
; wait, or none while lent. Keeps
; AF/BC/DE/HL.

LCDD:
  push af
  ld a,(LCLENT)
  or a
  jr nz,LCKEEP   ; the debugger's
  call LCDWAIT
  pop af
  out (LCDDAT),a
  ret

LCKEEP:
  pop af
  ret

; HL=LCTEXT+20*B+C. Keeps BC/DE.
; Changes AF.

LCADR:
  ld a,b
  add a,a
  add a,a
  ld l,a
  add a,a
  add a,a
  add a,l        ; 20*B
  add a,c
  ld hl,LCTEXT
  add a,l
  ld l,a
  ret nc
  inc h          ; page carry
  ret

; A=the set-address command for row B,
; column C. Keeps BC/DE/HL.

LCDDA:
  push hl
  ld hl,LCDROWS
  ld a,b
  add a,l
  ld l,a
  jr nc,.at
  inc h          ; table page carry

.at:
  ld a,(hl)
  add a,c
  pop hl
  ret

; A into the cell at HL, row B, column
; C, unless it holds A already: the
; panel shows it. LCAT is the command
; for the panel's address, FFh unknown;
; a write that follows the last sends
; no address. Keeps BC/DE/HL. Changes
; AF.

LCSYNC:
  cp (hl)
  ret z
  ld (hl),a      ; read back to send
  call LCDDA
  push hl
  ld hl,LCAT
  cp (hl)
  ld (hl),a
  pop hl         ; flags kept
  call nz,LCCMD  ; set the address
  inc a          ; the next column's
  ld (LCAT),a
  ld a,(hl)
  and $7F
  jp LCDD

; VPUT: A at row B, column C. Bit 7 set
; puts the panel's cursor there; clear,
; it takes the cursor off if it was on.
; Keeps BC/DE. Changes AF/HL.

LCPUT:
  push af
  call LCADR
  ld a,$FF
  ld (LCAT),a
  pop af
  push af
  call LCSYNC
  pop af
  rla
  jr c,.on
  ld a,(LCDCT)
  and 2          ; the cursor shown?
  ret z
  ld a,$0C       ; display on, no cursor
  jr LCCTL

.on:
  call LCDDA
  call LCCMD     ; back to the cell
  ld a,$0E       ; underline cursor

LCCTL:
  ld l,a
  ld a,(LCLENT)
  or a
  ret nz         ; lent: modes kept
  ld a,l
  call LCDC
  jp LCDREC

; The pager's pause (ccpterm.asm). On
; serial DE's text: [more] or its
; erasure. On a screen, A: 0Dh while a
; page waits for its key, 0Ch after it.
; The LCD's console shows the panel's
; blinking block on the bottom-right
; cell, then no cursor; the VDP and the
; GLCD invert that cell and put it back.
; Neither hides text or takes a row.
; VCURV is set while it waits, so the
; wait draws no cursor of its own, and
; is clear again before any output.
; Changes AF, BC, DE and HL.

LCPAUS:
  ld c,a
  ld a,(VHGT)
  or a
  jp z,PUTSTR    ; serial: the text
  ld a,c
  and 1          ; 0Dh: the wait's
  ld (VCURV),a   ; cursor kept off
  call LCDMINE
  jr nz,.cell    ; the VDP or GLCD
  ld a,(LCDROWS+LCROWS-1)
  add a,LCCOLS-1 ; the bottom-right
  call LCCMD
  ld a,c         ; the display control
  jr LCCTL

.cell:
  ld hl,(VWID)   ; L=columns, H=rows
  dec l
  dec h
  ld b,h
  ld c,l         ; the bottom-right
  push bc
  call VGET
  pop bc
  xor $80        ; inverted, or back
  jp VPUT

; VGET: A=the cell at row B, column C.
; Keeps BC/DE. Changes F/HL.

LCGET:
  call LCADR
  ld a,(hl)
  ret

; VCLREOL: blank row B from column C,
; sending every cell. C>=20 changes
; nothing. Keeps B. Changes AF/C/HL.

LCCLR:
  ld a,c
  cp LCCOLS
  ret nc
  call LCDDA
  call LCCMD     ; to column C
  call LCADR
  ld a,' '

.loop:
  ld (hl),a
  call LCDD
  inc hl
  inc c
  ld a,c
  cp LCCOLS
  ld a,' '
  jr c,.loop
  ret

; VRDROW: row B's 20 cells to LINEBUF.
; Changes AF/BC/DE/HL.

LCRDR:
  ld c,0
  call LCADR
  ld de,LINEBUF
  ld bc,LCCOLS
  ldir
  ret

; VWRROW: 20 LINEBUF bytes to row B,
; sending only the changed cells. Keeps
; B. Changes AF/C/DE/HL.

LCWRR:
  ld c,0
  call LCADR
  ld de,LINEBUF
  ld a,$FF
  ld (LCAT),a

.loop:
  ld a,(de)
  call LCSYNC
  inc hl
  inc de
  inc c
  ld a,c
  cp LCCOLS
  jr c,.loop
  ret

; VREST: take the panel back from a
; debugger or a program, set it up
; again and write the four rows back
; from LCTEXT. Changes AF/BC/HL.

LCRST:
  xor a
  ld (LCLENT),a
  call LCDINIT

; The four rows from LCTEXT, each from
; its address, no cursor. Changes
; AF/BC/HL.

LCPAINT:
  ld b,0

.row:
  ld c,0
  call LCDDA
  call LCDC
  call LCADR

.col:
  ld a,(hl)
  and $7F
  call LCDD
  inc hl
  inc c
  ld a,c
  cp LCCOLS
  jr c,.col
  inc b
  ld a,b
  cp LCROWS
  jr c,.row
  ret
