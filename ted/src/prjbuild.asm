; The project module's resident part:
; session writes, the keys after ^T
; and the session message on the
; status row. The start-up overlay is
; gone by the time these run, so all
; they need is here or in the workspace.

; EditorProjectCodeStart

PROCODST:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; Tests whether the buffer's file is a
; source, one whose type is in the
; language table, LANTAB. Only a source
; can be the work file or be built.
; Takes nothing. Returns as LANFND
; does. Changes A, BC, DE, HL.

SESLAN:
  ld de,FCB+9    ; The type follows the
                 ; drive and the name.

; Looks up the type at DE in LANTAB.
; Takes DE at the three-byte type.
; Returns zero set and HL at the row's
; build-line word, or zero clear for a
; type not in the table. Changes A, BC,
; HL.

LANFND:
  ld hl,LANTAB

; Each row is the type, then the word
; of its build line.

LANLOO:
  ld a,(hl)
  or a
  jr z,LANNON    ; The table's 0: not a
                 ; source.
  push de        ; The type, for the
                 ; next row.
  ld bc,$0300    ; B counts the three,
                 ; C gathers the
                 ; differences.

LANCMP:
  ld a,(de)
  xor (hl)       ; Zero for a byte that
                 ; matches.
  or c
  ld c,a
  inc hl         ; INC and DJNZ keep the
                 ; flags of the OR.
  inc de
  djnz LANCMP
  pop de
  ret z          ; All three matched. HL
                 ; at the build word.
  inc hl         ; Over the word to the
                 ; next row.
  inc hl
  jr LANLOO

; A is 0 here: one makes zero clear.

LANNON:
  inc a
  ret

;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; Builds TED.xxx in the transaction
; FCB. Takes HL at the three-byte type.
; Returns the FCB ready to open and A 0.
; Changes A, BC, DE, HL.

THOFCB:
  push hl        ; The type waits while
                 ; the name goes in.
  ld hl,THONAM   ; The drive byte and
                 ; the eight of the
                 ; name.
  ld de,TRAFCB
  ld bc,9
  ldir
  pop hl         ; The type's address,
                 ; kept since the first
                 ; LDIR.
  ld c,3         ; B is 0 after LDIR, so
                 ; BC is the type's
                 ; three.
  ldir
  xor a          ; The FCB's other 24 of
                 ; 36 bytes go to zero.
  ld b,24        ; The count for
                 ; CLEFCBTA, which fills
                 ; from DE.
  jp CLEFCBTA

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; Writes the session. If the buffer is
; a source it first takes the work
; file's name, cursor and viewport top.
; Other file types preserve those saved
; work-file fields.
; Takes nothing. Returns STATUS at
; STASES if the write failed. Changes A,
; BC, DE, HL.

SESWRI:
  call SESLAN
  jr nz,SESWRF   ; Not a source: the
                 ; record stands as it
                 ; is.

; The place a bare TED will restore.

  ld hl,(CURSOR)
  ld (SESCUR),hl
  ld hl,(TOP)
  ld (SESVTP),hl
  ld hl,FCB+1    ; The buffer becomes
                 ; the work file.
  ld de,SESWRK
  ld bc,11       ; A name is 11 bytes in
                 ; FCB form.
  ldir

; Writes the record as it stands, by way
; of THOWRI below. A failed write is
; reported on its own. Takes nothing.
; Returns and changes as SESWRI does.

SESWRF:
  ld hl,SESTYP
  ld de,SESREC   ; THOWRI takes the type
                 ; and the record.

; Writes one record to TED.xxx, over
; any record it holds. Takes HL at the
; type and DE at the 128 bytes. Returns
; STATUS at STASES on any failure, with
; the DMA back at its usual place.
; Changes A, BC, DE, HL.

THOWRI:
  push de        ; THOFCB uses DE.
  call THOFCB
  pop de         ; THOWRI's record, back
                 ; for the DMA.
  call SETDMA    ; The record to write.
  ld c,15        ; Open: an old file is
                 ; written from record
                 ; 0.
  call TRACAL
  inc a          ; 255, no such file,
                 ; goes to zero.
  jr z,SESWR3    ; No file: make one.

; The type's first byte.

  ld a,(TRAFCB+9)
  rlca           ; Its top bit marks a
                 ; read-only file.
  jr c,SESWRX    ; Writing it would end
                 ; the program in the
                 ; BDOS.

; Its records: one already there needs
; no close.

  ld a,(TRAFCB+15)
  jr SESWR1      ; Write the existing
                 ; file. Its record
                 ; count controls
                 ; whether close is
                 ; required.

SESWR3:
  ld c,22        ; Make the file.
  call TRACAL
  inc a          ; 255 again: the
                 ; directory is full.
  jr z,SESWRX
  xor a          ; A new file: its entry
                 ; needs the close.
                 ; Writes, then closes a
                 ; file that had no
                 ; record.

SESWR1:
  push af        ; The old file's record
                 ; count, or 0.
  ld c,21        ; One sequential write.
  call TRACAL
  or a           ; Any nonzero result
                 ; means it wasn't
                 ; written.
  pop bc         ; B the count; POP
                 ; leaves the flags.
  jr nz,SESWRX
  inc b          ; Tests B for 0,
                 ; leaving A alone.
  dec b
  jr nz,SESWR2   ; Rewritten in place:
                 ; the directory stands.
  ld c,16        ; The close.
  call TRACAL
  inc a          ; 255: the close
                 ; failed, with the same
                 ; message.
  jr nz,SESWR2   ; Closed: the session
                 ; is on disk. Every
                 ; failure ends here, as
                 ; No session.

SESWRX:
  ld a,STASES
  ld (STATUS),a  ; Later keys read
                 ; STATUS for this
                 ; failure. Restore
                 ; the DMA address
                 ; before returning.

SESWR2:
  ld de,DMA      ; TED.PRJ's room and
                 ; DMA reads need it
                 ; back.
  jp SETDMA

; Called for a good save. A source sets
; the changed flag, since the last build
; no longer matches it, then the
; session is written, unless a key
; saved, since the key writes it. Takes
; nothing. Returns and changes as
; SESWRI does.

SESSAV:
  call SESLAN
  jr nz,SESSA1   ; A text file changes
                 ; nothing a build uses.
  ld hl,SESFLG
  set 1,(hl)     ; SFCHG: bit 1 of the
                 ; flags. The project
                 ; command writes the
                 ; session after
                 ; its save.

SESSA1:
  ld a,(LDRVL)
  rla            ; Bit 7, set by KEYSAV
                 ; for the save.
  ret c          ; The key writes the
                 ; session itself.
  jr SESWRI

; COMPRE dispatches the key after ^T
; to a project command. Those commands
; use CCP command lines to chain tools.
; Entered by a jump from the main
; loop. Takes nothing. Leaves through
; the key's routine, or rings and
; redraws for any other key.
; Changes all.

COMPRE:
  call READBYTE  ; The key named by the
                 ; prefix.
  cp 27          ; An arrow or other
                 ; sequence begins with
                 ; Esc.
  jr z,PREESC
  or $20         ; Folded, so ^T B and
                 ; ^T b are the same
                 ; key.
  ld hl,PRETAB

; Each entry is a key and its
; routine's address.

PRELOO:
  ld b,(hl)
  inc hl
  inc b          ; Tests B for the
                 ; table's 0, leaving A
                 ; alone.
  dec b          ; Back again: zero if B
                 ; was 0.
  jp z,COMUNS    ; Not a key: ring as
                 ; any unsupported key
                 ; does.
  cp b
  jr z,PREHIT
  inc hl         ; Over the address of a
                 ; key that didn't
                 ; match.
  inc hl
  jr PRELOO

; A match: HL is at its
; routine's address.

PREHIT:
  ld a,(hl)      ; The low byte waits in
                 ; A while H is loaded.
  inc hl
  ld h,(hl)
  ld l,a
  jp (hl)        ; The keys leave by the
                 ; chain or the main
                 ; loop.

; An escape sequence after the prefix is
; taken whole and rings, so none of it
; is typed into the buffer. Takes
; nothing. Leaves through COMUNS.

PREESC:
  call REAESCBY
  jp c,COMUNS    ; Carry: nothing
                 ; followed, so it was a
                 ; bare Esc.
  cp '['
  jp nz,COMUNS   ; Not a sequence with a
                 ; final byte.
  call REAESCBY  ; The final byte, not
                 ; to be taken as a key.
  jp COMUNS      ; Rings, the sequence
                 ; used up.

; Saves the buffer for a key. Called
; from the key's routine, and if the
; save fails or is cancelled it drops
; that return and goes to the main loop,
; so the key stops there. Takes nothing.
; Returns only after a good save.
; Changes all.

KEYSAV:
  ld hl,LDRVL    ; Bit 7 tells SESSAV
                 ; the key writes the
                 ; session.
  set 7,(hl)
  call SAVE      ; An unnamed buffer
                 ; takes its name here.
  ld hl,LDRVL    ; The load drive alone
                 ; again; flags kept.
  res 7,(hl)
  jr c,KEYSA1
  ld a,(FCB+1)   ; SAVE's prompt puts a
                 ; given name here.
  cp ' '         ; Still unnamed: Esc at
                 ; the prompt.
  ret nz
  pop hl         ; The key ends with
                 ; nothing chained.
  jp COMREN

; The failed save has set its
; own message.

KEYSA1:
  pop hl         ; The key won't go on.
  scf            ; Carry makes COMCOM
                 ; ring the bell.
  jp COMCOM      ; Rings, and the
                 ; failure's message
                 ; shows.

; Selects the build source: MAIN,
; the pending MAIN, the buffer if it is
; a source, or the work file, in that
; order. The pending MAIN comes before
; the buffer so that an error opened in
; an include doesn't change what is
; built. The source's type then picks
; its row in LANTAB. Takes nothing.
; Returns HL at the row's build-line
; word and SCRATCHA at the 11-byte
; name, or with no name or a type not
; in the table stays on No source,
; dropping the caller's return. Changes
; A, BC, DE, HL.

BLDSEL:
  ld hl,MAINNM   ; TED.PRJ's MAIN, as
                 ; read at start-up.
  ld a,(hl)
  cp ' '         ; An absent name is 11
                 ; blanks.
  jr nz,BLDLAN   ; MAIN wins whenever
                 ; the project names
                 ; one.
  ld hl,SESPMN   ; The source the last
                 ; build key used.
  ld a,(hl)
  cp ' '
  jr nz,BLDLAN   ; The pending name is
                 ; the next choice.
  call SESLAN
  ld hl,FCB+1    ; LD keeps the zero
                 ; flag SESLAN gave.
  jr z,BLDLAN
  ld hl,SESWRK   ; Last, the work file.
  ld a,(hl)
  cp ' '
  jr z,BLDNOS    ; No work file: no
                 ; name at all.

; The name chosen: its type's row.

BLDLAN:
  ld (SCRATCHA),hl
  ld de,8        ; The type follows the
                 ; eight of the name.
  add hl,de
  ex de,hl
  call LANFND
  ret z          ; A source: HL at its
                 ; build word.

; Stays on No source, dropping the key's
; return. Takes nothing.

BLDNOS:
  pop hl         ; The key's return: on
                 ; to the main loop.
  ld a,STANOS    ; The message for no
                 ; usable name.

; Writes the session, which a key's save
; left to the key, then shows the status
; code in A and goes back to the
; main loop.

BLDSTA:
  push af        ; The key's message
                 ; wins over the
                 ; write's.
  call SESWRI
  pop af
  ld (STATUS),a  ; Shared by every
                 ; message that ends a
                 ; key.
  jp COMREN      ; Redraws with it and
                 ; waits for a key.

; ^T R and F5: build, then run. When the
; buffer has no unsaved edits, the last
; build of this same source was good,
; nothing has been saved since and
; NAME.COM is there, the build is
; skipped: the session records a good
; build with the run pending, and a bare
; TED's start runs the program as it
; does after a build. Takes nothing.
; Leaves as COMBLD does.

COMRUN:
  ld a,(FLAGS)
  and FLADIR     ; Unsaved edits: save
                 ; and build.
  jr nz,RUNBLD
  call BLDSEL    ; HL at the build word,
                 ; SCRATCHA at the name.
  ld a,(SESFLG)
  and SFOK+SFCHG
  cp SFOK        ; Good, and unchanged
                 ; since?
  jr nz,RUNBLD
  ld hl,(SCRATCHA)
  ld de,SESGOD   ; The last build's
                 ; source.
  ld b,11
  call COMEXTLO  ; Zero if all 11 agree.
  jr nz,RUNBLD
  ld hl,(SCRATCHA)

; NAME.COM, on the current drive.

  ld de,TRAFCB+1
  ld bc,8
  ldir
  ld hl,COMTYP
  ld bc,3
  ldir
  xor a
  ld (TRAFCB),a
  ld b,24
  call CLEFCBTA
  ld c,15        ; Open: is it there?
  call TRACAL
  inc a
  jr z,RUNBLD    ; No NAME.COM.

; SESBLT is that good build's NAME.COM:
; the start runs it.

  ld hl,SESFLG
  ld a,(hl)
  or SFOK+SFBLD+SFRUN
  ld (hl),a
  call SESWRI
  ld hl,TPLAGN   ; A bare TED, which
                 ; runs the program.
  ld de,DMA
  call BLDTXT
  jp BLDCHN

RUNBLD:
  ld a,SFRUN     ; The flag BLDGO adds
                 ; to the session's.
  jr BLDGO       ; The rest of the key
                 ; is the same.

; ^T B: saves, writes TED.ERR then the
; session, and chains the build.
; TED.ERR comes first: a session saying
; a build runs with no record would read
; as a good build. Takes nothing. Leaves
; by the chain, or to the main loop with
; a message. Changes all, and STLINE,
; spare once the file is placed.

COMBLD:
  xor a          ; No flag to add. A is
                 ; the flag to add.
                 ; STLINE keeps it.

BLDGO:
  ld (STLINE),a
  call KEYSAV
  call BLDSEL    ; HL at the build word,
                 ; SCRATCHA at the name.
  ld a,(hl)      ; The build line's
                 ; template.
  inc hl
  ld h,(hl)
  ld l,a
  ld de,DMA      ; Function 47 takes its
                 ; line from the DMA.
  call BLDTXT    ; The chained line, now
                 ; at the DMA.
  jp c,BLDNOQ    ; A ! or & in the name
                 ; would split the line.
  xor a          ; Clear, so that STATUS
                 ; reports this write.
  ld (STATUS),a
  ld hl,ERRTYP
  ld de,BLDNOT   ; 128 bytes go, and
                 ; only its first line
                 ; counts.
  call THOWRI    ; The DMA moves,
                 ; leaving the line
                 ; intact.
  ld a,(STATUS)  ; A failed write left
                 ; STASES here.
  cp STASES
  jp z,BLDSTA    ; No record: the key
                 ; stays, the flag
                 ; unset.
  ld hl,(SCRATCHA)
  ld a,(MAINNM)
  cp ' '         ; Blanks mean no MAIN
                 ; in TED.PRJ.
  jr nz,BLDNA1   ; MAIN stands, so there
                 ; is no pending name
                 ; to promote.
  ld de,SESPMN   ; Pending MAIN is
                 ; promoted only after
                 ; a successful build.
  ld bc,11
  ldir

; Restore the source-name pointer after
; LDIR. The next copy records NAME.COM
; for the following startup.

  ld hl,(SCRATCHA)

BLDNA1:
  ld de,SESBLT
  ld bc,8        ; The name part only.
  ldir
  ex de,hl       ; HL now at the
                 ; output's type.
  ld (hl),'C'    ; The output is always
                 ; a .COM.
  inc hl
  ld (hl),'O'
  inc hl
  ld (hl),'M'
  ld hl,(SCRATCHA)
  ld de,SESGOD   ; The source, for F5's
                 ; test of a current
                 ; build.
  ld bc,11
  ldir
  xor a          ; An old message goes
                 ; with the old build.
  ld (SESTLN),a
  ld a,(STLINE)  ; The run flag, kept
                 ; over the save.
  ld b,a         ; B holds it while the
                 ; flags are read.
  ld hl,SESFLG
  ld a,(hl)
  and $FE        ; Bit 0: the result
                 ; isn't known yet.

; Building, and a build is held.

  or SFBUSY+SFBLD
  or b           ; The run-pending bit,
                 ; or nothing.
  ld (hl),a
  call SESWRI    ; A failed write shows,
                 ; and the chain goes
                 ; on.

; Chains the line at DMA by function 47,
; which doesn't return unless it
; refused. Takes the line at DMA.
; Returns only to the main loop, on
; Chain refused.

BLDCHN:
  call BLDCH0    ; Comes back only on a
                 ; refusal.

; Shows the refusal and stays in
; this buffer.

BLDFIN:
  ld a,STACHA    ; Function 47 came
                 ; back: the message.
  ld (STATUS),a
  call RENDER    ; The chain's exit
                 ; cleared the screen.
  jp MAINLOOP    ; The key is over and
                 ; the buffer stays.

; A name that can't go on a line, by a
; jump: stays on No source.

BLDNOQ:
  ld a,STANOS    ; The message for a
                 ; name that can't be
                 ; used.
  jp BLDSTA

; Leaves the screen as a quit does and
; chains. Takes the line at DMA. Returns
; only on a refusal, with the building
; and run-pending flags cleared in
; memory, and TED.ERR left so the next
; start says the build didn't finish.
; Changes all.

BLDCH0:
  call COMEX1    ; Restore console
                 ; state before the
                 ; CCP command chain.
  ld c,47        ; On success nothing
                 ; here runs again.
  call CALLBDOS  ; Still here: a
                 ; refusal, or no
                 ; function 47.
  ld hl,SESFLG
  ld a,(hl)
  and $9F        ; Clears bits 5 and 6,
                 ; building and run
                 ; pending.
  ld (hl),a
  ret            ; To the key, which
                 ; reports the refusal.
