; Classic Save, as current TED saves:
; the document goes to NAME.$$$, then
; NAME.BAK goes, NAME.TXT becomes
; NAME.BAK and NAME.$$$ becomes
; NAME.TXT. One rendering, with a CRC
; kept as it is written, and one read
; back. The source is not reread: the
; editor read it at open and owns it.

; NAME.$SV, two 128-byte copies of one
; marker, names the next phase once
; NAME.$$$ is whole. A fresh CLRECOV
; repeats that phase and goes on, so a
; reset never leaves a name ambiguous.

; CLSTATE: 0 nothing written, 1 NAME.$$$
; begun, 2 NAME.$$$ checked, 3 marker
; on the card, 4 Save complete.

CLSAVE:
  xor a
  ld (CLERR),a
  ld (CLSTATE),a
  ld (CLIDOK),a
  call VAGUARD
  ld a,(VERR)
  or a
  jp nz,CLFAIL
  call VOCHK
  ld a,(VERR)
  or a
  jp nz,CLFAIL
  ld a,(VOARM)
  cp 1
  jp nz,CLCONF

; A marker means a Save to finish
; first, by CLRECOV.

  ld de,XBUF
  ld c,26
  call BDOS
  ld a,3
  call CLSEEK
  inc a
  jp nz,CLCONF

; With no marker, a NAME.$$$ is a
; write that was cut short.

  ld a,2
  call CLSET
  ld c,19
  call CLFILE
  call CLFLUSH
  jp nz,CLIO
  ld a,2
  call CLSET
  ld c,22
  call CLFILE
  inc a
  jp z,CLIO
  ld a,1
  ld (CLSTATE),a

; One read scope for the whole render,
; so the source stays open instead of
; opening and closing for each record.

  ld a,(VHPOL)
  push af
  ld a,1
  ld (VHPOL),a
  call VHBEGIN
  pop af
  ld (VHPOL),a
  ld a,(VERR)
  or a
  jp nz,CLIO
  ld a,1
  ld (VAACT),a
  ld hl,XSPOS
  ld de,VPOS
  call COPY32
  ld hl,XPOS
  call ZERO32
  ld hl,CLRECS
  call ZERO32
  call CLCRC0

.write:
  call XTAKE
  ld a,(XERR)
  or a
  jp nz,CLIOX
  ld hl,(XCOUNT)
  ld a,h
  or l
  jr z,.written
  ld ix,READBUF
  ld c,128
  call CLCRCU
  ld de,READBUF
  ld c,26
  call BDOS
  ld c,21
  call CLFILE
  or a
  jp nz,CLIOX
  ld hl,CLRECS
  call INC32
  jr .write

.written:
  call CLEND
  ld a,(VERR)
  or a
  jp nz,CLIO
  ld c,16
  call CLFILE
  cp 4
  jp nc,CLIO
  call CLFLUSH
  jp nz,CLIO

; Read it back by the engine's own
; identity reader, IDSCAN, aimed at
; NAME.$$$: the same count and CRC. Its
; result is NAME.TXT's identity once
; the names move, which CLAGAIN uses.

  ld hl,CLCRC
  ld de,CLWCRC
  ld bc,4
  ldir
  ld hl,IDDRIVE
  ld de,CLIDSV
  ld bc,12
  ldir
  ld hl,CLNAME
  ld de,IDDRIVE
  ld bc,9
  ldir
  ld a,2
  call CLTYPE
  ld de,IDNAME+8
  ld bc,3
  ldir
  call IDSCAN
  ld hl,CLIDSV
  ld de,IDDRIVE
  ld bc,12
  ldir
  ld a,(IDERR)
  or a
  jp nz,CLIO
  ld hl,IDREC
  ld de,CLRECS
  call CMP32
  jp nz,CLIO
  ld hl,CLWCRC
  ld b,4

.invert:
  ld a,(hl)
  cpl
  ld (hl),a
  inc hl
  djnz .invert
  ld hl,IDCRC
  ld de,CLWCRC
  ld b,4
  call IDCMP
  jp nz,CLIO
  ld hl,IDDATA
  ld de,CLID
  ld bc,12
  ldir
  ld a,(IDFOUND)
  ld (CLIDF),a
  ld a,2
  ld (CLSTATE),a

; The marker: both copies at phase 1.

  ld hl,CLMREC
  ld de,CLMREC+1
  ld bc,127
  ld (hl),0
  ldir
  ld hl,CLMAGIC
  ld de,CLMREC
  ld bc,4
  ldir
  ld hl,CLWCRC
  ld de,CLMREC+6
  ld bc,4
  ldir
  ld hl,CLRECS
  ld bc,4
  ldir
  ld hl,CLNAME
  ld bc,9
  ldir
  ld a,1
  ld (CLMREC+4),a
  ld (CLMREC+5),a
  call CLMCRC
  ld a,3
  call CLSET
  ld c,22
  call CLFILE
  inc a
  jp z,CLIO
  ld de,CLMREC
  ld c,26
  call BDOS
  ld c,21
  call CLFILE
  or a
  jp nz,CLIO
  ld c,21
  call CLFILE
  or a
  jp nz,CLIO
  ld c,16
  call CLFILE
  cp 4
  jp nc,CLIO
  call CLFLUSH
  jp nz,CLIO
  ld a,3
  ld (CLSTATE),a
  call CLRUN

; Only a Save that finished here leaves
; NAME.TXT's identity for the reopen.

  ld a,(CLSTATE)
  cp 4
  ret nz
  ld a,1
  ld (CLIDOK),a
  ret

; Finishes a Save the marker names.
; Without a marker, a NAME.$$$ goes.
; A marker with neither copy whole was
; cut short as it was made, before any
; name changed: it and NAME.$$$ go.

CLRECOV:
  xor a
  ld (CLERR),a
  ld (CLSTATE),a
  ld (CLMREC+5),a
  ld a,3
  call CLSET
  ld c,15
  call CLFILE
  inc a
  jr z,CLDROP
  ld de,XBUF
  ld c,26
  call BDOS
  ld b,2

.copy:
  push bc
  ld c,20
  call CLFILE
  pop bc
  cp 2
  jp nc,CLIO
  or a
  jr nz,.read
  push bc
  call CLMOK
  pop bc
  jr nz,.next
  ld a,(XBUF+5)
  ld hl,CLMREC+5
  cp (hl)
  jr c,.next
  jr z,.next
  push bc
  ld hl,XBUF
  ld de,CLMREC
  ld bc,128
  ldir
  pop bc

.next:
  djnz .copy

.read:
  ld c,16
  call CLFILE
  ld a,(CLMREC+5)
  or a
  jr z,.torn
  ld hl,CLMREC+14
  ld de,CLNAME
  ld b,9
  call IDCMP
  jp nz,CLCONF
  ld a,3
  ld (CLSTATE),a
  jp CLRUN

.torn:
  ld a,3
  call CLSET
  ld c,19
  call CLFILE
  call CLFLUSH
  jp nz,CLIO

CLDROP:
  ld a,2
  call CLSET
  ld c,19
  call CLFILE
  call CLFLUSH
  jp nz,CLIO
  ret

; The phases. Each is repeated whole
; after a reset, then checked by a
; fresh search, and the marker moves on
; before the next starts.

CLRUN:
  ld de,XBUF     ; Searches fill DMA.
  ld c,26
  call BDOS
  ld a,(CLMREC+4)
  cp 2
  jr z,CLP2
  cp 3
  jr z,CLP3
  cp 1
  jp nz,CLCONF
  ld a,1
  call CLSET
  ld c,19
  call CLFILE
  call CLFLUSH
  jp nz,CLIO
  ld a,1
  call CLGONE
  ld a,(CLERR)
  or a
  ret nz
  ld a,2
  call CLMARK

CLP2:
  ld a,(CLERR)
  or a
  ret nz
  ld a,0
  call CLSEEK
  inc a
  jr z,.moved    ; A first Save: no old
                 ; file to keep.
  ld bc,1
  call CLREN
  ld a,(CLERR)
  or a
  ret nz
  ld a,0
  call CLGONE
  ld a,(CLERR)
  or a
  ret nz

.moved:
  ld a,3
  call CLMARK

CLP3:
  ld a,(CLERR)
  or a
  ret nz
  ld a,2
  call CLSEEK
  inc a
  jr z,.done     ; Moved already.
  ld bc,$0200
  call CLREN
  ld a,(CLERR)
  or a
  ret nz
  ld a,2
  call CLGONE

.done:
  ld a,(CLERR)
  or a
  ret nz
  ld a,0
  call CLSEEK
  inc a
  jp z,CLIO
  ld a,3
  call CLSET
  ld c,19
  call CLFILE
  call CLFLUSH
  jp nz,CLIO
  ld a,4
  ld (CLSTATE),a
  ret

; Renames type B to type C, then
; flushes. Sets CLERR on a failure.

CLREN:
  push bc
  ld a,b
  call CLSET
  pop bc
  ld a,c
  push af
  call CLTYPE
  ld de,CLFCB+25
  ld bc,3
  ldir
  ld hl,CLNAME+1
  ld de,CLFCB+17
  ld bc,8
  ldir
  ld a,(CLNAME)
  ld (CLFCB+16),a
  pop af
  ld c,23
  call CLFILE
  ld (CLRRES),a
  call CLFLUSH
  ret z
  jp CLIO

; Type A must be gone: a fresh search
; finds nothing.

CLGONE:
  call CLSEEK
  inc a
  ret z
  jp CLIO

; Phase A into the marker, in the copy
; its new sequence picks, then read
; back from the card.

CLMARK:
  ld (CLMREC+4),a
  ld hl,CLMREC+5
  inc (hl)
  call CLMCRC
  ld a,3
  call CLSET
  ld c,15
  call CLFILE
  inc a
  jp z,CLIO
  ld a,(CLMREC+5)
  and 1          ; Even sequences in
                 ; the first copy.
  ld (CLFCB+33),a
  ld de,CLMREC
  ld c,26
  call BDOS
  ld c,34
  call CLFILE
  or a
  jp nz,CLIO
  ld c,16
  call CLFILE
  cp 4
  jp nc,CLIO
  call CLFLUSH
  jp nz,CLIO
  ld a,3
  call CLSET
  ld c,15
  call CLFILE
  inc a
  jp z,CLIO
  ld a,(CLMREC+5)
  and 1
  ld (CLFCB+33),a
  ld de,XBUF
  ld c,26
  call BDOS
  ld c,33
  call CLFILE
  or a
  jp nz,CLIO
  ld c,16
  call CLFILE
  ld hl,XBUF
  ld de,CLMREC
  ld b,128
  call IDCMP
  ret z
  jp CLIO

; Zero if the record at XBUF is a whole
; marker.

CLMOK:
  ld hl,XBUF
  ld de,CLMAGIC
  ld b,4
  call IDCMP
  ret nz
  ld a,(XBUF+4)
  dec a
  cp 3
  jr nc,.bad
  call CLCRC0
  ld ix,XBUF
  ld c,124
  call CLCRCU
  ld hl,XBUF+124
  ld de,CLCRC
  ld b,4
  jp IDCMP

.bad:
  or 1
  ret

CLMCRC:
  call CLCRC0
  ld ix,CLMREC
  ld c,124
  call CLCRCU
  ld hl,CLCRC
  ld de,CLMREC+124
  ld bc,4
  ldir
  ret

CLCRC0:
  ld hl,$FFFF
  ld (CLCRC),hl
  ld (CLCRC+2),hl
  ret

; IX the bytes, C their count.

CLCRCU:
  ld hl,(CLCRC)
  ld de,(CLCRC+2)
  call CRCRUN
  ld (CLCRC),hl
  ld (CLCRC+2),de
  ret

; The FCB for CLNAME with type A: 0
; TXT, 1 BAK, 2 $$$, 3 $SV.

CLSET:
  push af
  ld hl,CLFCB
  ld de,CLFCB+1
  ld bc,35
  ld (hl),0
  ldir
  ld hl,CLNAME
  ld de,CLFCB
  ld bc,9
  ldir
  pop af
  call CLTYPE
  ld de,CLFCB+9
  ld bc,3
  ldir
  ret

; Searches for type A in any extent: a
; rename cut short can leave a file's
; later entries without its first.

CLSEEK:
  call CLSET
  ld a,'?'
  ld (CLFCB+12),a
  ld c,17
  jp CLFILE

CLTYPE:
  ld hl,CLTYPES
  ld e,a
  add a,a
  add a,e
  ld e,a
  ld d,0
  add hl,de
  ret

CLFILE:
  ld de,CLFCB
  jp BDOS

; Zero for a good flush.

CLFLUSH:
  ld de,0
  ld c,48
  call BDOS
  or a
  ret

; Ends the render: the cursor back, the
; busy flag down, the read scope closed.
; VERR reports the scope's close.

CLEND:
  ld hl,VPOS
  ld de,XSPOS
  call COPY32
  xor a
  ld (VAACT),a
  jp VHEND

CLIOX:
  call CLEND

CLIO:
  ld a,2
  jr CLFAIL

CLCONF:
  ld a,3

CLFAIL:
  ld (CLERR),a
  ret

CLERR:    DB    0
CLSTATE:  DB    0
CLRRES:   DB    0
CLNAME:   DB    1,"SOURCE  "
CLTYPES:  DB    "TXTBAK$$$$SV"
CLMAGIC:  DB    "CLS1"
CLCRC:    DS    4
CLWCRC:   DS    4
CLRECS:   DS    4
CLTEMP:   DS    4
CLID:     DS    12
CLIDOK:   DB    0
CLIDF:    DB    0
CLIDSV:   DS    12
CLFCB:    DS    36
CLMREC:   DS    128
