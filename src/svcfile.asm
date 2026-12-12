; Service lookup retains FINDCOM's
; absent-only fallback to A. Found but
; damaged input returns carry/NZ.

svcFind:
  call DOSSEQ    ; open CMDFCB
  DB 15
  inc a
  jr z,.absent   ; only absent files
                 ; retry A
  xor a
  ld (SVCRC),a   ; found, before INIT
  inc a
  ld (SlDisk),a  ; stream is open
  ld de,LOADBUF
  call svcRead   ; header record in
                 ; scratch
  ld iy,LOADBUF  ; header after the read
  call nc,svcCore   ; validate,
                    ; transfer, INIT
  ret nc         ; installed or retained
  call svcClose  ; close every failed
                 ; load before return
  ld a,1         ; found failure is not
                 ; absent
  or a
  scf
  ret

.absent:
  ld hl,CMDFCB   ; inspect the drive
  ld a,(hl)
  or a
  jp nz,COMNONE  ; explicit drive
  ld a,(PZDU)
  or a
  jp z,COMNONE   ; A already searched
  inc (hl)       ; retry on A only
  jp svcFind

; Close once, before INIT or on a
; refusal. Preserve the caller's flags
; only when it saves them. Close status
; has always been ignored.

svcClose:
  ld a,(SlDisk)
  or a
  ret z
  xor a
  ld (SlDisk),a  ; prevent a second
                 ; close
  call DOSSEQ    ; close CMDFCB
  DB 16
  jp svcBase     ; close may change IY

; Read one record at DE. Preserve the
; transfer's BC/DE. HL may change.
; The caller reconstructs IY afterwards.
; Nonzero status, including EOF, fails.

svcRead:
  push bc        ; image bytes still
                 ; needed
  push de        ; final image
                 ; destination
  ld c,26        ; inline to keep the
                 ; stack cap
  call BDOS
  call DOSSEQ
  DB 20          ; sequential CMDFCB
                 ; read
  pop de         ; resume image
                 ; placement
  pop bc
  or a
  ret z          ; a complete record
  scf            ; early EOF is
                 ; truncation
  ret

; Sequential metadata byte at HL.
; Streaming wraps only at LOADBUF+128.
; Legacy extents were checked first.
; Keep BC/DE/IY. Return byte A, carry
; on failure, HL advanced on success.

svcByte:
  ld a,(SlDisk)
  or a
  jr z,.byte     ; staged extent already
                 ; checked
  ld a,h
  cp HIGH(LOADBUF+128)
  jr nz,.byte    ; cursor still in
                 ; scratch
  ld a,l
  cp LOW(LOADBUF+128)
  jr nz,.byte    ; not the exclusive end
  push bc        ; remaining metadata
                 ; bytes
  push de        ; patch/dependency
                 ; cursor
  ld de,LOADBUF
  ld c,26        ; no extra READSRC
                 ; frame
  call BDOS
  call DOSSEQ
  DB 20
  pop de         ; resume metadata
                 ; destination
  pop bc
  or a
  jr z,.read     ; refill completed
  scf            ; no byte after a
                 ; failed read
  ret

.read:
  call svcBase   ; restore header after
                 ; external I/O
  ld hl,LOADBUF  ; next record begins
                 ; here

.byte:
  ld a,(hl)
  inc hl         ; consume exactly one
                 ; byte
  or a           ; byte value, no
                 ; failure
  ret

; Transfer BC image bytes, first record
; already in LOADBUF. Full later records
; DMA directly to final memory. A mixed
; tail stays in scratch. Return HL at
; metadata suffix, BC=0, carry clear.

svcImage:
  ld a,(SLDL)    ; selected base page
  ld d,a         ; allocated page
  ld e,0         ; image DMA begins at
                 ; base
  ld hl,LOADBUF
  ld a,b
  or a
  jr nz,.first   ; at least one whole
                 ; record
  ld a,c
  cp 128
  jr c,.tail     ; short image in first
                 ; record

.first:
  push bc        ; total image bytes
  ld bc,128
  ldir           ; first record has the
                 ; header
  pop bc         ; subtract that first
                 ; record

.less:
  ld hl,-128
  add hl,bc      ; remaining count minus
                 ; 128
  ld b,h
  ld c,l         ; image bytes still to
                 ; read
  ld hl,LOADBUF+128
  ld a,b
  or c
  ret z          ; metadata in next
                 ; record
  ld a,b
  or a
  jr nz,.direct  ; another full image
                 ; record
  ld a,c
  cp 128
  jr nc,.direct  ; exactly 128 is also
                 ; direct
  push de        ; save final image
                 ; cursor
  ld de,LOADBUF
  call svcRead   ; mixed tail stays in
                 ; scratch
  pop de
  ret c
  ld hl,LOADBUF

.tail:
  ldir           ; 1..127 image bytes
                 ; only
  or a
  ret

.direct:
  call svcRead
  ret c          ; failure dirties free
                 ; image only
  ld hl,128
  add hl,de
  ex de,hl       ; next final DMA record
  jr .less

; Read a dependency into phase-dead
; words and the FCB's unused random
; bytes. Keep IY. HL is the stream.
; Carry propagates an incomplete read.

svcDeps:
  call svcByte   ; minimum record
                 ; version
  ret c
  ld (SlVer),a   ; unused random byte R0
  ld de,SlName0  ; LOADTOP no longer
                 ; live
  call svcPair   ; first two name bytes
  ret c
  ld de,SlName2  ; before registry
                 ; publication
  call svcPair   ; next two name bytes
  ret c
  ld de,SlName4  ; CKS=0 checksum
                 ; placeholder
  call svcPair   ; next two name bytes
  ret c
  ld de,SlName6  ; unused random bytes
                 ; R1/R2

; Read two bytes to DE and DE+1. HL
; advances two, DE ends at the second
; byte. Keep BC/IY.
; The last pair falls through here.

svcPair:
  call svcByte   ; first half of this
                 ; word
  ret c
  ld (de),a
  inc de         ; second byte in same
                 ; slot
  call svcByte   ; may refill scratch
  ret c
  ld (de),a
  ret

; Reconstruct the resident header from
; the selected page after external I/O.
; Return IY=HL=base, A=page. Keep flags,
; BC and DE. No old IY value is trusted.

svcBase:
  ld a,(SLDL)    ; selected base page
  ld h,a
  ld l,0
  push hl        ; form the index value
  pop iy
  ret
