; SHELL.SVC: the resident shell. It
; takes the prompt through the ROM's
; shell hook and holds what the minimal
; ROM CCP leaves out: lines of pieces
; joined by ! and &, .CMD scripts, the
; rest of STARTUP.CMD, COPY, DEL,
; SERVICES, CD's script guard, DIR with
; sizes, ECHO and PAUSE. The ROM gives
; it the pager, CLS and
; the prompt's volume (ABI 5.6). Every
; other piece goes back to the ROM to
; run. The hook's contract,
; the .CMD rules and the separators are
; set out in docs/shell.md.

%INCLUDE "../src/abi.inc"

BDOS EQU $0005
CURDSK EQU $0004
FCBONE EQU $005C
DEFDMA EQU $0080
CR EQU 13
LF EQU 10
TAB EQU 9
SPACE EQU 32
CTRLN EQU 14
QUERY EQU 65535  ; BDOS 108: the code
FAILCODE EQU 255*256

  ORG $0100

; Removable format-4 header, no deps.
; The writer fills INIT, REMOVE, size
; and relocation. XTRA bytes of extra
; RAM follow the image. Declared stack
; use: none on the BDOS's, BIOS's or
; CCP's: LINE moves at once to the
; shell's own stack, and the ROM keeps
; the pager.

HDR: DB 'D',SVCFMT,0,1
  DW 0,0,XTRA,0
  DB 0,0,0
  DW 0
  DB "SHELL   "

; The execution record, version 1. Its
; entry is an offset from HDR, here 41:
; the JP below. State bit 1 asks the
; CCP to enter the shell when it
; installs; INIT sets bit 0, ready.

EXREC: DB "EX",1
EXRDY: DB 2
  DW 41
EXNAM: DS 8,' '
  DB 0,1

ENTRY0:
  jr ENTRY

; The hook's table, one word, LINE: the
; ROM pages itself from ABI 5.6. It lies in the
; first page.

TABLE: DW LINE

; SHELL's registry record, version 1:
; its table's first word is EDIT, the
; line editor, for any program.

SHREC: DW 0
  DB "SHELL   ",1
  DW SHETAB

SHETAB: DW EDIT

; BC points at the eight-byte name the
; loader read the file by, the FCB's
; drive the byte before it. Refuse a
; ROM without the ABI 6 service jump. Keep the
; name in the record, and the drive and
; user for the overlay, clear the extra
; RAM and set ready last. Returns no
; records: HL=SHREC, A=0, NC. Clobbers BC
; and DE.

INIT:
  ld a,(ABIMAJ)
  cp 6
  ld a,TN_EBAD
  scf
  ret nz         ; no ABI 6 service jump
  push bc        ; the name
  ld e,$FF
  ld c,32        ; 32: the user
  call BDOS
  pop hl         ; HL = the name
  push af
  dec hl
  ld a,(hl)      ; the FCB's drive
  inc hl
  or a
  jr nz,IN1      ; a drive named
  ld a,(CURDSK)  ; none: the current
  and $0F
  inc a          ; from 1

IN1:
  push af
  ld de,EXNAM    ; the record's name
  ld bc,8        ; into the record
  ldir
  ld hl,VARS     ; state and buffers
  ld de,VARS+1   ; a byte at a time
  ld bc,CLRLEN
  ld (hl),0      ; all zero
  ldir
  pop af
  ld (OVDRV),a   ; the file's drive
  pop af
  ld (OVUSR),a   ; and its user
  ld hl,EXRDY
  set 0,(hl)     ; ready, bit 1 kept
  ld hl,SHREC    ; the editor's record
  xor a          ; A=0 and NC
  ret            ; to the loader

; Not ready, then give the hook back,
; but only if this shell holds it:
; TN_SHELL returns the holder, and when
; that is another shell its table is
; put back. The table kept from the
; first claim goes to the hook only in
; place of this shell's own. Returns
; A=0, NC. Clobbers BC, DE and HL.

REMOVE:
  ld hl,EXRDY
  res 0,(hl)     ; not ready first
  ld hl,(PREV)   ; the table it replaced
  ld c,TN_SHELL  ; HL = the old table
  call TEC_SVC   ; HL = the holder
  jr c,RM1       ; refused: leave it
  ld de,TABLE
  or a           ; compare the holder
  sbc hl,de
  jr z,RM1       ; it was this shell
  add hl,de      ; another's table
  ld c,TN_SHELL
  call TEC_SVC   ; put it back

RM1:
  xor a          ; done, NC
  ret

; The execution entry, from the CCP as
; a transient: A=FFh from the startup
; line, else 0. Claim the hook; RET
; warm boots, and the next prompt is
; this shell's. Only the first entry
; keeps the table it replaced, and only
; the first from the startup line reads
; the rest of STARTUP.CMD. A later
; entry takes the hook back from any
; later shell and changes nothing else.

ENTRY:
  ld b,a         ; the line's origin
  ld hl,TABLE    ; this shell's table
  ld c,TN_SHELL
  call TEC_SVC   ; HL = the old table
  ret c
  ld a,(CLAIMD)  ; the first claim?
  or a
  ret nz         ; not the first entry
  inc a          ; A = 1
  ld (CLAIMD),a  ; claimed once
  ld (PREV),hl   ; kept for REMOVE
  ld a,b         ; FFh: startup
  inc a
  ret nz         ; typed: no startup
  dec a
  ld (STSKIP),a  ; read the rest next
  ret

; LINE, called by the ROM at each
; prompt on the CCP's stack. A = the
; ROM's flags: bit 0 a function 47 line
; at DE, bit 1 the rest of the line
; dropped. DE = the ROM's 128-byte line
; buffer; B = the lowest owner's page
; and C the stub's. Take the shell's
; own stack, then write the next piece
; at DE, zero-ended, and return A = its
; origin, FFh for a line of STARTUP.CMD
; so that its quiet paths hold. The
; shell's own built-ins run here and
; return an empty line.

LINE:
  ld (SAVSP),sp  ; the CCP's stack
  ld sp,STKTOP   ; the shell's stack
  ld (OUTP),de
  ld (OWNPG),bc  ; C stub, B lowest
  bit 1,a        ; dropped?
  call nz,SPEND  ; the rest is dropped

; A function 47 line replaces the line
; in hand. Its pieces run as a typed
; line's, its first unconditionally.

LN1:
  rrca           ; bit 0 to carry
  jr nc,LN2      ; no function 47 line
  ld hl,(OUTP)
  ld de,LTXT
  ld bc,127      ; the line, bounded
  ldir
  xor a
  ld (de),a      ; zero-ended
  ld (LORG),a    ; typed origin
  ld hl,LTXT     ; its start
  call LEAD      ; its first piece
  jr z,NEXT      ; nothing in it
  ld (LPOS),hl
  xor a          ; A = 0
  ld (LCOND),a   ; runs whatever

; The next piece of the line in hand. A
; piece after a run of & alone runs
; only if the last code is not a
; failure, FF00h to FFFEh; a skipped
; piece leaves the code as it is, so
; the next & tests the same code.

LN2:
  ld hl,(LPOS)
  ld a,h         ; 0 high: none
  or a
  jr z,NEXT      ; no line in hand
  ld a,(LCOND)
  or a
  jr z,LNRUN     ; after !: it runs
  push hl
  ld de,QUERY
  ld c,108       ; get the code
  call BDOS      ; HL = the last code
  ld a,h         ; FFh in the high
  inc a
  jr nz,LN3      ; high byte below FFh
  ld a,l         ; and FFh in the low
  inc a
  jr z,LN3       ; FFFFh: not a failure
  pop hl
  call SPLIT     ; skipped
  jr LN2         ; the next piece

LN3:
  pop hl         ; the piece's start

LNRUN:
  call SPLIT     ; the piece at PIECE
  call PROMPT    ; its prompt
  ld hl,(PIECE)
  call PUTZ      ; and its echo
  jp BUILTIN     ; run it

; The next line: the rest of the
; startup file, then a script, then the
; keyboard. A script's line is echoed
; whole after the prompt, and blank
; lines and lines of only blanks and !
; are passed over without an echo.

NEXT:
  call SPEND     ; no line in hand
  ld a,(STSKIP)  ; startup's rest due?
  or a
  call nz,STOPEN
  ld a,(SOPEN)   ; a script open?
  or a
  jr z,TYPED     ; no script open
  call SLINE     ; the script's next
  jr c,SEND      ; its end
  ld hl,LTXT
  call SKIPSB    ; anything there?
  jr z,NEXT      ; blanks and ! only
  call PROMPT
  ld hl,LTXT
  call PUTZ      ; echoed whole
  ld e,CR        ; CR after the echo
  call PUTC      ; as BDOS 10 ends one
  ld a,(SORG)
  ld (LORG),a    ; the script's origin
  ld hl,LTXT     ; its first piece
  jr FIRST

SEND:
  xor a
  ld (SOPEN),a   ; the script is done
  jr NEXT

; A typed line, through the shell's own
; editor: Left, Right, insert, delete,
; and Up and Down for its history.

TYPED:
  call PROMPT
  ld hl,127      ; LBUF's capacity,
  ld (LBUF),hl   ; empty
  xor a
  ld (HPOS),a

TYED:
  ld de,LBUF
  call EDIT
  cp $C1
  jr z,TYOLD     ; Up
  cp $C2
  jr z,TYNEW     ; Down
  ld e,CR
  cp e
  jp nz,0        ; ^C: warm boot
  call PUTC      ; CR, as BDOS 10 echoes
  ld hl,LBUF+1
  ld e,(hl)      ; the count
  ld d,0         ; DE = the count
  inc hl
  add hl,de
  ld (hl),d      ; zero-ended
  call TYKEEP
  xor a
  ld (LORG),a    ; typed origin
  ld hl,LTXT

; A line's first piece runs whatever
; the last line returned.

FIRST:
  call LEAD
  jp z,HAND0     ; an empty line
  call SPLIT
  jp BUILTIN

; Up and Down: the older or newer line
; from the history into LBUF, edited
; again. HPOS is the line shown: 0 the
; one being typed, 1 the newest.

TYOLD:
  ld a,(HPOS)
  inc a
  jr TYGET

TYNEW:
  ld a,(HPOS)
  or a
  jr z,TYED      ; none newer
  dec a

TYGET:
  ld (HPOS),a
  ld hl,HBUF
  ld b,a
  ld c,0         ; its count
  or a
  jr z,TYSET     ; 0: an empty line

TYSKIP:
  dec b
  jr z,TYFND     ; HL at line HPOS

TYS1:
  ld a,(hl)
  inc hl
  or a
  jr nz,TYS1
  jr TYSKIP

TYFND:
  ld a,(hl)
  or a
  jr nz,TYCOPY
  ld hl,HPOS     ; none that far:
  dec (hl)       ; as it was
  jr TYED

TYCOPY:
  ld de,LTXT

TYC1:
  ld a,(hl)
  or a
  jr z,TYSET
  ld (de),a
  inc hl
  inc de
  inc c
  jr TYC1

TYSET:
  ld a,c
  ld (LBUF+1),a
  jr TYED

; Keep the line in the history, unless
; empty or too long: E its count, D 0.
; The lines
; there move up by it and its zero, the
; oldest bytes dropping off the end, and
; it goes in first.

TYKEEP:
  ld a,e
  dec a
  cp HLEN-2
  ret nc         ; not kept
  or a           ; NC for SBC
  inc e          ; with its zero
  ld hl,HLAST
  sbc hl,de      ; the last byte kept
  push de
  ld a,HLEN
  sub e
  ld c,a
  ld b,0
  ld de,HLAST
  lddr
  pop bc
  ld hl,LTXT
  ld de,HBUF
  ldir
  ret

; A line's start: past blanks and !.
; Z at its end, else HL at its first
; piece. An & there would test the last
; line's code, so the line is refused,
; &WORD? with FF00h, and nothing of it
; runs.

LEAD:
  call SKIPSB    ; past blanks and !
  ret z          ; an empty line
  cp '&'
  ret nz         ; HL: the first piece
  ld (PIECE),hl
  call FOLD      ; as the ROM's words
  call SPEND     ; none of it runs
  call CRLF      ; after the line
  jp BADW

; Take the piece at HL, as typed, and
; end it at ! or at an & after a
; blank, a space or a tab. The piece
; ends before the blanks that come
; before its separator, so a tab there
; is not left on a name. The run of
; blanks, ! and & that follows is one
; separator: & alone makes the next
; piece conditional (LCOND nonzero),
; any ! makes it run. LPOS is the next
; piece, or 0 at the line's end. An &
; inside a word is text. Changes AF,
; BC, DE and HL.

SPLIT:
  ld (PIECE),hl  ; this piece
  ld d,h         ; DE: the piece's end
  ld e,l         ; none kept yet
  ld c,SPACE     ; as after a blank

SP1:
  ld a,(hl)
  or a
  jr z,SPEND     ; the line's end
  cp '!'         ; a !?
  jr z,SPSEP     ; ! always splits
  cp '&'         ; an & after a blank?
  jr nz,SP3
  ld b,a         ; keep the &
  ld a,c         ; the byte before it
  cp SPACE       ; after a space?
  jr z,SPAMP
  cp TAB         ; or a tab?
  ld a,b         ; the & again
  jr nz,SP3      ; no: it is text

SPAMP:
  ld a,b
  jr SPSEP       ; then it splits

SP3:
  ld c,a         ; the byte before next
  cp SPACE
  jr z,SP4       ; a blank leaves DE
  cp TAB
  jr z,SP4       ; so does a tab
  ld d,h
  ld e,l
  inc de         ; DE: past this byte

SP4:
  inc hl         ; on to the next byte
  jr SP1

SPSEP:
  ex de,hl
  ld (hl),0      ; the end, at DE
  ex de,hl
  inc hl         ; past the separator
  sub '!'        ; ! or & here
  ld b,a         ; 0 for !, else &

; The separator run: blanks, & and !.
; Any ! in it makes it unconditional.

SPRUN:
  ld a,(hl)      ; the run's next
  or a
  jr z,SPEND     ; separators at the end
  cp SPACE
  jr z,SPR1      ; a space
  cp TAB
  jr z,SPR1      ; a tab
  cp '&'         ; & is absorbed
  jr z,SPR1
  cp '!'         ; so is !
  jr nz,SPRE     ; the next piece
  ld b,0         ; ! makes it run

SPR1:
  inc hl
  jr SPRUN

SPRE:
  ld (LPOS),hl   ; the next piece
  ld a,b
  ld (LCOND),a   ; how it runs
  ret            ; LCOND 0: runs

SPEND:
  ld hl,0        ; no next piece
  ld (LPOS),hl   ; nothing follows
  ret

; COPY, DEL, SERVICES, CD, DIR, CLS,
; ECHO and PAUSE are the shell's (SHTAB
; holds each keyword, zero-ended, and
; its handler, entered with HL after the
; word). TYPE, ERA, REN, CON and UNLOAD
; are the ROM's: their entries hand the
; piece straight to it, so a script of
; the same name is never found. A first
; word of type CMD is a script. Only the first word is folded
; to match them, so ECHO keeps the
; text's case: the ROM folds the rest of
; a piece it is handed, and a handler
; folds what it reads.

BUILTIN:
  ld hl,(PIECE)
  call FOLDW     ; the word, upper case
  ld de,SHTAB

BI1:
  ld hl,(PIECE)  ; this piece's word

BI2:
  ld a,(de)      ; the keyword's byte
  or a
  jr z,BI4       ; the keyword's end
  cp (hl)
  jr nz,BI3      ; another word
  inc de         ; both match
  inc hl
  jr BI2

BI3:
  ld a,(de)      ; past the keyword
  inc de         ; the next byte
  or a
  jr nz,BI3
  inc de         ; past its handler
  inc de         ; the next keyword
  ld a,(de)
  or a
  jr nz,BI1      ; the next keyword
  jr SCRCHK      ; the table's end

BI4:
  ld a,(hl)
  or a           ; zero: the word ends
  jr z,BI5       ; the word ends here
  cp SPACE+1
  jr nc,BI3      ; a longer word

BI5:
  inc de
  ld a,(de)      ; the handler, low
  ld c,a
  inc de
  ld a,(de)      ; the handler, high
  ld b,a         ; BC = the handler
  push bc        ; run by the RET
  ret            ; HL after the word

; A first word of type CMD is a script:
; the name is parsed into CFCB, not
; SFCB, since a script may be open.
; Anything else goes to the ROM.

SCRCHK:
  ld hl,(PIECE)
  ld de,CFCB
  call PARSEFCB  ; the name in CFCB
  jp c,HAND      ; the ROM refuses it
  ld a,(CFCB+1)
  cp SPACE
  jp z,HAND      ; drive-only command
  ld a,(CFCB+9)
  cp SPACE
  jr z,SCRBARE
  ld hl,(CFCB+9)
  ld de,'M'*256+'C'
  or a
  sbc hl,de
  jp nz,HAND     ; not .CM?
  ld a,(CFCB+11)
  cp 'D'
  jp nz,HAND     ; not .CMD
  call CRLF      ; after the line
  jp CMDSCR

; Bare commands select COM, SVC then CMD.
; Only scripts are opened here. The ROM
; loads executables after HAND. Search
; uses DMA 0080h, which script reads
; already reload between lines.

SCRBARE:
  ld hl,(PIECE)

SBDOT:
  ld a,(hl)
  cp '.'
  jp z,HAND      ; explicit trailing dot
  or a
  jr z,SBLOOK
  cp SPACE
  jr z,SBLOOK
  inc hl
  jr SBDOT

SBLOOK:
  call UNAMBIG   ; no empty/wildcard name
  jp c,BADW
  call SETDMA
  ld hl,SBEXT
  call SBPROBE
  jp nz,HAND     ; COM on named/current
  ld a,(CFCB)
  or a
  jr nz,SBSVC    ; explicit drive
  ld a,(CURDSK)
  and $0F
  jr z,SBSVC     ; already on A
  ld a,1
  ld (CFCB),a
  call SBFIND    ; COM on A
  push af
  xor a
  ld (CFCB),a    ; restore default drive
  pop af
  jp nz,HAND

SBSVC:
  ld hl,SBEXT+3
  call SBPROBE
  jp nz,HAND     ; SVC before CMD
  call SBRES
  jp c,HAND      ; resident entry, no file
  ld hl,SBEXT+6
  call SBPROBE
  jp z,HAND      ; ROM reports missing
  call CRLF
  jp CMDSCR

SBPROBE:
  ld de,CFCB+9
  ld bc,3
  ldir

SBFIND:
  ld de,CFCB
  ld c,17        ; presence, no image load
  call BDOS
  inc a          ; FFh absent -> Z
  ret

; Ready execution records retain their
; names after the source file is gone.
; Check the same EX/version/state/name
; fields as the ROM. Carry delegates
; matches to SVCRUN, including ambiguity.
; No service entry is called here.

SBRES:
  ld a,(LOWPG)

SBRLOOP:
  or a
  ret z
  ld h,a
  ld l,25        ; execution record
  ld a,(hl)
  cp 'E'
  jr nz,SBRNEXT
  inc l
  ld a,(hl)
  cp 'X'
  jr nz,SBRNEXT
  inc l
  ld a,(hl)
  dec a          ; version 1
  jr nz,SBRNEXT
  inc l
  ld a,(hl)
  cpl
  and 3          ; ready and enter
  jr nz,SBRNEXT
  ld l,31        ; file name, eight bytes
  ld de,CFCB+1
  ld b,8

SBRCMP:
  ld a,(de)
  cp (hl)
  jr nz,SBRNEXT
  inc de
  inc l
  djnz SBRCMP
  scf
  ret

SBRNEXT:
  ld l,8         ; next resident owner
  ld a,(hl)
  jr SBRLOOP

SBEXT: DB "COMSVCCMD"

; Fold a..z to upper case from HL to
; the zero, or with FOLDW to the first
; blank. Changes AF, C and HL.

FOLD:
  ld c,1         ; stop at the zero
  jr FD0

FOLDW:
  ld c,SPACE+1   ; stop at a blank

FD0:
  ld a,(hl)
  cp c
  ret c          ; the end
  cp 'a'
  jr c,FD1       ; below 'a'
  cp 'z'+1
  jr nc,FD1      ; above 'z'
  and $DF        ; fold to upper case
  ld (hl),a

FD1:
  inc hl
  jr FD0

HAND0:
  ld (PIECE),hl

; Give the piece to the ROM to run:
; copy it to its buffer, restore the
; CCP's stack and return its origin.

HAND:
  ld hl,(PIECE)
  ld de,(OUTP)   ; DE = the ROM's

HC1:
  ld a,(hl)
  ld (de),a      ; copy a byte
  inc hl
  inc de
  or a
  jr nz,HC1      ; to the zero, copied
  jr BACK        ; to the ROM

; DEL is ERA by another name: the ROM
; runs it.

CMDDEL:
  ld hl,(PIECE)
  ld (hl),'E'    ; rewrite the word
  inc hl
  ld (hl),'R'
  inc hl
  ld (hl),'A'    ; DEL becomes ERA
  jr HAND

; A built-in's refusal: the word at
; PIECE up to a blank, then ?, as the
; ROM refuses a command.

BADW:
  ld hl,(PIECE)  ; the refused word

BW1:
  ld a,(hl)
  or a
  jr z,BW2       ; the word's end
  cp SPACE+1
  jr c,BW2       ; a blank ends it
  ld e,a         ; print it
  call PUTC
  inc hl
  jr BW1         ; to the word's end

BW2:
  ld e,'?'       ; then ?
  call PUTC
  call CRLF      ; and a new line

; A built-in's end: the code in DE,
; FF00h for a failure and 0 for
; success, then an empty line to the
; ROM. It prints the blank line before
; its prompt, as after its own
; built-ins, and calls LINE again, so
; the next piece runs from there.

FAILED:
  ld de,FAILCODE

CODED:
  ld c,108       ; 108: set the code
  call BDOS      ; set the code
  ld hl,(OUTP)
  ld (hl),0      ; an empty line

; Back to the ROM on the CCP's stack,
; with the line's origin in A.

BACK:
  ld a,(LORG)
  ld sp,(SAVSP)  ; the CCP's stack
  ret

BDONE:
  ld de,0
  jr CODED

; A message for a built-in's failure.

ERRMSG:
  call PUTS      ; the message
  call CRLF
  jr FAILED

; NAME.CMD, parsed into CFCB: a script.
; From a script, or with pieces after
; it, it is refused for now, and so is
; a name with no file.

CMDSCR:
  ld a,(SOPEN)   ; from a script?
  or a
  jr nz,BADW     ; a script is running
  ld hl,(LPOS)   ; pieces after it?
  ld a,h
  or a
  jr nz,BADW     ; pieces after it
  ld hl,CFCB     ; the parsed name
  ld de,SFCB
  ld bc,36
  ldir           ; the script's FCB

; A name with no drive is read from the
; current one, named in the FCB, so a
; drive change in the script leaves its
; next record on its own drive.

  ld a,(SFCB)
  or a
  jr nz,CS1      ; a drive named
  ld a,(CURDSK)
  and $0F
  inc a          ; A: is 1
  ld (SFCB),a

CS1:
  call SOPENF    ; open it
  jr c,BADW      ; no file
  xor a
  ld (SORG),a    ; its lines are typed
  jr BDONE       ; its first line next

; The shell's keywords, each zero-ended
; with its handler.

SHTAB:
  DB "COPY",0
  DW OVCOPY
  DB "DEL",0
  DW CMDDEL
  DB "SERVICES",0
  DW OVSVC
  DB "CD",0
  DW CMDCD
  DB "DIR",0
  DW OVDIR
  DB "ECHO",0
  DW CMDECHO
  DB "PAUSE",0
  DW CMDPAU
  DB "TYPE",0
  DW HAND
  DB "ERA",0
  DW HAND
  DB "REN",0
  DW HAND
  DB "CON",0
  DW HAND
  DB "UNLOAD",0
  DW HAND
  DB 0

%INCLUDE "shellio.asm"
%INCLUDE "shelled.asm"
%INCLUDE "shellcd.asm"
%INCLUDE "shellovl.asm"

IMGEND:

; Extra RAM, after the image, cleared
; by INIT. PREV is the table the first
; claim replaced. STSKIP: the rest of
; STARTUP.CMD is due. The script:
; SOPEN open, SEOF its end read, SOFF
; the next byte's offset in 0080h,
; SLOAD its record there, SORG its
; lines' origin. The line: LORG its
; origin, LPOS its next piece (0 for
; none), PIECE this piece, LCOND
; nonzero when the next follows & only.
; OUTP is the ROM's buffer, STUBPG and
; LOWPG LINE's C and B. SAVSP holds
; the SP that LINE was called with.

VARS EQU IMGEND
PREV EQU VARS
STSKIP EQU PREV+2
SOPEN EQU STSKIP+1
SEOF EQU SOPEN+1
SOFF EQU SEOF+1
SLOAD EQU SOFF+1
SORG EQU SLOAD+1
LORG EQU SORG+1
LPOS EQU LORG+1
PIECE EQU LPOS+2
OUTP EQU PIECE+2
OWNPG EQU OUTP+2
STUBPG EQU OWNPG
LOWPG EQU OWNPG+1
SAVSP EQU OWNPG+2
LCOND EQU SAVSP+2

; CLAIMD: the first claim is made.
; FCBBASE: the FCB the parser fills.
; OVDRV and OVUSR: the drive, from 1,
; and the user the shell's file was
; read from, for the overlay. CFCB
; is COPY's destination, a script's
; name and the overlay's file, SFCB the
; open script, LBUF typed input: its
; capacity, count and LTXT, the text,
; which also holds a script's line. The shell's 48-byte
; stack is under STKTOP.

; The line editor's: EDB its buffer and
; EDC the cursor. The history: HPOS the
; line shown and HBUF the lines, newest
; first, each with its zero; two zeros
; after it end the last. A line of 95
; or more is not kept.

EDB EQU LCOND+1
EDC EQU EDB+2
HPOS EQU EDC+1
HBUF EQU HPOS+1
HLEN EQU 96
HLAST EQU HBUF+HLEN-1

CLAIMD EQU HBUF+HLEN+2
FCBBASE EQU CLAIMD+1
OVDRV EQU FCBBASE+2
OVUSR EQU OVDRV+1
CFCB EQU OVUSR+1
LBUF EQU CFCB+36
LTXT EQU LBUF+2

; DIR searches with CFCB, whose extent
; byte is CFEX.

CFEX      EQU   CFCB+12

; SFCB lies under the stack: nothing but
; an open script writes it, so a guard
; laid there reads any overrun.

SFCB      EQU   LBUF+130
STKBOT    EQU   SFCB+36
STKTOP    EQU   STKBOT+48

; The extra RAM ends with the stack.

XEND EQU STKTOP
XTRA EQU XEND-IMGEND
CLRLEN EQU XEND-VARS-1

; The overlay: DIR, COPY and SERVICES,
; assembled for the TPA at OVBASE,
; above DIR's table at 0100h-223Fh. The
; build puts it at the back of the
; file, from a record of its own, with
; its relocation list after OVEND, and
; writes OVHDR's stamp and record count
; and the shell's OVREC and OVSTMP. Its
; table enters DIR, COPY and SERVICES.

OVBASE EQU $2300

  ORG OVBASE

OVHDR:    DW    0
OVNREC:   DB    0
  jp CMDDIR
  jp CMDCOPY
  jp CMDSVC

%INCLUDE "shelldir.asm"
%INCLUDE "shellcmd.asm"

OVEND:

; The overlay's own variables, after
; its code, over the relocation list,
; which is done with once it runs.
; COPY: CCOUNT its records. SERVICES:
; PDNZ, a decimal digit printed. DIR:
; DDRV its drive, DNUM the files shown,
; DTOT their bytes, DPASS its pass,
; HMAP the marked names. NUMV is a
; 24-bit number, DIGB its digits.

CCOUNT    EQU   OVEND
PDNZ      EQU   CCOUNT+2
DDRV      EQU   PDNZ+1
DNUM      EQU   DDRV+1
DTOT      EQU   DNUM+2
NUMV      EQU   DTOT+3
DIGB      EQU   NUMV+3
DPASS     EQU   DIGB+9
HMAP      EQU   DPASS+1
