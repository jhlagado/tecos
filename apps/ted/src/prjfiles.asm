
; ESC [ n ~, as terminals send F5 to F12
; and Tecos sends Fn with a digit. A is
; n's first digit. F5 (15) runs and F9
; (20) builds. Any other key is read to
; its ~ and rings. Leaves as those keys
; do.

comFkey:
  sub '0'
  ld e,a         ; The number so far.

.digit:
  push de
  call reaEscBy  ; Changes BC, DE and
                 ; HL.
  pop de
  jr c,.uns
  cp '~'
  jr z,.end
  cp ';'         ; A modifier: Shift,
  jr z,.mod      ; Ctrl and the like.
  sub '0'
  jr c,.uns
  cp 10
  jr nc,.uns
  ld d,a
  ld a,e
  cp 25          ; A third digit would
                 ; pass 255.
  jr nc,.uns
  add a,a
  ld c,a         ; Twice the number.
  add a,a
  add a,a
  add a,c        ; Ten times.
  add a,d
  ld e,a
  jr .digit

.end:
  ld a,e
  cp 11
  jp z,comHelp
  cp 15
  jp z,comRun
  cp 20
  jp z,comBld
  ld e,OPPGUP    ; ESC [ 5 ~ and 6 ~,
  cp 5           ; Page Up and Down;
  jr z,.op       ; 1 or 7 Home, 4 or 8
  ld e,OPPGDN    ; End.
  cp 6
  jr z,.op
  ld e,OPHOME
  cp 1
  jr z,.op
  cp 7
  jr z,.op
  ld e,OPEND
  cp 4
  jr z,.op
  cp 8
  jr nz,.uns

.op:
  jp comOpe

.uns:
  jp comUns

; The modifier: ESC [ 1 ; 2 A, Shift
; with an arrow, moves and selects, and
; ESC [ 5 ; 2 ~ pages and selects.
; ESC [ 1 ; 5 B and A, Ctrl with Down
; and Up, go to the next and previous
; match. Other modifiers move as the key
; does. D holds the modifier's last
; byte, 1 after a 2.

.mod:
  ld d,a
  push de
  call reaEscBy
  pop de
  jr c,.uns
  cp '0'
  jr c,.modend
  cp '9'+1
  jr nc,.modend
  cp '2'         ; 2 is Shift: the move
  jr nz,.mod     ; selects.
  ld a,1
  ld (SelShf),a
  jr .mod

.modend:
  cp '~'
  jr z,.end
  ld e,a         ; The key's letter.
  ld a,d
  cp '5'         ; 5 is Ctrl.
  ld a,e
  jr nz,.arr
  cp 'A'         ; Ctrl+Up: the
  jp z,seaPrk    ; previous match.
  cp 'B'         ; Ctrl+Down: the next.
  jp z,comSeaRe

.arr:
  jp comArr

; F3: saves, asks, and chains TED NAME,
; the buffer becoming the previous file.
; The answer starts as the previous
; file's name, and that name unchanged
; flips back to it at its place. One
; buffer stays. Takes nothing. Leaves by
; the chain, or to the main loop with a
; message. Changes all.

comOpn:
  call keySav
  call sesWri    ; The buffer's place,
                 ; kept before the
                 ; chain.

; comName parses into the Fcb, so the
; buffer's name waits here in case it is
; needed again.

  ld hl,Fcb+1
  ld de,TraFcb+1
  ld bc,11
  ldir
  ld hl,Dma
  ld (hl),0      ; With no previous
                 ; file, an empty
                 ; answer.
  ld a,(SesPrv)
  cp ' '
  ld hl,SesPrv   ; LD keeps the zero
                 ; flag of the CP.
  call nz,dmaNam
  ld hl,Dma
  ld de,OpnPro
  call litInp    ; Fills the Dma with
                 ; the answer.
  jp c,comRen    ; Esc: the name in the
                 ; Fcb was never
                 ; touched.
  ld hl,Dma      ; The answer's start,
                 ; for the name's parse.
  ld b,(hl)      ; The answer's length,
                 ; its text after it.
  inc hl
  call comSkiSp
  jr z,opnBad    ; Nothing but blanks.
  call comName   ; Edit's name rule,
                 ; into the Fcb.
  jr c,opnBad    ; A name Edit's rule
                 ; refuses.
  ld hl,Fcb+1
  ld de,SesPrv
  ld b,11
  call comExtLo  ; Zero if the previous
                 ; file's name.
  jr nz,.new
  call opnFcb
  jp comFlp      ; Back to it.

.new:
  ld hl,Fcb+1

; The new name goes on the line.

  ld (ScratchA),hl
  ld hl,TplTed
  ld de,Dma
  call bldTxt    ; Chained line at the
                 ; Dma, the Fcb still
                 ; new.
  jr c,opnBad    ; A ! or & would split
                 ; the chained line.
  call opnFcb    ; From here the buffer
                 ; is the Fcb's name
                 ; again.
  call keyHld    ; For a refusal, the
                 ; old previous file.
  call keyPrv    ; The buffer's name and
                 ; place replace it.
  call sesWrf    ; The work file was
                 ; written just above.
  call bldCh0    ; Comes back only on a
                 ; refusal.

; Function 47 refused: the previous file
; back as it was, and the place flag
; cleared on disk. Takes the old record
; at Dma+64. Leaves through bldFin.

keyUnd:
  ld hl,Dma+64   ; Where keyHld kept it.
  ld de,SesPrv
  ld bc,15
  ldir
  xor a          ; No place to restore,
                 ; so the flag goes.
  ld (SesFl2),a
  call sesWrf    ; Persist the restored
                 ; session record.
  jp bldFin      ; Then the Chain
                 ; refused message.

; Writes the name at HL into the Dma as
; a prompt's text, NAME.EXT after its
; length. A name the line can't take
; leaves the Dma as it was. Takes HL.
; Changes A, BC, DE, HL.

dmaNam:
  ld (ScratchA),hl
  ld hl,TplNam   ; The name and its
                 ; type, with no drive.
  ld de,Dma+1
  call bldTxt
  ret c          ; A ! or & in the name.
  ex de,hl
  ld de,Dma+1
  rst $28
  ld a,l         ; The text's length.
  ld (Dma),a
  ret

; A refused name: the buffer's own name
; back, and No name.

opnBad:
  call opnFcb
  ld a,STAUNNAM  ; The message for a
                 ; refused name.
  jp bldSta

; Puts the buffer's name back from the
; transaction Fcb. Takes nothing.
; Changes BC, DE, HL.

opnFcb:

; Where comOpn kept it.

  ld hl,TraFcb+1
  ld de,Fcb+1    ; The field the rest of
                 ; the program reads.
  ld bc,11
  ldir
  ret

; Keeps the previous file at Dma+64,
; clear of the chained line, for a
; refusal. Takes nothing. Changes BC,
; DE, HL.

keyHld:
  ld hl,SesPrv   ; From the session's
                 ; slot.
  ld de,Dma+64
  ld bc,15       ; Its name, its cursor
                 ; and its top.
  ldir           ; Copied whole, then
                 ; back to the caller.
  ret

; Records the buffer and its place as
; the previous file. Takes nothing.
; Changes A, BC, DE, HL.

keyPrv:
  ld hl,Fcb+1
  ld de,SesPrv
  ld bc,11
  ldir           ; Its name, and HL ends
                 ; after the field.
  ex de,hl       ; HL now at the
                 ; cursor's field.

; Little-endian, as all the record's
; words are.

  ld de,(Cursor)
  ld (hl),e
  inc hl
  ld (hl),d      ; The cursor's high
                 ; byte.
  inc hl
  ld de,(Top)    ; The view's top
                 ; follows the cursor.
  ld (hl),e
  inc hl
  ld (hl),d
  ret

; F3 with the name unchanged: the
; previous file by chain, the buffer
; taking its record. A source comes
; back at its place, as the place flag
; and the tail's name agree; a text file
; opens at the top. Takes the buffer
; saved and the session written. Leaves
; by the chain, or to the main loop with
; a message. Changes all.

comFlp:
  call keyHld    ; The target's record,
                 ; safe at Dma+64.
  ld hl,SesWrk   ; The work file, its
                 ; cursor and top, held
                 ; too:
  ld de,Dma+96   ; a source target
                 ; overwrites them
                 ; below.
  ld bc,15
  ldir
  ld hl,Dma+64   ; The held record, for
                 ; the line's name.

; The target's name goes on the line.

  ld (ScratchA),hl
  ld hl,TplTed
  ld de,Dma
  call bldTxt
  jp c,bldNoq    ; A ! or & in the
                 ; target's name stops
                 ; the flip.
  call keyPrv    ; The buffer goes into
                 ; the previous slot.

; The target's type, after its eight.

  ld de,Dma+64+8
  call lanFnd
  jr nz,.txt     ; Only a source is a
                 ; work file.
  ld hl,Dma+64   ; The target's record,
                 ; whole.
  ld de,SesWrk
  ld bc,15
  ldir
  ld a,1         ; Bit 0: restore the
                 ; place.
  ld (SesFl2),a

; Text or source, the chain is the
; same.

.txt:
  call sesWrf    ; The record, whichever
                 ; way it was set.
  call bldCh0    ; Comes back only on a
                 ; refusal.
  ld hl,Dma+96   ; Refused: the work
                 ; file as it was,
  ld de,SesWrk   ; then the rest as for
                 ; open.
  ld bc,15
  ldir
  jp keyUnd      ; Open's undo finishes
                 ; the job.

; Expands the template at HL to DE, as
; far as its 0. Byte 1 stands for the
; name at ScratchA and its type, byte 2
; for the name alone, byte 3 for the
; drive TED was loaded from, byte 4 for
; the session's drive. Takes HL, DE,
; ScratchA, LdrVl and SesDrv. Returns
; DE at the copied 0, carry clear, or
; carry at a ! or an & in the name that
; would split the chained line. Changes
; A, BC, DE, HL.

bldTxt:
  ld a,(hl)
  inc hl
  ld (de),a      ; The 0 goes too,
                 ; ending the line.
  or a
  ret z          ; Carry is clear from
                 ; the OR.
  cp 3           ; Bytes 1 and 2 are the
                 ; codes for a name.
  jr c,bldTx1    ; 1 or 2 is a name,
                 ; written over this
                 ; byte.
  jr z,.ld       ; 3 is the load drive,
                 ; before a tool's name.
  cp 4           ; 4 is the session's
  jr z,.sd       ; drive, before a name.
  inc de         ; An ordinary byte of
                 ; the template.
  jr bldTxt

.sd:
  ld a,(SesDrv)  ; 0 for the current.
  jr .dr

.ld:
  ld a,(LdrVl)   ; 1 for A:, set at the
                 ; start.

; Either drive: bldDrv returns to
; bldTxt.

.dr:
  ld bc,bldTxt
  push bc

; Writes drive A's letter and colon at
; DE, or nothing for 0. Takes A and DE.
; Returns DE after them. Changes A, DE.

bldDrv:
  or a
  ret z          ; The current drive: no
                 ; letter.
  add a,'A'-1    ; Drive 1 is A:.
  ld (de),a      ; The letter, then the
                 ; colon.
  inc de
  ld a,':'
  ld (de),a
  inc de         ; DE after the colon,
                 ; for what follows.
  ret

; A name: C says which kind, B
; counts eight.

bldTx1:
  push hl        ; The template's place.
  ld c,a         ; The code.
  ld hl,(ScratchA)
  ld b,8
  call bldCpy    ; The name, HL then at
                 ; the type.
  jr c,.fai      ; A separator can't go
                 ; on a line.
  dec c          ; Code 1 goes to zero:
                 ; the type is wanted.
  jr nz,.don     ; Code 2: the name
                 ; alone.
  ld a,(hl)
  cp ' '         ; A blank type's first
                 ; byte means no type.
  jr z,.don      ; A typeless name gets
                 ; no dot.
  ld a,'.'
  ld (de),a
  inc de
  ld b,3         ; Copy the three-byte
                 ; type field.
  call bldCpy
  jr c,.fai      ; One in the type. Back
                 ; to the template's
                 ; next byte.

.don:
  pop hl         ; The template's place,
                 ; pushed at bldTx1.
  jr bldTxt      ; Resume the template
                 ; after the name.

.fai:
  pop hl         ; POP leaves the carry
                 ; for the key.
  ret

; Copies a field of B bytes from HL to
; DE up to its first blank. Takes HL, DE
; and B. Returns HL after the field, DE
; after what was copied, carry clear, or
; carry at a byte that would split the
; line, as bldSep finds. Changes A, B,
; DE, HL.

bldCpy:
  ld a,(hl)
  inc hl
  cp ' '
  jr z,bldSkp    ; The rest of the field
                 ; is blank.
  ld (de),a      ; Kept only if DE then
                 ; moves past it.
  call bldSep
  scf            ; SCF keeps the zero
                 ; flag of bldSep.
  ret z          ; A separator in the
                 ; name.
  inc de
  djnz bldCpy    ; The field's next
                 ; byte.
  or a           ; A letter: clears the
                 ; carry.
  ret

; Sets zero at a byte that would split a
; chained line under the shell: a !, or
; an & after a blank. An & inside a word
; is text. The byte before DE is on the
; line, except for ^T R's name, which a
; build has already passed. Takes A, the
; byte, and DE at its place on the line.
; Changes A.

bldSep:
  cp '!'
  ret z          ; A ! always splits.
  cp '&'
  ret nz         ; Any other byte is
                 ; text.
  dec de         ; Reads the byte before
                 ; the &, DE kept.
  ld a,(de)
  inc de
  cp ' '         ; A blank before it:
                 ; zero, a split.
  ret

; HL past this blank: B less 1 more to
; the end.

bldSkp:
  dec b
  ret z          ; Carry clear from the
                 ; compare with a blank.
  inc hl
  jr bldSkp

; Prints the session's text on the
; status row, by its length, for the
; STAERR message. Takes nothing. Changes
; A, BC, DE, HL.

staErm:
  ld hl,SesTln   ; The length byte, just
                 ; before the text.
  ld a,(hl)
  or a
  ret z          ; An empty text prints
                 ; nothing.
  ld b,a         ; The count of bytes to
                 ; print. Each byte of
                 ; the text follows the
                 ; length.

.erl:
  inc hl
  ld a,(hl)      ; The next character,
                 ; from the record.
  cp ' '         ; Only printable ASCII:
  jr c,.ern      ; a control, or a byte
  cp $7F         ; with bit 7 set, is
  jr nc,.ern     ; left out.
  push hl        ; staByt uses both.
  push bc
  rst $10        ; Prints it, stopping
                 ; at the row's end.
  pop bc         ; The count and the
                 ; place, back from the
                 ; stack.
  pop hl

.ern:
  djnz .erl      ; B bytes in all.
  ret

; EditorProjectCodeEnd

proCodEn:
