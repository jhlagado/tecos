; CCP DIR, paging, field output and
; TYPE. ERA/REN/COPY and hex output
; belong to ccpmut.asm.

; DIR [d:][name]: list the names of
; visible matches through the pager,
; packed: NAME.TYP, a space between,
; each row taking names while the next
; fits. System entries are hidden. With
; none listed, NO FILE. The shell's DIR
; gives sizes and free space.
; Parse the optional operand into CMDFCB
; and reject errors/non-space suffixes.
; If the first name byte is SPACE, fill
; all 11 name/type bytes with '?' while
; keeping any explicit drive. Uses
; LOADBUF as public search DMA.

CMDDIR:
  call ARGSKIP   ; optional operand
  call CMDPARSE  ; parse pattern
  call ENDCHK    ; reject extra text

  ld a,(CMDFCB+1)
  cp SPACE

  jr nz,DIRREADY

  ld hl,CMDFCB+1
  ld b,11        ; whole name/type
  ld a,'?'       ; wildcard fill byte

DIRWILD:
  ld (hl),a
  inc hl
  djnz DIRWILD

; Set DMA=LOADBUF and clear DIRCOL.
; DIRNCOL is the width, VWID with 0
; meaning 80. Search first through BDOS
; 17 and pass result A to DIRLOOP.

DIRREADY:
  call SETLB     ; search DMA LOADBUF
  xor a
  ld (DIRCOL),a  ; no row yet
  ld a,(VWID)    ; active video width
  or a
  jr nz,DIRW80
  ld a,80        ; serial width 80

DIRW80:
  ld (DIRNCOL),a ; the width
  call DOSSEQ    ; first public match
  DB 17*2+0      ; 17: CMDFCB

; Handle search result A: FFh ends.
; Otherwise slot 0..3 selects
; LOADBUF+32*slot. Skip entry byte 10
; bit 7 (system). For a visible entry
; save its pointer until DIRNAME. Pager
; abort abandons that word until
; MAINLOOP resets SP.

DIRLOOP:
  inc a          ; FFh: search ended
  jr z,DIRDONE
  dec a
  rrca           ; slot 0..3 times 32:
  rrca           ; its offset in the
  rrca           ; record
  ld l,a
  ld h,0
  ld de,LOADBUF  ; DMA record base
  add hl,de
  push hl        ; keep entry base
  ld de,10       ; system byte offset
  add hl,de
  bit 7,(hl)     ; t2 attribute bit
  pop hl
  jr nz,DIRNEXT  ; hidden
  push hl        ; entry until DIRNAME

; C: the entry's width, as DIRNAME
; prints it: its bytes but spaces, and
; with a type a dot.

  ld bc,11*256   ; 11 bytes, none yet

DIRLEN:
  inc hl         ; the user's passed
  ld a,(hl)
  and $7F
  cp SPACE
  jr z,DIRLEN1   ; a space: none
  inc c
  ld a,b
  cp 3           ; the type's first?
  jr nz,DIRLEN1
  inc c          ; its dot

DIRLEN1:
  djnz DIRLEN
  ld a,(DIRNCOL)
  ld d,a         ; the width

; DIRCOL is the row's columns so far, 0
; before the first. The entry goes on
; the row with a space before it if it
; fits, else on a new row: the first
; visible row needs no leading newline,
; later rows use LSTCRLF. Carry enters
; STARTED with the saved entry pointer
; abandoned until MAINLOOP resets SP.

DIRHEAD:
  ld hl,DIRCOL
  ld a,(hl)      ; the row's so far
  ld (hl),c      ; a new row's
  or a
  jr z,DIRNAME   ; first row: no newline
  add a,c
  cp d           ; with a space, fits?
  jr c,DIRSEP    ; on this row
  call LSTCRLF   ; listing row break
  jp c,STARTED   ; abort abandons word
  jr DIRNAME

DIRSEP:
  inc a          ; and the space
  ld (hl),a
  ld e,SPACE     ; inter-entry separator
  call PUTCHAR

; Print the saved entry: eight name
; bytes through PUTTRIM, then, unless
; the type's first byte is SPACE, a dot
; and three type bytes. Attribute bits
; and all spaces are omitted.

DIRNAME:
  pop hl         ; recover entry base
  inc hl         ; skip user byte
  ld b,8         ; positive name length
  call PUTTRIM   ; all spaces omitted
  ld a,(hl)      ; first type byte
  and $7F        ; ignore attribute bit
  cp SPACE
  jr z,DIRNEXT   ; SPACE: omit all type
  ld e,'.'
  call PUTCHAR
  ld b,3         ; positive type length
  call PUTTRIM   ; print masked type

; Continue through BDOS 18 and enter
; DIRLOOP with A's result.

DIRNEXT:
  call DOSSEQ    ; public continuation
  DB 18*2+0      ; 18: CMDFCB
  jp DIRLOOP

; Finish DIR: STARTED ends the last
; row; none listed is NO FILE.

DIRDONE:
  ld a,(DIRCOL)
  or a
  jp nz,STARTED
  jp FILENO

; Listing output for DIR's row breaks:
; CR, then LF through the pager, pgPut.
; Carry from either stops the listing.

LSTCRLF:
  ld e,CR
  call pgPut
  ret c          ; propagate stop
  ld e,LF
  jp pgPut


; Print a field from HL with positive
; B=1..255. Current callers use 8 or 3.
; Examine exactly B bytes, mask bit 7
; and skip every SPACE, including
; internal ones. Increment C per output
; from its incoming value.
; Return HL advanced by original B and
; B=0. Changes AF/DE. B=0 would iterate
; 256 times, not perform a zero-length
; operation.

PUTTRIM:
  ld a,(hl)
  and $7F        ; ignore attribute bit
  cp SPACE
  jr z,PUTTSK    ; skip every SPACE
  ld e,a
  call PUTCHAR   ; keeps BC/HL
  inc c          ; accumulate width

PUTTSK:
  inc hl
  djnz PUTTRIM   ; positive-B loop
  ret

; TYPE name: require one unambiguous
; complete reference. No operand or FFh
; open result enters FILENO. Set
; DMA=LOADBUF, initialise the pager and
; stream 128-byte records, stopping
; before 1Ah.

CMDTYPE:
  call ARGSKIP   ; missing operand
  jr z,FILENO    ; NO FILE branch
  call ONENAME   ; one complete name
  call DOSSEQ    ; open descriptor
  DB 15*2+0      ; 15: CMDFCB
  inc a
  jr z,FILENO    ; FFh open: NO FILE
  call SETLB     ; record DMA LOADBUF

; Read CMDFCB's next record through BDOS
; 20. On zero set HL=LOADBUF and B=128
; for the byte loop. Any nonzero
; returned result enters TYPEEND without
; distinguishing EOF/read error. Other
; BDOS errors may abort nonlocally.

TYPEREAD:
  call DOSSEQ    ; sequential read
  DB 20*2+0      ; 20: CMDFCB
  or a
  jr nz,TYPEEND  ; all nonzero statuses
  ld hl,LOADBUF  ; record start
  ld b,128       ; 128 byte counter

; Print record bytes until 1Ah, detected
; before output. Preserve BC/HL around
; PGPUT, restoring count/pointer even on
; carry abort. Carry enters TYPEEND.
; Otherwise advance until the next
; record.

TYPEBYTE:
  ld a,(hl)
  cp $1A         ; 1Ah before output
  jr z,TYPEEND
  ld e,a
  push bc        ; count across pager
  push hl        ; pointer across pager
  call pgPut     ; paged: carry stops
  pop hl
  pop bc
  jr c,TYPEEND   ; carry after restore
  inc hl
  djnz TYPEBYTE  ; remaining record
  jr TYPEREAD    ; next record

; Attempt to close CMDFCB, ignoring its
; ordinary result, then enter STARTED
; for newline and command loop. This
; handles text EOF, nonzero reads and
; pager abort.

TYPEEND:
  call DOSSEQ    ; unchecked close
  DB 16*2+0      ; 16: CMDFCB
  jp STARTED     ; newline/prompt

; Report NOFILE through ERRGO: set
; PRGCODE=FF00h, print the message and
; join STARTED. Includes missing TYPE
; operand and FFh open.

FILENO:
  ld de,NOFILE
  jp ERRGO       ; failure-code message

