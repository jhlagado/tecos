; After a classic Save the engine still
; reads unchanged spans from the old
; file, now NAME.BAK. CLAGAIN reopens on
; the new NAME.TXT the way a fresh start
; would: it reloads this program from
; its COM file, which restores every
; variable, keeps the settings below,
; deletes the session's private files
; and opens the document again.

; The loader runs from CLHIGH, above
; the image, and uses only relative
; jumps inside itself.

CLHIGH    EQU   $8000
CLHFCB    EQU   CLHIGH+$60
CLHRET    EQU   CLHIGH+$90
CLHSV     EQU   CLHIGH+$92
CLHKEEP   EQU   CLHIGH+$A0
CLHSP     EQU   CLHIGH+$200

CLAGAIN:
  xor a
  ld (CLERR),a
  ld hl,(6)      ; The loader needs the
  ld de,CLHSP+1  ; room up to CLHSP.
  or a
  sbc hl,de
  jp c,CLCONF
  pop hl
  ld (CLHRET),hl
  ld (CLHSV),sp
  ld de,CLHKEEP
  ld hl,CLKEEPT

.out:
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  inc hl
  or a
  jr z,.load
  push hl
  ld h,b
  ld l,c
  ld c,a
  ld b,0
  ldir
  pop hl
  jr .out

.load:
  ld hl,CLSELF
  ld de,CLHFCB
  ld bc,12
  ldir
  ld h,d
  ld l,e
  inc de
  ld (hl),0
  ld bc,23
  ldir
  ld hl,CLLOAD
  ld de,CLHIGH
  ld bc,CLLSIZE
  ldir
  jp CLHIGH

; Copied to CLHIGH. A failed open leaves
; the image whole, so it returns with
; CLERR set.

CLLOAD:
  ld sp,CLHSP
  ld de,CLHFCB
  ld c,15
  call BDOS
  inc a
  jr z,.fail
  ld de,$0100

.next:
  push de
  ld c,26
  call BDOS
  ld de,CLHFCB
  ld c,20
  call BDOS
  pop de
  or a
  jr nz,.done
  ld hl,128
  add hl,de
  ex de,hl
  jr .next

.done:
  cp 1           ; 1 is the end. Any
                 ; other is a broken
                 ; image: stop here.

.stop:
  jr nz,.stop
  jp CLAFTER

.fail:
  ld a,2
  ld (CLERR),a
  ld sp,(CLHSV)
  ld hl,(CLHRET)
  jp (hl)

CLLEND:
CLLSIZE   EQU   CLLEND-CLLOAD

; In the fresh image: the caller's
; return, the kept settings, then the
; session again.

CLAFTER:
  ld sp,(CLHSV)
  ld hl,(CLHRET)
  push hl
  ld de,CLHKEEP
  ld hl,CLKEEPT

.in:
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  inc hl
  or a
  jr z,.files
  push hl
  ex de,hl
  ld d,b
  ld e,c
  ld c,a
  ld b,0
  ldir
  ex de,hl
  pop hl
  jr .in

; The private files belong to the
; session that ended with the Save.

.files:
  ld hl,CLPRIV

.drop:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld a,d
  or e
  jr z,.open
  push hl
  ex de,hl
  ld de,CLFCB
  ld bc,12
  ldir
  ld h,d
  ld l,e
  inc de
  ld (hl),0
  ld bc,23
  ldir
  ld a,1         ; A file's drive is set
                 ; as it is opened, so
                 ; both drives are
                 ; cleared.
  ld (CLFCB),a
  ld de,CLFCB
  ld c,19
  call BDOS
  ld a,2
  ld (CLFCB),a
  ld de,CLFCB
  ld c,19
  call BDOS
  pop hl
  jr .drop

.open:
  call CLFLUSH
  jp nz,CLIO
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

; Kept over the reload: address, length.

CLKEEPT:
  DW CRCFAST
  DB 1
  DW VFMODE
  DB 1
  DW VTMODE
  DB 1
  DW VQMODE
  DB 2
  DW VEMODE
  DB 1
  DW JSKIP
  DB 1
  DW VDISK
  DB 1
  DW CLNAME
  DB 9
  DW VPOS
  DB 4
  DW 0
  DB 0

; The session's private files.

CLPRIV:
  DW VFCB
  DW VAFCB
  DW OVDFCB
  DW JFCB0
  DW JFCB1
  DW JWFCB0
  DW JWFCB1
  DW 0

CLSELF:   DB    0,"CL      COM"
