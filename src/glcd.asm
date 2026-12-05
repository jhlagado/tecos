; ROM GLCD console: the ST7920's 128x64
; pixels as 21x8 cells, each 6x8. The
; text lives in GLTEXT, since the panel
; can't be read back; glyphs come from
; FNTGLY. Cold GLCINIT installs it as
; UC1 with the matrix keyboard and makes
; it the console. Calls use the caller
; stack. No interrupt printing or
; overlapping calls: drawing, poll and
; output scratch are shared. Busy
; polling neither identifies the device
; nor acknowledges rendering.

; UC1's table: six terminal vectors in
; ROM order, no page-function vector
; (only CRT moves pages), then geometry.

GLTPL: DW GLCPUT,GLCGET,GLCCLR,GLCRST,GLRDR,GLWRR
  DW 0
  DB GLCOLS,GLROWS

; Cold CONINIT tail after VIDINIT. With
; the matrix keyboard and the panel's
; busy flag clearing, set CDGLC, publish
; GLTPL in GLVEC and make UC1 the
; IOBYTE console. CONMOD stays CMTTY for
; next-call selection, which clears the
; text. Otherwise return with no change.
; Changes AF/HL.

GLCINIT:
  ld hl,CONDEV
  bit 0,(hl)     ; CDMTX
  ret z
  call GLCWAIT
  ret nz         ; no panel
  set 2,(hl)     ; CDGLC
  ld hl,GLTPL
  ld (GLVEC),hl
  ld a,CMUC1
  ld (IOBYTE),a
  ret

; The ST7920's ports: commands and the
; busy flag, and display data.

GLCCMD EQU $07
GLCDAT EQU $87

; Poll busy bit 7 at most 256 times.
; Ready: A=0, Z, NC. Timeout: A=1, NZ,
; NC. Keeps BC/DE/HL. Uses shared GLWN,
; no extra counter push. No elapsed-time
; or permanent-absence guarantee.

GLCWAIT:
  xor a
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
  ld de,LINEBUF  ; to LINEBUF
  ld bc,GLCOLS
  ldir
  ret

; VWRROW: 21 LINEBUF bytes to valid row
; B=0..7, then redraw. Keeps B through
; copy and redraw. Changes AF/C/DE/HL.
; Text is copied even if graphics bytes
; later drop.

GLWRR:
  push bc
  ld c,0
  call GLCADR

; Exchange that row address into DE,
; then use LINEBUF as the copy source.

  ex de,hl
  ld hl,LINEBUF
  ld bc,GLCOLS
  ldir
  pop bc
  jp GLCROW

; VREST: attempt graphics-mode setup.
; First poll timeout: A=1/NZ, no output.
; Else attempt all five GLCMOD bytes,
; even after an earlier byte drops.
; Final Z/NZ describes only the last
; byte, not the whole sequence. No
; GLTEXT clear or explicit graphics-RAM
; write occurs here.
; Changes AF/B/HL. Keeps C/DE.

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
; from 8*B. Send high byte then low.
; Keeps B. Changes AF/C/DE/HL and shared
; drawing/poll/output scratch. Drops do
; not undo text or stop the loops.

GLCPUT:
  push af
  call GLCADR
  pop af
  ld (hl),a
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
  jr GLCWD

; VGET: A=stored byte at valid row B,
; column C, including reverse bit 7.
; Software text, not graphics RAM.
; Changes F/HL. Keeps BC/DE.

GLCGET:
  call GLCADR
  ld a,(hl)
  ret

; VCLREOL: C>=21 keeps text/drawing
; unchanged. Else clear 21-C cells, draw
; valid row B. Pending-wrap C=21 would
; give a zero count and a 256-byte fill
; without this guard. Keeps B. Changes
; AF/C/DE/HL on redraw. Byte drops can
; leave graphics partial, text cleared.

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
  jr GLCROW

; Redraw valid row B=0..7: all eight
; words. Keeps B. Changes AF/C/DE/HL
; and shared scratch. Byte drops do not
; stop the loops or form an aggregate
; status.

GLCROW:
  ld de,7        ; words 0 to 7

; Words D..E of row B, one at a time:
; its characters' glyphs, then eight
; pixel rows, an address pair each.
; B and E wait in GLB and GLE, so the
; glyph calls go no deeper. Leaves
; GLW=E and GLY=8*B+8.

GLCWD:
  ld c,0
  call GLCADR
  ld (GLROWP),hl
  ld a,b
  ld (GLB),a
  ld a,e
  ld (GLE),a
  ld a,d

GLCW1:
  ld (GLW),a
  ld a,(GLB)
  add a,a
  add a,a
  add a,a
  ld (GLY),a     ; its first pixel row

; The word's characters from GLROWP's
; row: each one's eight rows from the
; ROM into GLCACH, eight bytes apart.
; GLOFF counts them; GLCCMP sets it
; afresh.

  call GLSPAN
  ld a,(hl)      ; the first character
  inc hl
  ld b,(hl)      ; and how many
  ld hl,(GLROWP)
  add a,l
  ld l,a
  jr nc,GLFL1    ; text-row page carry
  inc h

GLFL1:
  ld de,GLCACH
  ld a,b
  ld (GLOFF),a

GLFL2:
  ld b,(hl)      ; the character
  ex de,hl
  call FNTGLY    ; its rows, HL on
  ex de,hl       ; DE the next slot
  inc hl
  ld a,(GLOFF)
  dec a
  ld (GLOFF),a
  jr nz,GLFL2

; Eight pixel rows, until GLY reaches
; the next text row's first: nothing
; more on the stack.

GLCW2:
  call GLCSETA
  call GLCCMP
  ld a,d
  call GLCDW
  ld a,e
  call GLCDW
  ld hl,GLY
  inc (hl)       ; the next pixel row
  ld a,(hl)
  and 7
  jr nz,GLCW2
  ld a,(GLB)
  ld b,a         ; B as it came
  ld a,(GLW)
  ld hl,GLE
  cp (hl)
  ret z          ; the last word
  inc a
  jr GLCW1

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

; Address valid GLY=0..63/GLW=0..7.
; Lower rows subtract 32 from vertical
; and add 8 to horizontal: rows 32..63
; map to rows 0..31, words 8..15.
; Set bit 7 on both, vertical first.
; Final Z/NZ is horizontal only.
; Changes AF/B. Keeps C/DE/HL.

GLCSETA:
  ld a,(GLY)
  ld b,0
  cp 32
  jr c,GLCSU
  sub 32
  ld b,8

GLCSU:
  or $80
  call GLCC
  ld a,(GLW)
  add a,b
  or $80
  jp GLCC

; Compose word GLW=0..7 at GLY=0..63
; from GLCACH, which GLFILL filled for
; this word. Returns DE pixels, D
; left/high. Signed offset=6*first-
; 16*word. Shift right for positive,
; left for negative, discard outside
; bits then OR pieces. A reversed row's
; low two bits are dropped here.
; Changes AF/BC/HL/GLOFF.

GLCCMP:
  call GLSPAN
  ld b,(hl)
  inc hl
  ld c,(hl)
  ld a,b
  add a,a
  ld l,a
  add a,a
  add a,l
  ld l,a
  ld a,(GLW)
  add a,a
  add a,a
  add a,a
  add a,a
  neg
  add a,l
  ld (GLOFF),a
  ld de,0
  ld a,(GLY)
  and 7          ; this pixel row
  ld hl,GLCACH
  add a,l
  ld l,a
  jr nc,GLCCH    ; cache page carry
  inc h

GLCCH:
  push bc
  push hl
  ld a,(hl)      ; the glyph's row
  and $FC        ; six pixels
  ld h,a
  ld l,0
  ld a,(GLOFF)
  or a
  jr z,GLCCO
  jp m,GLCCLF

GLCCR:
  srl h
  rr l
  dec a
  jr nz,GLCCR
  jr GLCCO

GLCCLF:
  neg

GLCCLL:
  add hl,hl
  dec a
  jr nz,GLCCLL

GLCCO:
  ld a,d
  or h
  ld d,a
  ld a,e
  or l
  ld e,a
  ld a,(GLOFF)
  add a,6
  ld (GLOFF),a
  pop hl
  ld bc,8        ; the next glyph
  add hl,bc
  pop bc
  dec c
  jr nz,GLCCH
  ret

; For each word: the first character it
; touches and how many. Final two screen
; pixels remain blank.

GLCSPAN:
  DB 0,3, 2,4, 5,3, 8,3, 10,4, 13,3, 16,3, 18,3
