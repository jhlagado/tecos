; Portable CP/M BDOS with the CP/M 2.2
; interface, adapted for Tecos ROM
; residency. Provenance: PROVENANCE.md.
; Code and constant text stay in ROM.
; The BDOS workspace and stack are in
; src/ram.asm. CPMINIT clears that RAM
; at cold/warm boot and sets
; CURDMA=0080h.

BDOSBAS:

; These aliases name RAM BIOS entries.
; Calls through them reach installed
; hooks for BDOS input, output and warm
; boot.
; CONSTQ is the exception: output-time
; polling calls ROM BCONST without
; drawing the cursor.

BIOWBT EQU RAMBIOS+$03
BIOCST EQU RAMBIOS+$06
BIOCIN EQU RAMBIOS+$09
BIOCOT EQU RAMBIOS+$0C
BIOLST EQU RAMBIOS+$0F
BIOPUN EQU RAMBIOS+$12
BIORDR EQU RAMBIOS+$15
BIOHOM EQU RAMBIOS+$18
BIOSEL EQU RAMBIOS+$1B
BIOTRK EQU RAMBIOS+$1E
BIOSEC EQU RAMBIOS+$21
BIODMA EQU RAMBIOS+$24
BIORDS EQU RAMBIOS+$27
BIOWRS EQU RAMBIOS+$2A
BIOTRN EQU RAMBIOS+$30

CTRLC EQU 3
BACKSP EQU 8
TAB EQU 9
LF EQU 10
CR EQU 13
CTRLP EQU 16
CTRLS EQU 19
ESC EQU $1B
SPACE EQU 32
DELETE EQU $7F

; Function 47: make the text at the DMA
; address in CURDMA the next command
; line. E is ignored. The text must hold
; a zero within 128 bytes and no CR/LF
; before it. Validate before changing
; CMDTXT/CHPOS, then copy all 128 DMA
; bytes, set CHPOS bit 0 and jump
; through BIOWBT. The next prompt runs
; the line whole, or hands it to the
; shell's LINE. Invalid input returns
; A=FFh through RETA with the command
; unchanged. FNCHNO is also the FFh tail
; for 44/99.

FNCHAIN:
  ld hl,(CURDMA)
  ld b,128       ; terminator bound

FNCH1:
  ld a,(hl)
  or a
  jr z,FNCH2     ; zero ends validation
  cp CR          ; no CR/LF before zero
  jr z,FNCHNO
  cp LF
  jr z,FNCHNO
  inc hl
  djnz FNCH1     ; 128 bytes, no zero

FNCHNO:
  ld a,$FF       ; invalid/unsupported
  ret

FNCH2:

  ld hl,(CURDMA)
  ld de,CMDTXT
  ld bc,128      ; copy full DMA record
  ldir
  ld a,1         ; a function 47 line
  ld (CHPOS),a

TOBIOWBT:
  jp BIOWBT      ; RAM warm-boot hook

; Drop the rest of the current line:
; set CHPOS bit 1, which the shell reads
; at its next LINE, then jump through
; BIOWBT. The normal warm-boot hook ends
; the transient without returning here.

CHDROP:
  ld a,2         ; the rest is dropped
  ld (CHPOS),a
  jr TOBIOWBT

; BDOS entry: CALL 0005h with C=function
; and DE=parameter. Save SP in OLDSP and
; DE in PARAM. Use stack STKTOP, with
; RETA pushed first: a function's RET
; returns its A through RETA.
; Handle 44-48, 99 and 108 directly.
; Other values above 40 return zero.
; For 0-40 look up the handler in FNTAB.
; A set FCBMAP bit requires FCBSEL drive
; binding. FCBSEL receives the original
; C but binding may change C. Save the
; handler over that call, reload DE from
; PARAM and jump to it. RETZERO, RETA
; and RETWORD return on OLDSP. Any
; register may change.

BENTRY:
  ld (OLDSP),sp
  ld sp,STKTOP
  ld hl,RETA     ; functions return
  push hl        ; their A by RET
  ld (PARAM),de
  call HKENTER
  ld a,c
  cp 108         ; direct dispatch cases
  jr z,FNRETC    ; 108: return-code slot
  cp 47
  jr z,FNCHAIN   ; 47: chain
  cp 44
  jr z,FNMULT    ; 44: count 1 only
  cp 45
  jr z,FNERRM    ; 45: the error mode
  cp 46
  jp z,FNFREE    ; 46: free space
  cp 48
  jr z,FNFLSH    ; 48: flush
  cp 99
  jr z,FNCHNO    ; 99: unsupported
  cp 41          ; 41 FNTAB entries
  jr nc,RETZERO  ; other functions: zero
  add a,a        ; word index for C
  ld e,a
  ld d,0
  ld hl,FNTAB
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the routine

; FCBMAP: byte C/8, bit C mod 8.

  ld hl,FCBMAP-1
  ld a,c

FCBBYTE:
  inc hl
  sub 8
  jr nc,FCBBYTE
  ld b,a         ; (C mod 8) - 8
  ld a,(hl)

FCBBIT:
  rlca
  inc b
  jr nz,FCBBIT
  ex de,hl       ; HL = the routine

  jr nc,DISPATCH
  push hl        ; save handler address
  call FCBSEL    ; bind caller FCB drive
  pop hl

DISPATCH:
  ld de,(PARAM)
  jp (hl)

; Function 44 accepts only E=1. Other
; counts return FFh through FNCHNO.
; Function 99 always returns FFh without
; truncating a file.

FNMULT:
  dec e          ; E=1 succeeds
  jr nz,FNCHNO

; Return zero through RETA.

RETZERO:
  xor a

; Return A in L with H=0 through
; RETWORD.

RETA:
  ld l,a
  ld h,0

; Return HL to the program with A=L and
; B=H. Restore OLDSP before RET,
; discarding internal BDOS call frames.
; Other registers remain as the function
; left them.

RETWORD:
  call HKLEAVE
  ld a,l
  ld b,h
  ld sp,(OLDSP)
  ret

; Function 0: jump through RAM BIOWBT.
; The normal hook ends the transient.
; This entry leaves CHPOS unchanged.

FNZERO:
  jr TOBIOWBT    ; RAM warm-boot hook

; Function 45: set ERRMODE from E and
; return A=0. Warm boot resets it to 0.
; Later errors use FFh for silent
; return, FEh for message then return
; and other values for message, key and
; CHDROP.
; Returned errors have A=L=FFh and
; B=H=code.

FNERRM:
  ld a,e
  ld (ERRMODE),a
  jr RETZERO

; Function 48: flush every dirty cache
; line through VFLUSH. Return 0 if all
; writes succeed or FFh if any fail.
; Failed lines stay dirty for retry.
; E is ignored so E=FFh uses the same
; flush without a separate purge.

FNFLSH:
  call VFLUSH    ; flush dirty lines
  jr z,RETZERO
  ld a,$FF       ; any write failed
  ret

; Function 108: DE=FFFFh queries shared
; PRGCODE through RETWORD. Any other DE
; stores the code and returns zero.
; PRGCODE is outside CPMINIT's cleared
; span. The CCP tests it for conditional
; pieces and clears it before dispatch.

FNRETC:
  ld hl,(PARAM)  ; query marker or code
  ld a,h
  and l
  inc a          ; Z: query FFFFh
  jr z,FNRETG

  ld (PRGCODE),hl
  jr RETZERO

FNRETG:

; Query the shared result word.

  ld hl,(PRGCODE)
  jr RETWORD

; Function 1: get a pending character or
; wait through GETCHAR, then echo it.
; TAB echoes as spaces but the original
; byte returns in A/L. Any register may
; change.

FNCIN:
  call CKEY      ; write every line
  call GETCHAR   ; pending byte first
  ld c,a
  push af        ; save original byte
  call ECHOCHAR
  pop af
  ret

; Function 2: send E through OUTCHAR
; with tab expansion and ready-key
; handling for ^S, ^P and ordinary
; input. Return zero.

FNCOUT:
  ld c,e         ; E: output byte
  call OUTCHAR
  jr RETZERO

; Function 3: read a byte through RAM
; BIORDR and return it through RETA.

FNREAD:
  jp BIORDR      ; RAM reader hook

; Function 4: send E as C through RAM
; BIOPUN. Return zero.

FNPUNCH:
  ld c,e         ; E: output byte
  call BIOPUN
  jr RETZERO

; Function 5: send E as C through RAM
; BIOLST. Return zero.

FNLIST:
  ld c,e         ; E: output byte
  call BIOLST
  jr RETZERO

; Function 6: E=FFh checks CONSTAT.
; Return zero if none is ready,
; otherwise get a pending/BIOS byte
; without echo. This is nonblocking
; under the normal status/input
; contract. Other E values enter DIROUT.

FNDIRECT:
  ld a,e         ; E selects mode
  inc a          ; FFh: direct input
  jr nz,DIROUT   ; not FFh: output
  call CKEY      ; write every line
  call CONSTAT   ; pending or BIOS ready
  or a
  ret z          ; A=0: zero
  jp GETCHAR     ; unechoed input

; Function 6 output: E is the byte.
; Send it as C directly through BIOCOT.
; No tab expansion, CHKKEY, printer echo
; or COLUMN update. Return zero.

DIROUT:
  ld c,e
  call BIOCOT    ; RAM console hook
  jr RETZERO

; Function 7: return IOBYTE at 0003h
; through RETA.

FNGETIO:
  ld a,(IOBYTE)
  ret

; Function 8: store E in IOBYTE and
; return zero. Console entry points
; apply a changed CON: field on their
; next call.

FNSETIO:
  ld a,e
  ld (IOBYTE),a
  jr RETZERO

; Function 9: print text at DE/PARAM
; through OUTCHAR before the first
; dollar byte. Return zero.
; Save the scan pointer across output
; and BIOS-hook clobbers.

FNPRINT:
  ex de,hl       ; HL: the string

PRLOOP:
  ld a,(hl)
  cp '$'         ; excluded terminator
  jr z,RETZERO
  inc hl
  push hl        ; save scan position
  ld c,a
  call OUTCHAR
  pop hl
  jr PRLOOP

; Function 10: edit a line in the buffer
; at DE/PARAM: byte 0 the capacity, byte
; 1 the count, then the text, with no
; terminator. Left and Right move the
; cursor, a printable key or TAB goes in
; at it, and BS or DEL takes the byte
; before it. The cursor moves by BS,
; which the terminal takes back to the
; row above, so a line may wrap. TAB is
; kept and shown as one space, so each
; byte is one cell. CR or LF ends the
; line, echoed as CR; so does filling
; it. ^C on an empty line drops the
; rest and warm boots; ^P toggles the
; printer echo. While HFLAG is set (a
; prompt), Up and Down bring back older
; and newer lines, and the line typed is
; kept. Other keys are ignored. Returns
; zero. Any register may change.

FNLINE:
  call CKEY      ; write every line
  ex de,hl
  inc hl
  xor a
  ld (hl),a      ; empty
  ld (HistPos),a ; the newest next
  ld (LINPOS),a  ; the cursor

; Each key's work returns to LINLOOP.

LINLOOP:
  ld hl,LINLOOP
  push hl
  call LINKEY
  ld hl,LINPOS
  cp CR
  jr z,LINEND
  cp LF
  jr z,LINEND
  cp CTRLC
  jr z,LINCTC
  cp BACKSP
  jp z,LINBS
  cp DELETE
  jp z,LINBS
  cp $C3         ; Right: ESC [ C
  jp z,LINRGT
  cp $C4         ; Left: ESC [ D
  jp z,LINLFT
  cp $C1         ; Up
  jp z,LINVRT
  cp $C2         ; Down
  jp z,LINVRT
  cp CTRLP
  jp z,TOGLIST
  cp TAB
  jr z,LININS
  cp SPACE
  ret c          ; another control
  cp DELETE
  ret nc

; A byte in at the cursor, the bytes
; from there on carried up one. A full
; buffer ends the line.

LININS:
  ld d,a
  call LINLEN
  dec hl
  cp (hl)
  jr z,LINFUL    ; full already
  inc hl
  inc (hl)
  ld hl,LINPOS
  sub (hl)
  inc a
  ld b,a         ; to the old end
  ld a,(hl)
  inc (hl)
  push af
  call LINAT
  ld a,d

LINUP:
  ld c,(hl)
  ld (hl),a
  ld a,c
  inc hl
  djnz LINUP
  pop af
  call LINTL
  call LINLEN
  dec hl
  cp (hl)
  ret nz         ; room still

LINFUL:
  ld hl,LINPOS

; The line ends: the cursor to its end,
; CR echoed, and a prompt's line kept.

LINEND:
  pop de         ; out of the loop
  ld a,(hl)
  call LINTOE
  ld a,CR
  call LINOUT
  ld hl,HFLAG    ; one-shot history gate
  ld a,(hl)
  ld (hl),0
  or a
  call nz,hstKeep
  xor a
  ret

; ^C: on an empty line, drop the rest
; and warm boot. Otherwise ignored.

LINCTC:
  call LINLEN
  or a
  ret nz
  jp CHDROP

; Draw the text from A to its end, then
; back to the cursor.

LINTL:
  ld d,a
  call LINLEN
  sub d
  ld b,a
  ld a,d
  call LINAT
  inc b

LINTX:
  dec b
  jr z,LINBK
  ld a,(hl)
  call LINOUT
  inc hl
  jr LINTX

LINBK:
  call LINLEN
  ld hl,LINPOS
  sub (hl)
  ld b,a
  ld a,BACKSP

; A echoed B times; B may be 0.

LINREP:
  inc b

LINRP1:
  dec b
  ret z
  call LINOUT
  jr LINRP1

; Left, and BS's first step: NC and one
; back, or C at the start.

LINLFT:
  ld a,(hl)
  sub 1
  ret c
  ld (hl),a
  ld a,BACKSP

; Echo A, TAB as a space. Keeps AF, BC
; and HL.

LINOUT:
  push af
  push bc
  push hl
  cp TAB
  jr nz,LINO1
  ld a,SPACE

LINO1:
  ld c,a
  call ECHOONE
  pop hl
  pop bc
  pop af
  ret

LINRGT:
  call LINLEN
  ld hl,LINPOS
  cp (hl)
  ret z          ; at the end
  ld a,(hl)
  inc (hl)
  call LINAT
  ld a,(hl)
  jr LINOUT      ; over the byte

; BS or DEL: the byte before the cursor
; taken, the rest moved down and drawn
; with a space over the old last byte,
; and only then one fewer.

LINBS:
  call LINLFT
  ret c
  call LINLEN
  ld hl,LINPOS
  sub (hl)       ; the bytes from it on
  ld b,a
  ld a,(hl)
  push af
  call LINAT

LINDN:
  inc hl
  ld a,(hl)
  dec hl
  ld (hl),a
  inc hl
  djnz LINDN
  dec hl
  ld (hl),SPACE  ; the old last byte
  pop af
  call LINTL
  call LINLEN
  dec (hl)       ; one fewer
  ret

; Draw from A to the end, the cursor
; going to the end.

LINTOE:
  push af
  call LINLEN
  ld (LINPOS),a
  pop af
  jr LINTL

; A = the line's count, HL at it.

LINLEN:
  ld hl,(PARAM)
  inc hl
  ld a,(hl)
  ret

; HL = the text's byte A. Changes F.

LINAT:
  ld hl,(PARAM)
  inc hl
  inc hl
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; The next key. A terminal key's escape
; sequence gives its final byte with bit
; 7 set: the arrows C1h to C4h. A lone
; Esc is dropped and the key after it
; read as itself.

LINKEY:
  call GETCHAR
  cp ESC
  ret nz
  call GETCHAR
  cp '['
  jr z,LINFIN
  cp 'O'
  ret nz

LINFIN:
  call GETCHAR
  cp $40
  jr c,LINFIN    ; digits and ;
  or $80
  ret

; Up or Down at a prompt: the line
; cleared from the screen, and the older
; or newer kept line put in its place,
; or an empty one below the newest.

LINVRT:
  ld c,a
  ld a,(HFLAG)
  or a
  ret z          ; a program's line
  push bc
  ld b,(hl)
  ld a,BACKSP
  call LINREP    ; to the start
  call LINLEN
  ld b,a
  push bc
  ld a,SPACE
  call LINREP    ; cleared
  pop bc
  ld a,BACKSP
  call LINREP
  pop bc
  ld hl,HistPos
  ld a,(hl)
  rr c           ; C1h Up: carry
  jr c,LINOLD
  or a
  jr z,LINSHW    ; none newer
  dec a
  dec a

LINOLD:
  inc a
  ld (hl),a
  ld hl,HistBuf
  ld b,a
  ld c,0         ; its count
  or a
  jr z,LINSET    ; 0: an empty line

LINSKP:
  dec b
  jr z,LINFND

LINSK1:
  ld a,(hl)
  inc hl
  or a
  jr nz,LINSK1
  jr LINSKP

LINFND:
  ld a,(hl)
  or a
  jr nz,LINCPY
  ld hl,HistPos  ; none that far:
  dec (hl)       ; as it was
  jr LINSHW

LINCPY:
  xor a
  push hl
  call LINAT
  ex de,hl
  pop hl

LINC1:
  ld a,(hl)
  or a
  jr z,LINSET
  ld (de),a
  inc hl
  inc de
  inc c
  jr LINC1

LINSET:
  call LINLEN
  ld (hl),c

LINSHW:
  xor a
  jp LINTOE

; Keep the line in the history, newest
; first, unless empty or too long. The
; lines there move up by it and its
; zero, the oldest bytes dropping off
; the end, and a line cut there is
; cleared, so no part of one is kept.

hstKeep:
  call LINLEN
  ld e,a
  ld d,0
  dec a
  cp HIST_LEN-2
  ret nc         ; not kept
  or a           ; NC for SBC
  inc e          ; with its zero
  ld hl,HistBuf+HIST_LEN-1
  sbc hl,de      ; the last byte kept
  push de
  ld a,HIST_LEN
  sub e
  ld c,a
  ld b,0
  ld de,HistBuf+HIST_LEN-1
  lddr
  pop bc
  xor a
  call LINAT
  ld de,HistBuf
  dec bc
  ldir           ; the text
  xor a
  ld (de),a      ; and its zero
  ld hl,HistBuf+HIST_LEN-1

; A line cut at the end lost its zero:
; clear it back to the zero before it.

HSTCUT:
  cp (hl)
  ret z          ; a whole line's end
  ld (hl),a
  dec hl
  jr HSTCUT

; Function 11: return 1 for pending or
; BIOS-ready input, otherwise 0. An
; existing pending byte is not consumed.
; A newly ready BIOS byte is read into
; PENDCHR and marked PENDING=1 for
; GETCHAR.

FNSTAT:
  call CKEY      ; write every line

  ld a,(PENDING)
  or a
  jr nz,STATYES  ; pending: ready
  call BIOCST    ; RAM BIOS readiness
  or a
  ret z          ; A=0: zero
  call BIOCIN    ; capture BIOS byte
  call CHKPND    ; pending, A=1

STATYES:
  ld a,1
  ret

; Function 12: CP/M 2.2 version. Return
; HL=0022h, A=22h and B=H=0, identifying
; CP/M rather than MP/M.

FNVERS:
  ld a,$22       ; CP/M 2.2 version
  ret
