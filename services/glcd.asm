; GLCD.SVC: the GLCD's console, record
; version 1. The ST7920's 128 x 64
; pixels as 21 x 8 cells, each 6 x 8.
; The text lives in GLTEXT, since the
; panel can't be read back; glyphs come
; from the ROM's TN_GLYPH. Drawing takes
; the panel to show GLTEXT: what is
; written over the same text draws
; nothing. INIT needs the matrix
; keyboard and the panel's busy flag
; clearing, and installs UC1's table
; through TN_DRVR, over the ROM's LCD.
; A startup line passes over it quietly
; while VDP.SVC's console is in effect.
; Removal gives UC1 back to the LCD.
; Calls use the caller stack and classic
; bank mapping; the image, LINEBUF and
; the return stack must be mapped. No
; interrupt printing or overlapping
; calls: drawing, poll and output
; scratch are shared. Busy polling
; neither identifies the device nor
; acknowledges rendering.
; Removable format-4 header, no deps.
; Writer fills REMOVE, size, relocation
; and INIT. Extra RAM is zero. Declared
; stack use: BDOS 2, BIOS 0, CCP 6.

%INCLUDE "../src/abi.inc"

IOBYTE EQU $0003
CMUC1 EQU 3      ; IOBYTE CON: UC1
GLCOLS EQU 21
GLROWS EQU 8
GLCVER EQU 1     ; the record's version

  ORG $0100

HDR: DB 'D',SVCFMT,0,1
  DW 0,0,0,0
  DB 2,0,6
  DW 0
  DB "GLCD    "

; UC1's table: six terminal vectors in
; ROM order, no page-function vector
; (only CRT moves pages), then geometry.
; It lies in the first page: SVCGO
; knows it by that page. Then the
; record and the ROM's LINEBUF.

VTAB: DW GLCPUT,GLCGET,GLCCLR,GLCRST,GLRDR,GLWRR
  DW 0
  DB GLCOLS,GLROWS
GLREC: DW 0      ; Record link = 0.
  DB "GLCD    ",GLCVER
  DW VTAB        ; Record table.
LBUF: DW 0       ; the ROM's LINEBUF

; INIT: ABI 6, the matrix keyboard and
; the panel, then UC1's hook through
; TN_DRVR, which wants an empty slot
; and refuses in a startup line while
; VDP.SVC's console is in effect. No
; matrix or no panel: TN_ENODV, so a
; startup line passes quietly.
; Success: A=0, NC, HL=GLREC, the one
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
  and HWBMTX
  jr z,.none     ; no keyboard
  call GLCWAIT
  jr z,.hook     ; the panel answers

.none:
  ld a,TN_ENODV
  scf
  ret

.hook:
  ld b,CMUC1
  ld hl,VTAB
  ld c,TN_DRVR
  call TEC_SVC
  ret c
  ld (LBUF),hl
  ld hl,GLREC
  xor a
  ret

; REMOVE: drop UC1's hook. The ROM
; reselects at the next console call:
; UC1 with no table is its LCD. The
; panel keeps its last picture.
; Returns A=0, Z, NC. Changes
; AF/BC/DE/HL.

REMOVE:
  ld b,CMUC1
  ld hl,0
  ld c,TN_DRVR
  jp TEC_SVC

; The ST7920's ports: commands and the
; busy flag, and display data.

GLCCMD EQU $07
GLCDAT EQU $87

; Poll busy bit 7 at most 256 times: the
; first, then 255 counted in shared
; GLWN, no extra counter push. Ready:
; A=0, Z, NC. Timeout: A=1, NZ, NC.
; Keeps BC/DE/HL. No elapsed-time or
; permanent-absence guarantee.

GLCWAIT:
  in a,(GLCCMD)
  and $80        ; busy bit 7 alone
  ret z          ; ready at the first
  ld a,$FF       ; 255 more at most
  ld (GLWN),a

GLCWL:
  in a,(GLCCMD)  ; bit 7, busy, into
                 ; carry
  rlca
  jr nc,GLCWOK
  ld a,(GLWN)
  dec a
  ld (GLWN),a
  jr nz,GLCWL
  or 1
  ret

GLCWOK:
  xor a
  ret

; Send command A after bounded polling.
; NZ: byte dropped, no OUT. Z: sent.
; Returns the original A, carry clear.
; Keeps BC/DE/HL. Changes F. Shared
; GLOUT makes overlapping calls unsafe.

GLCC:
  ld (GLOUT),a
  call GLCWAIT
  ld a,(GLOUT)
  ret nz         ; no OUT (KE-198)
  out (GLCCMD),a
  ret

; Data A, with GLCC's per-byte result:
; original A, Z sent/NZ dropped, NC.
; Keeps BC/DE/HL. Changes F.
; Graphics words send high byte first,
; then low. A drop is not rolled back
; or aggregated into a redraw result.

GLCDW:
  ld (GLOUT),a
  call GLCWAIT
  ld a,(GLOUT)
  ret nz
  out (GLCDAT),a
  ret

; VRDROW: valid row B=0..7 to installed
; LINEBUF, exactly 21 bytes of text.
; No graphics I/O. Changes AF/BC/DE/HL.
; BC ends at zero, HL/DE advance 21.

GLRDR:
  ld c,0
  call GLCADR
  ld de,(LBUF)   ; to LINEBUF
  ld bc,GLCOLS
  ldir
  ret

; VWRROW: 21 LINEBUF bytes to valid row
; B=0..7, then redraw the words with a
; changed cell; the panel shows the
; others already. No cell changed: no
; drawing. Keeps B through copy and
; redraw. Changes AF/C/DE/HL. Text is
; copied even if graphics bytes later
; drop.

GLWRR:
  push bc
  ld c,0
  call GLCADR

; Exchange that row address into DE,
; then use LINEBUF as the copy source.
; Each cell that differs is copied, and
; its words' bits from .Words go into B.
; C counts the columns.

  ex de,hl
  ld hl,(LBUF)
  ld b,c         ; no word yet

.loop:
  ld a,(de)      ; the row's cell
  cp (hl)        ; against LINEBUF's
  jr z,.next     ; the same: kept
  ld a,(hl)
  ld (de),a      ; the new one in
  push hl
  ld hl,.Words   ; its words' bits
  ld a,c
  add a,l
  ld l,a
  jr nc,.merge   ; table page carry
  inc h

.merge:
  ld a,b
  or (hl)        ; with the others
  ld b,a
  pop hl         ; LINEBUF's cell

.next:
  inc hl
  inc de
  inc c          ; the next column
  ld a,c
  cp GLCOLS
  jr c,.loop     ; to the row's end
  ld a,b         ; the changed words
  pop bc         ; B the row
  or a
  ret z          ; none changed
  ld (GlcMask),a
  jp GLCROW      ; draw those

; The words each column's cell touches,
; bit 0 word 0.

.Words:
  DB $01,$01,$03,$02,$02,$06,$04,$04
  DB $08,$08,$18,$10,$10,$30,$20,$20
  DB $40,$40,$C0,$80,$80

; VREST: attempt graphics-mode setup,
; then draw every word of the eight
; rows from GLTEXT, over whatever a
; program left in graphics RAM: warm
; boot and selection call it. First
; poll timeout: A=1/NZ, no output. Else
; attempt all five GLCMOD bytes, even
; after an earlier byte drops. Changes
; AF/BC/DE/HL.

GLCRST:
  call GLCWAIT
  ret nz
  ld hl,GLCMOD
  ld b,5

GLCRSL:
  ld a,(hl)
  call GLCC
  inc hl
  djnz GLCRSL

.row:
  ld de,7        ; words 0 to 7
  call glcAll    ; B the row
  inc b
  bit 3,b
  jr z,.row      ; rows 0 to 7
  ret

; Basic set, display on/no cursor, text
; clear, extended set, graphics on.

GLCMOD: DB $30,$0C,$01,$34,$36

; HL=GLTEXT+21*B+C, B=0..7/C=0..20.
; C=0 for row bases. No bounds check.
; Keeps BC/DE. Changes AF.

GLCADR:
  push de
  ld hl,GLTEXT
  ld de,GLCOLS
  ld a,b
  or a
  jr z,GLCAC

GLCAM:
  add hl,de
  dec a
  jr nz,GLCAM

GLCAC:
  ld e,c         ; D=0 from DE=21
  add hl,de
  pop de
  ret

; VPUT: A at valid B=0..7/C=0..20. Store
; the full byte, bit 7 means reverse.
; Redraw words floor(6*C/16) through
; floor((6*C+5)/16) on eight pixel rows
; from 8*B. Send high byte then low. The
; byte already there: no drawing, the
; panel shows it. Keeps B. Changes
; AF/C/DE/HL and shared drawing/poll/
; output scratch. Drops do not undo text
; or stop the loops.

GLCPUT:
  push af
  call GLCADR
  pop af
  cp (hl)
  ret z          ; unchanged
  ld (hl),a
  call glcWords
  jr glcAll

; Column C=0..20 to its words: D the
; first, floor(6*C/16), E the last,
; floor((6*C+5)/16). Keeps BC/HL.
; Changes AF.

glcWords:
  ld a,c         ; pixels 6*C..6*C+5
  add a,a
  ld e,a
  add a,a
  add a,e
  ld e,a
  rrca
  rrca
  rrca
  rrca
  and $0F
  ld d,a         ; first word
  ld a,e
  add a,5
  rrca
  rrca
  rrca
  rrca
  and $0F
  ld e,a         ; last word
  ret

; VGET: A=stored byte at valid row B,
; column C, including reverse bit 7.
; Software text, not graphics RAM.
; Changes F/HL. Keeps BC/DE.

GLCGET:
  call GLCADR
  ld a,(hl)
  ret

; VCLREOL: C>=21 keeps text/drawing
; unchanged. Else clear 21-C cells and
; redraw valid row B's words from the
; one with cell C-1's last pixel; the
; panel shows those left of it already.
; Pending-wrap C=21 would give a zero
; count and a 256-byte fill without this
; guard. Keeps B. Changes AF/C/DE/HL on
; redraw. Byte drops can leave graphics
; partial, text cleared.

GLCCLR:
  ld a,c
  cp GLCOLS
  ret nc
  call GLCADR
  ld a,GLCOLS
  sub c

GLCCL:
  ld (hl),' '
  inc hl
  dec a
  jr nz,GLCCL

; The words wholly right of column C are
; blank now: on each pixel row one
; address pair, then their zero bytes,
; the controller stepping on a word
; after each low byte. E is the last
; word with a cell left of C, FFh for
; none; word E is then composed.

  ld e,$FF
  dec c
  call p,glcWords
  ld a,e
  inc a          ; first blank word
  ld (GLW),a
  cp 8
  jr z,.draw     ; word 7 kept: none
  ld a,b
  add a,a
  add a,a
  add a,a
  ld (GLY),a

.row:
  call glcSetY
  call glcSetX   ; HL at GLW
  ld a,8
  sub (hl)
  add a,a
  ld c,a         ; two bytes a word

.zero:
  xor a
  call GLCDW
  dec c
  jr nz,.zero
  ld hl,GLY
  inc (hl)       ; the next pixel row
  ld a,(hl)
  and 7
  jr nz,.row

.draw:
  inc e
  ret z          ; C was 0: all blank
  dec e
  ld d,e
  jr glcAll

; Redraw valid row B=0..7's words with
; a bit set in GlcMask, bit 0 word 0.
; Keeps B. Changes AF/C/DE/HL and shared
; scratch. Byte drops do not stop the
; loops or form an aggregate status.

GLCROW:
  ld de,7        ; words 0 to 7
  jr GLCWD

; Words D..E of row B: glcAll all of
; them, GLCWD those with a bit set in
; GlcMask, bit 0 for word D. Each one:
; its characters' glyphs, then eight
; pixel rows, an address pair each. B
; and E wait in GLB and GLE, so the
; glyph calls go no deeper. Leaves GLW=E
; and, with a word drawn, GLY=8*B+8.

glcAll:
  ld a,$FF
  ld (GlcMask),a

GLCWD:
  ld a,b
  ld (GLB),a
  ld a,e
  ld (GLE),a
  ld a,d

; GLOFF=3*first-8*word: the first
; cell's signed offset from the word's
; edge, in pixel pairs, 0, -1 or -2.

GLCW1:
  ld (GLW),a
  ld hl,GlcMask
  rrc (hl)       ; this word's bit
  jp nc,glcNextW    ; not to be drawn
  add a,a
  add a,a
  add a,a
  ld e,a         ; 8*word
  call GLSPAN
  ld a,(hl)      ; the first character
  inc hl
  ld b,(hl)      ; and how many
  ld c,a
  add a,a
  add a,c
  sub e
  ld (GLOFF),a

; The word's characters from GLB's row:
; each one's eight rows from the ROM
; into GLCACH, eight bytes apart. GLY
; counts them, then is the word's first
; pixel row.

  push bc
  ld a,(GLB)
  ld b,a
  call GLCADR    ; HL at the first
  pop bc         ; B how many
  ld de,GLCACH
  ld a,b

GLFL2:
  ld (GLY),a
  ld b,(hl)      ; the character
  ex de,hl
  ld c,TN_GLYPH
  call TEC_SVC   ; its rows, HL on
  ex de,hl       ; DE the next slot
  inc hl
  ld a,(GLY)
  dec a
  jr nz,GLFL2
  ld a,(GLB)
  add a,a
  add a,a
  add a,a
  ld (GLY),a     ; its first pixel row

; Eight pixel rows, until GLY reaches
; the next text row's first: nothing
; more on the stack. Each row: vertical
; address, horizontal, high byte, low,
; every one after its busy poll. The
; cells are composed between them, in
; the controller's busy time: the high
; byte is whole after two cells, the
; rest touch only the low.

GLCW2:
  ld a,(GLY)
  and 7          ; this pixel row
  ld hl,GLCACH
  add a,l
  ld c,a
  ld b,h
  jr nc,.addr    ; cache page carry
  inc b

.addr:
  call glcSetY

; The first cell is at the word's edge
; or left of it: its six pixels shift
; left in the high byte, a pair for
; each of GLOFF's 0, -1 or -2.

  ld a,(GLOFF)
  ld l,a
  ld a,(bc)
  and $FC

.shift:
  inc l
  dec l
  jr z,.first
  add a,a
  add a,a
  inc l
  jr .shift

.first:
  ld d,a
  ld e,0
  call glcNext
  call glcSetX   ; then horizontal
  ld a,(GLOFF)
  add a,3
  call GLCCMP    ; the second cell
  ld a,d
  call GLCDW     ; high byte, whole
  ld a,(GLOFF)
  add a,6
  call GLCCMP    ; the third

; A fourth cell is at 7 pairs: GLOFF -2
; starts words 1, 4 and 7, and word 7
; ends with cell 20, its third.

  ld a,(GLOFF)
  add a,9
  cp 7
  jr nz,.low
  ld hl,GLW
  bit 1,(hl)     ; not word 7
  call z,GLCCMP

.low:
  ld a,e
  call GLCDW     ; then the low
  ld hl,GLY
  inc (hl)       ; the next pixel row
  ld a,(hl)
  and 7
  jr nz,GLCW2

glcNextW:
  ld a,(GLB)
  ld b,a         ; B as it came
  ld a,(GLW)
  ld hl,GLE
  cp (hl)
  ret z          ; the last word
  inc a
  jp GLCW1

; Vertical address for valid GLY=0..63:
; rows 32..63 are rows 0..31 of words
; 8..15. Bit 7 set. GLCC's result.
; Keeps BC/DE/HL.

glcSetY:
  ld a,(GLY)
  and $1F
  or $80
  jp GLCC

; Horizontal address for valid GLW=0..7,
; plus 8 for GLY=32..63, after the
; vertical. Bit 7 set. GLCC's result.
; Keeps BC/DE. Leaves HL at GLW.

glcSetX:
  ld a,(GLY)
  rrca
  rrca
  and 8          ; the lower half
  ld hl,GLW
  or (hl)
  or $80
  jp GLCC

; HL at GLCSPAN's entry for word GLW.
; Changes AF.

GLSPAN:
  ld a,(GLW)
  add a,a
  ld hl,GLCSPAN
  add a,l
  ld l,a
  ret nc
  inc h          ; table page carry
  ret

; OR one cell's pixel row into DE, D
; left/high. BC at its GLCACH byte, A
; its signed offset from the word's
; edge in pixel pairs, 1..7. Below 4
; the six pixels shift left from the
; low byte, 4-A pairs; from 4 they
; stay in it and shift right, bits
; outside discarded. A reversed row's
; low two bits are dropped here.
; Changes AF/HL. glcNext alone: BC on
; eight, the next cell. Changes AF.

GLCCMP:
  ld h,a
  ld a,(bc)      ; the glyph's row
  and $FC        ; six pixels
  ld l,a
  ld a,h
  ld h,0
  sub 4
  jr nc,GLCCR    ; all in the low
  neg            ; pairs to the left

GLCCLL:
  add hl,hl
  add hl,hl
  dec a
  jr nz,GLCCLL
  jr GLCCO

GLCCR:
  jr z,GLCCO

.right:
  srl l
  srl l
  dec a
  jr nz,.right

GLCCO:
  ld a,d
  or h
  ld d,a
  ld a,e
  or l
  ld e,a

glcNext:
  ld a,c
  add a,8        ; the next glyph
  ld c,a
  ret nc
  inc b          ; cache page carry
  ret

; For each word: the first character it
; touches and how many. Final two screen
; pixels remain blank.

GLCSPAN:
  DB 0,3, 2,4, 5,3, 8,3, 10,4, 13,3, 16,3, 18,3

; GLTEXT: 21 x 8 cells in row order,
; bit 7 for reverse; selection clears
; it. At glcSetY/glcSetX use, GLY=0..63
; and GLW=0..7. After eight pixel rows,
; GLY=8*B+8; GLCWD's glyph fill counts
; in it first. GlcMask is set per
; operation. GLCACH holds up to four
; glyphs, a word's. Shared scratch is
; not re-entrant.

GLTEXT: DS GLCOLS*GLROWS,' '
GLY: DS 1
GLW: DS 1
GlcMask: DS 1    ; words to draw, from
                 ; bit 0, word GLCWD's D
GLOFF: DS 1      ; first cell's offset
                 ; from word edge, in
                 ; pixel pairs, 0..-2
GLWN: DS 1       ; busy polls left
GLOUT: DS 1      ; byte over polling
GLCACH: DS 32    ; four glyphs' rows
GLB: DS 1        ; GLCWD's row
GLE: DS 1        ; and its last word

IMGEND:
