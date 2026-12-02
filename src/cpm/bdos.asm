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
CTRLE EQU 5
BACKSP EQU 8
TAB EQU 9
LF EQU 10
CR EQU 13
CTRLP EQU 16
CTRLR EQU 18
CTRLS EQU 19
CTRLU EQU 21
CTRLX EQU 24
CTRLW EQU 23
CTRLN EQU 14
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
; addressed by DE/PARAM. Byte 0 is the
; maximum, byte 1 receives the count and
; data starts at byte 2. CR/LF complete
; it without storing a terminator.
; Handle editing keys before the
; ordinary-character capacity check. A
; stored byte that fills the buffer
; completes with C=CR. If already full
; echo the triggering key without
; storing it even at maximum 0.
; BS/DEL, ^C/^E/^R/^U/^X/^P and
; prompt-only ^W/^N use the handlers
; below. Escape sequences for terminal
; keys are consumed without echo or
; storage. Raw character input remains
; unchanged. Return zero. Any register
; may change.

FNLINE:
  call CKEY      ; write every line
  ex de,hl       ; HL: the buffer
  ld a,(hl)
  ld (LINMAX),a  ; buffer capacity
  inc hl
  xor a
  ld (hl),a      ; buffer count byte
  ld (LINCNT),a
  inc hl

  ld (LINPTR),hl

LINLOOP:
  call GETCHAR   ; next unechoed key

LINKEY:
  cp $1B         ; terminal key prefix
  jp z,LINESC
  ld c,a         ; C: key/echo argument
  cp CR          ; CR/LF completes
  jr z,TOLINDON
  cp LF
  jr z,TOLINDON
  cp CTRLP       ; ^P: printer toggle
  jr z,LINTGL
  cp BACKSP      ; BS: logical removal
  jr z,LINBACK
  cp DELETE      ; DEL: rubout echo
  jr z,LINDEL
  cp CTRLC       ; ^C: start-only abort
  jr z,LINABRT
  cp CTRLE       ; ^E: display newline
  jr z,LINEOL
  cp CTRLR       ; ^R: retype line
  jp z,LINRETY
  cp CTRLU       ; ^U: discard line
  jr z,LINCTU
  cp CTRLX       ; ^X: clear logical
                 ; line
  jp z,LINCLEAR
  cp CTRLW       ; ^W: older history
  jr z,LINHIST
  cp CTRLN       ; ^N: newer history
  jr z,LINHIST

LINCHR:
  ld hl,(LINMAX)
  ld a,l         ; LINMAX, H=LINCNT
  cp h
  jr z,TOLINDON  ; full: echo key only
  call lineAdd   ; store and echo C
  ld hl,(LINMAX)
  ld a,l         ; post-store capacity
  cp h
  jr nz,LINLOOP  ; room for another byte
  ld c,CR        ; capacity end: echo CR

TOLINDON:
  jp LINDONE

; Append C to the input buffer and echo
; it. The caller has checked capacity.
; Changes HL and ECHOCHAR's registers.

lineAdd:
  ld hl,(LINPTR)
  ld (hl),c      ; next input byte
  inc hl
  ld (LINPTR),hl
  ld hl,LINCNT
  inc (hl)       ; count the stored byte
  jp ECHOCHAR    ; return to the caller

; ^P toggles LISTEN through TOGLIST and
; resumes input without storing the key.

LINTGL:
  call TOGLIST   ; printer echo toggle
  jr LINLOOP

; At a CCP prompt, ^W and ^N recall
; older and newer lines from HistRing.
; Carry from hstRecal means the ring
; has no line in that direction.
; A program's BDOS 10 stores either
; byte through LINCHR.

LINHIST:
  ld a,(HFLAG)   ; prompt history gate
  or a
  jr z,LINCHR    ; program: ordinary
                 ; byte
  call hstRecal  ; C: ^W older, ^N newer
  jr c,TOLINLP   ; carry: none to show
  jp LINHR       ; show the recalled line

; BS: if nonempty, decrement LINCNT and
; LINPTR and call ERASE1 once. It sends
; BS, SPACE, BS without overwriting the
; removed buffer byte. Empty input is
; unchanged.

LINBACK:
  call LINDROP   ; C: empty, unchanged
  call nc,ERASE1
  jr LINLOOP     ; after BS-SPACE-BS

; DEL: if nonempty, decrement LINCNT and
; LINPTR and echo the removed byte
; through ECHOCHAR. Old buffer storage
; remains. Empty input is unchanged.

LINDEL:
  call LINDROP   ; C: empty, unchanged
  ld c,(hl)      ; removed byte to echo
  call nc,ECHOCHAR
  jr TOLINLP     ; after its echo

; ^C: ignore it on a nonempty line. At
; the start, store CTRLC through LINPTR,
; echo literal ^C and enter CHDROP to
; drop the rest of the line before warm
; boot.

LINABRT:
  ld a,(LINCNT)  ; start-only abort
  or a
  jr nz,TOLINLP  ; nonempty: ignore ^C

  ld hl,(LINPTR)
  ld (hl),CTRLC
  ld c,'^'       ; literal ^C display
  call ECHOCHAR
  ld c,'C'
  call ECHOCHAR
  jp CHDROP      ; drop the rest, warm
                 ; boot

; ^E: send CR/LF through ECHOONE and
; continue the same logical line. Store
; no byte and leave its count unchanged.

LINEOL:
  ld c,CR
  call ECHOONE   ; display newline
  ld c,LF
  call ECHOONE

TOLINLP:
  jp LINLOOP

; ^U: set LINCNT=0 and LINPTR=(PARAM)+2
; then fall into ^R, which prints #, CR,
; LF and retypes the now empty line.
; Old character bytes remain.

LINCTU:
  xor a
  ld (LINCNT),a
  ld hl,(PARAM)
  inc hl         ; skip max/count bytes
  inc hl
  ld (LINPTR),hl

; ^R: print #, CR, LF and re-echo LINCNT
; bytes from the buffer at (PARAM)+2.
; Keep LINCNT/LINPTR unchanged and
; resume input.

LINRETY:
  ld c,'#'       ; mark retyped line
  call ECHOONE
  ld c,CR        ; new display line
  call ECHOONE
  ld c,LF
  call ECHOONE
  ld hl,(PARAM)
  inc hl         ; skip max/count bytes
  inc hl
  ld a,(LINCNT)  ; retype byte count
  or a
  jr z,RETYX     ; nothing to retype
  ld b,a

RETYLP:
  ld c,(hl)
  push bc        ; save loop count
  push hl        ; save scan pointer
  call ECHOCHAR  ; echo byte, expand TAB
  pop hl
  pop bc
  inc hl
  djnz RETYLP    ; restored byte count

RETYX:
  jr TOLINLP     ; resume input

; ^X: call LINERASE to clear logical
; input and emit one ERASE1 sequence per
; counted byte, then resume input.
; Buffer bytes are not wiped.

LINCLEAR:
  call LINERASE
  jr TOLINLP

; For each byte counted by LINCNT call
; ERASE1 and decrement LINCNT/LINPTR.
; Return with count 0 and the pointer
; rewound by the original count. At
; count 0 leave LINPTR unchanged.
; Also used by history HRSHOW. Clobbers
; A, C, HL and BIOS-output clobbers. Old
; buffer bytes remain.

LINERASE:
  call LINDROP
  ret c          ; zero: all erased
  call ERASE1    ; BS-SPACE-BS once
  jr LINERASE

; Drop the last byte: decrement LINCNT
; and LINPTR. Carry and nothing changed
; when the line is empty. HL=LINPTR
; either way. Changes AF/HL.

LINDROP:
  ld hl,(LINPTR)
  ld a,(LINCNT)
  sub 1          ; carry only from 0
  ret c          ; empty
  ld (LINCNT),a
  dec hl         ; back over the byte
  ld (LINPTR),hl
  ret

; Echo completion key C and write LINCNT
; to buffer byte 1. Data begins at byte
; 2 and has no appended CR/NUL
; terminator.
; Clear HFLAG before calling the
; shell's HSTORE, with DE the data and B
; its count, for a nonempty line. Warm
; boot also clears HFLAG.
; Return zero. Capacity completion uses
; C=CR. The already-full path echoes its
; triggering key instead.

LINDONE:
  call ECHOCHAR  ; echo completion key
  ld hl,(PARAM)
  inc hl
  ld a,(LINCNT)
  ld (hl),a
  inc hl         ; DE: data, B: count
  ex de,hl
  ld b,a
  ld hl,HFLAG    ; one-shot history gate
  ld a,(hl)      ; FFh prompt, 0 program
  ld (hl),0
  and b          ; prompt with data
  jr z,LINDN1    ; nothing to store
  call hstStore  ; DE: data, B: count

LINDN1:
  xor a
  ret

; Erase the line and show the history's
; zero-ended line at HL in its place.

LINHR:
  push hl        ; the zero-ended line
  call LINERASE
  pop hl

; Copy the history's line into the
; buffer and echo it, until its zero or
; the buffer is full. It is read in
; place in HistRing, so each step wraps
; through hstNext.

LINHC:
  ld a,(hl)
  or a
  jp z,LINLOOP   ; the line's end
  ld c,a         ; C: the byte to store
  ld de,(LINMAX)
  ld a,e         ; E=LINMAX, D=LINCNT
  cp d
  jp z,LINLOOP   ; full
  push hl        ; the history's line
  call lineAdd   ; store and echo C
  pop hl
  call hstNext   ; its next byte
  jr LINHC

; Consume a terminal key without
; inserting its escape bytes. Plain up
; and down use shell prompt history.
; Other navigation is ignored.
; CSI and SS3 share the
; final-byte range. A control key ends
; an incomplete sequence through its
; normal line-editing handler.
; A lone Escape has no effect. Its next
; ordinary byte is processed normally,
; except [ or O begins a sequence.
; No extra call frame or saved state.

LINESC:
  call GETCHAR
  cp '['
  jr z,LINCSI
  cp 'O'
  jp nz,LINKEY

LINCSI:
  call GETCHAR
  cp 'A'         ; plain up: older
  jr z,LINUP
  cp 'B'         ; plain down: newer
  jr z,LINDOWN
  jr LINCSCK

LINCSIN:
  call GETCHAR   ; no history modifiers

LINCSCK:
  cp $1B         ; restart the prefix
  jr z,LINESC
  cp SPACE       ; control: normal edit
  jp c,LINKEY
  cp $40         ; parameters/intermediates
  jr c,LINCSIN
  cp $7F         ; DEL/high byte: normal
  jp nc,LINKEY
  jp LINLOOP     ; final consumed

LINUP:
  ld c,CTRLW     ; existing older action
  jr LINARH

LINDOWN:
  ld c,CTRLN     ; existing newer action

LINARH:
  ld a,(HFLAG)   ; shell prompt only
  or a
  jp z,LINLOOP   ; program or bare CCP
  jp LINHIST     ; no additional frame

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
