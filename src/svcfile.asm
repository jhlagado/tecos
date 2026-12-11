; Service lookup retains FINDCOM's
; absent-only fallback to A. Found but
; damaged input returns carry/NZ.

svcFind:
  call svcFile
  ret nc         ; installed, no second open
  ret nz         ; found but refused
  ld hl,CMDFCB
  ld a,(hl)
  or a
  jp nz,COMNONE   ; explicit drive
  ld a,(PZDU)
  or a
  jp z,COMNONE    ; A already searched
  inc (hl)       ; default drive then A
  jp svcFile

; Open and load CMDFCB. Keep IX local.
; All ordinary exits close the file.
; Warm boot abandons it as before.

svcFile:
  call DOSSEQ    ; open CMDFCB
  DB 15
  inc a
  scf
  ret z          ; absent: try A if allowed
  xor a
  ld (SVCRC),a   ; found, before INIT
  inc a
  ld (SlDisk),a  ; stream is open
  push ix        ; caller's index register
  ld ix,LOADBUF
  ld de,LOADBUF
  call svcRead   ; header record in scratch
  call nc,svcCore ; validate, transfer, INIT
  push af        ; retain load status
  call svcClose
  pop af
  pop ix
  ret nc         ; installed or retained
  ld a,1         ; found failure is not absent
  or a
  scf
  ret

; Close once, before INIT or on a
; refusal. Preserve the caller's flags
; only when it saves them. Close status
; has always been ignored.

svcClose:
  ld a,(SlDisk)
  or a
  ret z
  xor a
  ld (SlDisk),a  ; prevent a second close
  push ix        ; BDOS may change IX
  call DOSSEQ    ; close CMDFCB
  DB 16
  pop ix
  ret

; Read one record at DE. Preserve the
; transfer's BC/DE/HL. Any nonzero
; status fails, including early EOF.

svcRead:
  push ix        ; BDOS may change IX
  push bc        ; image/list byte count
  push de        ; final DMA or patch cursor
  push hl        ; image/metadata cursor
  call READSRC   ; set DMA, then sequential read
  pop hl
  pop de
  pop bc
  pop ix
  or a
  ret z          ; a complete record
  scf            ; EOF is truncation here
  ret

; Sequential metadata byte at HL.
; Streaming wraps only at LOADBUF+128.
; Legacy extents were checked first.
; Keep BC/DE. Return byte A, carry on
; a read failure, HL advanced on success.

svcByte:
  ld a,(SlDisk)
  or a
  jr z,.byte     ; staged extent already checked
  ld a,h
  cp HIGH(LOADBUF+128)
  jr nz,.byte    ; cursor still in scratch
  ld a,l
  cp LOW(LOADBUF+128)
  jr nz,.byte    ; not the exclusive end
  push de        ; preserve the patch cursor
  ld de,LOADBUF
  call svcRead
  pop de
  ret c          ; no byte after failed read
  ld hl,LOADBUF  ; restart at next record

.byte:
  ld a,(hl)
  inc hl         ; consume exactly one byte
  or a           ; byte value, no failure
  ret

; Transfer BC image bytes, first record
; already in LOADBUF. Full later records
; DMA directly to final memory. A mixed
; tail stays in scratch. Return HL at
; the metadata suffix, BC=0, carry clear.

svcImage:
  ld a,(SLDL)
  ld d,a         ; allocated page
  ld e,0         ; image DMA begins at base
  ld hl,LOADBUF
  ld a,b
  or a
  jr nz,.first   ; at least one whole record
  ld a,c
  cp 128
  jr c,.tail     ; short image in first record

.first:
  push bc        ; total image bytes
  ld bc,128
  ldir           ; first record has the header
  pop bc         ; subtract that first record

.less:
  ld hl,-128
  add hl,bc      ; remaining count minus 128
  ld b,h
  ld c,l         ; image bytes still to read
  ld hl,LOADBUF+128
  ld a,b
  or c
  ret z          ; metadata in next record
  ld a,b
  or a
  jr nz,.direct  ; another full image record
  ld a,c
  cp 128
  jr nc,.direct  ; exactly 128 is also direct
  push de        ; save final image cursor
  ld de,LOADBUF
  call svcRead   ; mixed tail stays in scratch
  pop de
  ret c
  ld hl,LOADBUF

.tail:
  ldir           ; 1..127 image bytes only
  or a
  ret

.direct:
  call svcRead
  ret c          ; failure dirties free image only
  ld hl,128
  add hl,de
  ex de,hl       ; next final DMA record
  jr .less

