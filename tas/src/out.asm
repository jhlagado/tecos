; The output is written once, at the
; end, to a work file. After successful
; assembly, the work file replaces the
; requested output. A failed build
; preserves earlier output files.

; output writes the image IMGBASE up to
; PTR, once all source has been
; assembled. A driver has its last step
; first. A .COM must start at 0100h,
; where CP/M loads it; no image may pass
; the top of memory. Ends in the CCP.

output:
  ld a,(DRVMODE)
  or a

; drvFin changes the image and PTR.

  call nz,drvFin
  call dbgGlob   ; The debug file ends
                 ; now.

; Only type COM has the 0100h rule.

  ld hl,OUTFCB+9
  ld de,TXTCOM
  call typeQ     ; NZ: not a COM.
  jr nz,.span

; The address of the image's first byte.

  call orgOf     ; Memory less DELTA is
                 ; the address.
  ld de,$0100
  or a
  sbc hl,de      ; The address must be
                 ; exactly 0100h.
  jp nz,erBase

.span:
  call lenOf     ; HL is the length, DE
                 ; IMGBASE.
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
  jp nz,erFull   ; Anything beyond
                 ; 10000h is refused.

.fits:

; outMk makes the work file NAME.$$O,
; removing any left from an earlier
; build. The window calls this part on
; its own, with a return in place
; of outRec.

outMk:
  ld hl,OUTFCB   ; A read-only output
                 ; goes no further.
  ld bc,OUTFCB+9
  call roTest
  ld hl,DBGFCB   ; Check the symbol file
                 ; on its chosen drive.
  ld bc,TxtDbg
  call roTest
  call workNm
  call tDel      ; A stale work file
                 ; would block the make.
  call tMake     ; A fresh, empty work
                 ; file.
  inc a          ; FFh: no directory
                 ; entry free.
  jp z,erDisk

; outRec writes the image a record at a
; time, starting from memory IMGBASE.

outRec:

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

  jr nc,outClose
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
  call dma       ; The record is written
                 ; from where it stands.
  ld de,TMPFCB
  ld c,FBWRITE   ; Sequential, as
                 ; nothing moves the
                 ; file.
  call BDOS
  or a           ; Non-zero: the write
                 ; failed.
  jp nz,erDisk
  ld hl,(OUTP)
  ld de,RECLEN   ; On to the next 128
                 ; bytes.
  add hl,de
  jr .rec

; outClose closes the work file and
; clears TED.ERR, then moves the old
; output aside and places the work
; file. This order preserves an output
; named TED.ERR. It then prints the
; output name. A failed close is a disk
; error.
; A failed rename is one too, and no
; success is printed.

outClose:
  call tbd0      ; Closes the work file.
  inc a          ; FFh: the close
                 ; failed.
  jp z,erDisk
  ld a,(HEXMODE)
  or a
  call nz,hxWrite
  call errClr    ; A good build leaves
                 ; no record.

; A holding file from an interrupted
; build is restored if the output is
; missing, else dropped: the new output
; is then in place.

  ld bc,TxtHold
  call roqC      ; NAME.$$P, closed.
  jr z,.noold
  call roqOut    ; NAME.EXT, closed.
  jr nz,.dropold

; The holding file is the old output,
; so it goes back.

  call restore
  inc a          ; FFh: it failed.
  jr z,errWork
  jr .noold

.dropold:
  call holdNm
  call tDel      ; The old output goes.
  inc a          ; FFh: it failed.
  jr z,errWork

.noold:

; An old output moves aside first, so a
; failed rename keeps it. Z: none there.

  call roqOut    ; NAME.EXT, closed.
  jr z,.put
  call aside     ; The old output takes
                 ; NAME.$$P.
  call putOut
  inc a          ; FFh: placing failed.
  jr z,.undo
  call holdNm    ; The old output goes.
  call tDel
  jr .placed

.undo:
  call restore   ; The old output comes
                 ; back, as far as the
                 ; disk allows.
  jr errWork

.put:
  call putOut
  inc a          ; FFh: the rename
                 ; failed.
  jp z,erRename

.placed:
  call dbgShip   ; The debug file goes
                 ; with it.
  inc a          ; FFh: its rename
                 ; failed.
  jr z,errWork

; Tell the user it worked.

  call spinClr   ; Completion overwrites
                 ; a cleared mark.
  ld hl,OUTFCB+1
  call prName
  ld hl,TXTOK
  call prText
  jp 0           ; The build succeeded:
                 ; back to the CCP.

TxtWork:
  DB "$$O"

; What a good build prints after
; the name.

TXTOK:    ISTR  " written\r\n"

; errWork fails the build with TMPFCB
; made the work file, so the cleanup
; deletes only the work file, never the
; old output or its holding name.

errWork:
  call workNm
  jp erRename

; TxtHold is the old output's holding
; type, NAME.$$P.

TxtHold:
  DB "$$P"

; holdNm makes TMPFCB the old output's
; holding name, NAME.$$P, from OUTFCB.

holdNm:
  ld hl,OUTFCB
  ld de,TMPFCB
  ld bc,TxtHold  ; The holding type.
  jp namTyp

; aside renames the old output,
; NAME.EXT, to NAME.$$P. Failure ends
; the build
; with the old output in place.

aside:
  ld de,TMPFCB
  call cpOut     ; From NAME.EXT,
  ld hl,OUTFCB
  ld de,TMPFCB+16
  ld bc,TxtHold
  call namTyp    ; to NAME.$$P.
  call tRen
  inc a          ; FFh: it failed.
  jr z,errWork
  ret

; restore renames NAME.$$P back to
; NAME.EXT after a failed placing.

restore:
  call holdNm    ; From NAME.$$P.
  jr renOut

; putOut renames the work file to the
; output's name. A returns the answer.

putOut:
  call workNm    ; From NAME.$$O.

; renOut renames TMPFCB to the output's
; name. A returns the answer.

renOut:
  ld de,TMPFCB+16
  call cpOut     ; The new name.
  jr tRen

; cpOut copies the output's drive and
; name, 12 bytes, to DE.

cpOut:
  ld hl,OUTFCB
  ld bc,12
  ldir
  ret

; workNm names NAME.$$O in the work
; file's FCB, the output's drive
; and name. Changes BC, DE, HL and
; flags; A is kept.

workNm:
  push af
  ld hl,OUTFCB
  ld de,TMPFCB
  ld bc,TxtWork
  ld a,(HXREADY)
  or a
  jr z,.name
  ld bc,HXWORK

.name:
  pop af
  jp namTyp

; roqOut tests the output, as roq does,
; then closes it; roqC the same with
; the type at BC. Flags as roq's.

roqOut:
  ld bc,OUTFCB+9

roqC:
  ld hl,OUTFCB
  call roq
  push af        ; Close, keeping flags.
  call tbd0
  pop af
  ret

; roq opens the file named at HL with
; the type at BC in the work file's FCB.
; Returns carry if it is there and
; read-only: an open shows the mark at
; t1, bit 7. Returns Z and no carry if
; it isn't there. Changes all registers.

roq:
  call fcbSet
  call tOpen     ; Open it.
  inc a          ; FFh: not there.
  or a           ; Carry clear for that
                 ; answer.
  ret z
  ld a,(TMPFCB+9)
  rlca           ; t1's bit 7 into
                 ; carry.
  ret

; roTest rejects the file named at HL
; with the type at BC if it is there and
; marked read-only. The work file's FCB
; is the only one with room. Changes
; all registers.

roTest:
  call roq
  ret nc         ; Absent or writable.
  xor a          ; No work file yet, so
                 ; errExit deletes
                 ; nothing.
  ld (TMPFCB+1),a
  ld a,33        ; error's message for
                 ; this.
  jp error

; tedF names TED.xxx in the work
; file's FCB, BC at the type. A closed
; NAME.$$O may still be on the disk:
; its FCB is free once it is closed.
; Changes all registers.

tedF:
  ld hl,TXTTED

; fcbSet makes the work file's FCB
; fresh, the name at HL, the type at BC.

fcbSet:
  ld de,TMPFCB
  call namTyp

; clr24 clears 24 bytes at DE, the
; rest of an FCB after its name.

clr24:
  xor a          ; The rest of a fresh
                 ; FCB.
  ld b,24

.z:
  ld (de),a      ; Extent, counts and
                 ; record, all zero.
  inc de
  djnz .z
  ret

; tDel, tMake, tOpen, tWrite, tRen and
; tbd0 call the BDOS for that function
; on the work file's FCB. Each DB $11
; (LD DE,nn) passes over the next
; load.

tDel:
  ld c,FBDEL
  DB $11

tMake:
  ld c,FBMAKE
  DB $11

tOpen:
  ld c,FBOPEN
  DB $11

tWrite:
  ld c,FBWRITE
  DB $11

tRen:
  ld c,FBREN
  DB $11

tbd0:
  ld c,FBCLOSE

; tbd calls the BDOS on the work
; file's FCB.

tbd:
  ld de,TMPFCB
  jp wBdos       ; From a slide, IX and
                 ; IY are in use.

; errClr deletes TED.ERR, TED's record,
; only if TED.SES is there. With no
; session TAS behaves as it always has.
; A read-only TED.ERR stays, since the
; BDOS would stop for a key at deleting
; it. Returns carry if no new record may
; be written. Changes all registers.

errClr:
  ld bc,TXTSES
  call tedF
  call tOpen     ; The session file.
  inc a          ; FFh: no session.
  scf            ; SCF leaves Z as it
                 ; was.
  ret z
  ld hl,TXTTED
  ld bc,TXTERR
  call roq
  ret z          ; Not there: nothing to
                 ; do.
  ret c          ; Read-only: left in
                 ; place.
  call tDel      ; roq's open named it
                 ; in the FCB.
  or a           ; Carry clear: the way
                 ; is clear.
  ret

; errRec writes the printed line to
; TED.ERR, one record, if errClr clears
; the way for it. The line runs from
; DEFDMA to ERRTP; the record is padded
; with ^Z. Changes all registers.

errRec:
  call errClr
  ret c
  ld bc,TXTERR   ; A fresh FCB for the
                 ; make.
  call tedF
  call tMake     ; A fresh TED.ERR.
  ld hl,(ERRTP)  ; The line's end.

.fill:
  ld (hl),$1A    ; ^Z to the record's
                 ; end, at a page's.
  inc l
  jr nz,.fill
  ld de,DEFDMA   ; The line was kept
                 ; there.
  call dma
  call tWrite    ; A full disk loses it:
                 ; the build has failed.
  jr tbd0        ; Then the file is
                 ; whole.

; Drive, then eight of name.

TXTTED:   DB    0,"TED     "

; The session, TED's.

TXTSES:   DB    "SES"

; The line for TED.

TXTERR:   DB    "ERR"
