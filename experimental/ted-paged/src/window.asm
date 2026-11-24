; W03: bounded raw-text edit window.
; 512 bytes loaded, 1024-byte capacity.
; Dirty spill atomically replaces its
; old range in the private span store.
; No named source writes or Save here.
; WERR uses EDERR values. WUNSAVE is
; document dirty; WDIRTY is RAM dirty.

WBUF      EQU   $5600
WSTAGE    EQU   $5A00
WOUT      EQU   $5C00

WOPEN:
  xor a
  ld (WERR),a
  ld a,(WOPENED)
  or a
  jp nz,WBUSY
  call EDINIT
  ld a,(EDERR)
  or a
  jp nz,WERROR
  xor a
  ld (WDIRTY),a
  ld (WUNSAVE),a
  ld (WVALID),a
  ld hl,WBASE
  call ZERO32
  ld hl,WLEN
  call ZERO32
  ld hl,WOLD
  call ZERO32
  ld hl,WCPOS
  call ZERO32
  ld hl,WREQ
  call ZERO32
  ld hl,0
  ld (WOFF),hl
  ld a,1
  ld (WOPENED),a
  jp WLOAD

WREADY:
  xor a
  ld (WERR),a
  ld a,(WOPENED)
  or a
  jp z,WCLOSED
  xor a
  ret

WGETLEN:
  ld hl,WDOC
  ld de,DOCLEN
  call COPY32
  ld hl,WDOC
  ld de,WOLD
  call SUB32
  ld hl,WDOC
  ld de,WLEN
  jp ADD32

; WREQ is requested cursor position.
; Cursor stays put if loading fails.

WMOVE:
  call WREADY
  ret nz
  call WGETLEN
  ld hl,WREQ
  ld de,WDOC
  call CMP32
  jp c,WRANGE
  ld a,(WVALID)
  or a
  jp z,WLOAD
  ld hl,WREQ
  ld de,WBASE
  call CMP32
  jr c,.checkend
  jr z,.checkend
  jp WLOAD

.checkend:
  ld hl,WEND
  ld de,WBASE
  call COPY32
  ld hl,WEND
  ld de,WLEN
  call ADD32
  ld hl,WREQ
  ld de,WEND
  call CMP32
  jp c,WLOAD
  jp WSETCUR

WSETCUR:
  ld hl,WCPOS
  ld de,WREQ
  call COPY32
  ld hl,WBOUND
  ld de,WREQ
  call COPY32
  ld hl,WBOUND
  ld de,WBASE
  call SUB32
  ld hl,(WBOUND)
  ld (WOFF),hl
  ret

; Stage a new half-KiB neighborhood.
; The old window survives read failure.

WLOAD:
  call WREADY
  ret nz
  call WGETLEN
  ld hl,WREQ
  ld de,WDOC
  call CMP32
  jp c,WRANGE
  call WSPILL
  ld a,(WERR)
  or a
  ret nz
  ld hl,WNEWBASE
  ld de,WREQ
  call COPY32
  xor a
  ld (WNEWBASE),a
  ld a,(WNEWBASE+1)
  and $FE
  ld (WNEWBASE+1),a
  ld hl,WRAW
  ld de,WNEWBASE
  call COPY32
  ld hl,0
  ld (WLOADED),hl
  ld hl,WSTAGE
  ld (WSTPTR),hl

.record:
  ld hl,EDITPOS
  ld de,WRAW
  call COPY32
  ld hl,128
  ld (READLEN),hl
  call EDREAD
  ld a,(EDERR)
  or a
  jp nz,WERROR
  ld bc,(RCOUNT)
  ld a,b
  or c
  jr z,.publish
  ld hl,READBUF
  ld de,(WSTPTR)
  ldir
  ld (WSTPTR),de
  ld hl,(WLOADED)
  ld de,(RCOUNT)
  add hl,de
  ld (WLOADED),hl
  ld de,512
  or a
  sbc hl,de
  jr z,.publish
  ld hl,WSHIFT
  call ZERO32
  ld hl,(RCOUNT)
  ld (WSHIFT),hl
  ld hl,WRAW
  ld de,WSHIFT
  call ADD32
  jr .record

.publish:
  ld bc,(WLOADED)
  ld a,b
  or c
  jr z,.empty
  ld hl,WSTAGE
  ld de,WBUF
  ldir

.empty:
  ld hl,WBASE
  ld de,WNEWBASE
  call COPY32
  ld hl,WLEN
  call ZERO32
  ld hl,(WLOADED)
  ld (WLEN),hl
  ld hl,WOLD
  ld de,WLEN
  call COPY32
  ld a,1
  ld (WVALID),a
  jp WSETCUR

WSPILL:
  call WREADY
  ret nz
  ld a,(WDIRTY)
  or a
  ret z
  ld hl,EDITPOS
  ld de,WBASE
  call COPY32
  ld hl,DELETE
  ld de,WOLD
  call COPY32
  ld bc,(WLEN)
  ld (PUTLEN),bc
  ld a,b
  or c
  jr z,.replace
  ld hl,WBUF
  ld de,PUTBUF
  ldir

.replace:
  call EDREPL
  ld a,(EDERR)
  or a
  jp nz,WERROR
  ld hl,WOLD
  ld de,WLEN
  call COPY32
  xor a
  ld (WDIRTY),a
  ret

WINS:
  call WREADY
  ret nz
  ld a,(WCHAR)
  cp $1A
  ld a,6
  jp z,WERROR
  ld a,(WVALID)
  or a
  jr z,.load
  ld hl,(WLEN)
  ld de,1024
  or a
  sbc hl,de
  jr nz,.insert

.load:
  ld hl,WREQ
  ld de,WCPOS
  call COPY32
  call WLOAD
  ld a,(WERR)
  or a
  ret nz

.insert:
  ld hl,(WLEN)
  ld de,(WOFF)
  or a
  sbc hl,de
  ld c,l
  ld b,h
  ld a,b
  or c
  jr z,.put
  ld hl,(WLEN)
  ld de,WBUF-1
  add hl,de
  ld d,h
  ld e,l
  inc de
  lddr

.put:
  ld hl,(WOFF)
  ld de,WBUF
  add hl,de
  ld a,(WCHAR)
  ld (hl),a
  ld hl,(WOFF)
  inc hl
  ld (WOFF),hl
  ld hl,WLEN
  call COUNT
  ld hl,WCPOS
  call COUNT
  jp WCHANGED

WDEL:
  call WREADY
  ret nz
  call WGETLEN
  ld hl,WCPOS
  ld de,WDOC
  call CMP32
  ret z
  ld hl,(WOFF)
  ld de,(WLEN)
  or a
  sbc hl,de
  jr nz,.delete
  ld hl,WREQ
  ld de,WCPOS
  call COPY32
  call WLOAD
  ld a,(WERR)
  or a
  ret nz

.delete:
  ld hl,(WLEN)
  ld de,(WOFF)
  or a
  sbc hl,de
  dec hl
  ld c,l
  ld b,h
  ld a,b
  or c
  jr z,.length
  ld hl,(WOFF)
  ld de,WBUF
  add hl,de
  ld d,h
  ld e,l
  inc hl
  ldir

.length:
  ld hl,(WLEN)
  dec hl
  ld (WLEN),hl
  jp WCHANGED

WBACK:
  call WREADY
  ret nz
  ld hl,WCPOS
  call NONZERO
  ret z
  ld hl,WREQ
  ld de,WCPOS
  call COPY32
  ld hl,WREQ
  ld de,WONE
  call SUB32
  call WMOVE
  ld a,(WERR)
  or a
  ret nz
  jp WDEL

WCHANGED:
  ld a,1
  ld (WDIRTY),a
  ld (WUNSAVE),a
  ret

; Unified read overlays accepted RAM
; edits on the private backing map.
; WDPOS / WREADLEN -> WOUT / WCOUNT.

WREAD:
  call WREADY
  ret nz
  call WGETLEN
  ld hl,WDPOS
  ld de,WDOC
  call CMP32
  jp c,WRANGE
  ld hl,(WREADLEN)
  ld de,129
  or a
  sbc hl,de
  jp nc,WRANGE
  ld hl,(WREADLEN)
  ld (WLEFT),hl
  ld hl,0
  ld (WCOUNT),hl
  ld hl,WOUT
  ld (WOUTAT),hl
  ld hl,WRP
  ld de,WDPOS
  call COPY32

.range:
  ld hl,(WLEFT)
  ld a,h
  or l
  ret z
  ld (WCHUNK),hl
  ld hl,WRP
  ld de,WDOC
  call CMP32
  ret z
  ld hl,WRP
  ld de,WBASE
  call CMP32
  jr c,.within
  jr z,.within
  ld hl,WBOUND
  ld de,WBASE
  call COPY32
  ld hl,WBOUND
  ld de,WRP
  call SUB32
  call WCAP
  ld hl,WRAW
  ld de,WRP
  call COPY32
  jp .map

.within:
  ld hl,WEND
  ld de,WBASE
  call COPY32
  ld hl,WEND
  ld de,WLEN
  call ADD32
  ld hl,WRP
  ld de,WEND
  call CMP32
  jr c,.after
  jr z,.after
  ld hl,WBOUND
  ld de,WEND
  call COPY32
  ld hl,WBOUND
  ld de,WRP
  call SUB32
  call WCAP
  ld hl,WBOUND
  ld de,WRP
  call COPY32
  ld hl,WBOUND
  ld de,WBASE
  call SUB32
  ld hl,(WBOUND)
  ld de,WBUF
  add hl,de
  ld (WSRCPTR),hl
  jr .copy

.after:
  ld hl,WRAW
  ld de,WRP
  call COPY32
  ld hl,WRAW
  ld de,WLEN
  call SUB32
  ld hl,WRAW
  ld de,WOLD
  call ADD32

.map:
  ld hl,EDITPOS
  ld de,WRAW
  call COPY32
  ld hl,(WCHUNK)
  ld (READLEN),hl
  call EDREAD
  ld a,(EDERR)
  or a
  jp nz,WERROR
  ld hl,(RCOUNT)
  ld a,h
  or l
  jp z,WIO
  ld (WCHUNK),hl
  ld hl,READBUF
  ld (WSRCPTR),hl

.copy:
  ld hl,(WSRCPTR)
  ld de,(WOUTAT)
  ld bc,(WCHUNK)
  ldir
  ld (WOUTAT),de
  ld hl,(WCOUNT)
  ld de,(WCHUNK)
  add hl,de
  ld (WCOUNT),hl
  ld hl,(WLEFT)
  or a
  sbc hl,de
  ld (WLEFT),hl
  ld hl,WSHIFT
  call ZERO32
  ld hl,(WCHUNK)
  ld (WSHIFT),hl
  ld hl,WRP
  ld de,WSHIFT
  call ADD32
  jp .range

WCAP:
  ld hl,(WBOUND+2)
  ld a,h
  or l
  ret nz
  ld hl,(WBOUND)
  ld de,(WCHUNK)
  or a
  sbc hl,de
  ret nc
  add hl,de
  ld (WCHUNK),hl
  ret

WCLOSE:
  call WSPILL
  ld a,(WERR)
  or a
  ret nz
  call EDCLOSE
  ld a,(EDERR)
  or a
  jp nz,WERROR
  xor a
  ld (WOPENED),a
  ret

WRANGE:
  ld a,1
  jr WERROR

WIO:
  ld a,2
  jr WERROR

WBUSY:
  ld a,4
  jr WERROR

WCLOSED:
  ld a,5

WERROR:
  ld (WERR),a
  or a
  ret

WOPENED:  DB    0
WERR:     DB    0
WVALID:   DB    0
WDIRTY:   DB    0
WUNSAVE:  DB    0
WCHAR:    DB    0
WONE:     DB    1,0,0,0
WBASE:    DS    4
WLEN:     DS    4
WOLD:     DS    4
WCPOS:    DS    4
WREQ:     DS    4
WDOC:     DS    4
WDPOS:    DS    4
WRP:      DS    4
WRAW:     DS    4
WEND:     DS    4
WBOUND:   DS    4
WSHIFT:   DS    4
WNEWBASE: DS    4
WOFF:     DW    0
WLOADED:  DW    0
WSTPTR:   DW    0
WREADLEN: DW    0
WCOUNT:   DW    0
WLEFT:    DW    0
WCHUNK:   DW    0
WOUTAT:   DW    0
WSRCPTR:  DW    0

WCODEEND:
  DS (STACK-256-$)>>15
