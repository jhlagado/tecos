
; ESC [ n ~, as terminals send F5 to F12
; and TEC-OS sends Fn with a digit. A is
; n's first digit. F5 (15) runs and F9
; (20) builds. Any other key is read to
; its ~ and rings. Leaves as those keys
; do.

COMFKEY:
  sub '0'
  ld e,a         ; The number so far.

.digit:
  push de
  call REAESCBY  ; Changes BC, DE and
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
  cp 15
  jp z,COMRUN
  cp 20
  jp z,COMBLD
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
  jp COMOPE

; The modifier: ESC [ 1 ; 2 A, Shift
; with an arrow, moves and selects, and
; ESC [ 5 ; 2 ~ pages and selects. Other
; modifiers move as the key does.

.mod:
  push de
  call REAESCBY
  pop de
  jr c,.uns
  cp '0'
  jr c,.modend
  cp '9'+1
  jr nc,.modend
  cp '2'         ; 2 is Shift: the move
  jr nz,.mod     ; selects.
  ld a,1
  ld (SELSHF),a
  jr .mod

.modend:
  cp '~'
  jr z,.end
  jp COMARR

.uns:
  jp COMUNS

; F3: saves, asks, and chains TED NAME,
; the buffer becoming the previous file.
; The answer starts as the previous
; file's name, and that name unchanged
; flips back to it at its place. One
; buffer stays. Takes nothing. Leaves by
; the chain, or to the main loop with a
; message. Changes all.

COMOPN:
  call KEYSAV
  call SESWRI    ; The buffer's place,
                 ; kept before the
                 ; chain.

; COMNAME parses into the FCB, so the
; buffer's name waits here in case it is
; needed again.

  ld hl,FCB+1
  ld de,TRAFCB+1
  ld bc,11
  ldir
  ld hl,DMA
  ld (hl),0      ; With no previous
                 ; file, an empty
                 ; answer.
  ld a,(SESPRV)
  cp ' '
  jr z,OPNASK
  ld hl,SESPRV
  ld (SCRATCHA),hl

; TPLTED's code 1 and its 0: the name
; and its type.

  ld hl,TPLTED+5
  ld de,DMA+1
  call BLDTXT
  jr c,OPNASK    ; A name the line
                 ; can't take.
  ex de,hl
  ld de,DMA+1
  or a
  sbc hl,de
  ld a,l         ; The text's length.
  ld (DMA),a

OPNASK:
  ld hl,DMA
  ld de,OPNPRO
  call LITINP    ; Fills the DMA with
                 ; the answer.
  jp c,COMREN    ; Esc: the name in the
                 ; FCB was never
                 ; touched.
  ld hl,DMA      ; The answer's start,
                 ; for the name's parse.
  ld b,(hl)      ; The answer's length,
                 ; its text after it.
  inc hl
  call COMSKISP
  jr z,OPNBAD    ; Nothing but blanks.
  call COMNAME   ; Edit's name rule,
                 ; into the FCB.
  jr c,OPNBAD    ; A name Edit's rule
                 ; refuses.
  ld hl,FCB+1
  ld de,SESPRV
  ld b,11
  call COMEXTLO  ; Zero if the previous
                 ; file's name.
  jr nz,OPNNEW
  call OPNFCB
  jr COMFLP      ; Back to it.

OPNNEW:
  ld hl,FCB+1

; The new name goes on the line.

  ld (SCRATCHA),hl
  ld hl,TPLTED
  ld de,DMA
  call BLDTXT    ; Chained line at the
                 ; DMA, the FCB still
                 ; new.
  jr c,OPNBAD    ; A ! or & would split
                 ; the chained line.
  call OPNFCB    ; From here the buffer
                 ; is the FCB's name
                 ; again.
  call KEYHLD    ; For a refusal, the
                 ; old previous file.
  call KEYPRV    ; The buffer's name and
                 ; place replace it.
  ld a,2         ; Chained: the start
                 ; leaves pending MAIN
                 ; alone.
  ld (SESFL2),a
  call SESWRF    ; The work file was
                 ; written just above.
  call BLDCH0    ; Comes back only on a
                 ; refusal.

; Function 47 refused: the previous file
; back as it was, and the chain flag
; cleared on disk. Takes the old record
; at DMA+64. Leaves through BLDFIN.

KEYUND:
  ld hl,DMA+64   ; Where KEYHLD kept it.
  ld de,SESPRV
  ld bc,15
  ldir
  xor a          ; Nothing chained, so
                 ; the flag goes.
  ld (SESFL2),a
  call SESWRF    ; Persist the restored
                 ; session record.
  jp BLDFIN      ; Then the Chain
                 ; refused message.

; A refused name: the buffer's own name
; back, and No name.

OPNBAD:
  call OPNFCB
  ld a,STAUNNAM  ; The message for a
                 ; refused name.
  jp BLDSTA

; Puts the buffer's name back from the
; transaction FCB. Takes nothing.
; Changes BC, DE, HL.

OPNFCB:

; Where COMOPN kept it.

  ld hl,TRAFCB+1
  ld de,FCB+1    ; The field the rest of
                 ; the program reads.
  ld bc,11
  ldir
  ret

; Keeps the previous file at DMA+64,
; clear of the chained line, for a
; refusal. Takes nothing. Changes BC,
; DE, HL.

KEYHLD:
  ld hl,SESPRV   ; From the session's
                 ; slot.
  ld de,DMA+64
  ld bc,15       ; Its name, its cursor
                 ; and its top.
  ldir           ; Copied whole, then
                 ; back to the caller.
  ret

; Records the buffer and its place as
; the previous file. Takes nothing.
; Changes A, BC, DE, HL.

KEYPRV:
  ld hl,FCB+1
  ld de,SESPRV
  ld bc,11
  ldir           ; Its name, and HL ends
                 ; after the field.
  ex de,hl       ; HL now at the
                 ; cursor's field.

; Little-endian, as all the record's
; words are.

  ld de,(CURSOR)
  ld (hl),e
  inc hl
  ld (hl),d      ; The cursor's high
                 ; byte.
  inc hl
  ld de,(TOP)    ; The view's top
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

COMFLP:
  call KEYHLD    ; The target's record,
                 ; safe at DMA+64.
  ld hl,SESWRK   ; The work file, its
                 ; cursor and top, held
                 ; too:
  ld de,DMA+96   ; a source target
                 ; overwrites them
                 ; below.
  ld bc,15
  ldir
  ld hl,DMA+64   ; The held record, for
                 ; the line's name.

; The target's name goes on the line.

  ld (SCRATCHA),hl
  ld hl,TPLTED
  ld de,DMA
  call BLDTXT
  jp c,BLDNOQ    ; A ! or & in the
                 ; target's name stops
                 ; the flip.
  call KEYPRV    ; The buffer goes into
                 ; the previous slot.
  ld a,2         ; Chained, with no
                 ; place to restore so
                 ; far.
  ld (SESFL2),a

; The target's type, after its eight.

  ld de,DMA+64+8
  call LANFND
  jr nz,FLPTXT   ; Only a source is a
                 ; work file.
  ld hl,DMA+64   ; The target's record,
                 ; whole.
  ld de,SESWRK
  ld bc,15
  ldir
  ld a,3         ; Chained, and bit 0:
                 ; restore the place.
  ld (SESFL2),a

; Text or source, the chain is the
; same.

FLPTXT:
  call SESWRF    ; The record, whichever
                 ; way it was set.
  call BLDCH0    ; Comes back only on a
                 ; refusal.
  ld hl,DMA+96   ; Refused: the work
                 ; file as it was,
  ld de,SESWRK   ; then the rest as for
                 ; open.
  ld bc,15
  ldir
  jp KEYUND      ; Open's undo finishes
                 ; the job.

; Expands the template at HL to DE, as
; far as its 0. Byte 1 stands for the
; name at SCRATCHA and its type, byte 2
; for the name alone, byte 3 for the
; drive TED was loaded from. Takes HL,
; DE, SCRATCHA and LDRVL. Returns DE at
; the copied 0, carry clear, or carry at
; a ! or an & in the name that would
; split the chained line. Changes A, BC,
; DE, HL.

BLDTXT:
  ld a,(hl)
  inc hl
  ld (de),a      ; The 0 goes too,
                 ; ending the line.
  or a
  ret z          ; Carry is clear from
                 ; the OR.
  cp 3           ; Bytes 1 and 2 are the
                 ; codes for a name.
  jr c,BLDTX1    ; 1 or 2 is a name,
                 ; written over this
                 ; byte.
  jr z,BLDLD     ; 3 is the load drive,
                 ; before a tool's name.
  inc de         ; An ordinary byte of
                 ; the template.
  jr BLDTXT

; The load drive: BLDDRV returns
; to BLDTXT.

BLDLD:
  ld bc,BLDTXT
  push bc
  ld a,(LDRVL)   ; 1 for A:, set at the
                 ; start.

; Writes drive A's letter and colon at
; DE, or nothing for 0. Takes A and DE.
; Returns DE after them. Changes A, DE.

BLDDRV:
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

BLDTX1:
  push hl        ; The template's place.
  ld c,a         ; The code, which
                 ; BLDDRV leaves.
  ld a,(SESDRV)  ; The project's drive,
                 ; 0 for the current.
  call BLDDRV    ; Its letter, or none.

; The name BLDTXT was given.

  ld hl,(SCRATCHA)
  ld b,8
  call BLDCPY    ; The name, HL then at
                 ; the type.
  jr c,BLDFAI    ; A separator can't go
                 ; on a line.
  dec c          ; Code 1 goes to zero:
                 ; the type is wanted.
  jr nz,BLDDON   ; Code 2: the name
                 ; alone.
  ld a,(hl)
  cp ' '         ; A blank type's first
                 ; byte means no type.
  jr z,BLDDON    ; A typeless name gets
                 ; no dot.
  ld a,'.'
  ld (de),a
  inc de
  ld b,3         ; Copy the three-byte
                 ; type field.
  call BLDCPY
  jr c,BLDFAI    ; One in the type. Back
                 ; to the template's
                 ; next byte.

BLDDON:
  pop hl         ; The template's place,
                 ; pushed at BLDTX1.
  jr BLDTXT      ; Resume the template
                 ; after the name.

BLDFAI:
  pop hl         ; POP leaves the carry
                 ; for the key.
  ret

; Copies a field of B bytes from HL to
; DE up to its first blank. Takes HL, DE
; and B. Returns HL after the field, DE
; after what was copied, carry clear, or
; carry at a byte that would split the
; line, as BLDSEP finds. Changes A, B,
; DE, HL.

BLDCPY:
  ld a,(hl)
  inc hl
  cp ' '
  jr z,BLDSKP    ; The rest of the field
                 ; is blank.
  ld (de),a      ; Kept only if DE then
                 ; moves past it.
  call BLDSEP
  scf            ; SCF keeps the zero
                 ; flag of BLDSEP.
  ret z          ; A separator in the
                 ; name.
  inc de
  djnz BLDCPY    ; The field's next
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

BLDSEP:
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

BLDSKP:
  dec b
  ret z          ; Carry clear from the
                 ; compare with a blank.
  inc hl
  jr BLDSKP

; Prints the session's text on the
; status row, by its length, for the
; STAERR message. Takes nothing. Changes
; A, BC, DE, HL.

STAERM:
  ld hl,SESTLN   ; The length byte, just
                 ; before the text.
  ld a,(hl)
  or a
  ret z          ; An empty text prints
                 ; nothing.
  ld b,a         ; The count of bytes to
                 ; print. Each byte of
                 ; the text follows the
                 ; length.

STAERL:
  inc hl
  ld a,(hl)      ; The next character,
                 ; from the record.
  push hl        ; STABYT uses both.
  push bc
  rst $10        ; Prints it, stopping
                 ; at the row's end.
  pop bc         ; The count and the
                 ; place, back from the
                 ; stack.
  pop hl
  djnz STAERL    ; B bytes in all.
  ret

; EditorProjectCodeEnd

PROCODEN:
