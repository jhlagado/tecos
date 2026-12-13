; LIVE filename. Read one text record
; through the ordinary prompt DMA.
; Reject longer files before loading.

liveRead:
  call OVARG     ; fold the filename
  call CRLF
  ld de,FCBONE
  call CPNAME    ; reject wildcards
  call ENDCHK    ; one operand only
  call SETDMA    ; default DMA
  call DOSSEQ
          DB    15*2
  inc a          ; FF means no file
  jp z,liveBad
  call DOSSEQ
          DB    20*2
  or a
  jr nz,.close   ; empty or error
  ld de,CFCB     ; second read needs
                 ; a full scratch area
  ld c,26
  call BDOS      ; away from text
  call DOSSEQ
          DB    20*2
  dec a          ; exactly EOF

.close:
  push af        ; save read status
  call DOSSEQ
          DB    16*2
  push af
  call SETDMA    ; restore DMA
  pop bc         ; B = close result
  pop af         ; read status
  jp nz,liveBad
  inc b
  jp z,liveBad   ; FF on close

; Accept blank-separated ASCII names.
; Build one reusable zeroed SVC FCB.

%IF typeof V_DEV != "undefined"
  ld hl,FCBONE+1
  ld de,PROJECT
  ld bc,8        ; environment stem
  ldir
  xor a          ; no runnable image
  ld (de),a
  inc de         ; high byte of end
  ld (de),a
%ENDIF
  ld hl,LIVEFCB
  ld de,LIVEFCB+1
  ld bc,35       ; remaining bytes
  ld (hl),b      ; clear drive
  ldir
  ld hl,OVTYPE
  ld de,LIVEFCB+9
  ld c,3         ; SVC extension
  ldir
  ld hl,DEFDMA   ; first record
  ld de,ROUTE
  ld bc,ROUTEMAX*256

.scan:
  ld a,l         ; DMA starts at 80h
  or a           ; beyond byte 127?
  jr z,.end
  ld a,(hl)
  inc hl
  cp $1A         ; CP/M text end
  jr z,.end
  or a           ; zero padding
  jr z,.end
  cp SPACE       ; four separators
  jr z,.space
  cp CR
  jr z,.space
  cp LF          ; Unix line end
  jr z,.space
  cp TAB         ; horizontal tab
  jr z,.space
  cp '0'         ; digits or letters
  jr c,.bad
  cp '9'+1
  jr c,.put
  and $DF        ; fold letters
  cp 'A'
  jr c,.bad
  cp 'Z'+1       ; reject punctuation
  jr nc,.bad

.put:
  ex af,af'      ; hold the character
  ld a,c
  cp 8
  jr z,.bad      ; ninth character
  or a
  jr nz,.store   ; same word
  ld a,b
  or a
  jr z,.bad      ; ninth name
  dec b          ; allocate slot

.store:
  ex af,af'      ; recover character
  inc c
  ld (de),a
  inc de         ; next column
  jr .scan

.space:
  call padName   ; finish word
  jr .scan

.end:
  call padName   ; finish last word
  ld a,b
  cp ROUTEMAX
  jr z,.bad      ; no tool
  xor a
  ld (de),a      ; ring terminator
  ld (LIVEBASE+VISITS),a
  di             ; foreground only
%IF typeof V_DEV != "undefined"
  ld hl,LIVEEND+256
%ENDIF
%IF typeof V_DEV == "undefined"
  ld hl,LIVEEND  ; exclusive limit
%ENDIF
  ld (LIVEBASE),hl

; The fixed context fits below this
; stack by construction. Record both
; root and current ownership once.

  ld bc,RES_TOP*256+TN_RES
  call TEC_SVC   ; current ownership
  jp c,liveBad
  ld (LIVEBASE+SUP_ROOT),hl
  ld (LIVEBASE+SUP_TOP),hl
  ld a,b         ; removal generation
  ld (LIVEBASE+SUP_GEN),a
  ld sp,LIVEEND  ; protected stack
  jp liveRun     ; overlay disposable

.bad:
  jp liveBad

; Pad a partial name to eight bytes.

padName:
  ld a,c
  or a
  ret z          ; between words

.pad:
  cp 8
  jr z,.done
  ld a,SPACE     ; fill remaining slot
  ld (de),a
  inc de
  inc c          ; count padding
  ld a,c
  jr .pad

.done:
  ld c,0         ; ready for next
  ret
