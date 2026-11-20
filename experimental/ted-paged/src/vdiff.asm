; Bounded clean-window byte baseline.
; Mode 0 whole, 1 changed interval.
; Input/window/context nonreentrant.
; No best-budget adoption claim.

VDBUF     EQU   $6000

VDOPEN:
  ld a,(VDOWN)
  or a
  jp nz,WBUSY
  ld a,(VDMODE)
  cp 2
  jp nc,WRANGE
  ld a,(WOPENED)
  or a
  jp nz,WBUSY
  xor a
  ld (VDVALID),a
  jp WOPEN

VDREADY:
  ld a,(VDOWN)
  or a
  jp nz,WBUSY
  call WREADY
  ret nz
  ld a,(VDMODE)
  cp 2
  jp nc,WRANGE
  xor a
  ret

VDMOVE:
  call VDREADY
  ret nz
  jp WMOVE

VDSPILL:
  call VDREADY
  ret nz
  jp WSPILL

VDREAD:
  ld hl,0
  ld (WCOUNT),hl
  call VDREADY
  ret nz
  jp WREAD

VDCLOSE:
  call VDREADY
  ret nz
  jp WCLOSE

; Reject known bad input/size before
; any possible dirty-window eviction.

VDINS:
  call VDREADY
  ret nz
  ld a,(WCHAR)
  cp $1A
  ld a,6
  jp z,WERROR
  ld a,(VDOC+3)
  or a
  jp nz,WRANGE
  ld a,(VDOC+2)
  cp $FF
  jr nz,.space
  call WGETLEN
  ld hl,WDOC
  ld de,VWMAX
  call CMP32
  jp c,WRANGE
  jp z,WRANGE

.space:
  ld a,(WVALID)
  or a
  jr z,.load
  ld hl,(WLEN)
  ld de,1024
  or a
  sbc hl,de
  jr nz,.snap

.load:
  ld hl,WREQ
  ld de,WCPOS
  call COPY32
  call WLOAD
  ld a,(WERR)
  or a
  ret nz

.snap:
  call VDSNAP
  ld a,(WERR)
  or a
  ret nz
  jp VWINS

VDDEL:
  call VDREADY
  ret nz
  call WGETLEN
  ld hl,WCPOS
  ld de,WDOC
  call CMP32
  ret z
  ld a,(WVALID)
  or a
  jr z,.load
  ld hl,(WOFF)
  ld de,(WLEN)
  or a
  sbc hl,de
  jr nz,.snap

.load:
  ld hl,WREQ
  ld de,WCPOS
  call COPY32
  call WLOAD
  ld a,(WERR)
  or a
  ret nz

.snap:
  call VDSNAP
  ld a,(WERR)
  or a
  ret nz
  jp WDEL

VDBACK:
  call VDREADY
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
  call VDMOVE
  ld a,(WERR)
  or a
  ret nz
  jp VDDEL

; First edit of a clean loaded window
; captures its exact current backing.
; Dirty edits retain the old baseline.

VDSNAP:
  ld a,(WDIRTY)
  or a
  jr z,.clean
  call VDMATCH
  ld a,(VERR)
  or a
  ret z
  jp WERROR

.clean:
  call VDSIZE
  ld a,(VERR)
  or a
  jp nz,WERROR
  ld hl,WOLD
  ld de,WLEN
  call CMP32
  ld a,3
  jp nz,WERROR
  jp VDFRESH

; Validate word-sized window extents.

VDSIZE:
  xor a
  ld (VERR),a
  ld a,(WVALID)
  cp 1
  jp nz,VBAD
  ld hl,(WLEN+2)
  ld de,(WOLD+2)
  ld a,h
  or l
  or d
  or e
  jp nz,VBAD
  ld hl,(WLEN)
  ld de,1025
  or a
  sbc hl,de
  jp nc,VBAD
  ld hl,(WOLD)
  or a
  sbc hl,de
  jp nc,VBAD
  ret

VDMATCH:
  call VDSIZE
  ld a,(VERR)
  or a
  ret nz
  ld a,(VDVALID)
  cp 1
  jp nz,VBAD
  ld hl,(VROOT)
  ld de,(VDBROOT)
  or a
  sbc hl,de
  jp nz,VBAD
  ld hl,WBASE
  ld de,VDBPOS
  call CMP32
  jp nz,VBAD
  ld hl,VDOC
  ld de,VDBDOC
  call CMP32
  jp nz,VBAD
  ld hl,(WOLD)
  ld de,(VDBLEN)
  or a
  sbc hl,de
  jp nz,VBAD
  ret

; Also used after successful private
; publication, before WOLD is updated.

VDFRESH:
  xor a
  ld (VDVALID),a
  ld bc,(WLEN)
  ld a,b
  or c
  jr z,.tag
  ld hl,WBUF
  ld de,VDBUF
  ldir

.tag:
  ld hl,(WLEN)
  ld (VDBLEN),hl
  ld hl,(VROOT)
  ld (VDBROOT),hl
  ld hl,VDBPOS
  ld de,WBASE
  call COPY32
  ld hl,VDBDOC
  ld de,VDOC
  call COPY32
  ld a,1
  ld (VDVALID),a
  ret

; Frozen WSPILL supplies whole-window
; arguments. Restore them after calling
; the backend with a smaller interval.

VDREPL:
  ld a,(VDOWN)
  or a
  jp nz,VBUSY
  xor a
  ld (VERR),a
  ld a,(VDMODE)
  cp 2
  jp nc,VRANGE
  ld (VDPOL),a
  call VDSIZE
  ld a,(VERR)
  or a
  ret nz
  ld hl,VPOS
  ld de,WBASE
  call CMP32
  jp nz,VBAD
  ld hl,VECUT
  ld de,WOLD
  call CMP32
  jp nz,VBAD
  ld hl,(VACOUNT)
  ld de,(WLEN)
  or a
  sbc hl,de
  jp nz,VBAD
  ld hl,VDPOS
  ld de,VPOS
  call COPY32
  ld hl,VDCUT
  ld de,VECUT
  call COPY32
  ld hl,(VACOUNT)
  ld (VDCNT),hl
  ld a,1
  ld (VDOWN),a
  ld a,(VDPOL)
  or a
  jr z,.backend
  call VDMATCH
  ld a,(VERR)
  or a
  jr nz,.finish
  call VDTRIM
  ld hl,(VDOLD)
  ld de,(VDNEW)
  ld a,h
  or l
  or d
  or e
  jr nz,.backend
  ld hl,(VROOT)
  ld (VRESULT),hl
  jr .finish

.backend:
  call VAEDIT

.finish:
  call VDREST
  ld a,(VERR)
  or a
  call z,VDFRESH
  xor a
  ld (VDOWN),a
  ret

VDREST:
  ld hl,VPOS
  ld de,VDPOS
  call COPY32
  ld hl,VECUT
  ld de,VDCUT
  call COPY32
  ld bc,(VDCNT)
  ld (VACOUNT),bc
  ld a,b
  or c
  ret z
  ld hl,WBUF
  ld de,VAPUT
  ldir
  ret

; Equal prefix then equal suffix of
; disjoint remaining ranges. No source
; reads or baseline overlap allowed.

VDTRIM:
  ld hl,(WOLD)
  ld de,(WLEN)
  call VDMIN
  ld hl,VDBUF
  ld de,WBUF

.prefix:
  ld a,b
  or c
  jr z,.prefend
  ld a,(de)
  cp (hl)
  jr nz,.prefend
  inc hl
  inc de
  dec bc
  jr .prefix

.prefend:
  ld de,VDBUF
  or a
  sbc hl,de
  ld (VDPRE),hl
  ld d,h
  ld e,l
  ld hl,(WOLD)
  or a
  sbc hl,de
  ld (VDOLD),hl
  ld hl,(WLEN)
  or a
  sbc hl,de
  ld (VDNEW),hl
  ld de,(VDOLD)
  call VDMIN
  ld (VDSMAX),bc
  ld hl,(WOLD)
  ld de,VDBUF-1
  add hl,de
  push hl
  ld hl,(WLEN)
  ld de,WBUF-1
  add hl,de
  ex de,hl
  pop hl

.suffix:
  ld a,b
  or c
  jr z,.sufend
  ld a,(de)
  cp (hl)
  jr nz,.sufend
  dec hl
  dec de
  dec bc
  jr .suffix

.sufend:
  ld hl,(VDSMAX)
  or a
  sbc hl,bc
  ex de,hl
  ld hl,(VDOLD)
  or a
  sbc hl,de
  ld (VDOLD),hl
  ld hl,(VDNEW)
  or a
  sbc hl,de
  ld (VDNEW),hl
  ld hl,VECUT
  call ZERO32
  ld hl,(VDOLD)
  ld (VECUT),hl
  ld hl,(VDNEW)
  ld (VACOUNT),hl
  ld hl,VDOFF
  call ZERO32
  ld hl,(VDPRE)
  ld (VDOFF),hl
  ld hl,VPOS
  ld de,VDOFF
  call ADD32
  ld bc,(VDNEW)
  ld a,b
  or c
  ret z
  ld hl,WBUF
  ld de,(VDPRE)
  add hl,de
  ld de,VAPUT
  ldir
  ret

VDMIN:
  ld a,h
  cp d
  jr c,.left
  jr nz,.right
  ld a,l
  cp e
  jr c,.left

.right:
  ld b,d
  ld c,e
  ret

.left:
  ld b,h
  ld c,l
  ret

VDMODE:   DB    0
VDPOL:    DB    0
VDOWN:    DB    0
VDVALID:  DB    0
VDBLEN:   DW    0
VDBROOT:  DW    0
VDBPOS:   DS    4
VDBDOC:   DS    4
VDPOS:    DS    4
VDCUT:    DS    4
VDCNT:    DW    0
VDPRE:    DW    0
VDOLD:    DW    0
VDNEW:    DW    0
VDSMAX:   DW    0
VDOFF:    DS    4
