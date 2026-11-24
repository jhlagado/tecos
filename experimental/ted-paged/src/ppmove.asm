; Prepared forward replacement over one
; RPI1 record. Header flag 0 records a
; request, 1 prepares it and authorizes
; the moves, 2 marks it complete. Only
; this file writes flags 1 and 2.
; Every phase starts from a fresh
; inspection; a torn header write
; leaves either the pristine or the
; complete namespace.

; PPCHECK reads any flag. PPPREP needs
; flag 0 and the pristine partition.
; PPMOVE needs flag 1 or 2 and finishes
; the moves from whatever recognised
; state it finds. PPRETIRE needs flag 2
; and the complete partition, fully
; read, and deletes the record. PRIOR
; stays as the previous version's
; backup.

PPMAIN:
  ld a,7         ; All three flags read.
  ld (RPFMASK),a
  call PPRUN
  ld a,(DPERR)
  or a
  ret nz
  ld a,(PPOPX)
  or a
  ret z          ; PPCHECK: read only.
  cp 3
  jp z,PPRET
  dec a
  jr nz,.move
  ld a,(PPFLAG)
  or a
  jp nz,DSFOREIG
  ld a,(PPSTATE)
  cp 1
  jp nz,DSFOREIG
  ld a,1
  jp PPMARK

.move:
  ld a,(PPFLAG)
  or a
  jp z,DSFOREIG  ; Flag 0: no authority.
  cp 2
  jr nz,.loop

; Complete: nothing to move.

  ld a,(PPSTATE)
  cp 5
  jp nz,DSFOREIG
  ret

.loop:
  ld a,(PPSTATE)
  cp 5
  jr z,.term
  ld (PPLAST),a
  call PPREN
  ld a,(DPERR)
  or a
  ret nz
  ld a,1         ; Names, not contents.
  ld (PPQUICK),a
  call PPRUN
  ld a,(DPERR)
  or a
  ret nz
  ld a,(PPLAST)
  ld hl,PPSTATE
  cp (hl)
  jr c,.loop     ; It moved forward.
  ld a,(PPRRES)  ; No progress: the
                 ; rename's own answer
                 ; names the class.
  inc a
  jp z,DSIO
  jp DSFOREIG

.term:
  ld a,(PPRENS)
  or a
  jr z,.mark     ; Fully read already.
  xor a
  ld (PPQUICK),a
  call PPRUN
  ld a,(DPERR)
  or a
  ret nz
  ld a,(PPSTATE)
  cp 5
  jp nz,DSFOREIG

.mark:
  ld a,2
  jp PPMARK

; Retire a complete request: delete the
; record once a full inspection has
; read both versions. A later Save can
; then make a new one. A fresh search
; must no longer find it.

PPRET:
  ld a,(PPFLAG)
  cp 2
  jp nz,DSFOREIG
  ld a,(PPSTATE)
  cp 5
  jp nz,DSFOREIG
  ld a,1
  ld (PPWSTATE),a
  ld hl,PPFCB
  ld de,PPFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld a,(DPDRIVE)
  ld (PPFCB),a
  ld hl,RPCAT
  ld de,PPFCB+1
  ld bc,11
  ldir
  ld de,PPFCB
  ld c,19
  call BDOS
  ld (PPRRES),a
  ld de,0
  ld c,48
  call BDOS
  or a
  jp nz,DSIO
  ld de,PPFCB
  ld c,17
  call BDOS
  inc a
  jp nz,DSIO     ; Still there.
  ld a,2
  ld (PPWSTATE),a
  ret

; Rename the next family: states 1-2
; move old SOURCE to PRIOR, 3-4 move new
; EXPORT to SOURCE. TEC-OS renames each
; matching entry in turn, so a partial
; move finishes by the same call. The
; directory is flushed before the next
; inspection.

PPREN:
  ld a,1
  ld (PPWSTATE),a
  ld hl,PPRENS
  inc (hl)
  ld hl,PPFCB
  ld de,PPFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld a,(PPSTATE)
  cp 3
  ld hl,RPHOLD+51
  ld de,RPHOLD+87
  jr c,.go
  ld hl,RPHOLD+76
  ld de,RPHOLD+51

.go:
  push de
  ld de,PPFCB+1
  ld bc,11
  ldir
  pop hl
  ld de,PPFCB+17
  ld bc,11
  ldir
  ld a,(DPDRIVE)
  ld (PPFCB),a
  ld (PPFCB+16),a
  ld de,PPFCB
  ld c,23
  call BDOS
  ld (PPRRES),a
  ld de,0
  ld c,48
  call BDOS
  or a
  jp nz,DSIO
  ret

; Rewrite the header with flag A and
; verify it by a fresh load. Only the
; header record changes.

PPMARK:
  ld (PPNEWF),a
  ld (RPHOLD+7),a
  call RPHCRC
  ld c,29
  ld de,0
  call BDOS
  ld a,(DPDRIVE)
  and l
  jp nz,DSFOREIG
  call RPSETUP
  ld a,(DPERR)
  or a
  ret nz
  call DSOPEN
  ld a,(DPERR)
  or a
  ret nz
  ld hl,(DSNREC)
  ld (DSFCB+33),hl
  xor a
  ld (DSFCB+35),a
  ld de,RPHOLD
  ld c,26
  call BDOS
  ld a,1
  ld (PPWSTATE),a
  ld c,34
  call DSFILEIO
  or a
  jp nz,DSIO
  call DSCLOSE
  ld a,(DPERR)
  or a
  ret nz
  ld a,1
  ld (DPBUSY),a
  call RPREAD
  ld a,(DPERR)
  or a
  ret nz
  ld a,(PPNEWF)
  ld hl,RPHOLD+7
  cp (hl)
  jp nz,DSFOREIG
  ld (PPFLAG),a
  ld a,2
  ld (PPWSTATE),a
  ret

PPNEWF:   DB    0
PPFCB:    DS    36
