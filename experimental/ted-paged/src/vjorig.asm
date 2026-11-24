; W06 immutable original-record view.
; Append-only 512-byte backup packets.
; Header/payload CRCs; negative filter,
; payload cache and 2-KiB lookup hints.
; Checked collisions scan the log.
; Private log, not Save or recovery.
; No source data writes in this module.

; The two 1-KiB source slots end here.
; Hint arena must fit before PUTBUF.
; Reject a larger cache without a new
; layout, rather than aliasing buffers.

OVHINT    EQU   CACHE1+PAGESIZE
OVHEND    EQU   OVHINT+2048
  DS (PUTBUF-OVHEND)>>15

OVINIT:
  xor a
  ld (OVERR),a
  ld a,(OVREADY)
  or a
  jp nz,OVBUSY
  ld a,(EDOPEN)
  or a
  jp z,OVCLOSED
  ld a,(OVWORK)
  dec a
  cp 16
  jp nc,OVRANGE
  call IDVERIFY
  ld a,(IDERR)
  or a
  jp nz,OVCLASH
  ld hl,LENGTH
  ld de,IDBASE+8
  call CMP32
  jp nz,OVCLASH
  ld hl,FCB+1
  ld de,IDBASE+14
  ld b,11
  call IDCMP
  jp nz,OVCLASH
  ld a,(FCB)
  or a
  jr nz,.drive
  ld c,25
  call BDOS
  inc a

.drive:
  ld hl,IDBASE+13
  cp (hl)
  jp nz,OVCLASH
  ld (FCB),a
  ld hl,OVSFCB
  ld de,OVSFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld hl,OVHINT
  ld de,OVHINT+1
  ld bc,2047
  ld (hl),0
  ldir
  ld hl,IDBASE+13
  ld de,OVSFCB
  ld bc,12
  ldir
  ld de,OVSFCB
  ld c,15
  call BDOS
  inc a
  jp z,OVIO
  ld a,(IDBASE+12)
  ld (OVUSER),a
  ld hl,OVSIZE
  ld de,IDBASE+4
  call COPY32
  ld hl,OVOWNER
  ld de,IDBASE
  call COPY32
  ld a,(OVWORK)
  ld (OVDFCB),a
  ld de,OVDFCB
  ld c,15
  call BDOS
  inc a
  jp nz,OVBUSY
  ld a,h
  or a
  jp nz,OVIO
  ld de,OVDFCB
  ld c,22
  call BDOS
  inc a
  jp z,OVIO
  call OVDRAIN
  ld a,(OVERR)
  or a
  ret nz
  ld hl,OVCNT
  call ZERO32
  ld hl,OVTAIL
  call ZERO32
  ld hl,OVBLOOM
  ld de,OVBLOOM+1
  ld bc,127
  ld (hl),0
  ldir
  xor a
  ld (OVCVALID),a
  ld a,1
  ld (OVREADY),a
  ld hl,OVREAD
  ld (PGHOOK),hl
  xor a
  ret

; Record input is physical u32 OVREC.
; Caller must establish fresh source
; identity/ownership before a batch.

OVCHECK:
  xor a
  ld (OVERR),a
  ld (OVFOUND),a
  ld a,(OVREADY)
  or a
  jp z,OVCLOSED
  ld a,(EDOPEN)
  or a
  jp z,OVCLOSED
  ld a,(OVWORK)
  ld hl,OVDFCB
  cp (hl)
  jp nz,OVCLASH
  ld e,$FF
  ld c,32
  call BDOS
  ld hl,OVUSER
  cp (hl)
  jp nz,OVCLASH
  ld hl,OVREC
  ld de,OVSIZE
  call CMP32
  jp c,OVRANGE
  jp z,OVRANGE
  xor a
  ret

; A negative filter hit is certain;
; positives require a checked lookup.

OVLOOK:
  ld a,(OVCVALID)
  or a
  jr z,.filter
  ld hl,OVREC
  ld de,OVCTAG
  call CMP32
  jr nz,.filter
  ld hl,OVCACHE
  ld de,OVPAY
  ld bc,128
  ldir
  ld a,1
  ld (OVFOUND),a
  ret

.filter:
  call OVBIT
  and (hl)
  ret z
  ld a,(OVFAST)
  or a
  jr z,.linear
  call OVHLOC
  ex de,hl
  ld hl,OVAT
  call COPY32
  ld hl,OVAT
  call NONZERO
  jr z,.linear
  ld hl,OVAT
  call DEC32
  ld hl,OVAT
  ld de,OVCNT
  call CMP32
  jr c,.linear
  jr z,.linear
  call OVNUM
  ld hl,OVBUF
  ld (OVIOPTR),hl
  call OVGET
  ld a,(OVERR)
  or a
  ret nz
  call OVHEADER
  ld a,(OVERR)
  or a
  ret nz
  ld hl,OVBUF+4
  ld de,OVREC
  call CMP32
  jp z,.payload

.linear:
  ld hl,OVAT
  call ZERO32

.scan:
  ld hl,OVAT
  ld de,OVCNT
  call CMP32
  ret z
  call OVNUM
  ld hl,OVBUF
  ld (OVIOPTR),hl
  call OVGET
  ld a,(OVERR)
  or a
  ret nz
  call OVHEADER
  ld a,(OVERR)
  or a
  ret nz
  ld hl,OVBUF+4
  ld de,OVREC
  call CMP32
  jr z,.payload
  ld hl,OVAT
  call INC32
  jr .scan

.payload:
  ld hl,OVWREC
  call INC32
  ld hl,OVPAY
  ld (OVIOPTR),hl
  call OVGET
  ld a,(OVERR)
  or a
  ret nz
  call OVPAYCHK
  ld a,(OVERR)
  or a
  ret nz
  jp OVCACHIT

OVBACK:
  call OVCHECK
  or a
  ret nz
  call OVLOOK
  ld a,(OVERR)
  or a
  ret nz
  ld a,(OVFOUND)
  or a
  jr z,.new
  xor a
  ret

.new:
  ld a,(OVTAIL+3)
  or a
  jp nz,OVRANGE
  ld a,(OVTAIL+2)
  cp 2
  jp nc,OVRANGE
  ld hl,OVBUF
  ld de,OVBUF+1
  ld bc,511
  ld (hl),0
  ldir
  ld hl,OVMAGIC
  ld de,OVBUF
  ld bc,4
  ldir
  ld hl,OVBUF+4
  ld de,OVREC
  call COPY32
  ld hl,OVBUF+8
  ld de,OVOWNER
  call COPY32
  ld hl,OVBUF+12
  ld de,OVCNT
  call COPY32
  ld hl,OVSFCB
  ld de,OVREC
  call IXNUMBER
  ld de,OVPAY
  ld c,26
  call BDOS
  ld de,OVSFCB
  ld c,33
  call BDOS
  or a
  jp nz,OVIO
  ld ix,OVPAY
  ld c,128
  call OVHASH
  ld hl,OVBUF+16
  ld de,OVHASHED
  call COPY32
  ld hl,OVEXPECT
  ld de,OVHASHED
  call COPY32
  ld ix,OVBUF
  ld c,28
  call OVHASH
  ld hl,OVBUF+28
  ld de,OVHASHED
  call COPY32
  ld hl,OVWREC
  ld de,OVTAIL
  call COPY32
  ld hl,OVBUF
  ld (OVIOPTR),hl
  ld a,4
  ld (OVLEFT),a

.write:
  ld hl,OVDFCB
  ld de,OVWREC
  call IXNUMBER
  ld de,(OVIOPTR)
  ld c,26
  call BDOS
  ld de,OVDFCB
  ld c,34
  call BDOS
  or a
  jp nz,OVIO
  call OVSTEP
  jr nz,.write
  ld hl,OVNEXT
  ld de,OVWREC
  call COPY32
  call OVDRAIN
  ld a,(OVERR)
  or a
  ret nz
  ld hl,OVWREC
  ld de,OVTAIL
  call COPY32
  ld hl,OVBUF
  ld (OVIOPTR),hl
  ld a,4
  ld (OVLEFT),a

.verify:
  call OVGET
  ld a,(OVERR)
  or a
  ret nz
  call OVSTEP
  jr nz,.verify
  ld hl,OVAT
  ld de,OVCNT
  call COPY32
  call OVHEADER
  ld a,(OVERR)
  or a
  ret nz
  ld hl,OVBUF+4
  ld de,OVREC
  call CMP32
  jp nz,OVIO
  call OVPAYCHK
  ld a,(OVERR)
  or a
  ret nz
  ld hl,OVBUF+16
  ld de,OVEXPECT
  call CMP32
  jp nz,OVIO

; Publish only after all data/checks.

  ld hl,OVTAIL
  ld de,OVNEXT
  call COPY32
  ld hl,OVCNT
  call INC32
  call OVBIT
  or (hl)
  ld (hl),a
  call OVCACHIT
  xor a
  ret

OVREAD:
  ld hl,(DEST)
  ld (OVDST),hl
  ld hl,(FCB+33)
  ld (OVREC),hl
  ld a,(FCB+35)
  ld (OVREC+2),a
  xor a
  ld (OVREC+3),a
  call OVCHECK
  or a
  ret nz
  call OVLOOK
  ld a,(OVERR)
  or a
  ret nz
  ld a,(OVFOUND)
  or a
  jr z,.source
  ld hl,OVPAY
  ld de,(OVDST)
  ld bc,128
  ldir
  xor a
  ret

.source:
  ld hl,OVSFCB
  ld de,OVREC
  call IXNUMBER
  ld de,(OVDST)
  ld c,26
  call BDOS
  ld de,OVSFCB
  ld c,33
  call BDOS
  or a
  jp nz,OVIO
  ret

OVGET:
  ld hl,OVDFCB
  ld de,OVWREC
  call IXNUMBER
  ld de,(OVIOPTR)
  ld c,26
  call BDOS
  ld de,OVDFCB
  ld c,33
  call BDOS
  or a
  jp nz,OVIO
  ret

OVSTEP:
  ld hl,OVWREC
  call INC32
  ld hl,(OVIOPTR)
  ld de,128
  add hl,de
  ld (OVIOPTR),hl
  ld hl,OVLEFT
  dec (hl)
  ret

OVNUM:
  ld hl,OVWREC
  ld de,OVAT
  call COPY32
  ld b,2

.shift:
  push bc
  ld hl,OVWREC
  ld b,4
  or a

.byte:
  rl (hl)
  inc hl
  djnz .byte
  pop bc
  djnz .shift
  ret

OVHEADER:
  ld hl,OVBUF
  ld de,OVMAGIC
  ld b,4
  call IDCMP
  jp nz,OVIO
  ld hl,OVBUF+8
  ld de,OVOWNER
  call CMP32
  jp nz,OVIO
  ld hl,OVBUF+12
  ld de,OVAT
  call CMP32
  jp nz,OVIO
  ld ix,OVBUF
  ld c,28
  call OVHASH
  ld hl,OVBUF+28
  ld de,OVHASHED
  call CMP32
  jp nz,OVIO
  ret

OVPAYCHK:
  ld ix,OVPAY
  ld c,128
  call OVHASH
  ld hl,OVBUF+16
  ld de,OVHASHED
  call CMP32
  jp nz,OVIO
  ret

OVHASH:
  ld hl,$FFFF
  ld de,$FFFF
  call CRCRUN
  ld a,l
  cpl
  ld (OVHASHED),a
  ld a,h
  cpl
  ld (OVHASHED+1),a
  ld a,e
  cpl
  ld (OVHASHED+2),a
  ld a,d
  cpl
  ld (OVHASHED+3),a
  ret

OVCACHIT:
  ld hl,OVPAY
  ld de,OVCACHE
  ld bc,128
  ldir
  ld hl,OVCTAG
  ld de,OVREC
  call COPY32
  ld hl,OVHVAL
  ld de,OVAT
  call COPY32
  ld hl,OVHVAL
  call INC32
  call OVHLOC
  ld de,OVHVAL
  call COPY32
  ld a,1
  ld (OVCVALID),a
  ld (OVFOUND),a
  xor a
  ret

; A direct-mapped hint, never the map.
; Collisions fall back to checked scan.

OVHLOC:
  ld hl,(OVREC)
  ld a,h
  and 1
  ld h,a
  add hl,hl
  add hl,hl
  ld de,OVHINT
  add hl,de
  ret

OVBIT:
  ld a,(OVREC)
  and 7
  ld b,a
  inc b
  ld a,1

.mask:
  djnz .shift
  jr .index

.shift:
  add a,a
  jr .mask

.index:
  push af
  ld hl,(OVREC)
  ld a,h
  and 3
  ld h,a
  ld b,3

.divide:
  srl h
  rr l
  djnz .divide
  ld de,OVBLOOM
  add hl,de
  pop af
  ret

OVDRAIN:
  ld de,OVDFCB
  ld c,16
  call BDOS
  inc a
  jp z,OVIO
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,OVIO
  ret

OVRANGE:
  ld a,1
  jr OVFAIL

OVIO:
  ld a,2
  jr OVFAIL

OVCLASH:
  ld a,3
  jr OVFAIL

OVBUSY:
  ld a,4
  jr OVFAIL

OVCLOSED:
  ld a,5

OVFAIL:
  ld (OVERR),a
  or a
  ret

OVERR:    DB    0
OVREADY:  DB    0
OVWORK:   DB    1
OVUSER:   DB    0
OVCVALID: DB    0
OVFOUND:  DB    0
OVLEFT:   DB    0
OVFAST:   DB    1
OVREC:    DS    4
OVCNT:    DS    4
OVTAIL:   DS    4
OVNEXT:   DS    4
OVSIZE:   DS    4
OVOWNER:  DS    4
OVAT:     DS    4
OVWREC:   DS    4
OVCTAG:   DS    4
OVEXPECT: DS    4
OVHASHED: DS    4
OVHVAL:   DS    4
OVIOPTR:  DW    0
OVDST:    DW    0
OVMAGIC:  DB    "OVB1"
OVDFCB:   DB    1,"EDIT    OVB"
  DS 24
OVSFCB:   DS    36
OVBUF     EQU   $5A00
OVPAY     EQU   OVBUF+128
OVBLOOM   EQU   $5C00
OVCACHE   EQU   $5C80
