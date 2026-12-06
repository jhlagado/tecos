; CCP built-ins UNLOAD/CON,
; file-reference parsing, page-zero
; preparation, output wrappers, service
; listing and startup record handling.

; UNLOAD: call SVCUNL without validating
; arguments. Carry clear enters STARTED.
; Carry enters BADCMD. Loader prechecks
; may refuse before REMOVE. The loader
; handles hook calls and page/registry
; release.

CMDUNL:
  call SVCUNL
  jp nc,STARTED  ; NC: unload completed

TOBADCMD:
  jp BADCMD

; A refused width puts CON: back.

CONWB:
  call CONRST
  jr TOBADCMD

; CLS: the screen cleared and the
; cursor home, by the terminal's codes;
; the prompt then starts the top row.

cmdCls:
  ld de,ClsMsg   ; ESC [H, ESC [2J
  call PUTSTR
  jp MAINLOOP    ; no CRLF before it

; Retry the next console name. Input DE
; is the differing table byte, C
; includes the unconsumed suffix, B is
; the name index and the argument
; pointer is on the stack. Pop that
; pointer to HL, skip C table bytes and
; retry. Index 7 enters BADCMD.

CONNO:
  pop hl

CONSKIP:
  inc de         ; skip unmatched suffix
  dec c
  jr nz,CONSKIP
  inc b
  ld a,b
  cp 7           ; seven name records
  jr nz,CONNXT

CONBAD:
  jr TOBADCMD    ; CON's refusals

; CON reports the effective console or
; selects TTY/CRT/BAT/UC1. VDP maps to
; CRT, GLCD and LCD to UC1: GLCD loads
; GLCD.SVC as CRT and VDP load VDP.SVC,
; and LCD keeps UC1 on the ROM's LCD
; with GLCD.SVC loaded (CDLCW). A colon
; is optional. An optional two-digit
; width after CRT/VDP uses the
; versioned VDPWID entry (KD-174).
; Match seven four-byte CONNAMS records.
; Three-letter names stop at the table
; colon. GLCD consumes four letters.
; Save the argument pointer per trial
; for CONNO.

CMDCON:
  call ARGSKIP   ; argument/error start
  jp z,CONSHOW   ; no operand: report
  ld de,CONNAMS  ; four-byte name table
  ld b,0         ; TTY index 0

CONNXT:
  push hl        ; save trial argument
  ld c,4         ; four bytes remaining

CONCMP:
  ld a,(de)      ; table letter/colon
  cp ':'
  jr z,CONMAT    ; three-letter end
  cp (hl)
  jr nz,CONNO    ; retry at mismatch
  inc hl
  inc de
  dec c
  jr nz,CONCMP   ; four-letter alias

; Map matched CON index to B mode: 0..3
; unchanged, GLCD 4 and LCD 6->UC1 3,
; VDP 5->CRT 1 (3-2*(B AND 1)). C keeps
; the index. Discard the saved argument
; word and consume an optional colon.
; HL then points at following text.

CONMAT:
  pop af         ; discard saved pointer
  ld c,b         ; the name's index
  ld a,b
  cp 4
  jr c,CONHIT    ; 0..3 already modes
  and 1
  add a,a
  cpl
  add a,4        ; 3-2*(B AND 1)
  ld b,a         ; selected mode

CONHIT:
  ld a,(hl)
  cp ':'
  jr nz,CONEND
  inc hl

; Width requires spaces after the
; console name and CRT mode. Parse
; exactly two decimal digits and require
; no non-space suffix. Preserve the
; width for the table lookup below.

CONEND:
  ld a,(hl)      ; width needs a space
  cp SPACE
  jr nz,CONNW
  call CMDSKIP   ; record width operand
  jr z,CONNW     ; spaces only: no width
  ld a,b
  cp CMCRT       ; CRT/VDP width only
  jr nz,CONBAD
  ld a,(hl)      ; first decimal digit
  sub '0'
  cp 10          ; reject nondigit
  jr nc,CONBAD
  ld c,a
  add a,a        ; tens multiplication
  add a,a
  add a,c
  add a,a
  ld c,a
  inc hl         ; second digit
  ld a,(hl)
  sub '0'
  cp 10          ; reject nondigit
  jr nc,CONBAD
  add a,c        ; binary width
  inc hl
  push af        ; width across calls
  call ENDCHK    ; reject suffix

; Ask for CRT in IOBYTE, so a startup
; line's load isn't refused while UC1 is
; in effect, and load VDP.SVC if CRT has
; no table. Then FIND VDP at VDPWVER through
; TN_FIND. Keep the width across
; ENDCHK/VDPLD/FIND and recover it in B.
; If no table is found, typed input
; enters BADCMD. A startup line enters
; STARTED without changing CON. Width
; validation has not run yet (KD-173).

  ld b,CMCRT     ; CRT asked for first,
  call CONFLD    ; for VDP.SVC's INIT
  call VDPLD     ; load/reuse driver
  ld de,VDPKEY
  ld bc,VDPWVER*256+TN_FIND
  call TEC_SVC   ; FIND result table
  pop bc         ; B=saved width
  jr nc,CONWD    ; NC: table found
  jr CONREF      ; refused

; FIND returned the VDP table in HL.
; Load its little-endian VDPWID entry
; and invoke through VHLJP with A=width.
; Carry enters BADCMD. Success joins
; CONFL with B=CMCRT. The ROM accepts
; 80/40/32 and refuses nonzero VCLAIM
; before changing width.

CONWD:
  ld de,VDPWID  ; table width offset
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld a,b
  call VHLJP     ; width call: A=B
  jp c,CONWB     ; refused: CON back
  ld b,CMCRT     ; width set: CRT mode
  jr CONFL

; Name only, index C. LCD sets CDLCW,
; GLCD clears it and loads or reuses
; GLCD.SVC; either then has UC1 chosen
; afresh, CONMOD cleared, since the
; field may be UC1 already.

CONNW:
  call ENDCHK    ; name-only suffix
  ld hl,CONDEV
  ld a,c
  sub 4          ; GLCD 0, LCD 2
  jr z,CONGL
  cp 2
  jr nz,CONFL    ; not LCD
  set 5,(hl)     ; CDLCW: the LCD
  jr CONUC

CONGL:
  res 5,(hl)     ; CDLCW: the GLCD's
  call CONFLD    ; UC1 asked for first
  call GLCLD     ; load/reuse GLCD.SVC
  jr c,CONREF

CONUC:
  xor a
  ld (CONMOD),a  ; UC1 chosen afresh
  ld b,CMUC1

; Select B through CONFLD. CRT calls
; VDPLD to reuse/load VDP.SVC. After a
; returned failure, VDPLD copies
; then-current CONMOD through B into CON
; bits, keeping other IOBYTE fields, and
; the command is refused: typed, it
; enters BADCMD, and from a startup
; line STARTED. CONHDR output triggers
; routing. Report resulting CONMOD and
; enter MAINLOOP.

CONFL:
  call CONFLD    ; write requested mode
  ld a,b
  cp CMCRT       ; CRT requires VDP.SVC
  jr nz,CONSHOW
  call VDPLD     ; load/reuse driver
  jr nc,CONSHOW

CONREF:
  ld a,(STFLAG)  ; startup origin flag
  or a           ; typed: bad command
  jp z,CONBAD
  jp STARTED

; The report: CON:, the mode in effect
; and, for a display, its CON word from
; CONDEV's flags, which the routing has
; just set: UC1: LCD, UC1: GLCD or
; CRT: VDP. Serial names none.

CONSHOW:
  ld de,CONHDR   ; report after routing
  call PUTSTR    ; output triggers route
  ld a,(CONMOD)  ; effective mode
  call CONNM     ; its device name
  ld e,(hl)      ; and the colon CONNM
  call PUTCHAR   ; stopped at
  ld a,(CONDEV)
  ld c,4         ; GLCD's record
  bit 2,a        ; CDGLC
  jr nz,CONSH2
  inc c          ; VDP's
  bit 6,a        ; CDVDC
  jr nz,CONSH2
  inc c          ; LCD's
  bit 3,a        ; CDLCD
  jr z,CONSH3    ; serial: none

CONSH2:
  ld e,' '
  call PUTCHAR   ; keeps BC/HL
  ld a,c
  call CONNM     ; the display's word

CONSH3:
  ld de,CRLFMSG
  call PUTSTR
  jp MAINLOOP

; Print CONNAMS record A's letters, up
; to its colon or all four; HL is left
; at the colon. Changes AF/B/DE/HL.

CONNM:
  add a,a        ; four bytes per name
  add a,a
  ld l,a
  ld h,0
  ld de,CONNAMS
  add hl,de
  ld b,4

CONNM1:
  ld a,(hl)
  cp ':'
  ret z          ; a three-letter name
  ld e,a
  call PUTCHAR   ; keeps BC/HL
  inc hl
  djnz CONNM1
  ret

; Prepare transient page zero after a
; successful load. Input (ARGSTRT) is
; the bounded zero-ended argument tail.
; Save its original start, parse into
; FCBONE/FCBTWO, then copy the full tail
; with length at 0080h and zero after
; it. Set DMA=0080h through BDOS 26.
; FCBBASE/scratch and AF/BC/DE/HL may
; change.

PREPPAGE:

; Both parses ignore carry. An early
; error can leave the next parse at the
; same byte and partial FCB contents.
; The 36-byte areas at 005Ch/006Ch
; overlap. The second reaches 008Fh.
; Copy the original tail only after both
; parses.

  ld hl,(ARGSTRT)
  push hl        ; tail before trimming
  call SKIPSP
  ld de,FCBONE   ; first default FCB
  call PARSEFCB  ; ignore parser carry
  call SKIPSP
  ld de,FCBTWO   ; overlapping FCB
  call PARSEFCB  ; ignore parser carry
  pop hl
  ld de,CMDTAIL+1
  ld b,0

TAILLOOP:
  ld a,(hl)
  or a
  jr z,TAILDONE  ; zero-ended piece
  ld (de),a
  inc hl
  inc de
  inc b
  jr TAILLOOP

TAILDONE:
  ld a,b

  ld (CMDTAIL),a
  xor a
  ld (de),a      ; zero after tail
  ld de,CMDTAIL
  jp SETDMA      ; 26: default DMA

; Parse from HL into 36 writable FCB
; bytes at DE, saved in FCBBASE.
; Initialise drive=0, eleven name/type
; spaces and 24 trailing zero bytes.
; Empty input succeeds with a blank FCB.
; Uppercase A..P before a colon encodes
; drive 1..16.
; On success HL reaches the delimiter.
; Invalid drive leaves it at the token
; start. Field errors follow PARFLD.
; AF/B/DE change, C is preserved and HL
; is the position result. Errors can
; leave partial copied fields.

PARSEFCB:

  ld (FCBBASE),de
  push de        ; keep destination base
  xor a
  ld (de),a      ; logical default drive
  inc de
  ld b,11
  ld a,SPACE     ; blank name/type

FCBSPACE:
  ld (de),a
  inc de
  djnz FCBSPACE
  xor a

; Clear EX/S1/S2/RC, allocation map, CR
; and random fields before reuse. A
; stale CR could make a later COM load
; start at record one instead of zero.

  ld b,24        ; clear trailing state

FCBZERO:
  ld (de),a
  inc de
  djnz FCBZERO
  pop de         ; recover FCB base
  ld a,(hl)
  or a
  ret z          ; empty token: success
  inc hl
  ld a,(hl)      ; drive colon position
  dec hl
  cp ':'
  jr nz,FCBNAME  ; no prefix: default
  ld a,(hl)
  sub 'A'        ; A..P to 0..15
  cp 16
  jr nc,PLEND    ; not A..P: carry
  inc a
  ld (de),a      ; FCB drive 1..16
  inc hl
  inc hl         ; past drive prefix

; Parse eight name slots through PARFLD.
; Propagate carry errors. After a dot,
; advance DE by unfilled B slots to the
; type field, including address carry,
; then parse three slots. Otherwise
; return carry clear. FCBDRBAD rejects
; all drive letters outside A..P,
; including below A.

FCBNAME:
  inc de         ; name field
  ld b,8         ; positive name bound
  call PARFLD
  ret c          ; propagate field error
  ld a,(hl)
  cp '.'
  jr z,FCBDOT    ; type follows dot
  or a           ; successful parse
  ret

FCBDOT:
  inc hl
  ld a,e
  add a,b        ; skip unfilled slots
  ld e,a
  jr nc,FCBTYP
  inc d          ; type address carry

FCBTYP:
  ld b,3         ; positive type bound

; Parse a field with positive B=8 or 3,
; source HL and destination DE. FCBEND
; defines delimiters. A star enters
; PARSTAR. Validate other bytes before
; copying.
; Forbidden bytes return carry at that
; byte. A full field succeeds only
; before a delimiter. Otherwise scan to
; one and return carry. Success: Z/carry
; clear, A/HL at delimiter, DE after
; output and B slots left. C is
; preserved.

PARFLD:
  call FCBEND    ; test exact delimiter
  ret z          ; short field succeeds
  cp '*'
  jr z,PARSTAR   ; expand field suffix
  call VALIDCHR  ; validate copied byte
  ret c          ; early invalid byte
  ld (de),a
  inc de
  inc hl
  djnz PARFLD    ; bounded field copy

PARSKIP:
  call FCBEND
  ret z          ; exactly full succeeds

PARLONG:
  inc hl
  call FCBEND
  jr nz,PARLONG  ; overlong: scan to end

PLEND:
  scf            ; overlong, bad drive
  ret

; Require an unambiguous parsed name at
; (FCBBASE). Reject first name byte
; SPACE or '?' in any of the 11
; name/type bytes. Parsed stars have
; expanded to question marks. Raw stars
; are not scanned here.
; Preserve BC/HL/DE. Return carry for
; rejection through CHRRET. A is not
; preserved.

UNAMBIG:
  push hl
  push bc
  ld hl,(FCBBASE)
  inc hl
  ld a,(hl)
  cp SPACE
  jr z,CHRRET    ; blank name rejected
  ld bc,11       ; name/type scan length
  ld a,'?'
  cpir           ; find parsed wildcard
  jr CHRRET

; Test input A against BADCHARS' 13-byte
; blacklist. Dot/equals are separate
; delimiters. Question/star are grammar.
; No other control/high-bit filtering is
; added here.
; Preserve A/BC/HL. Change F. CHRRET
; sets carry for membership.

VALIDCHR:
  push hl
  push bc
  ld hl,BADCHARS
  ld bc,13       ; 13 forbidden bytes
  cpir           ; membership -> Z

; Shared scan return: callers pushed HL
; then BC, so BC is above HL. Pop BC
; then HL. Incoming Z returns carry set.
; Incoming NZ uses OR A to clear carry.
; VALIDCHR preserves input A. UNAMBIG
; does not.

CHRRET:
  pop bc
  pop hl
  scf            ; carry for match
  ret z          ; incoming Z
  or a           ; nonmatch: carry clear
  ret

; Expand a star into positive B
; remaining slots at DE, filling '?' and
; leaving B=0. Advance HL past the star
; and skip its suffix to an FCBEND
; delimiter without further validation.
; Return PARFLD's successful
; delimiter/flags result.

PARSTAR:
  ld a,'?'

STARLOOP:
  ld (de),a
  inc de
  djnz STARLOOP  ; positive B slots
  inc hl

PARIGN:
  call FCBEND    ; delimiter test only
  ret z
  inc hl
  jr PARIGN

; Read (HL) without advancing. Zero,
; SPACE, '=' and '.' return Z/carry
; clear with that byte in A. Other bytes
; return NZ with flags from CP '.'.
; Changes AF only.

FCBEND:
  ld a,(hl)
  or a
  ret z          ; zero delimiter
  cp SPACE
  ret z          ; SPACE delimiter
  cp '='         ; equals delimiter
  ret z
  cp '.'         ; dot delimiter
  ret            ; other byte: NZ

; Skip literal SPACE bytes from HL.
; Return A=(HL), NZ and carry if the
; first other byte is below SPACE,
; including zero. Callers needing
; end-of-line Z must OR A. Changes AF
; and HL.

SKIPSP:
  ld a,(hl)
  cp SPACE       ; flags from CP SPACE
  ret nz         ; NZ even at zero
  inc hl         ; literal spaces only
  jr SKIPSP

; Compare keyword at DE with text at
; (CMDSTRT). Match requires the
; keyword's zero and command zero/SPACE
; together. Return Z with DE at keyword
; zero. On mismatch return NZ with DE at
; the differing byte or keyword zero for
; a longer command.
; Changes AF/HL. DE advances during
; matching. KEYNXT skips only the
; unmatched suffix.

ISCMD:

  ld hl,(CMDSTRT)

KEYLOOP:
  ld a,(de)
  or a
  jr z,KEYEND    ; keyword ended
  cp (hl)
  ret nz         ; differing byte
  inc de
  inc hl
  jr KEYLOOP     ; matched prefix

KEYEND:
  ld a,(hl)
  or a
  ret z          ; command zero: match
  cp SPACE
  ret            ; SPACE is also match

; BDOS 26, set DMA: to LOADBUF (SETLB)
; or to the caller's DE (SETDMA).
; Changes AF/BC/DE/HL according to BDOS.

SETLB:
  ld de,LOADBUF

SETDMA:
  ld c,26        ; 26: set DMA

TOBDOS:
  jp BDOS

; Print the dollar-ended string at DE
; through BDOS 9. Tail-enter BDOS
; without a private save frame. Changes
; AF/BC/DE/HL according to BDOS.

PUTSTR:
  ld c,9         ; 9: dollar string
  jr TOBDOS

; Print E through BDOS 2 with OUTCHAR
; bookkeeping and printer echo.
; Save/restore BC/HL around the call.
; AF/DE may change. Callers rely on that
; traversal/count preservation.

PUTCHAR:
  push bc
  push hl
  ld c,2         ; 2: character E
  call BDOS
  pop hl
  pop bc
  ret

; Attempt startup only at STPOS=0. Set
; 80h before access, then bypass if raw
; STSPORT bit 6 is low. Otherwise open
; A:STARTUP.CMD and read its first
; record into LOADBUF, which nothing
; else uses before STLINE takes the
; line. Failure leaves the finished
; state. A zero read result sets
; STPOS=1.
; On the returning I/O path set
; CURDMA=DEFDMA directly. No close is
; attempted. Changes AF/BC/DE/HL.

STBOOT:
  ld hl,STPOS    ; one-shot state
  ld a,(hl)
  or a
  ret nz         ; attempt already done
  set 7,(hl)     ; mark before access

  in a,(STSPORT)
  and $40        ; bit 6 bypass test
  ret z          ; low: bypass startup
  ld hl,STFCB    ; A:STARTUP.CMD
  ld de,CMDFCB
  ld bc,12       ; 12-byte reference
  ldir
  call SETLB     ; 26: LOADBUF DMA
  call DOSSEQ    ; open descriptor
  DB 15*2+0      ; 15: CMDFCB
  inc a
  jr z,STBDMA    ; FFh: leave finished
  call DOSSEQ    ; read one record
  DB 20*2+0      ; 20: CMDFCB
  or a
  jr nz,STBDMA   ; NZ: leave finished
  inc a          ; one-based first byte
  ld (STPOS),a

STBDMA:
  ld hl,DEFDMA   ; default DMA value

  ld (CURDMA),hl
  ret

; Get the one startup line, once: the
; first line of the record in LOADBUF
; that is neither empty nor starting
; with ;. Zero, 1Ah or the record's end
; ends the text, and CR or LF a line.
; At most 127 characters are kept; the
; rest of the line is read past. A
; shell loaded by this line reads the
; rest of the file itself. Carry: no
; line. Otherwise set CMDLEN, echo the
; line through PUTSTR and return carry
; clear. Changes AF/BC/DE/HL.

STLINE:
  ld hl,STPOS    ; 1: a record waits
  ld a,(hl)
  dec a
  scf
  ret nz         ; none, or done
  ld (hl),$80    ; done after this one
  ld hl,LOADBUF
  ld de,CMDTXT
  ld bc,127*256+128

; B counts the slots left, C the record
; bytes left.

STL1:
  ld a,(hl)
  inc hl
  or a
  jr z,STLE      ; zero ends source
  cp 26
  jr z,STLE      ; 1Ah ends source
  cp 13
  jr z,STLCR     ; CR ends a line
  cp 10
  jr z,STLCR     ; LF ends a line
  inc b          ; test full, keep A
  dec b
  jr z,STLN      ; full: keep no more
  ld (de),a
  inc de
  dec b

STLN:
  dec c
  jr nz,STL1     ; record bytes left
  jr STLE

STLCR:
  ld a,e
  cp LOW(CMDTXT)
  jr z,STLN      ; blank so far: skip
  ld a,(CMDTXT)
  cp ';'
  jr nz,STLE     ; a line ends
  ld de,CMDTXT   ; a comment: restart
  ld b,127
  jr STLN

STLE:
  ld a,(CMDTXT)
  cp ';'
  scf
  ret z          ; a last comment line
  ld a,e
  sub LOW(CMDTXT)
  scf
  ret z          ; no line
  ld (CMDLEN),a  ; counted input layout

; At 127 characters CR uses the last
; CMDTXT byte; the dollar uses APIRTPC
; low. CCP owns no outer hardware/BIOS
; return here. BDOS echo inherits its
; own context; a later root API call
; sets the complete return PC anew.

  ex de,hl
  ld (hl),13     ; CR for echo
  inc hl
  ld (hl),'$'    ; PUTSTR echo end
  ld de,CMDTXT
  call PUTSTR    ; stops at embedded $
  or a           ; carry-clear line
  ret

