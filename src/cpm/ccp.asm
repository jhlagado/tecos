; Portable CP/M Console Command
; Processor, CP/M 2.2 interface profile.
;
; This is an independent implementation
; against the public CP/M interfaces and
; reviewed black-box CCP fixtures.
;
; Tecos ROM-resident adaptation (see
; PROVENANCE.md). The code and text are
; in ROM; the command buffers, scratch
; FCBs and stack are in src/ram.asm. The
; transient ceiling is the page of the
; BDOS entry jump (the byte at 0007h),
; rather than the CCP origin.

CCPBAS:

BDOS EQU $0005
WBOOT EQU $0000
CURDSK EQU $0004
FCBONE EQU $005C
FCBTWO EQU $006C
CMDTAIL EQU $0080
TPA EQU $0100
MN3ORG EQU $4000 ; an MN3 file's load
MN3STK EQU $0880 ; and its stack top

; RCFAIL=FF00h: this CCP's chosen
; failure code in function 108's shared
; slot.

RCFAIL EQU 255*256

; Enter on cold/warm boot with C holding
; page zero's drive byte: only its low
; nibble is read. Use stack CSTKTOP.
; Validate the drive through
; MAXDRV/DRVIDX and fall back to A when
; unavailable. Save BOOTDRV, set
; one-shot WRFLAG for BDOS 13's
; dirty/checksum reset, call STBOOT and
; select non-A BOOTDRV with function 14.
; The user number is 0: warm boot
; cleared it with the BDOS's state.
; Returned reset/selection errors stay
; in the retry console. Join STARTED
; only with valid disk defaults. This
; entry does not return.

CCPENT:
  ld sp,CSTKTOP
  ld a,c
  and $0F        ; saved drive nibble
  cp MAXDRV
  jr nc,CCPDA    ; invalid drive -> A
  ld e,a
  ld d,0
  ld hl,DRVIDX   ; drive-to-volume index
  add hl,de
  ld a,(hl)      ; 0: no mounted volume
  or a
  ld a,e         ; LD keeps flags
  jr nz,CCPDR

CCPDA:
  xor a

CCPDR:

  ld (BOOTDRV),a
  ld hl,WRFLAG   ; dirty/checksum reset
  ld (hl),$FF    ; one-shot WRFLAG
  ld a,$FF
  ld (ERRMODE),a ; bootstrap errors return

CCPRST:
  ld c,13        ; 13: reset disks
  call BDOS
  inc a          ; FFh: reset failed
  jr z,CCPRERR
  xor a
  ld (ERRMODE),a ; normal startup policy
  call STBOOT    ; once after cold boot
  ld a,(BOOTDRV)
  or a
  jr z,CCPRDY    ; A already selected
  ld e,a
  ld a,$FF
  ld (ERRMODE),a ; selection can fail too
  ld c,14        ; 14: restore drive
  call BDOS
  inc a
  jr nz,CCPRDY

; No normal command, shell LINE or
; program starts after a failed login.
; Discard only command continuation and
; all login bits, not dirty data.
; A buffered cold startup stays pending
; until saved-drive selection succeeds.
; APIs 9/1 need no default disk pointers
; and keep their normal hook/reentry and
; maintenance rules. No SDINIT here.

CCPRERR:
  ld hl,0
  ld (LOGINV),hl
  ld (WARMV),hl
  ld a,2
  ld (CHPOS),a
  ld de,RSTERR
  call PUTSTR

CCPRKEY:
  ld c,1
  call BDOS
  cp CR          ; LF/other keys don't retry
  jr nz,CCPRKEY
  jr CCPRST      ; nonrecursive explicit retry

CCPRDY:
  xor a
  ld (ERRMODE),a ; ordinary command policy

; Once each warm boot: if the lowest
; resident's execution record has state
; bit 2, set by the service before its
; exit, clear the bit and remove the
; service as UNLOAD does. A refusal
; leaves it installed, the bit clear.

  ld a,(SVCHEAD)
  ld h,a         ; none: page zero,
  call EXMAG     ; 0019h zero at warm
                 ; boot, so no record
  jr nz,STARTED  ; no execution record
  inc l          ; the state byte
  bit 2,(hl)     ; remove at warm boot?
  res 2,(hl)     ; RES keeps Z
  call nz,SVCUNL

; Print CRLFMSG before joining MAINLOOP,
; but on the LCD console not at column 0
; of a blank row, so no blank row costs
; one of its four. TN_FRESH's bit, STPOS
; bit 4, skips the new row once and is
; cleared here. Some completion paths
; enter MAINLOOP directly.

STARTED:
  ld hl,STPOS
  bit 4,(hl)     ; screen just cleared?
  res 4,(hl)     ; RES keeps Z
  jr nz,MAINLOOP ; the prompt's row
  bit 1,(hl)     ; interactive return?
  jr z,mlBreak
  ld a,(CHPOS)
  rrca           ; submitted a line?
  jr c,MAINLOOP  ; dispatch owns CRLF

mlBreak:
  call LCDMINE   ; the LCD the console,
  call z,LCFRESH ; on a fresh row:
  jr z,MAINLOOP  ; no new line

STCRLF:
  ld de,CRLFMSG
  call PUTSTR

; Resume the ROM queue.

MAINLOOP:
  ld sp,CSTKTOP  ; discard leftover
                 ; stack

MLREAD:

; Each line's output starts a new page.

  ld hl,0
  ld (PgLine),hl
  call SAVEDRV   ; the drive, at 0004h
  jp tsQueue

mlPrompt:
  ld a,(CURDSK)
  ld e,a
  call drvVol
  ld e,'>'
  jp PUTCHAR

mlInput:
  call mlPrompt
  ld a,$FF
  ld (HFLAG),a
  ld de,CMDBUF
  ld c,10
  call BDOS
  jr MLGOT

; The zero-ended text at HL. Returns HL
; at the zero.

PUTZ:
  ld a,(hl)
  or a
  ret z
  ld e,a
  call PUTCHAR   ; keeps HL
  inc hl
  jr PUTZ

; End the counted line with a zero.

MLGOT:
  ld hl,CMDLEN
  ld e,(hl)
  ld d,0
  inc hl
  add hl,de
  ld (hl),d
  jp tsTyped

MLSKIP:
  call SKIPSP
  or a
  jr z,TOSTART   ; an empty line

; Fold a..z to upper case, clear
; PRGCODE and take a lone A:..P: as a
; drive change. Other lines enter
; NOTDRIVE. ECHO and PAUSE, the first
; two words in KEYTAB, keep their
; text's case.

MLTAKE:
  ld (ARGSTRT),hl
  ld (CMDSTRT),hl
  ld c,SPACE+1   ; the first word
  call MLFOLD
  push hl
  ld de,KEYTAB   ; ECHO?
  call ISCMD
  jr z,MLTK2
  ld de,KEYTAB+7 ; PAUSE?
  call ISCMD

MLTK2:
  pop hl
  ld c,1         ; the rest, to the zero
  call nz,MLFOLD
  jr MLTK3

; Fold a..z from HL up to a byte below
; C. Returns HL there.

MLFOLD:
  ld a,(hl)
  cp c
  ret c          ; the end
  cp 'a'
  jr c,MLTKN     ; below ASCII a
  cp 'z'+1
  jr nc,MLTKN    ; above ASCII z
  and $DF        ; ASCII uppercase
  ld (hl),a

MLTKN:
  inc hl
  jr MLFOLD

MLTK3:
  ld hl,0        ; new command success
  ld (PRGCODE),hl
  ld hl,(ARGSTRT)
  ld a,(hl)
  sub 'A'
  cp 16          ; A..P?
  jr nc,NOTDRIVE
  ld b,a         ; possible drive 0..15
  inc hl
  ld a,(hl)
  cp ':'

  jr nz,NOTDRIVE
  inc hl
  call SKIPSP    ; drive-only suffix
  or a           ; A: the next byte

  jr nz,NOTDRIVE
  call VFLUSH    ; write-behind moves
  ld a,b
  ld (BOOTDRV),a
  ld e,a
  ld c,14        ; 14: select drive
  call BDOS
  call SAVEDRV   ; save selected drive

TOSTART:
  jp STARTED

; Put the BDOS back in user area 0 and
; save the prompt's drive at 0004h. A
; service's INIT or REMOVE returns here
; with no warm boot, so the area is
; cleared directly. BDOS
; 25 gives the drive, stored whole: the
; user nibble is zero. Return the drive
; in A. BC/DE/HL/F may change.

SAVEDRV:
  xor a
  ld (USERNO),a  ; the prompt's area 0
  ld c,25        ; 25: logical default
  call BDOS
  ld (CURDSK),a  ; drive, user nibble 0
  ret

; Dispatch the uppercased zero-ended
; piece at (ARGSTRT). Print a newline,
; set CMDSTRT through CMDSKIP, parse the
; first word into CMDFCB and retain the
; argument delimiter in ARGSTRT.
; Walk KEYTAB word/zero/address entries
; with ISCMD. Tail-jump a matching
; handler, which reads ARGSTRT. On
; mismatch skip only the remaining
; keyword suffix, zero and handler word.
; Table end requires an unambiguous file
; name before SVC/COM dispatch.

NOTDRIVE:
  call tsTools   ; before output CRLF
  ld de,CRLFMSG  ; command output
                 ; newline
  call PUTSTR

  ld hl,(ARGSTRT)
  call CMDSKIP   ; diagnostic word start
  call CMDPARSE  ; first word -> CMDFCB

  ld (ARGSTRT),hl
  ld de,KEYTAB   ; word/zero/handler

KEYNXT:
  call ISCMD     ; DE=keyword mismatch
  ex de,hl       ; HL=remaining suffix
  jr nz,KEYSK    ; skip unmatched suffix
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  jp (hl)        ; handler reads ARGSTRT

KEYSK:
  ld a,(hl)      ; skip through keyword
                 ; 0
  inc hl
  or a
  jr nz,KEYSK
  inc hl         ; skip handler word
  inc hl
  ex de,hl       ; DE=next keyword
  ld a,(de)
  or a
  jr nz,KEYNXT   ; zero ends KEYTAB
  ld de,CMDFCB
  call UNAMBIG   ; reject empty/wildcard
  jp c,BADCMD

; Exact type SVC enters the loader's
; SVCRUN: it enters a service that is
; in, or installs the file, read as a
; COM is, from A: too when no drive is
; named (SVCGO's FINDCOM). CMDCOM
; checks every other explicit type
; before loading application memory.

  ld de,VDPFCB+9 ; SVC
  call typeIs
  jr nz,CMDCOM
  jp SVCRUN

; A bare name with no file staged
; (SVCRC=4) is NAME.MN3, found as a COM
; is, or else NAME.CMD, a script. The
; word is parsed again for each, since
; a search may have moved its drive to
; A.
; A failed install is quiet only for a
; startup line (STFLAG nonzero) with
; SVCRC=1 and SVCRA=TN_ENODV: INIT found
; no device. PRGCODE stays 0, so a
; following & piece runs. Typed input
; and other failures enter BADCMD.

SVCFAIL:
  ld a,(SVCRC)
  cp 4
  jr nz,SVCF1    ; a file was staged
  ld hl,(CMDSTRT)
  call CMDPARSE  ; the word again
  ld a,(CMDFCB+9)
  cp SPACE
  jp nz,BADCMD   ; NAME.SVC: refused
  ld hl,Mn3Type
  call typeSet
  call openCmd
  jr nc,mn3Load
  ld hl,(CMDSTRT)
  call CMDPARSE  ; no MN3: once more
  ld hl,STFCB+9  ; CMD
  call typeSet

; CMDFCB names NAME.CMD: open it as the
; script, its lines typed. Refused while
; a script is open, or with no file. A
; name with no drive is read from the
; current one, named, so a drive change
; in the script leaves its next record
; on its own drive. Nothing is printed.

CMDSCR:
  ld a,(SOPEN)
  or a
  jp nz,BADCMD   ; one already open
  ld hl,CMDFCB
  ld a,(hl)
  or a
  jr nz,CMDS1    ; a drive named
  ld a,(CURDSK)
  and $0F
  inc a          ; A: is 1
  ld (hl),a

CMDS1:
  xor a          ; typed origin
  call SCROPEN
  jp c,BADCMD    ; no file
  jp MAINLOOP    ; no CRLF before it

SVCF1:
  ld hl,(SVCRC)  ; L=status, H=INIT A
  ld a,(STFLAG)  ; startup-line flag
  and h          ; startup gates INIT A
  xor TN_ENODV   ; compare absent-device
  dec l          ; require SVCRC=1
  or l           ; both conditions zero
  jp nz,BADCMD

  jp STARTED     ; normal newline entry

; Load a COM image. A blank type tries
; COM and SVC, then MN3 and CMD in
; SVCFAIL. Type CMD opens the script and
; type MN3 runs a MON-3 program. Reject
; other explicit types before LOADCOM
; changes memory. The parser left-aligns
; and pads the type.
; Call LOADCOM on the named/default
; drive. Carry clear enters CMDRUN.
; Carry/NZ rejects unloadable input.
; Carry/Z, no such file, retries on A
; only for an unqualified name when
; PZDU's drive is not A.

CMDCOM:
  ld a,(CMDFCB+9)
  cp SPACE
  jr z,COMBARE   ; search bare names
  ld de,STFCB+9  ; CMD
  call typeIs
  jr z,CMDSCR
  ld de,TsName+8 ; COM
  call typeIs
  jr z,COMTYPE
  ld de,Mn3Type
  call typeIs
  jp nz,BADCMD

; An MN3 file is a MON-3 program: raw
; code for 4000h, entered at its first
; byte. It is found as a COM file is and
; runs under the resident MON3 service,
; whose first entry installs RST 10h.
; Without the service, or if RST 10h is
; another program's, the reply is MON3?.
; An empty file is refused. Services
; stay above SVCFLOOR, past 4000h.

  call openCmd
mn3Load:         ; carry clear: open
  ld hl,MN3ORG
  call nc,LOADLOOP
  jp c,BADCMD    ; absent or too big
  ld hl,(LOADTOP)
  ld a,h
  sub HIGH(MN3ORG)
  or l
  jp z,BADCMD    ; nothing loaded
  call PREPPAGE  ; arguments/FCBs/DMA
  ld a,(CMDFCB)
  ld (PZLDRV),a  ; the program's drive
  ld de,Mon3Name
  ld bc,1*256+TN_FIND
  call TEC_SVC
  call nc,VHLJP  ; activate MON-3
  jr c,noMon3

; MON-3's stack, with a return to warm
; boot, which takes RST 10h away again.

  ld sp,MN3STK
  ld hl,WBOOT
  push hl
  ld h,HIGH(MN3ORG)
  jp (hl)

noMon3:
  ld hl,Mon3Name
  jp BADLOOP     ; prints up to a space

Mn3Type:  DB    "MN3"
Mon3Name: DB    "MON3    "

COMTYPE:
  call SETCOM
  call FINDCOM
  jp c,BADCMD
  jr CMDRUN

; A name without a dot tries COM before
; SVC. Keep its original drive because
; FINDCOM may retry on A. A failed COM
; read must not fall through to SVC.

COMBARE:
  ld hl,(CMDSTRT)

CBDOT:
  ld a,(hl)
  cp '.'
  jr z,COMTYPE   ; trailing dot: COM only
  or a
  jr z,CBLOOK
  cp SPACE
  jr z,CBLOOK
  inc hl
  jr CBDOT

CBLOOK:
  ld a,(CMDFCB)
  push af
  call SETCOM
  call FINDCOM
  pop bc         ; B = original drive
  jr nc,CMDRUN
  jp nz,BADCMD   ; found but unloadable
  ld a,b
  ld (CMDFCB),a
  ld hl,VDPFCB+9 ; SVC
  call typeSet
  jp SVCRUN

SETCOM:
  ld hl,TsName+8 ; COM
typeSet:
  ld de,CMDFCB+9
  ld bc,3
  ldir
  ret

typeIs:
  ld hl,CMDFCB+9
  ld b,3
  jp tsMatch

; COM lookup keeps the established
; current-drive then A policy. Carry/Z
; means absent. Carry/NZ means a found
; file failed loading. No later type
; may hide that failure.

openCmd:
  call DOSSEQ    ; open CMDFCB
  DB 15
  inc a
  jr z,.miss
  or a           ; found, carry clear
  ret
.miss:
  ld hl,CMDFCB
  ld a,(hl)
  or a
  jr nz,COMNONE  ; explicit drive
  ld a,(PZDU)
  or a
  jr z,COMNONE   ; already on A
  inc (hl)       ; retry on A
  jr openCmd

COMNONE:
  xor a
  scf
  ret

; After a successful load, PREPPAGE
; publishes argument FCBs, tail and
; default DMA. Copy CMDFCB's drive byte
; to PZLDRV (0=current, 1=A, etc). Set
; SP=CSTKTOP, push WBOOT and jump to
; TPA=0100h with A=STFLAG, FFh for a
; startup line and 0 otherwise. The
; normal final RET warm boots through
; 0000h. CMDRN1 takes another entry in
; HL: SVCENT enters a service's
; execution entry by it.

CMDRUN:
  ld hl,TPA      ; transient entry

CMDRN1:
  push hl        ; the entry
  call PREPPAGE  ; arguments/FCBs/DMA
  ld a,(CMDFCB)  ; source FCB drive byte
  ld (PZLDRV),a  ; publish loaded drive
  pop de         ; the entry
  ld hl,(CVSLOT) ; an armed launch
  ld a,h
  or l
  call nz,COMHOOK

; The transient's two-byte return word
; is outside default DMA (0080h..00FFh).
; CCPSTN=56 leaves 54 bytes below it
; before the stack base.

  ld sp,CSTKTOP
  ld hl,WBOOT    ; 0000h warm-boot hook
  push hl
  ex de,hl       ; HL = the entry
  ld a,(STFLAG)  ; FFh: a startup line
  jp (hl)        ; transient or service

; Locate an argument for
; parsing/diagnostics. ARGSKIP loads
; HL=(ARGSTRT). CMDSKIP starts at input
; HL. Skip literal SPACE, save the
; pointer in CMDSTRT and return A=first
; byte, HL at it, Z at zero.

ARGSKIP:
  ld hl,(ARGSTRT)

CMDSKIP:
  call SKIPSP

  ld (CMDSTRT),hl
  or a           ; Z at end
  ret

; Call BDOS function n, the byte after
; the CALL, on CMDFCB, and return past
; that byte. Returned values follow
; BDOS, including A=L and B=H.
; READSRC's terminal CALL/byte/RET holds
; one extra return word.

DOSSEQ:
  ex (sp),hl
  ld c,(hl)
  inc hl
  ex (sp),hl
  ld de,CMDFCB
  jp BDOS

; Require only literal spaces after
; input HL. Return at zero. Otherwise
; enter BADCMD. Preserve B: SKIPSP uses
; A/HL only.

ENDCHK:
  call SKIPSP
  or a
  ret z          ; zero: no extra word
  jr BADCMD

; Parse a reference from HL into
; CMDFCB through PARSEFCB. If PARSEFCB
; returns carry, enter BADCMD. Otherwise
; return with HL at the delimiter.
; Empty/ambiguous names need separate
; UNAMBIG validation.

CMDPARSE:
  ld de,CMDFCB

  call PARSEFCB
  ret nc         ; valid parse

; Report the offending word from
; (CMDSTRT) up to SPACE or zero, append
; ? and fall into ERRGO with CRLFMSG.
; PUTCHAR preserves traversal HL. ERRGO
; records failure in PRGCODE.

BADCMD:

  ld hl,(CMDSTRT)

BADLOOP:
  ld a,(hl)
  or a
  jr z,BADEND    ; zero ends diagnostic
  cp SPACE
  jr z,BADEND    ; space ends diagnostic
  ld e,a
  call PUTCHAR   ; PUTCHAR keeps HL
  inc hl
  jr BADLOOP

BADEND:
  ld e,'?'       ; append question mark
  call PUTCHAR
  ld de,CRLFMSG  ; newline message

; ERRGO sets PRGCODE=RCFAIL (FF00h), so
; the shell skips a following & piece.
; PRTGO prints the
; dollar-ended message at DE and joins
; STARTED without itself changing
; PRGCODE.

ERRGO:
  ld hl,RCFAIL

  ld (PRGCODE),hl

PRTGO:
  call PUTSTR    ; dollar-ended message
  jp STARTED

; Load CMDFCB through public BDOS
; FCB/DMA calls. Open with function 15:
; Classify FFh open as carry/Z without
; inspecting H. Other results start at
; 0100h.
; Read 128-byte records through READSRC,
; saving the destination pointer. Stop
; at the page-aligned BDOS ceiling from
; 0007h. LOADLIM probes in scratch.
; Nonzero read status enters LOADEND.
; Success publishes LOADTOP through
; LOADOK. Changes BC/DE/HL. A/flags
; follow the result path.

FINDCOM:
  call openCmd
  ret c
  call tsSelect  ; may arm and leave
  jr loadBody

LOADCOM:
  call openCmd
  ret c
loadBody:
  ld hl,TPA      ; TPA first record

LOADLOOP:

  ld a,(PZBDOS+2)
  cp h
  jr z,LOADLIM   ; at ceiling: probe
  push hl        ; keep destination
  ex de,hl       ; DMA destination
  call READSRC   ; set DMA, then read
  pop hl
  or a
  jr nz,LOADEND  ; nonzero read result
  ld de,128
  add hl,de
  jr LOADLOOP

; At the exclusive load ceiling, read
; once into LOADBUF while preserving HL,
; then fall into LOADEND's test. Code 1
; is EOF: LOADOK. Otherwise LOADBAD
; returns carry/NZ: 0 is an extra record
; and other values are read errors. No
; probe data reaches the resident
; ceiling.

LOADLIM:
  push hl        ; keep exclusive
                 ; ceiling
  ld de,LOADBUF  ; probe in LOADBUF
  call READSRC
  pop hl

; Classify a nonzero read result before
; the ceiling: code 1 enters LOADOK,
; otherwise enter LOADBAD. HL is the
; next-record address, preserved around
; READSRC.

LOADEND:
  cp 1
  jr nz,LOADBAD  ; non-EOF read error

; Publish HL as LOADTOP, the
; record-rounded exclusive end (0100h
; for empty input), before requesting
; BDOS 16 close. Its ordinary result is
; unchecked. Return A=close's code with
; carry clear and Z from A. Nonlocal
; aborts do not take that return.

LOADOK:

  ld (LOADTOP),hl
  call DOSSEQ    ; inline close
                 ; descriptor
  DB 16          ; 16: CMDFCB
  or a           ; ignore close result
  ret

; COMVEC's callback, for entry 0100h
; only, with HL=0100h, DE=LOADTOP,
; BC=CMDFCB and A=the loading user. A
; return leaves the launch to the CCP;
; an owner never returns.

COMHOOK:
  ld a,d
  dec a
  or e
  ret nz         ; a service's entry
  push bc
  push de
  call COMHID
  pop de
  pop bc
  ret

COMHID:
  push hl        ; the callback
  ld hl,TPA
  ld de,(LOADTOP)
  ld bc,CMDFCB
  ld a,(USERNO)
  ret

; Return a non-EOF read failure: input
; NZ comes from LOADEND's CP 1. SCF sets
; carry and keeps NZ, suppressing
; CMDCOM's missing-file fallback.

LOADBAD:
  scf
  ret

; Read the source record into DMA
; address DE. BDOS 26 sets DMA. DOSSEQ
; descriptor 40 selects BDOS 20 on
; CMDFCB. Its decode preserves A/B/HL
; only until BDOS dispatch.
; Ordinary return A: 0 read, 1 EOF or
; another result. BDOS result
; registers/clobbers apply. Each call
; holds its return word above READSRC's
; caller word.

READSRC:
  ld c,26        ; 26: DMA from DE
  call BDOS
  call DOSSEQ    ; inline read
                 ; descriptor
  DB 20          ; 20: CMDFCB
  ret

%INCLUDE "ccpts.asm"
