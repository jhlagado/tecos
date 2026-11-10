; Failed builds preserve existing files.
; Output stays temporary until close
; and rename succeed.

; Open a temporary on the source drive.
; Return with OUTFCB open and OWNED=1.
; BDOS may change all registers.
; Errors end compilation.

MAKETEMP:
  ld a,(SRCFCB)
  ld (OUTFCB),a
  ld hl,TEMPNAME
  ld de,OUTFCB+1
  ld bc,11       ; private 8.3 name
  ldir

; Keep unfinished output from earlier
; builds by skipping occupied names.

TEMPPROB:
  ld hl,OUTFCB
  call INITFCB   ; fresh probe state
  ld de,OUTFCB
  ld c,15        ; BDOS open
  call BDOSFF    ; FFh is failure
  jr z,TEMPMAKE  ; unused name found
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; FFh is failure
  jp z,IOERR

; Open copied the occupied entry's
; attribute bits into the name. Clear
; them so later probes and the file
; made carry no R/O or SYS mark.

  ld hl,OUTFCB+1
  call CLRATTR   ; no R/O or SYS mark
  ld hl,OUTFCB+8
  ld b,6

; Carry through all six digits, stopping
; rather than wrapping the namespace.

TEMPNEXT:
  inc (hl)       ; next candidate digit
  ld a,(hl)
  cp '9'+1       ; decimal carry
  jr c,TEMPPROB
  ld (hl),'0'    ; carry into left digit
  dec hl
  djnz TEMPNEXT
  jp CAPACITY    ; name space exhausted

TEMPMAKE:
  ld hl,OUTFCB
  call INITFCB   ; make has fresh state
  ld de,OUTFCB
  ld c,22        ; create unused file
  call BDOSFF    ; FFh is failure
  jp z,IOERR
  ld a,1         ; own this open handle
  ld (OUTOPEN),a
  ld (OWNED),a   ; only our temporary
  ret

; Publish the finished COM by rename.
; The temporary closes first. An old COM
; of that name is renamed to a backup,
; BZnnnnnn.$$B with the temporary's
; digits, so it is never lost: if the
; new COM can't take the name, the old
; one gets it back. A backup name in use
; is refused, since it could hold an old
; COM. The backup goes on success, which
; exits with status 0.

PUBLISH:
  ld a,(OUTIDX)  ; pending record bytes
  or a
  call nz,FLUSH  ; flush pending record
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call BDOSFF    ; FFh is failure
  jp z,IOERR
  xor a          ; closed before rename

; Cleanup must not close this FCB again.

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
  xor a          ; publication succeeded
  ld (OWNED),a   ; output is now final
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
  ld c,9         ; CP/M diagnostic text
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
  jp BDOSFF      ; FFh is failure

; Open the file named at HL in RENFCB.
; Returns Z when it is absent. All
; registers change.

RENOPEN:
  ld de,RENFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,RENFCB
  call INITFCB   ; a fresh FCB
  ld de,RENFCB
  ld c,15        ; BDOS open
  jp BDOSFF      ; FFh is failure
