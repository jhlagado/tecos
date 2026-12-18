; Service lookup retains FINDCOM's
; absent-only fallback to A. Found but
; damaged input returns carry/NZ.

svcFind:
  call openCmd
  ret c
  xor a
  ld (SVCRC),a   ; found, before INIT
  inc a
  ld (SlDisk),a  ; stream is open
  ld de,LOADBUF
  call svcRead   ; header record in
                 ; scratch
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
  jr svcBase     ; close may change IY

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
; Keep BC/DE/IY. Return byte A, carry
; on failure, HL advanced on success.

svcByte:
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
