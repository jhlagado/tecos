; FILEREC.INC: a whole file as one
; 128-byte record, through the BDOS.
; It was the ROM's TN_FILE (ABI 6.2
; and 6.3); a program assembles it in.
;
; FileRec: DE points to a drive byte
; (0 or space: the current drive, 1-16
; A: to P:) and eleven padded name and
; type bytes; HL to 128 bytes; B the
; mode. 0 reads, 1 writes, 2 reads and
; checks, 3 sums and writes. The checked
; modes keep a 16-bit byte sum of bytes
; 0-125 at 126 and 127, low first.
; A write makes the file if needed,
; writes its first record, closes and
; flushes. A=0 is success. Carry with
; A=1: another mode; with A=2: an I/O
; error, no file to read or a bad sum.
; The BDOS returns its errors meanwhile;
; afterwards the error mode is 0 and
; the DMA 0080h, as at a warm boot. An
; overwrite in place is not safe from
; power loss. Changes AF, BC, DE, HL.

FileRec:
  ld a,b
  cp 4
  jr c,FRGo      ; a mode
  ld a,1         ; TN_EBAD
  scf
  ret

FRGo:
  ld (FRMode),a
  ld (FRBuf),hl
  ex de,hl       ; the name
  ld de,FRFcb
  ld bc,12
  ldir
  xor a
  ld b,24        ; the rest cleared

FRClr:
  ld (de),a
  inc de
  djnz FRClr
  ld a,(FRFcb)
  cp ' '
  jr nz,FRDrv
  xor a          ; space: current
  ld (FRFcb),a

FRDrv:
  ld e,$FF       ; errors return
  ld c,45
  call 5
  ld de,(FRBuf)
  ld c,26        ; the DMA
  call 5
  ld a,(FRMode)
  cp 3
  call z,FRSeal  ; a checked write
  ld c,15        ; open
  call FRCall
  inc a
  jr nz,FROpen
  ld a,h
  or a
  jr nz,FRFail   ; a disk error
  ld a,(FRMode)
  rrca
  jr nc,FRFail   ; a read: no file
  ld c,22        ; make
  call FRCall
  inc a
  jr z,FRFail

FROpen:
  ld a,(FRMode)
  and 1
  add a,20       ; 20 read, 21 write
  ld c,a
  call FRCall
  push af        ; its result
  ld c,16        ; close
  call FRCall
  inc a          ; Z: it failed
  pop bc         ; B: the transfer's
  jr z,FRFail
  ld a,b
  or a
  jr nz,FRFail
  ld a,(FRMode)
  rrca
  jr c,FRFlush   ; a write
  rrca
  jr nc,FRGood   ; an unchecked read
  call FRSum     ; DE, HL at 126
  ld a,(hl)
  cp e
  jr nz,FRFail
  inc hl
  ld a,(hl)
  cp d
  jr z,FRGood

FRFail:
  ld a,2         ; TN_ENODV
  jr FREnd

FRFlush:
  ld c,48        ; flush
  call 5
  or a
  jr nz,FRFail

FRGood:
  xor a

FREnd:
  push af
  ld de,$0080
  ld c,26
  call 5
  ld e,0         ; the default mode
  ld c,45
  call 5
  pop af
  or a
  ret z
  scf
  ret

FRCall:
  ld de,FRFcb
  jp 5

; Bytes 0-125 summed into 126 and 127.

FRSeal:
  call FRSum
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; DE = the sum of bytes 0-125, HL at
; byte 126.

FRSum:
  ld hl,(FRBuf)
  ld de,0
  ld b,126

FRAdd:
  ld a,(hl)
  inc hl
  add a,e
  ld e,a
  jr nc,FRNext
  inc d

FRNext:
  djnz FRAdd
  ret

FRMode: DS 1
FRBuf:  DS 2
FRFcb:  DS 36
