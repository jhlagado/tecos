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
  call 5
  cp $FF         ; FFh alone is failure
  jr z,TEMPMAKE  ; unused name found
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call 5
  cp $FF         ; FFh alone is failure
  jp z,IOERR

; Open copied the occupied entry's
; attribute bits into the name. Clear
; them so later probes and the file
; made carry no R/O or SYS mark.

  ld hl,OUTFCB+1
  ld b,11        ; name and type bytes

TEMPCLR:
  res 7,(hl)     ; attribute bit
  inc hl
  djnz TEMPCLR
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
  call 5
  cp $FF         ; FFh alone is failure
  jp z,IOERR
  ld a,1         ; own this open handle
  ld (OUTOPEN),a
  ld (OWNED),a   ; only our temporary
  ret

; Publish the finished COM by rename.
; The temporary must close first and
; the final name must still be unused.
; Success exits to TEC-OS with status0.

PUBLISH:
  ld a,(OUTIDX)  ; pending record bytes
  or a
  call nz,FLUSH  ; flush pending record
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call 5
  cp $FF         ; FFh alone is failure
  jp z,IOERR
  xor a          ; closed before rename

; Cleanup must not close this FCB again.

  ld (OUTOPEN),a
  call DROPCAN   ; release closed source
  call NOFINAL   ; final still absent
  ld hl,OUTFCB
  ld de,RENFCB
  ld bc,12       ; old and new 8.3 names
  ldir
  ld hl,FINFCB

; new name field in rename

  ld de,RENFCB+16
  ld bc,12       ; old and new 8.3 names
  ldir
  ld de,RENFCB
  ld c,23        ; publish by rename
  call 5
  cp $FF         ; FFh alone is failure
  jp z,IOERR
  xor a          ; publication succeeded
  ld (OWNED),a   ; output is now final
  ld de,OKMSG
  ld c,9         ; CP/M diagnostic text
  call 5
  ld de,0        ; successful exit code
  jp FINISH
