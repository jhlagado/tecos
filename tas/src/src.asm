; Source files. A window of whole
; records is parsed in place. A line
; starts with at least a page of the
; file after it, or the file's end. The
; window ends with a line feed and an
; end-of-file mark, so a comment's
; search needs no count. Each frame of
; the include stack keeps its file's
; place as a record and an offset.

; OPENSRC opens the file whose FCB is at
; CURF and fills the window. A file that
; cannot be opened is an error. Returns
; HL at the file's first byte.

OPENSRC:
  ld de,(CURF)
  ld c,FBOPEN
  call BDOS      ; Open returns FFh if
                 ; the file is not
                 ; there.
  inc a
  jp z,ERFILE
  ld hl,0        ; The record count
                 ; identifies the
                 ; resume point.
  ld (RECS),hl   ; The file's first
                 ; record will be read
                 ; next.
  xor a
  ld (EOFF),a    ; EOFF says the window
                 ; holds the file's end.
  ld de,WBUF
  call FILLW     ; Starting at the
                 ; window's first byte.
  ld hl,WBUF     ; The first line is the
                 ; window's first byte.
  ret

; FILLW reads whole records into the
; window at DE while they fit, then
; writes the sentinels after them. Sets
; WEND, and EOFF if the file ran out.

FILLW:

; A record fits if it can start by here.

  ld hl,WTOP-RECLEN
  or a
  sbc hl,de
  jr c,.end      ; No more room: mark
                 ; the end here.
  push de        ; The next record's
                 ; place is the DMA
                 ; address.
  ld c,FBDMA     ; DE is already the DMA
                 ; address.
  call BDOS
  ld de,(CURF)
  ld c,FBREAD    ; Sequential, from the
                 ; frame's FCB.
  call BDOS
  pop de
  or a           ; Non-zero from the
                 ; BDOS: no more
                 ; records.
  jr nz,.eof
  call SPINSTEP  ; One tick per source
                 ; record read.
  ld hl,(RECS)   ; RECS counts records
                 ; read from this file.
  inc hl
  ld (RECS),hl
  ld hl,RECLEN
  add hl,de      ; Advance past the
                 ; record just read.
  ex de,hl
  jr FILLW

.eof:
  ld a,1
  ld (EOFF),a    ; EOFF records that
                 ; the file has ended.

.end:
  ex de,hl       ; The sentinels follow
                 ; the data.
  ld (WEND),hl   ; Two bytes past the
                 ; window's top are
                 ; theirs.
  ld (hl),LF
  inc hl
  ld (hl),EOFCH  ; The end-of-text byte,
                 ; one past the line
                 ; feed.
  ret

; REFILL slides the window, HL at a
; line's start in its last part: what
; remains moves to the start and more is
; read. Returns HL at the same line.
; Once the file has run out there is
; nothing to do. A line that passed the
; sentinel is too long.

REFILL:
  ld a,(EOFF)
  or a           ; Reading can stop once
                 ; the file has ended.
  ret nz
  ex de,hl
  ld hl,(WEND)   ; What remains is WEND
                 ; less the line.
  or a
  sbc hl,de      ; HL is the bytes to
                 ; keep.
  jp c,ERLINE    ; Past WEND: the line
                 ; ate the sentinel.
  ld b,h
  ld c,l
  ex de,hl
  ld de,WBUF     ; Moved to the window's
                 ; very start.
  ld a,b
  or c           ; Nothing to move if
                 ; the line is at WEND.
  jr z,.none
  ldir           ; Slide what remains
                 ; down.

.none:
  call FILLW     ; DE is now just after
                 ; it.
  ld hl,WBUF     ; Same line, new
                 ; address.
  ret

; INCNAME reads a quoted file name into
; INCFCB, HL after the opening quote,
; and leaves HL after the closing one. A
; directory is dropped: the name after
; the last slash is the one used, on the
; current drive. Letters, digits and
; _ only.

INCNAME:
  ld d,h
  ld e,l

.slash:
  ld a,(hl)      ; Scan to the closing
                 ; quote.
  cp '"'         ; DE follows the
                 ; character after each
                 ; slash.
  jr z,.base     ; Stop at the closing
                 ; quote.
  cp ' '
  jr c,.base     ; Or stop at the line's
                 ; end.
  inc hl
  cp '/'         ; A slash: the name
                 ; restarts after it.
  jr nz,.slash
  ld d,h
  ld e,l
  jr .slash

.base:
  ex de,hl       ; HL at the name, past
                 ; any directory.

; The name and type start blank.

  ld de,INCFCB+1
  ld b,11
  push de
  ld a,' '       ; Eleven blanks into
                 ; the FCB's name.

.clr:
  ld (de),a
  inc de
  djnz .clr
  pop de         ; DE back at the name's
                 ; first byte.
  ld b,8         ; Up to eight
                 ; characters of name.
  call .part
  cp '.'         ; A period introduces
                 ; the type.
  jr nz,.close   ; No period: the type
                 ; stays blank.
  inc hl         ; HL moves to the name
                 ; itself.
  ld de,INCFCB+9
  ld b,3         ; Up to three of type.
  call .part

.close:
  cp '"'
  jp nz,ERINCL   ; Anything else in the
                 ; name is an error.
  inc hl

; A name is needed.

  ld a,(INCFCB+1)
  cp ' '         ; Blank first
                 ; character: no name.
  jp z,ERINCL
  ret

.part:
  push de        ; DE waits while the
                 ; class is read.

; Class of this byte.

  ld d,HIGH(CLS)
  ld e,(hl)
  ld a,(de)
  pop de
  or a           ; A non-name byte ends
                 ; this part.
  jr z,.stop
  inc b          ; A ninth character is
                 ; an error.
  dec b
  jp z,ERINCL
  ld (de),a      ; Stored folded to
                 ; upper case.
  inc de
  inc hl
  dec b          ; One less room.
  jr .part

.stop:
  ld a,(hl)      ; What stopped it is
                 ; for the caller to
                 ; see.
  ret

; NEWNAME records a file at HL's 11
; bytes: state open, at the head of the
; file list. Returns HL at the record.
; Error messages and pending references
; use it.

NEWNAME:
  push hl
  ld bc,NAMESZ   ; File records stay for
                 ; the whole build.
  call ALLOC
  ld de,(NAMEL)
  ld (hl),e      ; Link at the head of
                 ; the file list.
  inc hl
  ld (hl),d
  inc hl
  ld (hl),1      ; State 1: this file is
                 ; open.
  inc hl
  ld a,(NPARTS)  ; Parts are numbered as
                 ; they are met.
  ld (hl),a
  inc a          ; The 256th file does
                 ; not fit the part
                 ; byte.
  jp z,ERINC2
  ld (NPARTS),a
  inc hl
  ex de,hl       ; DE at the record's
                 ; name.
  pop hl
  ld bc,11
  ldir           ; DE ends just past the
                 ; name.

; Back from the name's end to
; the record.

  ld hl,0-NAMESZ
  add hl,de
  ld (NAMEL),hl  ; NAMEL holds the new
                 ; head.
  ret

; PUSHFILE starts the file named in
; INCFCB, HL at the next line of the
; current one. A file assembled already
; is skipped, one still open is a cycle.
; Otherwise the current file's place
; goes in its frame and the new file
; starts in the next. Returns HL at the
; next line to read, in whichever file
; that is.

PUSHFILE:
  ld (SRCP),hl   ; The line to go on
                 ; from, if nothing
                 ; happens.
  ld hl,(NAMEL)  ; Each file seen so
                 ; far.

.walk:
  ld a,h
  or l           ; End of the list: this
                 ; file is new.
  jr z,.new
  push hl        ; Compare this record's
                 ; name with the new
                 ; one.
  ld de,NNAME
  add hl,de      ; HL at this record's
                 ; name.
  ld de,INCFCB+1
  ld b,11        ; Eleven bytes of name
                 ; and type.

.cmp:
  ld a,(de)
  cp (hl)
  jr nz,.diff    ; Any difference: not
                 ; this file.
  inc hl
  inc de
  djnz .cmp
  pop hl         ; The same file: look
                 ; at its state.
  inc hl
  inc hl
  ld a,(hl)      ; State 1 is open, 2
                 ; finished.
  dec a
  jp z,ERCYC     ; Still open: it is
                 ; including itself.
  ld hl,(SRCP)
  ret            ; Finished: skipped, as
                 ; each file goes once.

.diff:
  pop hl
  ld a,(hl)      ; The next record along
                 ; the list.
  inc hl
  ld h,(hl)
  ld l,a
  jr .walk

.new:
  ld a,(DEPTH)   ; The root and eight
                 ; more.
  cp MAXDEEP-1   ; MAXDEEP-1 includes
                 ; under the root.
  jp nc,ERINC2
  inc a
  ld (DEPTH),a   ; One level deeper.
  ld ix,(CURF)   ; Fill in the parent's
                 ; frame.
  ld hl,(WEND)   ; The window's end.
  ld de,(SRCP)   ; The place to resume.
  or a
  sbc hl,de      ; Bytes in the window
                 ; past that place.

; Round them up to whole records.

  ld de,RECLEN-1
  add hl,de
  add hl,hl      ; Bit 7 moves into H: H
                 ; is the record count.
  ld l,h
  ld h,0         ; H had the count; the
                 ; rest is cleared.
  push hl
  ex de,hl       ; Those records must be
                 ; read again.
  ld hl,(RECS)
  or a
  sbc hl,de      ; Records read less
                 ; those to read again.

; The first record that holds the
; next line.

  ld (ix+FRECS),l
  ld (ix+FRECS+1),h
  pop de         ; DE is the count of
                 ; records again.
  ld a,e         ; The offset is
                 ; records*128 less
                 ; those bytes.
  rrca           ; Only seven bits are
                 ; wanted.
  and $80        ; So bit 0 of the
                 ; records and the low
                 ; bytes do.
  ld e,a
  ld a,(SRCP)    ; The low byte of the
                 ; next line's address.
  ld hl,WEND
  add a,e
  sub (hl)       ; Line plus records
                 ; less the end.
  and RECLEN-1   ; Seven bits: the place
                 ; in the record.
  ld (ix+FOFF),a
  ld hl,(CURNAME)

; The parent's record of its file name.

  ld (ix+FNAMEP),l
  ld (ix+FNAMEP+1),h
  ld hl,(LINENO)

; The parent's line, to resume counting.

  ld (ix+FLINE),l
  ld (ix+FLINE+1),h
  ld a,(IFBASE)  ; The parent's
                 ; condition base is
                 ; kept.
  ld (ix+FIFB),a

; The new file's base is what is
; open now.

  ld a,(IFLEVEL)
  ld (IFBASE),a
  ld de,FRAMESZ
  add ix,de      ; IX is the new frame.
  ld (CURF),ix
  push ix        ; The new frame starts
                 ; with its FCB.
  pop de         ; DE is the new frame's
                 ; FCB.
  ld hl,FRAMES   ; Includes are on the
                 ; root file's drive.
  ldi            ; One byte: the drive.
  ld hl,INCFCB+1
  ld bc,11       ; The FCB's name and
                 ; type.
  ldir
  xor a          ; Clear the rest of the
                 ; FCB.
  ld b,36-12     ; What remains of a
                 ; 36-byte FCB.

.clr:
  ld (de),a
  inc de
  djnz .clr
  ld hl,INCFCB+1
  call NEWNAME   ; Record this file
                 ; for once-only checks.
  push hl        ; It becomes current
                 ; once it has opened.
  call OPENSRC   ; An error there names
                 ; the %INCLUDE line.
  ex (sp),hl

; The current file record supplies
; messages and pending references.

  ld (CURNAME),hl
  ld hl,0

; A new file starts at line 0.

  ld (LINENO),hl
  pop hl         ; HL is the included
                 ; file's first line.
  ret

; FILEEND ends a file. The root's end
; finishes the build. Otherwise the
; parent's frame comes back: its window
; is read again from the record holding
; its next line, and assembly goes
; on there.

FILEEND:
  call DBGLEN    ; The debug file
                 ; records its length.
  ld hl,(CURNAME)
  inc hl         ; HL at the record's
                 ; state.
  inc hl
  ld (hl),2      ; State 2: finished.
  ld a,(DEPTH)
  or a           ; The root has no
                 ; parent frame.
  jp z,FINISH
  dec a
  ld (DEPTH),a   ; One include fewer.
  ld ix,(CURF)
  ld de,0-FRAMESZ
  add ix,de      ; Back to the parent's
                 ; frame.
  ld (CURF),ix   ; The frame stays
                 ; current for the next
                 ; file.
  ld l,(ix+FNAMEP)
  ld h,(ix+FNAMEP+1)

; Messages go back to the parent.

  ld (CURNAME),hl
  ld l,(ix+FLINE)
  ld h,(ix+FLINE+1)

; Lines go on from the %INCLUDE line.

  ld (LINENO),hl
  ld a,(ix+FIFB)
  ld (IFBASE),a  ; Conditions go back to
                 ; the parent's base.
  ld l,(ix+FRECS)
  ld h,(ix+FRECS+1)
  ld (RECS),hl   ; RECS will count from
                 ; the resume record.
  ld (ix+33),l   ; Random read of that
                 ; record, to place the
                 ; file.
  ld (ix+34),h
  ld (ix+35),0   ; The third byte of the
                 ; record number.
  ld de,WBUF     ; The random read lands
                 ; in the window.
  ld c,FBDMA     ; It places the file,
                 ; and is read again
                 ; below.
  call BDOS      ; CP/M reads that
                 ; record again
                 ; sequentially.
  ld de,(CURF)
  ld c,FBRAND
  call BDOS
  xor a          ; Not the end of the
                 ; file, as far as is
                 ; known.
  ld (EOFF),a
  ld de,WBUF
  call FILLW     ; Fill the window from
                 ; the resume record.
  ld ix,(CURF)

; The offset within the record found
; on entry.

  ld e,(ix+FOFF)
  ld d,0
  ld hl,WBUF     ; Add the offset to the
                 ; window's start.
  add hl,de
  jp NEWLINE     ; HL is the parent's
                 ; next line.

; SPINSTEP turns the mark on the first
; source record and each eighth after.
; It preserves the main registers and
; IX/IY even across console BDOS calls.
; No clock, interrupt or RST is needed.

SPINSTEP:
  push af        ; The caller's flags.
  ld a,(SPINTICK)
  inc a          ; Eight-bit wrap keeps
                 ; the same cadence.
  ld (SPINTICK),a
  and 7          ; Only one in eight
                 ; records prints.
  cp 1
  jr nz,.done
  push bc        ; BDOS may change the
                 ; main registers.
  push de
  push hl
  ld a,(SPINTICK)
  rrca           ; Record eighths select
                 ; the next mark.
  rrca
  rrca
  and 3
  ld e,a
  ld d,0
  ld hl,SPINMARK
  add hl,de      ; The mark's address.
  ld e,(hl)
  call SPINCHAR
  ld e,8         ; Leave the cursor on
                 ; the mark.
  call SPINCHAR
  ld a,1
  ld (SPINON),a  ; SPINCLR now owns a
                 ; visible character.
  pop hl
  pop de
  pop bc

.done:
  pop af
  ret

; SPINCLR erases only a shown mark.
; Call before messages, and before
; ERROR enables the diagnostic recorder.
; All main registers may change.

SPINCLR:
  ld a,(SPINON)
  or a           ; Usage/open failures
                 ; may have no mark.
  ret z
  xor a
  ld (SPINON),a
  ld e,' '       ; Erase and return the
                 ; cursor to its place.
  call SPINCHAR
  ld e,8

; SPINCHAR bypasses PRCH and THOR.ERR.
; WBDOS preserves IX and IY. Function 6
; avoids console echo and flow control.

SPINCHAR:
  ld c,6         ; Direct console.
  jp WBDOS

SPINMARK: DB    124,47,45,92
