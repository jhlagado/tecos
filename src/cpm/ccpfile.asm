; CCP DIR, paging, field/decimal output
; and TYPE. ERA/REN/COPY and hex output
; belong to ccpmut.asm.

; DIR [d:][name]: list visible matches
; through the pager, then file count and
; free space. System entries are hidden.
; With none listed, even if hidden
; entries matched, "0 files" and the
; free space.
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

; Set DMA=LOADBUF and clear
; DIRCOL/DIRNUM. DIRNCOL is the width,
; VWID with 0 meaning 80. A width that
; holds two 12-column entries and a
; space between has fixed columns: a
; name padded to 12, a space between.
; A narrower one, the LCD's 20 or the
; GLCD's 21, packs the names: each as
; NAME.TYP, a space between. Either
; way a row takes entries while the
; next fits. Search first through BDOS
; 17 and pass result A to DIRLOOP.

DIRREADY:
  call SETLB     ; search DMA LOADBUF
  xor a
  ld (DIRCOL),a  ; no row yet
  ld h,a
  ld l,a

  ld (DIRNUM),hl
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
; bit 7 (system) without changing the
; visible count.
; For a visible entry save its pointer
; until DIRNAME. Pager abort abandons
; that word until MAINLOOP resets SP.

DIRLOOP:
  inc a          ; FFh: search ended
  jp z,DIRDONE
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
  jr nz,DIRNEXT  ; hidden: no count
  push hl        ; entry until DIRNAME

; C: the entry's width, as DIRNAME
; prints it: its bytes but spaces, and
; with a type a dot. Fixed columns take
; 12.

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
  cp 25          ; two of 12 and one?
  jr c,DIRHEAD   ; no: packed
  ld c,12        ; fixed: 12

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

STARTC:
  jp c,STARTED   ; abort abandons word
  jr DIRNAME

DIRSEP:
  inc a          ; and the space
  ld (hl),a
  ld e,SPACE     ; inter-entry separator
  call PUTCHAR

; Print the saved entry and increment
; visible DIRNUM. Skip its user byte,
; set C=0 and print eight name bytes
; through PUTTRIM. If the first type
; byte is SPACE, omit dot and the entire
; type. Otherwise count the dot and
; print three type bytes. Attribute bits
; and all spaces are omitted.

DIRNAME:

  ld hl,(DIRNUM)
  inc hl
  ld (DIRNUM),hl
  pop hl         ; recover entry base
  inc hl         ; skip user byte
  ld b,8         ; positive name length
  ld c,0         ; printed width count
  call PUTTRIM   ; all spaces omitted
  ld a,(hl)      ; first type byte
  and $7F        ; ignore attribute bit
  cp SPACE
  jr z,DIRPAD    ; SPACE: omit all type
  ld e,'.'
  call PUTCHAR
  inc c          ; dot adds to width
  ld b,3         ; positive type length
  call PUTTRIM   ; print masked type

; With fixed columns, an entry with room
; for another after it on the row adds
; spaces until C=12; the row's last and
; packed names have none. The next
; visible entry supplies its separate
; one-space separator.

DIRPAD:
  ld a,(DIRNCOL) ; the width
  cp 25
  jr c,DIRNEXT   ; packed: no pad
  ld hl,DIRCOL
  sub (hl)       ; the columns left
  cp 13          ; another 12 and one?
  jr c,DIRNEXT   ; last column: no pad

DIRPADC:
  ld a,c         ; current printed width
  cp 12
  jr nc,DIRNEXT  ; pad only to 12
  ld e,SPACE
  call PUTCHAR
  inc c          ; include padding
  jr DIRPADC

; Continue through BDOS 18 and enter
; DIRLOOP with A's result. Hidden system
; entries reach this path without
; changing the visible count or columns.

DIRNEXT:
  call DOSSEQ    ; public continuation
  DB 18*2+0      ; 18: CMDFCB
  jp DIRLOOP

; Finish DIR: complete the last row
; through PGCRLF and allow pager abort
; before the footer. Zero visible
; entries, including an all-hidden
; result, have no row to complete and
; print "0 files" and the free space.

DIRDONE:
  ld hl,(DIRNUM)
  ld a,h         ; visible count only
  or l           ; NC; Z: none listed
  call nz,LSTCRLF ; last row break

; Print the visible count, singular only
; for one. Query BDOS 46 for the
; explicit CMDFCB drive (1..16 mapped to
; 0..15) or CURDSK's drive. Current
; DMA LOADBUF receives a 24-bit
; free-record count.
; Shift right three for KiB and print HL
; plus K free, then STARTED. The
; supported drive sizes fit this 16-bit
; KiB result. Arbitrary 24-bit counts
; need not.

  jr c,STARTC    ; pager abort
  ld hl,(DIRNUM)
  call PUTDEC    ; decimal visible count

  ld de,FILESMSG
  ld hl,(DIRNUM)
  dec hl         ; one file is singular
  ld a,h
  or l
  jr nz,DIRSUM2
  ld de,FILEMSG

DIRSUM2:
  call PUTSTR
  ld a,(CMDFCB)  ; encoded drive byte
  dec a          ; FCB 1..16 -> 0..15
  jp p,DIRFREE   ; explicit drive
  ld a,(CURDSK)  ; saved default drive

DIRFREE:
  ld e,a         ; 0-based query drive
  ld c,46        ; 46: records to DMA
  call BDOS

  ld hl,(LOADBUF)

  ld a,(LOADBUF+2)
  ld b,3         ; records /8 -> KiB

DIRFK:
  srl a
  rr h
  rr l
  djnz DIRFK     ; KiB in HL
  call PUTDEC
  ld de,FREEMSG  ; K free suffix
  call PUTSTR
  jp STARTED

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

; Print unsigned HL in decimal,
; including zero, without leading zeros.
; Divide repeatedly by 10 through DIV16
; and push remainder digits above
; sentinel word 10. Pop/print in reverse
; until that sentinel.
; At most five digit words plus sentinel
; are used, excluding call frames.
; Divisor 10 meets DIV16's 1..8000h
; bound. Changes AF/BC/DE/HL.

PUTDEC:
  ld de,10       ; divisor and sentinel
  push de

PUTDL:
  call DIV16     ; quotient DE, rem HL
  push hl        ; low digit first
  ex de,hl       ; continue quotient
  or l           ; A=H: test quotient
  ld de,10       ; restore divisor 10
  jr nz,PUTDL    ; nonzero quotient

PUTDP:
  pop hl         ; high digit first
  ld a,l
  cp 10          ; sentinel, not digit
  ret z
  add a,'0'      ; digit character
  ld e,a
  call PUTCHAR
  jr PUTDP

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

