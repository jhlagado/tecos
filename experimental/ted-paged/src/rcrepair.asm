; Repair only after full inspection.
; Caller supplies explicit transaction
; pins; not a production owner protocol.
; Preserve journals on every failure.

RCRECOV:
  xor a
  ld (RCFIXED),a
  call RCINSPEC
  ld a,(JERR)
  or a
  ret nz
  ld a,(RCWIT)
  or a
  ret nz
  ld a,(RCACTION)
  cp 2
  ld a,1
  jr nz,.before
  ld a,2

.before:
  ld hl,RCMATCH
  and (hl)
  jp nz,.receipt
  ld a,(JSRCFCB+9)
  and $80
  jp nz,JRO
  xor a
  ld (JPREVOK),a
  ld hl,JINDEX
  call ZERO32
  ld hl,RCJPOS
  call ZERO32
  ld a,4
  ld (RCJPOS),a

.group:
  ld hl,JINDEX
  ld de,JCOUNT
  call CMP32
  jr z,.drain
  call RCNEXT
  ld a,(JERR)
  or a
  jp nz,JUNSURE
  ld hl,JSRCFCB
  ld (JFILE),hl
  ld hl,JRNUM
  ld de,JPACK+4
  call COPY32
  ld a,(JNVALID)
  ld (JRECS),a
  ld a,(RCACTION)
  cp 2
  ld hl,JBEFORE
  jr nz,.buffer
  ld hl,JAFTER

.buffer:
  ld (JBUF),hl
  call JWRITE
  ld a,(JERR)
  or a
  jp nz,JUNSURE
  ld hl,JINDEX
  call INC32
  jr .group

.drain:
  ld hl,JSRCFCB
  ld (JFILE),hl
  call JDRAIN
  ld a,(JERR)
  or a
  jp nz,JUNSURE
  call IDSCAN
  ld a,(IDERR)
  or a
  jp nz,JUNSURE
  ld hl,IDREC
  ld de,JHEAD+28
  call CMP32
  jp nz,JUNSURE
  ld a,(RCACTION)
  cp 2
  ld de,JHEAD+40
  jr nz,.crc
  ld de,JHEAD+44

.crc:
  ld hl,IDCRC
  call CMP32
  jp nz,JUNSURE
  ld hl,IDLEN
  ld de,JHEAD+32
  call CMP32
  jp nz,JUNSURE
  ld a,1
  ld (RCFIXED),a

.receipt:
  ld a,(RCCERT)
  or a
  ld a,1
  jr nz,.publish
  ld a,(RCACTION)
  cp 1
  ret nz
  ld a,2

; No valid receipt is overwritten. An
; invalid marker permits certification
; only for an exact checked snapshot.

.publish:
  ld (JMKIND),a
  call JTERMIN
  ld a,(JERR)
  or a
  jp nz,JUNSURE
  ld a,(JMKIND)
  inc a
  ld (RCACTION),a
  ret

RCFIXED:  DB    0
