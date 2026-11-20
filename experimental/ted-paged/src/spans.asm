; PG2: ordered immutable file spans.
; Source uses PG1's cache. Inserts
; append
; records to an owned EDIT.$$$ file.
; Metadata is rebuilt in a second table
; and published only after I/O succeeds.
; No Save, undo or power-loss recovery.
; 64 descriptors, 1024 bytes per insert.
; EDERR: 0 OK, 1 range, 2 I/O, 3 map
; full, 4 workspace exists, 5 not open.
; 6 rejects inserted SUB text EOF.

MAXSPAN   EQU   64
SPANLEN   EQU   9
PUTBUF    EQU   $5000
READBUF   EQU   $5400
LOGBUF    EQU   $5480

; EDINIT follows successful PGOPEN.
; The original LENGTH stays immutable;
; DOCLEN is the edited logical length.

EDINIT:
  xor a
  ld (EDERR),a
  ld a,(EDOPEN)
  or a
  jp nz,EDBUSY
  ld a,(OPENED)
  or a
  jp z,EDCLOSED
  ld a,(LENGTH+3)
  or a
  jp nz,EDRANGE
  ld hl,WORKFCB+12
  ld (hl),0
  ld de,WORKFCB+13
  ld bc,23
  ldir
  ld de,WORKFCB
  ld c,15
  call BDOS
  inc a
  jp nz,EDBUSY
  ld de,WORKFCB
  ld c,22
  call BDOS
  inc a
  jp z,EDIO
  ld de,WORKFCB
  ld c,16
  call BDOS
  inc a
  jp z,EDIO
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,EDIO
  xor a
  ld (LOGVALID),a
  ld hl,TAIL
  call ZERO32
  ld hl,DOCLEN
  ld de,LENGTH
  call COPY32
  ld hl,LIVE
  ld de,LIVE+1
  ld bc,8
  ld (hl),0
  ldir
  ld hl,LIVE+5
  ld de,LENGTH
  call COPY32
  ld hl,LENGTH
  call NONZERO
  ld a,0
  jr z,.count
  inc a

.count:
  ld (NODES),a
  ld a,1
  ld (EDOPEN),a
  ret

; EDITPOS u32, PUTLEN 0..1024 and bytes
; at PUTBUF. No input/output aliasing.

EDINSERT:
  ld hl,DELETE
  call ZERO32
  jp EDREPL

EDDELETE:
  ld hl,0
  ld (PUTLEN),hl
  jp EDREPL

; Atomic logical replace is also the
; private buffered-window spill entry.
; DELETE bytes are replaced by PUTLEN
; bytes at PUTBUF; neither side alone
; is published if append I/O fails.

EDREPL:
  call EDREADY
  ret nz
  ld hl,(PUTLEN)
  ld de,1025
  or a
  sbc hl,de
  jp nc,EDRANGE
  ld hl,(PUTLEN)
  ld a,h
  or l
  jr z,.valid
  ld b,h
  ld c,l
  ld hl,PUTBUF

.text:
  ld a,(hl)
  cp $1A
  jp z,EDTEXT
  inc hl
  dec bc
  ld a,b
  or c
  jr nz,.text

.valid:
  ld hl,(PUTLEN)
  ld (ADDLEN),hl
  xor a
  ld (ADDLEN+2),a
  ld (ADDLEN+3),a
  ld hl,NEWLEN
  ld de,DOCLEN
  call COPY32
  ld hl,NEWLEN
  ld de,EDITPOS
  call SUB32
  ld hl,DELETE
  ld de,NEWLEN
  call CMP32
  jp c,EDRANGE
  ld hl,NEWLEN
  ld de,DOCLEN
  call COPY32
  ld hl,NEWLEN
  ld de,DELETE
  call SUB32
  ld hl,NEWLEN
  ld de,ADDLEN
  call ADD32
  ld a,(NEWLEN+3)
  or a
  jp nz,EDRANGE
  ld hl,CUTEND
  ld de,EDITPOS
  call COPY32
  ld hl,CUTEND
  ld de,DELETE
  call ADD32
  ld hl,ADDLEN
  call NONZERO
  ld a,0
  jr z,.flag
  inc a

.flag:
  ld (INSERT),a
  or a
  jr nz,.build
  ld hl,DELETE
  call NONZERO
  ret z

.build:
  call REBUILD
  ld a,(EDERR)
  or a
  ret nz
  ld a,(INSERT)
  or a
  jr z,.publish
  call APPEND
  ld a,(EDERR)
  or a
  ret nz

.publish:
  jp PUBLISH

EDREADY:
  xor a
  ld (EDERR),a
  ld a,(EDOPEN)
  or a
  jp z,EDCLOSED
  ld hl,EDITPOS
  ld de,DOCLEN
  call CMP32
  jp c,EDRANGE
  xor a
  ret

; Release session, keep scratch for
; inspection. It is not a saved file or
; recoverable session. Reopen refuses
; an existing workspace deliberately.

EDCLOSE:
  xor a
  ld (EDERR),a
  ld a,(EDOPEN)
  or a
  ret z
  ld de,WORKFCB
  ld c,16
  call BDOS
  inc a
  jp z,EDIO
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,EDIO
  call PGCLOSE
  ld a,(ERROR)
  or a
  jp nz,EDIO
  xor a
  ld (EDOPEN),a
  ret

; Rebuild prefix, optional insertion,
; suffix in a bounded staging map.
; Rejection never changes LIVE.

REBUILD:
  xor a
  ld (NEWCOUNT),a
  ld (PLACED),a
  ld hl,CURPOS
  call ZERO32
  ld hl,STAGE
  ld (STAGEAT),hl
  ld hl,LIVE
  ld (SCANAT),hl
  ld a,(NODES)
  ld (SCANLEFT),a
  or a
  jr z,.tail

.node:
  ld hl,(SCANAT)
  ld de,NODE
  ld bc,SPANLEN
  ldir
  ld (SCANAT),hl
  ld hl,NODEEND
  ld de,CURPOS
  call COPY32
  ld hl,NODEEND
  ld de,NODE+5
  call ADD32
  call PREFIX
  ld a,(EDERR)
  or a
  ret nz
  ld a,(INSERT)
  or a
  jr z,.suffix
  ld a,(PLACED)
  or a
  jr nz,.suffix
  ld hl,EDITPOS
  ld de,NODEEND
  call CMP32
  call nc,PUTSPAN

.suffix:
  ld a,(EDERR)
  or a
  ret nz
  call SUFFIX
  ld a,(EDERR)
  or a
  ret nz
  ld hl,CURPOS
  ld de,NODEEND
  call COPY32
  ld hl,SCANLEFT
  dec (hl)
  jr nz,.node

.tail:
  ld a,(INSERT)
  or a
  ret z
  ld a,(PLACED)
  or a
  ret nz
  jp PUTSPAN

PREFIX:
  ld hl,CURPOS
  ld de,EDITPOS
  call CMP32
  ret c
  ret z
  ld hl,PART
  ld de,EDITPOS
  call COPY32
  ld hl,PART
  ld de,CURPOS
  call SUB32
  ld hl,PART
  ld de,NODE+5
  call CMP32
  jr nc,.ready
  ld hl,PART
  ld de,NODE+5
  call COPY32

.ready:
  call TEMPNODE
  ld hl,TEMP+5
  ld de,PART
  call COPY32
  jp EMIT

SUFFIX:
  ld hl,NODEEND
  ld de,CUTEND
  call CMP32
  ret nc
  ld hl,PART
  call ZERO32
  ld hl,CURPOS
  ld de,CUTEND
  call CMP32
  jr c,.ready
  jr z,.ready
  ld hl,PART
  ld de,CUTEND
  call COPY32
  ld hl,PART
  ld de,CURPOS
  call SUB32

.ready:
  call TEMPNODE
  ld hl,TEMP+1
  ld de,PART
  call ADD32
  ld hl,TEMP+5
  ld de,PART
  call SUB32
  jp EMIT

TEMPNODE:
  ld hl,NODE
  ld de,TEMP
  ld bc,SPANLEN
  ldir
  ret

PUTSPAN:
  ld a,1
  ld (PLACED),a
  ld (TEMP),a
  ld hl,TEMP+1
  ld de,TAIL
  call COPY32
  ld hl,TEMP+5
  ld de,ADDLEN
  call COPY32
  jp EMIT

EMIT:
  ld hl,TEMP+5
  call NONZERO
  ret z
  ld a,(NEWCOUNT)
  or a
  jr z,.new
  ld hl,(STAGEAT)
  ld de,-SPANLEN
  add hl,de
  ld (PREV),hl
  ld a,(TEMP)
  cp (hl)
  jr nz,.new
  inc hl
  ex de,hl
  ld hl,JOINEND
  call COPY32
  ld hl,(PREV)
  ld de,5
  add hl,de
  ex de,hl
  ld hl,JOINEND
  call ADD32
  ld hl,JOINEND
  ld de,TEMP+1
  call CMP32
  jr nz,.new
  ld hl,(PREV)
  ld de,5
  add hl,de
  ld de,TEMP+5
  call ADD32
  ret

.new:
  ld a,(NEWCOUNT)
  cp MAXSPAN
  jp nc,EDFULL
  inc a
  ld (NEWCOUNT),a
  ld hl,TEMP
  ld de,(STAGEAT)
  ld bc,SPANLEN
  ldir
  ld (STAGEAT),de
  ret

; Random append records are aligned;
; failed writes can leave unreachable
; bytes. TAIL advances only on success.
; Padding cannot overwrite a live span.

APPEND:
  ld hl,NEXTTAIL
  ld de,TAIL
  call COPY32
  ld hl,(PUTLEN)
  ld de,127
  add hl,de
  ld a,l
  and $80
  ld l,a
  ld (APPBYTES),hl
  ld a,l
  ld e,a
  ld d,h
  ld hl,PUTBUF
  add hl,de
  ld (APPENDAT),hl
  ld hl,PUTBUF
  ld (APPAT),hl
  ld hl,OFFSET
  ld de,TAIL
  call COPY32
  call LOGNUM

.record:
  ld de,(APPAT)
  ld c,26
  call BDOS
  ld de,WORKFCB
  ld c,34
  call BDOS
  or a
  jp nz,EDIO
  ld hl,WORKFCB+33
  inc (hl)
  jr nz,.next
  inc hl
  inc (hl)
  jr nz,.next
  inc hl
  inc (hl)

.next:
  ld hl,(APPAT)
  ld de,128
  add hl,de
  ld (APPAT),hl
  ld de,(APPENDAT)
  or a
  sbc hl,de
  jr nz,.record
  ld de,WORKFCB
  ld c,16
  call BDOS
  inc a
  jp z,EDIO
  ld e,0
  ld c,48
  call BDOS
  or a
  jp nz,EDIO
  ld hl,PART
  call ZERO32
  ld hl,(APPBYTES)
  ld (PART),hl
  ld hl,NEXTTAIL
  ld de,PART
  call ADD32
  ld a,(NEXTTAIL+3)
  or a
  jp nz,EDRANGE
  ret

PUBLISH:
  ld a,(NEWCOUNT)
  ld (NODES),a
  or a
  jr z,.length
  ld l,a
  ld h,0
  ld c,l
  ld b,h
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,bc
  ld c,l
  ld b,h
  ld hl,STAGE
  ld de,LIVE
  ldir

.length:
  ld hl,DOCLEN
  ld de,NEWLEN
  call COPY32
  ld a,(INSERT)
  or a
  ret z
  ld hl,TAIL
  ld de,NEXTTAIL
  call COPY32
  ret

; Read up to READLEN (0..128) bytes at
; EDITPOS into READBUF. RCOUNT reports
; the actual length, clipped at EOF.

EDREAD:
  call EDREADY
  ret nz
  ld hl,0
  ld (RCOUNT),hl
  ld hl,(READLEN)
  ld de,129
  or a
  sbc hl,de
  jp nc,EDRANGE
  ld hl,(READLEN)
  ld (READLEFT),hl
  ld hl,RPOS
  ld de,EDITPOS
  call COPY32
  ld hl,READBUF
  ld (READAT),hl

.range:
  ld hl,(READLEFT)
  ld a,h
  or l
  ret z
  ld (CHUNK),hl
  ld hl,RPOS
  ld de,DOCLEN
  call CMP32
  ret z
  call FINDSPAN
  ld a,(EDERR)
  or a
  ret nz
  ld hl,PART
  ld de,NODEEND
  call COPY32
  ld hl,PART
  ld de,RPOS
  call SUB32
  ld hl,(PART+2)
  ld a,h
  or l
  jr nz,.kind
  ld hl,(PART)
  call MINCHUNK

.kind:
  ld a,(NODE)
  or a
  jr nz,.log
  ld hl,(OFFSET)
  ld a,h
  and 3
  ld h,a
  ex de,hl
  ld hl,1024
  or a
  sbc hl,de
  call MINCHUNK
  call PGGET
  ld (SPANPTR),hl
  ld a,(ERROR)
  or a
  jp nz,EDIO
  jr .copy

.log:
  ld a,(OFFSET)
  and 127
  ld e,a
  ld d,0
  ld hl,128
  or a
  sbc hl,de
  call MINCHUNK
  call LOGGET
  ld (SPANPTR),hl
  ld a,(EDERR)
  or a
  ret nz

.copy:

; PGGET/LOGGET return HL at the cached
; byte. CHUNK cannot cross its page or
; record, the span, request or EOF.
; This internal contract is bound to
; the retained cache source identity.

  ld hl,(SPANPTR)
  ld de,(READAT)
  ld bc,(CHUNK)
  ldir
  ld (READAT),de
  ld hl,(RCOUNT)
  ld de,(CHUNK)
  add hl,de
  ld (RCOUNT),hl
  ld hl,(READLEFT)
  or a
  sbc hl,de
  ld (READLEFT),hl
  ld hl,PART
  call ZERO32
  ld hl,(CHUNK)
  ld (PART),hl
  ld hl,RPOS
  ld de,PART
  call ADD32
  jp .range

MINCHUNK:
  ld de,(CHUNK)
  or a
  sbc hl,de
  ret nc
  add hl,de
  ld (CHUNK),hl
  ret

FINDSPAN:
  ld hl,CURPOS
  call ZERO32
  ld hl,LIVE
  ld (SCANAT),hl
  ld a,(NODES)
  ld (SCANLEFT),a

.node:
  ld hl,(SCANAT)
  ld de,NODE
  ld bc,SPANLEN
  ldir
  ld (SCANAT),hl
  ld hl,NODEEND
  ld de,CURPOS
  call COPY32
  ld hl,NODEEND
  ld de,NODE+5
  call ADD32
  ld hl,RPOS
  ld de,NODEEND
  call CMP32
  jr c,.next
  jr z,.next
  ld hl,OFFSET
  ld de,RPOS
  call COPY32
  ld hl,OFFSET
  ld de,CURPOS
  call SUB32
  ld hl,OFFSET
  ld de,NODE+1
  call ADD32
  ret

.next:
  ld hl,CURPOS
  ld de,NODEEND
  call COPY32
  ld hl,SCANLEFT
  dec (hl)
  jr nz,.node
  jp EDIO

; Cache one inserted-file record.
; GET preserves no caller registers.

LOGGET:
  ld hl,LOGREC
  ld de,OFFSET
  call COPY32
  ld a,(LOGREC)
  and $80
  ld (LOGREC),a
  ld a,(LOGVALID)
  or a
  jr z,.miss
  ld hl,LOGREC
  ld de,LOGTAG
  call CMP32
  jr z,.at

.miss:
  xor a
  ld (LOGVALID),a
  call LOGNUM
  ld de,LOGBUF
  ld c,26
  call BDOS
  ld de,WORKFCB
  ld c,33
  call BDOS
  or a
  jp nz,EDIO
  ld hl,LOGTAG
  ld de,LOGREC
  call COPY32
  ld a,1
  ld (LOGVALID),a

.at:
  ld a,(OFFSET)
  and 127
  ld e,a
  ld d,0
  ld hl,LOGBUF
  add hl,de
  ld a,(hl)
  ret

LOGNUM:
  ld hl,(OFFSET)
  ld de,(OFFSET+2)
  ld b,7

.shift:
  srl d
  rr e
  rr h
  rr l
  djnz .shift
  ld (WORKFCB+33),hl
  ld a,e
  ld (WORKFCB+35),a
  ret

; u32 primitives. CMP32 compares rhs
; against lhs: C means lhs > rhs.
; COPY32: destination HL, source DE.

COPY32:
  ld b,4

.byte:
  ld a,(de)
  ld (hl),a
  inc hl
  inc de
  djnz .byte
  ret

ZERO32:
  ld b,4
  xor a

.byte:
  ld (hl),a
  inc hl
  djnz .byte
  ret

NONZERO:
  ld b,4
  xor a

.byte:
  or (hl)
  inc hl
  djnz .byte
  ret

ADD32:
  ld b,4
  or a

.byte:
  ld a,(de)
  adc a,(hl)
  ld (hl),a
  inc hl
  inc de
  djnz .byte
  ret

SUB32:
  ld b,4
  or a

.byte:
  ld a,(de)
  ld c,a
  ld a,(hl)
  sbc a,c
  ld (hl),a
  inc hl
  inc de
  djnz .byte
  ret

CMP32:
  push hl
  push de
  ld bc,3
  add hl,bc
  ex de,hl
  add hl,bc
  ex de,hl
  ld b,4

.byte:
  ld a,(de)
  cp (hl)
  jr nz,.done
  dec hl
  dec de
  djnz .byte

.done:
  pop de
  pop hl
  ret

EDRANGE:
  ld a,1
  jr EDFAIL

EDIO:
  ld a,2
  jr EDFAIL

EDFULL:
  ld a,3
  jr EDFAIL

EDBUSY:
  ld a,4
  jr EDFAIL

EDCLOSED:
  ld a,5
  jr EDFAIL

EDTEXT:
  ld a,6

EDFAIL:
  ld (EDERR),a
  or a
  ret

EDERR:    DB    0
EDOPEN:   DB    0
NODES:    DB    0
NEWCOUNT: DB    0
INSERT:   DB    0
PLACED:   DB    0
SCANLEFT: DB    0
LOGVALID: DB    0
EDITPOS:  DS    4
DELETE:   DS    4
DOCLEN:   DS    4
NEWLEN:   DS    4
CUTEND:   DS    4
TAIL:     DS    4
NEXTTAIL: DS    4
ADDLEN:   DS    4
CURPOS:   DS    4
NODEEND:  DS    4
PART:     DS    4
RPOS:     DS    4
LOGREC:   DS    4
LOGTAG:   DS    4
JOINEND:  DS    4
PUTLEN:   DW    0
READLEN:  DW    0
RCOUNT:   DW    0
SCANAT:   DW    0
STAGEAT:  DW    0
APPAT:    DW    0
APPENDAT: DW    0
APPBYTES: DW    0
READAT:   DW    0
READLEFT: DW    0
CHUNK:    DW    0
SPANPTR:  DW    0
PREV:     DW    0
NODE:     DS    SPANLEN
TEMP:     DS    SPANLEN
LIVE:     DS    SPANLEN*MAXSPAN
STAGE:    DS    SPANLEN*MAXSPAN
WORKFCB:  DB    0,"EDIT    $$$"
  DS 24

EDCODE:
  DS (STACK-256-$)>>15
