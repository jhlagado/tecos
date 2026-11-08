;@ROUTINE
; One statement at lsAt: its comments of
; their own, its labels, then its text
; and the comments after it. lsAt moves
; past it.
;
; One line.

lsLine:
  call rgStep    ; The region in force.
  ld a,(dbgOk)   ; Past the image's end
  or a           ; the regions say
                 ; nothing:
  jr z,.in       ; list it as code.
  ld hl,(lsAt)   ; Past it?
  ld de,(lsEnd)  ; Compare
  sbc hl,de      ; with the end; no
                 ; carry from OR.
  jr c,.in       ; No.
  xor a          ; Code.
  ld (lsKind),a  ; Kept.

; The entries here.

.in:
  call hClr      ; No hints yet.
  xor a          ; No comments.
  ld (cNum),a    ; Yet.
  ld hl,(lsAt)   ; The entries here.
  call gather    ; Taken.
  xor a          ; Comments of their own
  call cKind     ; before the labels.
  call lbls      ; The labels; the
                 ; limit.
  ld a,2         ; Comments after a
                 ; label
  call cKind     ; alone, on lines of
                 ; their own.
  ld hl,(lsAt)   ; The address.
  call hex4      ; Printed.
  ld b,4         ; Four spaces,
  call spN       ; then the text.
  ld a,(lsKind)  ; By kind.
  or a           ; Code?
  jr nz,.data    ; No.
  call stCode    ; An instruction.
  jr .after      ; Its comments.

; Data.

.data:
  dec a          ; Bytes?
  jr z,.bytes    ; Yes.
  dec a          ; Words?
  jr nz,.text    ; No: text.
  ld hl,(lsLim)  ; Two bytes left at
                 ; least?
  dec hl         ; Test.
  ld a,h         ; Zero
  or l           ; when one.
  jr z,.bytes    ; One: a byte.
  call stWords   ; Words.
  jr .after      ; Its comments.

; Text.

.text:
  call stText    ; Quoted.
  jr .after      ; Its comments.

; Bytes.

.bytes:
  call stBytes   ; Listed.

; The rest of the comments, the first on
; this line.

.after:
  ld a,3         ; Every kind.

;@ROUTINE IN A
; Print the held comments of kind A not
; yet printed, each on a line of its own
; and marked printed. A 3 takes every
; kind, after the statement: the first
; follows its text, and the line ends.
;
; Comments of one kind.

cKind:
  ld c,a         ; The kind.
  ld hl,cNum     ; How many held,
  ld b,(hl)      ; each.
  inc hl         ; From the first.
  inc b          ; None
  jr .next       ; at all?

; One.

.one:
  ld a,(hl)      ; Its kind.
  inc a          ; Printed already?
  jr z,.skip     ; Yes.
  dec a          ; The kind.
  cp c           ; This one,
  jr z,.take     ; or
  ld a,c         ; every one
  cp 3           ; after the statement?
  jr c,.skip     ; No.

; Print it.

.take:
  ld (hl),$FF    ; Printed, or refused.
  push bc        ; Keep the counts.
  call cOk       ; Shown?
  pop bc         ; The counts.
  jr c,.skip     ; No.
  ld a,c         ; After the statement,
  cp 3           ; the first
  jr nz,.own     ; follows
  ld c,4         ; its text.
  call say       ; Two
  DB "  ",0      ; spaces.
  jr .show       ; Then it.

; A line of its own.

.own:
  cp 4           ; After the first?
  call z,crlf    ; Then a new line.
  push bc        ; Keep the counts.
  ld b,8         ; Indented
  call spN       ; eight.
  pop bc         ; The counts.

; The text.

.show:
  push bc        ; Keep the counts.
  push hl        ; And the place.
  call cShow     ; Printed.
  pop hl         ; The place.
  pop bc         ; The counts.
  ld a,c         ; Of one kind,
  cp 3           ; each
  call c,crlf    ; ends its line.

; The next.

.skip:
  ld a,4         ; Four bytes on.
  call addA      ; There.

; Any more?

.next:
  djnz .one      ; Yes.
  ld a,c         ; After the statement
  cp 3           ; the line
  ret c          ; ends.
  jp crlf        ; Ended.

;@ROUTINE
; No hints: every operand's slot empty.
;
; Clear the hints.

hClr:
  ld hl,hTab     ; The slots.
  ld b,15        ; Three of five bytes.

; One byte.

.one:
  ld (hl),0      ; Zero.
  inc hl         ; Next.
  djnz .one      ; All.
  ret            ; Return.

;@ROUTINE
; Print the labels at lsAt, globals then
; the scope's privates, moving the
; scope; then lsLim, the distance to the
; nearest stop above lsAt: the next
; label, the next region or the image's
; end; FFFFh when there is none.
;
; The labels here.

lbls:
  ld hl,$FFFF    ; No stop yet: nearly
                 ; all room.
  ld (lsLim),hl  ; Kept.
  ld hl,(lsAt)   ; The globals at lsAt.
  call runFrst   ; A run of them.

; One.

.glob:
  call runNext   ; The next.
  jr c,.above    ; No more.
  call isLabel   ; A label?
  jr z,.glob     ; No: an equate.
  call lblLine   ; Its line.
  ld hl,(lsAt)   ; The scope

; is here now.

  ld (lsScope),hl
  jr .glob       ; Again.

; The next global label: from the first
; global past the run.

.above:
  ld hl,(rnI)    ; The run's end.
  dec hl         ; That global.

; One.

.glbl:
  ld de,(hdN)    ; Past the last?
  call cpHD      ; Compare.
  jr nc,.ends    ; None.
  push hl        ; Keep it.
  call gPtr      ; Its record.
  call isLabel   ; A label?
  jr nz,.glim    ; Yes.
  pop hl         ; The index.
  inc hl         ; The next.
  jr .glbl       ; Again.

; Its value.

.glim:
  call recVal    ; It.
  call limTo     ; Nearer?
  pop hl         ; Drop the index.

; The image's end and the next region.

.ends:
  ld hl,(lsEnd)  ; The end.
  call limTo     ; Nearer?
  ld hl,(lsReg)  ; The next region:
  ld de,(rgEnd)  ; is there
  call cpHD      ; one?
  jr nc,.priv    ; No.
  inc hl         ; Its address,
  ld a,(hl)      ; low
  inc hl         ; and
  ld h,(hl)      ; high.
  ld l,a         ; Complete.
  call limTo     ; Nearer?

; The scope's private labels: here, or
; above as stops.

.priv:

; The scope.

  ld de,(lsScope)
  call scGet     ; Its privates.
  ld iy,.pl      ; Each.
  jp pvEach      ; Walked.

; A label here, or a stop above.

.pl:
  call isLabel   ; A label?
  jr z,.on       ; No.
  push hl        ; Keep the record.
  call recVal    ; Its value.
  ld de,(lsAt)   ; Here?
  call cpHD      ; Compare.
  jr nz,.plim    ; No: a stop, if above.
  pop hl         ; The record.
  call lblLine   ; Its line.
  jr .on         ; On.

; Above or below.

.plim:
  call limTo     ; Nearer?
  pop hl         ; The record.

; NZ: the walk goes on.

.on:
  or $FF         ; So.
  ret            ; Return.

;@ROUTINE IN HL PRESERVES BC
; Print the record at HL as a
; label line.
;
; name:

lblLine:
  call nmPrint   ; The name.
  ld a,':'       ; The colon.
  call putc      ; Printed.
  jp crlf        ; Its line.

;@ROUTINE IN HL PRESERVES BC
; A stop at HL: lsLim becomes HL - lsAt
; when HL is above lsAt and nearer.
;
; Nearer?

limTo:
  ld de,(lsAt)   ; The distance:
  or a           ; HL
  sbc hl,de      ; less lsAt.
  ret c          ; Below:
  ret z          ; not a stop.
  ld de,(lsLim)  ; Nearer than the
                 ; nearest?
  call cpHD      ; Compare.
  ret nc         ; No.
  ld (lsLim),hl  ; Yes.
  ret            ; Return.

;@ROUTINE
; An instruction at lsAt, or DB for
; bytes that are none or that would run
; past the limit.
;
; Code.

stCode:
  ld hl,(lsAt)   ; Decode
  ld ix,decRec   ; into the record.
  call TDECODE   ; Its length in A,
                 ; carry if none.
  jr c,stDb1     ; None.
  ld e,a         ; The length.
  ld d,0         ; As a word.
  ld hl,(lsLim)  ; Within the room?
  or a           ; Compare:
  sbc hl,de      ; carry when not.
  jr c,stDb1     ; It runs past.

; The mnemonic.

  ld a,(decRec+1)
  ld hl,mnTab    ; Its name.
  call tabStr    ; Printed; B its
                 ; length.

; Operands?

  ld a,(decRec+4)
  or a           ; Test.
  jr z,.done     ; None.
  ld a,5         ; Pad to four, then a
                 ; space.
  sub b          ; Spaces.
  jr z,.one      ; At least
  jr nc,.pad     ; one:

; one for a long name.

.one:
  ld a,1         ; One.

; Spaces.

.pad:
  ld b,a         ; Their count.
  call spN       ; Printed.

; The first operand.

  ld ix,decRec+5
  ld c,0         ; Operand 0.

; One operand.

.op:
  ld a,c         ; The first?
  or a           ; Test.
  ld a,','       ; A comma
  call nz,putc   ; between.
  push bc        ; Keep the count.
  call opPrint   ; Printed.
  pop bc         ; The count.
  ld de,4        ; The next operand.
  add ix,de      ; There.
  inc c          ; Its number.

; All?

  ld a,(decRec+4)
  cp c           ; Test.
  jr nz,.op      ; No.

; Past it.

.done:
  ld a,(decRec)  ; The length.
  jr stPast      ; On.

;@ROUTINE
; DB of the one byte at lsAt.
;
; One byte.

stDb1:
  call sayDB     ; DB, padded.
  ld hl,(lsAt)   ; The byte.
  ld a,(hl)      ; It.
  call hexA      ; As $xx.
  ld a,1         ; One byte.
  jr stPast

;@ROUTINE
; Print DB and its padding.
;
; DB.

sayDB:
  call say       ; DB,
  DB "DB   ",0   ; padded.
  ret            ; Return.

;@ROUTINE IN A
; Move lsAt past A bytes.
;
; On.

stPast:
  ld hl,(lsAt)   ; The address.
  call addA      ; Plus A.
  ld (lsAt),hl   ; Kept.
  ret            ; Return.

;@ROUTINE IN A
; Print A as $xx.
;
; A byte in hex.

hexA:
  push af        ; Keep it.
  ld a,'$'       ; The prefix.
  call putc      ; Printed.
  pop af         ; The byte.
  jp hex2        ; Printed.

;@ROUTINE
; DB of up to 16 bytes from lsAt, within
; the room.
;
; Bytes.

stBytes:
  call sayDB     ; DB, padded.
  ld c,0         ; Items printed.

; One byte.

.item:
  call dItem     ; Its hints; a comma
                 ; between.
  ld hl,(lsAt)   ; The byte,
  ld a,(hl)      ; as

; an imm8

  ld (opRec+2),a
  xor a          ; operand.

; Its high byte.

  ld (opRec+3),a
  ld a,2         ; imm8.
  call dPrint    ; Printed.
  ld a,1         ; One byte on.
  call dPast     ; Room left, and fewer
                 ; than 16?
  jr nz,.item    ; Yes: another.
  ret            ; Done.

;@ROUTINE
; DW of up to 16 words from lsAt, within
; the room.
;
; Words.

stWords:
  call say       ; DW,
  DB "DW   ",0   ; padded.
  ld c,0         ; Items printed.

; One word.

.item:
  call dItem     ; Its hints; a comma
                 ; between.
  ld hl,(lsAt)   ; The word,
  ld a,(hl)      ; as

; an

  ld (opRec+2),a
  inc hl         ; imm16
  ld a,(hl)      ; operand.

; Its high byte.

  ld (opRec+3),a
  ld a,3         ; imm16.
  call dPrint    ; Printed.
  ld a,2         ; Two bytes on.
  call dPast     ; Room left, and fewer
                 ; than 16?
  ret z          ; No.
  ld hl,(lsLim)  ; Room for a whole
                 ; word?
  dec hl         ; At least
  ld a,h         ; two
  or l           ; bytes?
  jr nz,.item    ; Yes: another.
  ret            ; Done.

;@ROUTINE IN C
; Before data item C: the entries at its
; address (the first's are taken), and a
; comma after the first.
;
; An item's start.

dItem:
  ld a,c         ; The first?
  or a           ; Test.
  ret z          ; Its entries are
                 ; taken.
  ld a,','       ; A comma.
  call putc      ; Printed.
  push bc        ; Keep the count.
  call hClr      ; Its own hints.
  ld hl,(lsAt)   ; Its address.
  call gather    ; Taken.
  pop bc         ; The count.
  ret            ; Return.

;@ROUTINE IN A,C PRESERVES C
; Print the data operand of kind A in
; opRec as operand 0.
;
; One item.

dPrint:
  ld (opRec),a   ; Its kind.
  push bc        ; Keep the count.
  ld ix,opRec    ; The operand.
  ld c,0         ; Operand 0.
  call opPrint   ; Printed.
  pop bc         ; The count.
  ret            ; Return.

;@ROUTINE IN A,C OUT C,ZERO
; Move past an item of A bytes; NZ while
; there is room and fewer than 16 items.
;
; On.

dPast:
  push af        ; Keep the size.
  call stPast    ; lsAt on.
  pop af         ; The size.
  ld hl,(lsLim)  ; The room
  ld e,a         ; less
  ld d,0         ; the
  or a           ; item's
  sbc hl,de      ; size.
  ld (lsLim),hl  ; Kept.
  inc c          ; One more item.
  ld a,h         ; No room?
  or l           ; Z when none.
  ret z          ; Then stop.
  ld a,c         ; Sixteen?
  cp 16          ; Z if so.
  ret            ; Return.

;@ROUTINE
; Text from lsAt: printable characters
; other than " and \ quoted, the rest as
; $xx, at most 48 bytes, within
; the room.
;
; Text.

stText:
  call sayDB     ; DB, padded.
  ld bc,0        ; B quoting, C parts
                 ; printed.
  ld e,48        ; At most 48 bytes.

; One.

.byte:
  push de        ; Keep the count.
  push bc        ; And the state.
  ld hl,(lsAt)   ; Its entries:
  call gather    ; comments only matter.
  pop bc         ; The state.
  ld hl,(lsAt)   ; The byte.
  ld a,(hl)      ; It.
  cp ' '         ; Printable?
  jr c,.num      ; No.
  cp $7F         ; Test.
  jr nc,.num     ; No.
  cp '"'         ; A quote
  jr z,.num      ; is not.
  cp $5C         ; Nor a backslash.
  jr z,.num      ; A number.
  inc b          ; Quoting already?
  dec b          ; Test.
  jr nz,.char    ; Yes.
  call .comma    ; A comma after a part.
  ld b,1         ; Quoting now,
  call .quote    ; with a quote.

; In the quotes.

.char:
  call putc      ; Printed.
  jr .on         ; On.

; A number.

.num:
  call .close    ; End any quotes.
  call .comma    ; A comma after a part.
  call hexA      ; $xx.

; The next byte.

.on:
  ld a,1         ; One on.
  call stPast    ; Past it.
  pop de         ; The count.
  ld hl,(lsLim)  ; The room,
  dec hl         ; one less.
  ld (lsLim),hl  ; Kept.
  ld a,h         ; Any left?
  or l           ; Test.
  jr z,.close    ; No: end.
  dec e          ; Forty-eight?
  jr nz,.byte    ; No: another.

; End the quotes.

.close:
  inc b          ; Quoting?
  dec b          ; Test.
  ret z          ; No.
  ld b,0         ; Not now.

; A quote, A kept.

.quote:
  push af        ; Keep A.
  ld a,'"'       ; The quote.
  call putc      ; Printed.
  pop af         ; Restore A.
  ret            ; Return.

; A comma after the first part; the
; part counted.

.comma:
  push af        ; Keep A.
  ld a,c         ; The first?
  inc c          ; Counted.
  or a           ; Test.
  jr z,.first    ; No comma before it.
  ld a,','       ; The comma.
  call putc      ; Printed.

; Done.

.first:
  pop af         ; Restore A.
  ret            ; Return.
