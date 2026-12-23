; Opening, closing and reopening the
; engine around the classic Save. Each
; module's close below puts its state
; back as a fresh load has it: flags,
; caches and counters. Scratch that is
; always written before it is read is
; left. A host test compares every
; variable after a close and reopen
; with a fresh start on the same file.

; The session's private files on the
; work drive: the node index and the
; added text.

CLIDX:    DB    "TED     IDX"
CLADD:    DB    "TED     ADD"

; Opens NAME.TXT: an unfinished Save is
; finished first, the last session's
; private files go, then the index, the
; added text and the source open, and
; the whole file is one span.

CLOPEN:
  xor a
  ld (CLERR),a
  call CLRECOV
  ld a,(CLERR)
  or a
  ret nz
  call CLDROPP
  ld a,(CLERR)
  or a
  ret nz
  ld hl,CLIDX
  ld de,VFCB+1
  ld bc,11
  ldir
  ld hl,CLIDX
  ld de,VWFCB+1
  ld bc,11
  ldir
  ld hl,CLADD
  ld de,VANAME
  ld bc,11
  ldir
  ld hl,CLADD
  ld de,VAFCB+1
  ld bc,11
  ldir
  call VINIT
  call CLVOK
  ret nz
  call VOOPEN
  call CLVOK
  ret nz

; An empty file is the empty root.

  ld hl,IDLEN
  call NONZERO
  ret z
  xor a
  ld (VSPEC),a
  ld hl,VSPEC+1
  call ZERO32
  ld hl,VSPEC+5
  ld de,IDLEN
  call COPY32
  call VLEAF
  call CLVOK
  ret nz
  ld hl,(VRESULT)
  ld (VTARGET),hl
  call VSELECT

; CLERR 2 for an engine refusal, whose
; own code stays in VERR.

CLVOK:
  ld a,(VERR)
  or a
  ret z
  ld a,2
  ld (CLERR),a
  ret

; After a Save: close, then open the
; saved NAME.TXT. The cursor is kept.

CLAGAIN:
  ld hl,VPOS
  ld de,CLPOS
  ld bc,4
  ldir
  call CLCLOSE
  call CLOPEN
  ld hl,CLPOS
  ld de,VPOS
  ld bc,4
  ldir
  ret

; Deletes the private files.

CLDROPP:
  ld hl,CLIDX
  call CLDEL1
  ld hl,CLADD
  call CLDEL1
  call CLFLUSH
  ret z
  jp CLIO

CLDEL1:
  push hl
  ld hl,CLFCB
  ld de,CLFCB+1
  ld bc,35
  ld (hl),0
  ldir
  pop hl
  ld de,CLFCB+1
  ld bc,11
  ldir
  ld a,(VDISK)
  ld (CLFCB),a
  ld de,CLFCB
  ld c,19
  jp BDOS

; The close, module by module.

CLCLOSE:

; vcore: the node store.

  xor a
  ld (VERR),a
  ld (VREADY),a
  ld (VWORK),a
  ld (VUSER),a
  ld (VIORES),a
  ld hl,1
  ld (VNEXT),hl
  ld hl,0
  ld (VROOT),hl
  ld (VRESULT),hl
  ld (VNODE),hl
  ld (VRESERV),hl
  ld hl,VDOC
  call ZERO32
  ld hl,VCALC
  call ZERO32
  ld hl,VVALID
  call ZERO32

; vbatch: no batch active.

  xor a
  ld (VBACT),a
  ld (VBPHASE),a

; vchunk: no owner, no cached CRCs.

  ld (VQOWNER),a
  ld (VQCOUNT),a
  ld hl,0
  ld (VQFIRST),hl
  ld (VQINDEX),hl

; vtext and vofast: closed, the read
; accelerators empty.

  xor a
  ld (VTREADY),a
  ld (VFRESH),a
  ld hl,VTLEN
  call ZERO32
  ld hl,VTLENA
  call ZERO32
  ld hl,VTLENB
  call ZERO32
  call VTDROP

; vhread: no handle open.

  xor a
  ld (VHACT),a
  ld (VHAOPEN),a
  ld (VHBOPEN),a
  ld (VHERR),a

; vfappend: the added text closed.

  ld (VAREADY),a
  ld (VAACT),a
  ld (VAWORK),a
  ld (VAUSER),a
  ld hl,VATAIL
  call ZERO32
  ld hl,VABASE
  call ZERO32

; idcore: no identity held.

  xor a
  ld (IDERR),a
  ld (IDOK),a
  ld (IDREADY),a
  ld (IDFOUND),a

; clbridge: not armed.

  ld (VOARM),a
  ld (VFARM),a
  ld (VFUSED),a
  ret

CLPOS:    DS    4
