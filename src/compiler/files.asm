; Output files and publication. Pass 2
; writes a temporary, BZnnnnnn.$$$ on
; the source drive, and only a closed
; temporary that matched pass 1 is
; renamed to the final COM. An old COM
; is moved aside to BZnnnnnn.$$B first,
; so a failed build loses no file.
; OUTOPEN, OWNED and BAKOWN say what
; this run has open or made, for error
; to close and name.

; RENFCB holds a rename's two names: the
; old drive and 8.3 name at 0, the new
; at 16.

; Make a temporary on the source drive,
; under the first BZnnnnnn.$$$ name not
; in use. Returns with it open in
; OUTFCB, OUTOPEN and OWNED set. A BDOS
; failure is ioErr, and all names in use
; is capacity. All registers may change.

makeTemp:
  ld a,(SRCFCB)
  ld (OUTFCB),a
  ld hl,TempName
  ld de,OUTFCB+1
  ld bc,11       ; BZ000000.$$$
  ldir

; A name in use may hold the output of
; an earlier failed build, so it is
; skipped, not reused. So is a name
; whose backup, type $$B, is left over,
; as publish could not move an old COM
; aside under it.

tempProb:
  call tempOpen  ; NZ: the $$$ is there
  jr nz,tempUsed
  ld hl,BakType
  call tempType  ; probe the backup
  call tempOpen
  push af        ; NZ: it is there
  ld hl,TempName+8
  call tempType  ; back to $$$
  pop af
  jr z,tempMake  ; unused name found

; Open copied the occupied entry's
; attribute bits into the name. Clear
; them so later probes and the file
; made carry no R/O or SYS mark.

tempUsed:
  ld hl,OUTFCB+1
  call clrAttr   ; no R/O or SYS mark
  ld hl,OUTFCB+8
  ld b,6

; Count up through the six digits, from
; the last, and stop rather than wrap
; back to BZ000000.

tempNext:
  inc (hl)       ; next candidate digit
  ld a,(hl)
  cp '9'+1       ; decimal carry
  jr c,tempProb
  ld (hl),'0'    ; carry into left digit
  dec hl
  djnz tempNext
  jp capacity    ; every name in use

tempMake:
  ld hl,OUTFCB
  call initFcb   ; make has fresh state
  ld de,OUTFCB
  ld c,22        ; make the file
  call bdosFf    ; Z: it failed
  jp z,ioErr
  ld a,1         ; error closes it
  ld (OUTOPEN),a
  ld (OWNED),a   ; and names it
  ret

; Open the name in OUTFCB and, when it
; is there, close it again. Returns Z
; when it is absent. A failed close is
; ioErr. All registers change.

tempOpen:
  ld hl,OUTFCB
  call openFcb   ; Z: it failed
  ret z          ; absent
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call bdosFf    ; Z: it failed
  jp z,ioErr
  ret            ; NZ: it is there

; Copy the three type bytes at HL into
; OUTFCB. BC, DE and HL change.

tempType:
  ld de,OUTFCB+9

copy3:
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
; through finish with code 0. A failure
; is ioErr. Never returns.

publish:
  ld a,(OUTIDX)  ; bytes in the record
  or a
  call nz,flush  ; write the last one
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call bdosFf    ; Z: it failed
  jp z,ioErr
  xor a          ; error leaves it be
  ld (OUTOPEN),a
  ld a,(FINEXIST)
  or a           ; an old COM to keep?
  jr z,pubNew

; The backup's name: the temporary's
; drive and name, type $$B.

  ld hl,OUTFCB
  ld de,BAKNAME
  ld bc,9        ; drive and name
  ldir
  ld hl,BakType
  ld bc,3        ; type $$B
  ldir
  ld hl,BAKNAME
  call reNopen   ; Z: the name is free
  jp nz,ioErr
  ld hl,FINFCB
  ld de,BAKNAME
  call rename    ; old COM to backup
  jp z,ioErr     ; nothing changed
  ld a,1         ; the backup is ours
  ld (BAKOWN),a

pubNew:
  ld hl,OUTFCB
  ld de,FINFCB
  call rename    ; the new COM in place
  jr nz,pubOk
  ld a,(BAKOWN)
  or a           ; an old COM to undo?
  jp z,ioErr
  ld hl,BAKNAME
  ld de,FINFCB
  call rename    ; the old COM back
  jp z,ioErr     ; error names both
  xor a          ; restored
  ld (BAKOWN),a
  jp ioErr

pubOk:
  xor a          ; the temporary is now
  ld (OWNED),a   ; the final COM
  ld a,(BAKOWN)
  or a           ; a backup to remove?
  jr z,pubMsg
  ld hl,BAKNAME
  call reNopen   ; its FCB, opened
  ld de,RENFCB
  ld c,19        ; delete it
  call 5
  xor a          ; gone
  ld (BAKOWN),a

pubMsg:
  ld de,OkMsg
  call pr9       ; COM written
  ld de,0        ; successful exit code
  jp finish

; Rename the file named at HL, a drive
; and 8.3 name, to the name at DE.
; Returns Z on failure. All registers
; change.

rename:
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
  jp bdosFf      ; Z: it failed

; Open the file named at HL, a drive and
; 8.3 name, in RENFCB. Returns Z when it
; is absent. It is not written, so it is
; not closed. All registers change.

reNopen:
  ld de,RENFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,RENFCB
  jp openFcb     ; Z: it failed
