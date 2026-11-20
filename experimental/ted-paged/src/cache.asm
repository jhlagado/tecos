; Experimental TED document cache, slice
; PG1. Read-only backing store.
; The probe calls PGOPEN/PGGET through
; real TEC-OS BDOS, never a host trap.
; Caller writes OFFSET (u32); PGGET
; returns A=byte on ERROR=0.
; ERROR: 0 success, 1 EOF, 2 I/O, 3
; offset >=16 MiB, 4 not open.
; LENGTH is exact text bytes before SUB
; or physical EOF (u32).
; Two-slot LRU; only fully fetched pages
; receive a valid tag.
; PAGEBITS is supplied by the root, 10
; or 11. No console/UI dependency.

PAGESIZE  EQU   1<<PAGEBITS
RECORDS   EQU   PAGESIZE/128
CACHE0    EQU   $4000
CACHE1    EQU   CACHE0+PAGESIZE
STACK     EQU   $3F00

  ORG $100
  jp START

START:
  ld sp,STACK
  call PGOPEN

PARK:
  jp PARK

; Initialize the source FCB and count
; logical bytes with a bounded buffer.
; This deliberately separates
; length/import from cached random
; access.

PGOPEN:
  call PGCLOSE
  ld a,(ERROR)
  or a
  ret nz
  xor a
  ld (OPENED),a
  ld hl,0
  ld (PGHOOK),hl
  ld (VALID0),a
  ld (VALID1),a
  ld (NEXT),a
  ld hl,LENGTH
  ld de,LENGTH+1
  ld bc,4*5-1
  ld (hl),a
  ldir
  ld hl,FCB+12
  ld de,FCB+13
  ld bc,23
  ld (hl),a
  ldir
  ld e,$FF
  ld c,45
  call BDOS
  ld de,FCB
  ld c,15
  call BDOS
  inc a
  jp z,IOERROR

.scan:
  ld de,SCANBUF
  ld c,26
  call BDOS
  ld de,FCB
  ld c,20
  call BDOS
  or a
  jr z,.bytes
  cp 1
  jp nz,IOERROR
  jr .done

.bytes:
  ld hl,SCANBUF
  ld b,128

.byte:
  ld a,(hl)
  cp $1A
  jr z,.done
  push hl
  ld hl,LENGTH
  call COUNT
  pop hl
  inc hl
  djnz .byte
  jr .scan

.done:
  ld a,1
  ld (OPENED),a
  xor a
  ld (ERROR),a
  ret

; Release the read-only FCB without
; publishing a document or touching
; text.

PGCLOSE:
  xor a
  ld (ERROR),a
  ld a,(OPENED)
  or a
  ret z
  ld de,FCB
  ld c,16
  call BDOS
  inc a
  jp z,IOERROR
  xor a
  ld (OPENED),a
  ld (VALID0),a
  ld (VALID1),a
  ret

; Compare u32 OFFSET against LENGTH,
; before touching cache or file state.

PGGET:
  xor a
  ld (ERROR),a
  ld a,(OPENED)
  or a
  jp z,NOTOPEN
  ld a,(OFFSET+3)
  or a
  jp nz,RANGE
  ld hl,OFFSET+3
  ld de,LENGTH+3
  ld b,4

.cmp:
  ld a,(de)
  cp (hl)
  jr c,.eof
  jr nz,.inside
  dec hl
  dec de
  djnz .cmp

.eof:
  ld a,1
  jp SETERR

.inside:
  ld hl,(OFFSET)
  ld a,h
  and HIGH(PAGESIZE-1)
  ld h,a
  ld (WITHIN),hl
  ld hl,(OFFSET)
  ld de,(OFFSET+2)
  ld b,PAGEBITS

.shift:
  srl d
  rr e
  rr h
  rr l
  djnz .shift
  ld (PAGEID),hl
  ld a,(VALID0)
  or a
  jr z,.check1
  ld de,(TAG0)
  or a
  sbc hl,de
  jr z,.hit0

.check1:
  ld a,(VALID1)
  or a
  jr z,.miss
  ld hl,(PAGEID)
  ld de,(TAG1)
  or a
  sbc hl,de
  jr z,.hit1

.miss:
  ld hl,MISSES
  call COUNT
  ld a,(NEXT)
  ld (SLOT),a
  or a
  ld hl,CACHE0
  ld de,VALID0
  jr z,.chosen
  ld hl,CACHE1
  ld de,VALID1

.chosen:
  ld (BASE),hl
  xor a
  ld (de),a
  call FETCH
  ld a,(ERROR)
  or a
  ret nz
  ld hl,(PAGEID)
  ld a,(SLOT)
  or a
  jr nz,.tag1
  ld (TAG0),hl
  ld a,1
  ld (VALID0),a
  jr .take

.tag1:
  ld (TAG1),hl
  ld a,1
  ld (VALID1),a
  jr .take

.hit0:
  xor a
  jr .hit

.hit1:
  ld a,1

.hit:
  ld (SLOT),a
  ld hl,HITS
  call COUNT

.take:
  ld a,(SLOT)
  xor 1
  ld (NEXT),a
  xor 1
  or a
  ld de,CACHE0
  jr z,.at
  ld de,CACHE1

.at:
  ld hl,(WITHIN)
  add hl,de
  ld a,(hl)
  ret

; Fill a page via CP/M random records.
; Increment the full 24-bit record.
; A short final page is padded only in
; cache; OFFSET is checked against
; LENGTH.

FETCH:
  ld hl,(PAGEID)
  ld e,0
  ld b,PAGEBITS-7

.recnum:
  add hl,hl
  rl e
  djnz .recnum
  ld (FCB+33),hl
  ld a,e
  ld (FCB+35),a
  ld a,RECORDS
  ld (LEFT),a
  ld hl,(BASE)
  ld (DEST),hl

.read:

; Check against the logical end, not
; merely an EOF code from a read.

  ld hl,(FCB+33)
  ld a,(FCB+35)
  ld e,a
  ld d,0
  ld b,7

.bytepos:
  add hl,hl
  rl e
  rl d
  djnz .bytepos
  ld (CURREAD),hl
  ld (CURREAD+2),de
  ld hl,CURREAD+3
  ld de,LENGTH+3
  ld b,4

.endcmp:
  ld a,(de)
  cp (hl)
  jr c,.padpage
  jr nz,.doread
  dec hl
  dec de
  djnz .endcmp
  jr .padpage

.doread:
  ld de,(DEST)
  ld c,26
  call BDOS
  ld de,FCB
  ld c,33
  call PGRECORD
  or a
  jp nz,IOERROR
  jr .ok

.padpage:

; The known logical end is inside this
; partial cache page.

  ld hl,(DEST)
  ld a,(LEFT)
  ld b,a

.padrec:
  push bc
  ld b,128

.pad:
  ld (hl),$1A
  inc hl
  djnz .pad
  pop bc
  djnz .padrec
  ret

.ok:
  ld hl,READS
  call COUNT
  ld hl,FCB+33
  inc (hl)
  jr nz,.next
  inc hl
  inc (hl)
  jr nz,.next
  inc hl
  inc (hl)

.next:
  ld hl,(DEST)
  ld de,128
  add hl,de
  ld (DEST),hl
  ld hl,LEFT
  dec (hl)
  jr nz,.read
  ret

; Optional immutable-source provider.
; It receives the FCB random record and
; DEST. The zero hook uses ordinary
; BDOS; a new PGOPEN clears the hook.

PGRECORD:
  ld hl,(PGHOOK)
  ld a,h
  or l
  jr z,.bdos
  jp (hl)

.bdos:
  jp BDOS

; Preserve BC/DE. u32 counter at HL,
; little endian.

COUNT:
  inc (hl)
  ret nz
  inc hl
  inc (hl)
  ret nz
  inc hl
  inc (hl)
  ret nz
  inc hl
  inc (hl)
  ret

IOERROR:
  ld a,2
  jp SETERR

RANGE:
  ld a,3
  jp SETERR

NOTOPEN:
  ld a,4

SETERR:
  ld (ERROR),a
  ret
BDOS      EQU   5

; Stable prototype ABI/data symbols, not
; compatible with current TED ABI.

OFFSET:   DS    4
LENGTH:   DS    4
HITS:     DS    4
MISSES:   DS    4
READS:    DS    4
RESERVE:  DS    4
ERROR:    DB    0
OPENED:   DB    0
VALID0:   DB    0
VALID1:   DB    0
NEXT:     DB    0
SLOT:     DB    0
LEFT:     DB    0
PGHOOK:   DW    0
PAGEID:   DW    0
TAG0:     DW    0
TAG1:     DW    0
WITHIN:   DW    0
BASE:     DW    0
DEST:     DW    0
CURREAD:  DS    4
FCB:      DB    0,"SOURCE  TXT"
  DS 24
SCANBUF:  DS    128

CODEEND:
  DS (STACK-256-$)>>15
