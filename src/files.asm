; Owned temporary creation and
; publication. Old final and temporary
; files are never removed to make room.
; Close and rename results are checked
; before reporting success.

; Claim an unused BZ000000.$$$ name on
; the source drive. Probe and close
; existing candidates without changing
; them. Increment six decimal digits
; before retrying. Returns with OUTFCB
; open and OWNED set; failure
; terminates. BDOS may change all
; registers; no existing temporary is
; deleted.

MAKETEMP:
  ld a,(SRCFCB)
  ld (OUTFCB),a
  ld hl,TEMPNAME
  ld de,OUTFCB+1
  ld bc,11       ; private 8.3 name
  ldir

; Probe without erasing: another run may
; own an existing temporary.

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
  ld c,22        ; claim unused name
  call 5
  cp $FF         ; FFh alone is failure
  jp z,IOERR
  ld a,1         ; own this open handle

; temporary still open

  ld (OUTOPEN),a
  ld (OWNED),a   ; only our temporary
  ret

; Publish only after the last scan and
; source close succeed. Flush, check
; output close, recheck the final name,
; then rename the owned temporary. Only
; then clear ownership and report
; success. No return: FINISH warm boots
; with status zero. BDOS may change all
; registers. Failure preserves the
; temporary name.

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
  ld (OWNED),a   ; no temporary to erase
  ld de,OKMSG
  ld c,9         ; CP/M diagnostic text
  call 5
  ld de,0        ; rename published it
  jp FINISH
