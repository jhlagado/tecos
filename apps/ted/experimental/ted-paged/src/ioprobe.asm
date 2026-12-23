; Native sequential I/O baseline.
; MODE=0 reads, MODE=1 copies to a new
; WORK.TMP. BATCH=1..16 records. The
; reserved buffer is always 2048 bytes.
; Source and existing target preserved
; on rejection; owned scratch removed
; on reported failure. No replacement
; or power-failure guarantee is made.

BDOS      EQU   5
STACK     EQU   $3F00
BUFFER    EQU   $4000
BUFEND    EQU   BUFFER+2048

  ORG $100
  ld sp,STACK

PARK:
  jp PARK

; Host calls RUN only at PARK. Every
; file operation executes ROM BDOS.

RUN:
  xor a
  ld (ERROR),a
  ld (CLEANERR),a
  ld (SRCOPEN),a
  ld (OWNED),a
  ld (ATEND),a
  ld (PHASE),a
  ld a,(BATCH)
  dec a
  cp 16
  jp nc,BADARG
  ld a,(MODE)
  cp 2
  jp nc,BADARG
  ld hl,SRCFCB+12
  call RESETF
  ld hl,OUTFCB+12
  call RESETF
  ld e,$FF
  ld c,45
  call BDOS
  ld de,SRCFCB
  ld c,15
  call BDOS
  inc a
  jp z,OPENERR
  ld a,1
  ld (SRCOPEN),a
  ld a,(MODE)
  or a
  jr z,READSET
  ld de,OUTFCB
  ld c,15
  call BDOS
  inc a
  jp nz,EXISTS
  ld de,OUTFCB
  ld c,22
  call BDOS
  inc a
  jp z,MAKEERR
  ld a,1
  ld (OWNED),a

READSET:
  xor a
  ld (FILLED),a
  ld hl,BUFFER
  ld (BUFAT),hl

READREC:
  ld a,1
  ld (PHASE),a
  ld de,(BUFAT)
  ld c,26
  call BDOS
  ld de,SRCFCB
  ld c,20
  call BDOS
  or a
  jr z,READOK
  cp 1
  jp nz,READERR
  ld (ATEND),a
  jr WRITESET

READOK:
  ld hl,FILLED
  inc (hl)
  ld a,(BATCH)
  cp (hl)
  jr z,WRITESET
  call ADVANCE
  jr READREC

WRITESET:
  ld a,(MODE)
  or a
  jr z,BATCHEND
  ld a,(FILLED)
  or a
  jr z,BATCHEND
  ld hl,BUFFER
  ld (BUFAT),hl

WRITEREC:
  ld a,2
  ld (PHASE),a
  ld de,(BUFAT)
  ld c,26
  call BDOS
  ld de,OUTFCB
  ld c,21
  call BDOS
  or a
  jp nz,WRITEERR
  call ADVANCE
  ld hl,FILLED
  dec (hl)
  jr nz,WRITEREC

BATCHEND:
  ld a,(ATEND)
  or a
  jr z,READSET
  call CLOSESRC
  ld a,(ERROR)
  or a
  jp nz,CLEANUP
  ld a,(OWNED)
  or a
  jr z,FLUSHEND
  ld a,3
  ld (PHASE),a
  ld de,OUTFCB
  ld c,16
  call BDOS
  inc a
  jp z,CLOSEERR

FLUSHEND:
  ld a,4
  ld (PHASE),a
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,FLUSHERR
  ret

; Same memory reservation regardless
; of active batching. BDOS may clobber
; caller registers; all state is RAM.

ADVANCE:
  ld hl,(BUFAT)
  ld de,128
  add hl,de
  ld (BUFAT),hl
  ret

RESETF:
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,23
  ldir
  ret

CLOSESRC:
  ld a,(SRCOPEN)
  or a
  ret z
  ld a,3
  ld (PHASE),a
  ld de,SRCFCB
  ld c,16
  call BDOS
  inc a
  jr z,.failed
  xor a
  ld (SRCOPEN),a
  ret

.failed:
  ld a,5
  ld (ERROR),a
  ret

BADARG:
  ld a,7
  jr SETERR

OPENERR:
  ld a,1
  jr SETERR

MAKEERR:
  ld a,2
  jr SETERR

READERR:
  ld a,3
  jr SETERR

WRITEERR:
  ld a,4
  jr SETERR

CLOSEERR:
  ld a,5
  jr SETERR

FLUSHERR:
  ld a,6
  jr SETERR

EXISTS:
  ld a,8

SETERR:
  ld (ERROR),a

; Keep the primary error. Cleanup
; failure is separately visible.
; This is not a publication protocol.

CLEANUP:
  ld a,5
  ld (PHASE),a
  ld a,(SRCOPEN)
  or a
  jr z,.target
  ld de,SRCFCB
  ld c,16
  call BDOS
  call CHECKCL

.target:
  ld a,(OWNED)
  or a
  jr z,.flush
  ld de,OUTFCB
  ld c,16
  call BDOS
  call CHECKCL
  ld de,OUTFCB
  ld c,19
  call BDOS
  call CHECKCL

.flush:
  ld e,0
  ld c,48
  call BDOS
  call CHECKCL
  ret

CHECKCL:
  inc a
  ret nz
  ld a,1
  ld (CLEANERR),a
  ret

MODE:     DB    1
BATCH:    DB    1
ERROR:    DB    0
CLEANERR: DB    0
SRCOPEN:  DB    0
OWNED:    DB    0
ATEND:    DB    0
FILLED:   DB    0
PHASE:    DB    0
BUFAT:    DW    BUFFER
SRCFCB:   DB    0,"SOURCE  TXT"
  DS 24
OUTFCB:   DB    0,"WORK    TMP"
  DS 24

CODEEND:
  DS (STACK-256-$)>>15
