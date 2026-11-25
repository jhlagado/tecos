; The output is written once, at the
; end, to a work file. After successful
; assembly, the work file replaces the
; requested output. A failed build
; preserves earlier output files.

; OUTPUT writes the image IMGBASE up to
; PTR, once all source has been
; assembled. A driver has its last step
; first. A .COM must start at 0100h,
; where CP/M loads it; no image may pass
; the top of memory. Ends in the CCP.

OUTPUT:
  ld a,(DRVMODE)
  or a

; DRVFIN changes the image and PTR.

  call nz,DRVFIN
  call DBGGLOB   ; The debug file ends
                 ; now.

; Only type COM has the 0100h rule.

  ld hl,OUTFCB+9
  ld de,TXTCOM
  call TYPEQ     ; NZ: not a COM.
  jr nz,.span

; The address of the image's first byte.

  ld hl,(IMGBASE)
  ld de,(DELTA)
  or a
  sbc hl,de      ; Memory less DELTA is
                 ; the address.
  ld de,$0100
  or a
  sbc hl,de      ; The address must be
                 ; exactly 0100h.
  jp nz,ERBASE

.span:
  ld hl,(PTR)    ; The image's bytes,
                 ; plus its first
                 ; address.

; PTR less IMGBASE is the length.

  ld de,(IMGBASE)
  or a
  sbc hl,de
  ex de,hl       ; DE has the length, HL
                 ; IMGBASE.
  ld bc,(DELTA)
  or a
  sbc hl,bc      ; HL is the first
                 ; address.
  add hl,de      ; Carry means past
                 ; 10000h.
  jr nc,.fits    ; Exactly at 10000h is
                 ; still in range.
  ld a,h
  or l
  jp nz,ERFULL   ; Anything beyond
                 ; 10000h is refused.

.fits:

; OUTMK makes the work file NAME.$$O,
; removing any left from an earlier
; build. The window calls this part on
; its own, with a return in place
; of OUTREC.

OUTMK:
  ld hl,OUTFCB   ; A read-only output
                 ; goes no further.
  ld bc,OUTFCB+9
  call ROTEST
  ld hl,FRAMES   ; Nor a read-only debug
                 ; file.
  ld bc,TXTDBG
  call ROTEST
  call WORKNM
  ld de,TMPFCB   ; A stale work file
                 ; would block the make.
  ld c,FBDEL
  call WBDOS     ; From a slide, IX and
                 ; IY are in use.
  ld de,TMPFCB
  ld c,FBMAKE    ; A fresh, empty work
                 ; file.
  call WBDOS
  inc a          ; FFh: no directory
                 ; entry free.
  jp z,ERDISK

; OUTREC writes the image a record at a
; time, starting from memory IMGBASE.

OUTREC:

; Start at the first record.

  ld hl,(IMGBASE)

.rec:
  ld (OUTP),hl   ; OUTP is the record
                 ; being written.
  ld de,(PTR)    ; Compare the record
                 ; with the image's end.
  or a
  sbc hl,de      ; Past the end: all
                 ; written.

; Carry clear: none left.

  jr nc,OUTCLOSE
  ld hl,RECLEN   ; Does this record pass
                 ; the image's end?
  ld de,(OUTP)
  add hl,de      ; HL is the end of this
                 ; record.
  ex de,hl
  ld hl,(PTR)
  or a
  sbc hl,de      ; Carry: the record
                 ; passes the end.
  jr nc,.full
  ld de,(PTR)    ; The end of the data.
  ld b,l         ; L is the zeros to
                 ; pad, negated.
  xor a          ; Zero padding, as a
                 ; COM has it.

.pad:
  ld (de),a
  inc de
  inc b          ; B counts up to zero.
  jr nz,.pad

.full:
  ld de,(OUTP)   ; The record goes out
                 ; straight from the
                 ; image.
  ld c,FBDMA     ; The record is written
                 ; from where it stands.
  call BDOS
  ld de,TMPFCB
  ld c,FBWRITE   ; Sequential, as
                 ; nothing moves the
                 ; file.
  call BDOS
  or a           ; Non-zero: the write
                 ; failed.
  jp nz,ERDISK
  ld hl,(OUTP)
  ld de,RECLEN   ; On to the next 128
                 ; bytes.
  add hl,de
  jr .rec

; OUTCLOSE closes the work file and
; clears TED.ERR, then moves the old
; output aside and places the work
; file. This order preserves an output
; named TED.ERR. It then prints the
; output name. A failed close is a disk
; error.
; A failed rename is one too, and no
; success is printed.

OUTCLOSE:
  ld c,FBCLOSE   ; Closes the work file.
  call TBD
  inc a          ; FFh: the close
                 ; failed.
  jp z,ERDISK
  ld a,(HEXMODE)
  or a
  call nz,HXWRITE
  call ERRCLR    ; A good build leaves
                 ; no record.

; A holding file from an interrupted
; build is restored if the output is
; missing, else dropped: the new output
; is then in place.

  ld hl,OUTFCB
  ld bc,TXTHOLD
  call ROQ
  push af        ; Close, keeping flags.
  call TBD0
  pop af
  jr z,.noold
  ld hl,OUTFCB
  ld bc,OUTFCB+9
  call ROQ
  push af        ; Close, keeping flags.
  call TBD0
  pop af
  jr nz,.dropold

; The holding file is the old output,
; so it goes back.

  call RESTORE
  inc a          ; FFh: it failed.
  jp z,ERRWORK
  jr .noold

.dropold:
  call HOLDNM
  ld c,FBDEL
  call TBD
  inc a          ; FFh: it failed.
  jp z,ERRWORK

.noold:

; An old output moves aside first, so a
; failed rename keeps it. Z: none there.

  ld hl,OUTFCB
  ld bc,OUTFCB+9
  call ROQ
  push af        ; Close, keeping flags.
  call TBD0
  pop af
  jr z,.put
  call ASIDE     ; The old output takes
                 ; NAME.$$P.
  call PUTOUT
  inc a          ; FFh: placing failed.
  jr z,.undo
  call HOLDNM    ; The old output goes.
  ld c,FBDEL
  call TBD
  jr .placed

.undo:
  call RESTORE   ; The old output comes
                 ; back, as far as the
                 ; disk allows.
  jp ERRWORK

.put:
  call PUTOUT
  inc a          ; FFh: the rename
                 ; failed.
  jp z,ERRENAME

.placed:
  call DBGSHIP   ; The debug file goes
                 ; with it.
  inc a          ; FFh: its rename
                 ; failed.
  jp z,ERRWORK

; Tell the user it worked.

  call SPINCLR   ; Completion overwrites
                 ; a cleared mark.
  ld hl,OUTFCB+1
  call PRNAME
  ld hl,TXTOK
  call PRTEXT
  jp 0           ; The build succeeded:
                 ; back to the CCP.

TXTWORK:
  DB "$$O"

; What a good build prints after
; the name.

TXTOK:    ISTR  " written\r\n"

; ERRWORK fails the build with TMPFCB
; made the work file, so the cleanup
; deletes only the work file, never the
; old output or its holding name.

ERRWORK:
  call WORKNM
  jp ERRENAME

; TBD0 closes TMPFCB, the FCB ROQ
; opened. It changes all registers.

TBD0:
  ld c,FBCLOSE
  jp TBD

; TXTHOLD is the old output's holding
; type, NAME.$$P.

TXTHOLD:
  DB "$$P"

; HOLDNM makes TMPFCB the old output's
; holding name, NAME.$$P, from OUTFCB.

HOLDNM:
  ld hl,OUTFCB
  ld de,TMPFCB
  ld bc,12
  ldir
  ld hl,TXTHOLD
  ld de,TMPFCB+9
  ld bc,3
  ldir
  ret

; ASIDE renames the old output,
; NAME.EXT, to NAME.$$P. Failure ends
; the build
; with the old output in place.

ASIDE:
  ld hl,OUTFCB
  ld de,TMPFCB
  ld bc,12
  ldir
  ld hl,OUTFCB
  ld de,TMPFCB+16
  ld bc,12
  ldir
  ld hl,TXTHOLD
  ld de,TMPFCB+25
  ld bc,3
  ldir
  ld c,FBREN
  call TBD
  inc a          ; FFh: it failed.
  jp z,ERRWORK
  ret

; RESTORE renames NAME.$$P back to
; NAME.EXT after a failed placing.

RESTORE:
  call HOLDNM
  ld hl,OUTFCB
  ld de,TMPFCB+16
  ld bc,12
  ldir
  ld c,FBREN
  jp TBD

; PUTOUT renames the work file to the
; output's name. A returns the answer.

PUTOUT:
  call WORKNM
  ld hl,OUTFCB
  ld de,TMPFCB+16
  ld bc,12
  ldir
  ld c,FBREN
  jp TBD

; WORKNM names NAME.$$O in the work
; file's FCB, the output's drive
; and name. Changes BC, DE, HL and
; flags; A is kept.

WORKNM:
  push af
  ld hl,OUTFCB
  ld de,TMPFCB
  ld bc,TXTWORK
  ld a,(HXREADY)
  or a
  jr z,.name
  ld bc,HXWORK

.name:
  pop af
  jp NAMTYP

; ROQ opens the file named at HL with
; the type at BC in the work file's FCB.
; Returns carry if it is there and
; read-only: an open shows the mark at
; t1, bit 7. Returns Z and no carry if
; it isn't there. Changes all registers.

ROQ:
  call FCBSET
  ld c,FBOPEN
  call TBD
  inc a          ; FFh: not there.
  or a           ; Carry clear for that
                 ; answer.
  ret z
  ld a,(TMPFCB+9)
  rlca           ; t1's bit 7 into
                 ; carry.
  ret

; ROTEST rejects the file named at HL
; with the type at BC if it is there and
; marked read-only. The work file's FCB
; is the only one with room. Changes
; all registers.

ROTEST:
  call ROQ
  ret nc         ; Absent or writable.
  xor a          ; No work file yet, so
                 ; ERREXIT deletes
                 ; nothing.
  ld (TMPFCB+1),a
  ld a,33        ; ERROR's message for
                 ; this.
  jp ERROR

; TEDF names TED.xxx in the work
; file's FCB, BC at the type. A closed
; NAME.$$O may still be on the disk:
; its FCB is free once it is closed.
; Changes all registers.

TEDF:
  ld hl,TXTTED

; FCBSET makes the work file's FCB
; fresh, the name at HL, the type at BC.

FCBSET:
  ld de,TMPFCB
  call NAMTYP
  xor a          ; The rest of a fresh
                 ; FCB.
  ld b,24

.z:
  ld (de),a      ; Extent, counts and
                 ; record, all zero.
  inc de
  djnz .z
  ret

; TBD calls the BDOS on the work
; file's FCB.

TBD:
  ld de,TMPFCB
  jp WBDOS       ; From a slide, IX and
                 ; IY are in use.

; ERRCLR deletes TED.ERR, TED's record,
; only if TED.SES is there. With no
; session TAS behaves as it always has.
; A read-only TED.ERR stays, since the
; BDOS would stop for a key at deleting
; it. Returns carry if no new record may
; be written. Changes all registers.

ERRCLR:
  ld bc,TXTSES
  call TEDF
  ld c,FBOPEN
  call TBD
  inc a          ; FFh: no session.
  scf            ; SCF leaves Z as it
                 ; was.
  ret z
  ld hl,TXTTED
  ld bc,TXTERR
  call ROQ
  ret z          ; Not there: nothing to
                 ; do.
  ret c          ; Read-only: left in
                 ; place.
  ld c,FBDEL     ; ROQ's open named it
                 ; in the FCB.
  call TBD
  or a           ; Carry clear: the way
                 ; is clear.
  ret

; ERRREC writes the printed line to
; TED.ERR, one record, if ERRCLR clears
; the way for it. The line runs from
; DEFDMA to ERRTP; the record is padded
; with ^Z. Changes all registers.

ERRREC:
  call ERRCLR
  ret c
  ld bc,TXTERR   ; A fresh FCB for the
                 ; make.
  call TEDF
  ld c,FBMAKE
  call TBD
  ld hl,(ERRTP)  ; The line's end.

.fill:
  ld (hl),$1A    ; ^Z to the record's
                 ; end, at a page's.
  inc l
  jr nz,.fill
  ld de,DEFDMA   ; The line was kept
                 ; there.
  ld c,FBDMA
  call BDOS
  ld c,FBWRITE   ; A full disk loses it:
                 ; the build has failed.
  call TBD
  ld c,FBCLOSE   ; Then the file is
                 ; whole.
  jr TBD

; Drive, then eight of name.

TXTTED:   DB    0,"TED     "

; The session, TED's.

TXTSES:   DB    "SES"

; The line for TED.

TXTERR:   DB    "ERR"
