; CMDR's file operations, included by
; cmdr.asm. F5 copies, F6 moves and
; F8 deletes the active
; panel's marked files in order, or
; its current file with none marked.
; Enter on the question starts, or Y
; for a delete, and Escape writes
; nothing. A batch stops at its first
; failure, or after the file in hand
; when a key is pressed. Done files
; lose their marks, the rest keep
; them, and row 3 ends with the files
; done and asked for. CMDR reads the
; panels it wrote again, once, with
; their marks and cursors by name.
;
; A move deletes a source only after
; its copy has been verified, closed
; and flushed. A failed delete leaves
; the copy, reports Write fail and
; names the source Kept.
; Backspace checks the volume once, then
; deletes each file by its listed name.
; A delete that fails part way can
; leave some extents: Kept names them.
;
; A move cut short by a reset can
; leave a name on both volumes. A
; partial rename leaves scratch data
; in NAME.$$$ (NAME.$$0 for a $$$
; file). Only the source is known
; whole then. Check both volumes and
; reopen a full copy before removing
; any leftover. A name alone cannot
; distinguish an earlier collision.
;
; F2 renames one file in place to a
; typed NAME.EXT. A name already on
; the volume, hidden or not, is
; refused. A rename that stops part
; way leaves Old and New on rows 2
; and 1 and Split name. F2 on the old
; name with the same new name then
; finishes it, if the volume is the
; same and no other operation came
; between. Attribute bits are lost.
;
; A file of 65,536 records or more is
; Too big to copy, move or rename. A
; delete or rename the BDOS fails with
; a disk error resets the drive, so
; its next use reads the directory
; whole.

; F5, F6 and F8: the operation,
; then each file, then the panels.

copyKey:
  call modOn
  ld a,(Mode)    ; F5: 0, F6: 1
  jr opKey

delKey:
  ld a,2

opKey:
  ld (Op),a
  rst panLd
  ret z          ; no current file
  xor a
  ld (Touch),a
  ld (Calls),a   ; the block on first
  ld (All),a     ; ask at each clash
  call mods
  jr nz,.one
  ld (Pend),a    ; no rename to finish
  jr .all

; A chord takes no marks. Its prompt
; keeps a split rename to finish, and
; twin ends that when it goes on.

.one:
  ld de,0

.all:
  call tally
  call twin      ; CY: A its note
  jr c,opEnd
  call ask       ; delete's question
  ld a,NCANC
  jr c,opEnd
  call one
  ld (Bat),a     ; NZ: the count shown
  ld hl,0
  ld (Did),hl
  call prep
  jr c,opEnd

; The cursor walks the files. Each one
; done loses its mark here.

.file:
  ld hl,(Src)
  call panTo
  call draw
  call step
  call opOne     ; CY: A its note
  push af
  call act
  pop af
  jr nc,.did
  cp NSKIP
  jr nz,opEnd
  ld a,(Bat)     ; kept by N: go on
  or a
  ld a,NCANC
  jr z,opEnd     ; the one file
  jr .more

.did:
  ld hl,(Did)
  inc hl
  ld (Did),hl
  ld a,(Mkd)
  or a
  jr z,.ok       ; the one file
  ld hl,(Src)
  call markAt
  cpl
  and (hl)
  ld (hl),a      ; done: unmarked

.more:
  call nextMk
  jr c,.ok       ; every marked file
  call poll      ; a key waiting?
  ld a,NCANC
  jr nz,opEnd    ; taken: stop
  jr .file

.ok:
  ld hl,(Did)
  ld a,h
  or l
  ld a,NCANC
  jr z,opEnd     ; every file kept
  ld a,(Op)
  add a,NCOPY    ; Moved, Deleted

; Note A, after the panels written to
; are read again, with the cursor as it
; was.

opEnd:
  push af
  ld hl,(CurWas)
  ld bc,(TopWas)
  call panFix
  call dmaDef
  ld a,(Touch)
  ld (Place),a   ; cursors keep places
  or a
  call nz,after
  xor a
  ld (Place),a   ; saves go to the first
  call act
  pop af
  ld (Shown),a
  ret

; Copy reads the other panel again,
; move both, delete and rename the
; active one and the other when it
; shows the same volume. F5 on one
; volume reads both and puts the
; cursor on the copy.

after:
  call act
  ld a,(Op)
  cp 2
  jp nc,fresh    ; delete or rename
  or a
  call z,oneVol
  jp z,dupEnd    ; F5 on one volume
  ld a,(Op)
  or a
  call nz,renew  ; the moved sources
  call other
  jp renew

; (Total): the marked files of the
; first DE on IX's panel, (Src) the
; first and (Mkd) nonzero. None: (Src)
; the cursor HL, (Total) one and (Mkd)
; zero.

tally:
  ld (CurWas),hl
  ld (TopWas),bc
  ld a,d
  or e
  ld hl,0
  call nz,ixMks  ; not a chord
  ld (Total),hl
  ld a,h
  or l
  ld (Mkd),a
  ld hl,-1
  jr nz,nextHL   ; the first
  ld hl,1
  ld (Total),hl
  ld hl,(CurWas)
  jr setSrc      ; the cursor's

; HL: the files marked in IX's panel or
; panel HL. Z: none. Changes all.

ixMks:
  push ix
  pop hl

marked:
  ld de,PMRK
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld b,64
  ld de,0

.byte:
  ld a,(hl)
  inc hl

.bit:
  add a,a
  jr nc,.zero
  inc de         ; the flags kept

.zero:
  jr nz,.bit     ; bits left
  djnz .byte
  ex de,hl
  ld a,h
  or l
  ret

; (Src): the next marked file after
; it. CY: none.

nextMk:
  ld hl,(Src)

nextHL:

.f:
  inc hl
  call inCnt
  ccf
  ret c          ; past the last
  push hl
  call markAt
  and (hl)       ; NC
  pop hl
  jr z,.f

setSrc:
  ld (Src),hl
  ret

; The checks a batch needs once: for
; Backspace the volume as listed and
; writable. CY: A the note.

prep:
  ld a,(Op)
  cp 2
  ccf
  ret nc         ; copies check each

; The same for a rename or a new file.

volOK:
  call roomy     ; save names at WsEnd
  ret c
  call user      ; and the DMA
  call here
  ret c

; CY and A NRO: IX's volume, described
; in Desc, is read-only.

wrOK:
  ld a,(Desc+13)
  rra            ; bit 0: read-only
  ld a,NRO
  ret c
  call softRO
  ld a,NRO
  ret

; Source and destination on IX's drive.
; CY: A NGONE, its volume not there.

here:
  ld a,(ix+PDRV)
  ld (Sd),a
  ld (Dd),a
  call ident
  ld a,NGONE
  ret z          ; NC from its cp
  scf
  ret

; Copy, move or delete (Src). CY: A
; the note.

opOne:
  ld a,(Op)
  cp 2
  jr z,delOne
  call copy
  cp NCOPY
  scf
  ret nz         ; the source kept
  ld a,(Op)
  or a
  ret z          ; NC: copied
  ld a,(Sd)
  ld (Dd),a
  ld hl,Nm
  call del       ; the verified source
  ret nc         ; moved

; Not deleted: the copy stays and the
; source is named Kept.

unwrit:
  ld a,NWRIT

kept:
  push af
  ld a,$60       ; Kept, Nm
  ld de,Left
  call leftOf
  pop af
  scf
  ret

; Delete (Src) by its listed name in
; one directory pass. The BDOS refuses
; a read-only entry before writing it
; and writes each entry as it goes, so
; a failure part way leaves the rest.

delOne:
  call srcNm
  call wild
  ret c          ; A: its note
  ld a,1
  ld (Touch),a
  ld hl,Nm       ; on Dd, the same drive
  call dstDel    ; CY: A the error
  jr nc,.flush   ; deleted
  ld b,a
  ld a,NGONE
  ret z          ; no such file
  ld a,b
  cp 3           ; a read-only file
  ld a,NRO
  jr z,kept
  scf

.flush:
  call nc,flush
  ret nc         ; deleted
  jr unwrit

; CY and A NBADN when Nm holds a ?,
; which the BDOS takes as any byte.

wild:
  ld hl,Nm

; Check a listed name at HL too.

wildAt:
  ld bc,11
  ld a,'?'
  cpir
  ld a,NBADN
  scf
  ret z
  or a
  ret
