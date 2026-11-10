; Output files and publication. Pass 2
; writes a temporary, BZnnnnnn.$$$ on
; the source drive, and only a closed
; temporary that matched pass 1 is
; renamed to the final COM. An old COM
; is moved aside to BZnnnnnn.$$B first,
; so a failed build loses no file.
; OUTOPEN, OWNED and BAKOWN say what
; this run has open or made, for ERROR
; to close and name.

; RENFCB holds a rename's two names: the
; old drive and 8.3 name at 0, the new
; at 16.

; Make a temporary on the source drive,
; under the first BZnnnnnn.$$$ name not
; in use. Returns with it open in
; OUTFCB, OUTOPEN and OWNED set. A BDOS
; failure is IOERR, and all names in use
; is CAPACITY. All registers may change.

MAKETEMP:
  ld a,(SRCFCB)
  ld (OUTFCB),a
  ld hl,TEMPNAME
  ld de,OUTFCB+1
  ld bc,11       ; BZ000000.$$$
  ldir

; A name in use may hold the output of
; an earlier failed build, so it is
; skipped, not reused. So is a name
; whose backup, type $$B, is left over,
; as PUBLISH could not move an old COM
; aside under it.

TEMPPROB:
  call TEMPOPEN  ; NZ: the $$$ is there
  jr nz,TEMPUSED
  ld hl,BAKTYPE
  call TEMPTYPE  ; probe the backup
  call TEMPOPEN
  push af        ; NZ: it is there
  ld hl,TEMPNAME+8
  call TEMPTYPE  ; back to $$$
  pop af
  jr z,TEMPMAKE  ; unused name found

; Open copied the occupied entry's
; attribute bits into the name. Clear
; them so later probes and the file
; made carry no R/O or SYS mark.

TEMPUSED:
  ld hl,OUTFCB+1
  call CLRATTR   ; no R/O or SYS mark
  ld hl,OUTFCB+8
  ld b,6

; Count up through the six digits, from
; the last, and stop rather than wrap
; back to BZ000000.

TEMPNEXT:
  inc (hl)       ; next candidate digit
  ld a,(hl)
  cp '9'+1       ; decimal carry
  jr c,TEMPPROB
  ld (hl),'0'    ; carry into left digit
  dec hl
  djnz TEMPNEXT
  jp CAPACITY    ; every name in use

TEMPMAKE:
  ld hl,OUTFCB
  call INITFCB   ; make has fresh state
  ld de,OUTFCB
  ld c,22        ; make the file
  call BDOSFF    ; Z: it failed
  jp z,IOERR
  ld a,1         ; ERROR closes it
  ld (OUTOPEN),a
  ld (OWNED),a   ; and names it
  ret

; Open the name in OUTFCB and, when it
; is there, close it again. Returns Z
; when it is absent. A failed close is
; IOERR. All registers change.

TEMPOPEN:
  ld hl,OUTFCB
  call INITFCB   ; fresh probe state
  ld de,OUTFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; Z: it failed
  ret z          ; absent
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; Z: it failed
  jp z,IOERR
  ret            ; NZ: it is there

; Copy the three type bytes at HL into
; OUTFCB. BC, DE and HL change.

TEMPTYPE:
  ld de,OUTFCB+9
  ld bc,3        ; the type
  ldir
  ret

; Publish the finished COM by rename.
; The temporary closes first. An old COM
; of that name is renamed to a backup,
; BZnnnnnn.$$B with the temporary's
; digits, so it is never lost: if the
; new COM can't take the name, the old
; one gets it back. A backup name in use
; is refused, since it could hold an old
; COM. The backup is deleted on success,
; which prints "COM written" and exits
; through FINISH with code 0. A failure
; is IOERR. Never returns.

PUBLISH:
  ld a,(OUTIDX)  ; bytes in the record
  or a
  call nz,FLUSH  ; write the last one
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; Z: it failed
  jp z,IOERR
  xor a          ; ERROR leaves it be
  ld (OUTOPEN),a
  ld a,(FINEXIST)
  or a           ; an old COM to keep?
  jr z,PUBNEW

; The backup's name: the temporary's
; drive and name, type $$B.

  ld hl,OUTFCB
  ld de,BAKNAME
  ld bc,9        ; drive and name
  ldir
  ld hl,BAKTYPE
  ld bc,3        ; type $$B
  ldir
  ld hl,BAKNAME
  call RENOPEN   ; Z: the name is free
  jp nz,IOERR
  ld hl,FINFCB
  ld de,BAKNAME
  call RENAME    ; old COM to backup
  jp z,IOERR     ; nothing changed
  ld a,1         ; the backup is ours
  ld (BAKOWN),a

PUBNEW:
  ld hl,OUTFCB
  ld de,FINFCB
  call RENAME    ; the new COM in place
  jr nz,PUBOK
  ld a,(BAKOWN)
  or a           ; an old COM to undo?
  jp z,IOERR
  ld hl,BAKNAME
  ld de,FINFCB
  call RENAME    ; the old COM back
  jp z,IOERR     ; ERROR names both
  xor a          ; restored
  ld (BAKOWN),a
  jp IOERR

PUBOK:
  xor a          ; the temporary is now
  ld (OWNED),a   ; the final COM
  ld a,(BAKOWN)
  or a           ; a backup to remove?
  jr z,PUBMSG
  ld hl,BAKNAME
  call RENOPEN   ; its FCB, opened
  ld de,RENFCB
  ld c,19        ; delete it
  call 5
  xor a          ; gone
  ld (BAKOWN),a

PUBMSG:
  ld de,OKMSG
  ld c,9         ; COM written
  call 5
  ld de,0        ; successful exit code
  jp FINISH

; Rename the file named at HL, a drive
; and 8.3 name, to the name at DE.
; Returns Z on failure. All registers
; change.

RENAME:
  push de
  ld de,RENFCB   ; old name first
  ld bc,12
  ldir
  pop hl
  ld de,RENFCB+16
  ld bc,12       ; then the new
  ldir
  ld de,RENFCB
  ld c,23        ; BDOS rename
  jp BDOSFF      ; Z: it failed

; Open the file named at HL, a drive and
; 8.3 name, in RENFCB. Returns Z when it
; is absent. It is not written, so it is
; not closed. All registers change.

RENOPEN:
  ld de,RENFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,RENFCB
  call INITFCB   ; a fresh FCB
  ld de,RENFCB
  ld c,15        ; BDOS open
  jp BDOSFF      ; Z: it failed
