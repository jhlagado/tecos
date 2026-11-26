; The project module's resident part:
; session writes, the project keys
; and the session message on the
; status row. The start-up overlay is
; gone by the time these run, so all
; they need is here or in the workspace.

; EditorProjectCodeStart

proCodSt:

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; Tests whether the buffer's file is a
; source, one whose type is in the
; language table, LanTab. Only a source
; can be the work file or be built.
; Takes nothing. Returns as lanFnd
; does. Changes A, BC, DE, HL.

sesLan:
  ld de,Fcb+9    ; The type follows the
                 ; drive and the name.

; Looks up the type at DE in LanTab.
; Takes DE at the three-byte type.
; Returns zero set and HL at the row's
; build-line word, or zero clear for a
; type not in the table. Changes A, BC,
; HL.

lanFnd:
  ld hl,LanTab

; Each row is the type, then the word
; of its build line and the word of
; its run line, 0 for a program that
; is built and then run.

lanLoo:
  ld a,(hl)
  or a
  jr z,lanNon    ; The table's 0: not a
                 ; source.
  push de        ; The type, for the
                 ; next row.
  ld bc,$0300    ; B counts the three,
                 ; C gathers the
                 ; differences.

lanCmp:
  ld a,(de)
  xor (hl)       ; Zero for a byte that
                 ; matches.
  or c
  ld c,a
  inc hl         ; INC and DJNZ keep the
                 ; flags of the OR.
  inc de
  djnz lanCmp
  pop de
  ret z          ; All three matched. HL
                 ; at the build word.
  inc hl         ; Over the two words to
                 ; the next row.
  inc hl
  inc hl
  inc hl
  jr lanLoo

; A is 0 here: one makes zero clear.

lanNon:
  inc a
  ret

;@ROUTINE in HL out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; Builds TED.xxx in the transaction
; Fcb. Takes HL at the three-byte type.
; Returns the Fcb ready to open and A 0.
; Changes A, BC, DE, HL.

thoFcb:
  push hl        ; The type waits while
                 ; the name goes in.
  ld hl,ThoNam   ; The drive byte and
                 ; the eight of the
                 ; name.
  ld de,TraFcb
  ld bc,9
  ldir
  pop hl         ; The type's address,
                 ; kept since the first
                 ; LDIR.
  ld c,3         ; B is 0 after LDIR, so
                 ; BC is the type's
                 ; three.
  ldir
  xor a          ; The Fcb's other 24 of
                 ; 36 bytes go to zero.
  ld b,24        ; The count for
                 ; cleFcbTa, which fills
                 ; from DE.
  jp cleFcbTa

;@ROUTINE out A clobbers carry,zero,sign,parity,halfCarry,BC,DE,HL
; Writes the session. If the buffer is
; a source it first takes the work
; file's name, cursor and viewport top.
; Other file types preserve those saved
; work-file fields.
; Takes nothing. Returns Status at
; STASES if the write failed. Changes A,
; BC, DE, HL.

sesWri:
  call sesLan
  jr nz,sesWrf   ; Not a source: the
                 ; record stands as it
                 ; is.

; The place a bare TED will restore.

  ld hl,(Cursor)
  ld (SesCur),hl
  ld hl,(Top)
  ld (SesVtp),hl
  ld hl,Fcb+1    ; The buffer becomes
                 ; the work file.
  ld de,SesWrk
  ld bc,11       ; A name is 11 bytes in
                 ; Fcb form.
  ldir

; Writes the record as it stands, by way
; of thoWri below. A failed write is
; reported on its own. Takes nothing.
; Returns and changes as sesWri does.

sesWrf:
  ld hl,SesTyp
  ld de,SesRec   ; thoWri takes the type
                 ; and the record.

; Writes one record to TED.xxx, over
; any record it holds. Takes HL at the
; type and DE at the 128 bytes. Returns
; Status at STASES on any failure, with
; the Dma back at its usual place.
; Changes A, BC, DE, HL.

thoWri:
  push de        ; thoFcb uses DE.
  call thoFcb
  pop de         ; thoWri's record, back
                 ; for the Dma.
  call setDma    ; The record to write.
  ld c,15        ; Open: an old file is
                 ; written from record
                 ; 0.
  rst $18
  inc a          ; 255, no such file,
                 ; goes to zero.
  jr z,sesWr3    ; No file: make one.

; The type's first byte.

  ld a,(TraFcb+9)
  rlca           ; Its top bit marks a
                 ; read-only file.
  jr c,sesWrx    ; Writing it would end
                 ; the program in the
                 ; BDOS.

; Its records: one already there needs
; no close.

  ld a,(TraFcb+15)
  jr sesWr1      ; Write the existing
                 ; file. Its record
                 ; count controls
                 ; whether close is
                 ; required.

sesWr3:
  ld c,22        ; Make the file.
  rst $18
  inc a          ; 255 again: the
                 ; directory is full.
  jr z,sesWrx
  xor a          ; A new file: its entry
                 ; needs the close.
                 ; Writes, then closes a
                 ; file that had no
                 ; record.

sesWr1:
  push af        ; The old file's record
                 ; count, or 0.
  ld c,21        ; One sequential write.
  rst $18
  or a           ; Any nonzero result
                 ; means it wasn't
                 ; written.
  pop bc         ; B the count; POP
                 ; leaves the flags.
  jr nz,sesWrx
  inc b          ; Tests B for 0,
                 ; leaving A alone.
  dec b
  jr nz,sesWr2   ; Rewritten in place:
                 ; the directory stands.
  ld c,16        ; The close.
  rst $18
  inc a          ; 255: the close
                 ; failed, with the same
                 ; message.
  jr nz,sesWr2   ; Closed: the session
                 ; is on disk. Every
                 ; failure ends here, as
                 ; No session.

sesWrx:
  ld a,STASES
  ld (Status),a  ; Later keys read
                 ; Status for this
                 ; failure. Restore
                 ; the Dma address
                 ; before returning.

sesWr2:
  ld de,Dma      ; TED.PRJ's room and
                 ; Dma reads need it
                 ; back.
  jp setDma

; Called for a good save. A source sets
; the changed flag, since the last build
; no longer matches it, then the
; session is written, unless a key
; saved, since the key writes it. Takes
; nothing. Returns and changes as
; sesWri does.

sesSav:
  call sesLan
  jr nz,sesSa1   ; A text file changes
                 ; nothing a build uses.
  ld hl,SesFlg
  set 1,(hl)     ; SFCHG: bit 1 of the
                 ; flags. The project
                 ; command writes the
                 ; session after
                 ; its save.

sesSa1:
  ld a,(LdrVl)
  rla            ; Bit 7, set by keySav
                 ; for the save.
  ret c          ; The key writes the
                 ; session itself.
  jr sesWri

; Saves the buffer for a key. Called
; from the key's routine, and if the
; save fails or is cancelled it drops
; that return and goes to the main loop,
; so the key stops there. Takes nothing.
; Returns only after a good save.
; Changes all.

keySav:
  ld hl,LdrVl    ; Bit 7 tells sesSav
                 ; the key writes the
                 ; session.
  set 7,(hl)
  call save      ; An unnamed buffer
                 ; takes its name here.
  ld hl,LdrVl    ; The load drive alone
                 ; again; flags kept.
  res 7,(hl)
  jr c,keySa1
  ld a,(Fcb+1)   ; save's prompt puts a
                 ; given name here.
  cp ' '         ; Still unnamed: Esc at
                 ; the prompt.
  ret nz
  pop hl         ; The key ends with
                 ; nothing chained.
  jp comRen

; The failed save has set its
; own message.

keySa1:
  pop hl         ; The key won't go on.
  scf            ; Carry makes comCom
                 ; ring the bell.
  jp comCom      ; Rings, and the
                 ; failure's message
                 ; shows.

; Selects the build source: MAIN,
; the pending MAIN, the buffer if it is
; a source, or the work file, in that
; order. The pending MAIN comes before
; the buffer so that an error opened in
; an include doesn't change what is
; built. The source's type then picks
; its row in LanTab. Takes nothing.
; Returns HL at the row's build-line
; word and ScratchA at the 11-byte
; name, or with no name or a type not
; in the table stays on No source,
; dropping the caller's return. Changes
; A, BC, DE, HL.

bldSel:
  ld hl,MainNm   ; TED.PRJ's MAIN, as
                 ; read at start-up.
  ld a,(hl)
  cp ' '         ; An absent name is 11
                 ; blanks.
  jr nz,bldLan   ; MAIN wins whenever
                 ; the project names
                 ; one.
  ld hl,SesPmn   ; The source the last
                 ; build key used.
  ld a,(hl)
  cp ' '
  jr nz,bldLan   ; The pending name is
                 ; the next choice.
  call sesLan
  ld hl,Fcb+1    ; LD keeps the zero
                 ; flag sesLan gave.
  jr z,bldLan
  ld hl,SesWrk   ; Last, the work file.
  ld a,(hl)
  cp ' '
  jr z,bldNos    ; No work file: no
                 ; name at all.

; The name chosen: its type's row.

bldLan:
  ld (ScratchA),hl
  ld de,8        ; The type follows the
                 ; eight of the name.
  add hl,de
  ex de,hl
  call lanFnd
  ret z          ; A source: HL at its
                 ; build word.

; Stays on No source, dropping the key's
; return. Takes nothing.

bldNos:
  pop hl         ; The key's return: on
                 ; to the main loop.
  ld a,STANOS    ; The message for no
                 ; usable name.

; Writes the session, which a key's save
; left to the key, then shows the status
; code in A and goes back to the
; main loop.

bldSta:
  push af        ; The key's message
                 ; wins over the
                 ; write's.
  call sesWri
  pop af
  ld (Status),a  ; Shared by every
                 ; message that ends a
                 ; key.
  jp comRen      ; Redraws with it and
                 ; waits for a key.

; F5: run. A source with a run line,
; BASIC, is saved and run by its
; interpreter, and the next TED waits
; for a key. Otherwise it is built,
; then run. When the buffer has no
; unsaved edits, the last build of this
; same source was good, nothing has
; been saved since and NAME.COM is
; there, the build is skipped: the
; session records a good build with the
; run pending, and a bare TED's start
; runs the program as it does after a
; build. Takes nothing. Leaves as comBld
; does.

comRun:
  ld a,(Flags)
  and FLADIR     ; Unsaved edits: save
                 ; and build.
  jr nz,runBld
  call bldSel    ; HL at the build word,
                 ; ScratchA at the name.
  call runWrd
  jr nz,runInt   ; Interpreted: nothing
                 ; to build.
  ld a,(SesFlg)
  and SFOK+SFCHG
  cp SFOK        ; Good, and unchanged
                 ; since?
  jr nz,runBld
  ld hl,(ScratchA)
  ld de,SesGod   ; The last build's
                 ; source.
  ld b,11
  call comExtLo  ; Zero if all 11 agree.
  jr nz,runBld
  ld hl,(ScratchA)

; NAME.COM, on the current drive.

  ld de,TraFcb+1
  ld bc,8
  ldir
  ld hl,ComTyp
  ld bc,3
  ldir
  xor a
  ld (TraFcb),a
  ld b,24
  call cleFcbTa
  ld c,15        ; Open: is it there?
  rst $18
  inc a
  jr z,runBld    ; No NAME.COM.

; SesBlt is that good build's NAME.COM:
; the start runs it.

  ld hl,SesFlg
  ld a,(hl)
  or SFOK+SFBLD+SFRUN
  ld (hl),a
  call sesWri
  ld hl,TplAgn   ; A bare TED, which
                 ; runs the program.
  ld de,Dma
  call bldTxt
  jp bldChn

runBld:
  ld a,SFRUN     ; The flag bldGo adds
                 ; to the session's.
  jr bldGo       ; The rest of the key
                 ; is the same.

; Tests the row whose build word is at
; HL for a run line. Takes HL. Returns
; zero clear if it has one, HL kept.
; Changes A.

runWrd:
  push hl
  inc hl         ; Over the build word.
  inc hl
  ld a,(hl)
  inc hl
  or (hl)
  pop hl
  ret

; Chains the run line of the row whose
; build word is at HL. Takes HL and
; ScratchA. Leaves by the chain, or to
; the main loop with a message.

runInt:
  inc hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld de,Dma
  call bldTxt
  jp c,bldNoq    ; A ! or & in the name.
  ld hl,SesFlg
  set 7,(hl)     ; The next TED waits
                 ; for a key, so the
                 ; output can be read.
  call sesWri
  jp bldChn

; F9: saves, writes TED.ERR then the
; session, and chains the build.
; TED.ERR comes first: a session saying
; a build runs with no record would read
; as a good build. Takes nothing. Leaves
; by the chain, or to the main loop with
; a message. Changes all, and StLine,
; spare once the file is placed.

comBld:
  xor a          ; No flag to add. A is
                 ; the flag to add.
                 ; StLine keeps it.

bldGo:
  ld (StLine),a
  call keySav
  call bldSel    ; HL at the build word,
                 ; ScratchA at the name.
  ld a,(StLine)
  or a           ; F9 builds whatever
                 ; the row.
  call nz,runWrd
  jr nz,runInt   ; F5 on BASIC, saved.
  ld a,(hl)      ; The build line's
                 ; template.
  inc hl
  ld h,(hl)
  ld l,a
  ld de,Dma      ; Function 47 takes its
                 ; line from the Dma.
  call bldTxt    ; The chained line, now
                 ; at the Dma.
  jp c,bldNoq    ; A ! or & in the name
                 ; would split the line.
  xor a          ; Clear, so that Status
                 ; reports this write.
  ld (Status),a
  ld hl,ErrTyp
  ld de,BldNot   ; 128 bytes go, and
                 ; only its first line
                 ; counts.
  call thoWri    ; The Dma moves,
                 ; leaving the line
                 ; intact.
  ld a,(Status)  ; A failed write left
                 ; STASES here.
  cp STASES
  jp z,bldSta    ; No record: the key
                 ; stays, the flag
                 ; unset.
  ld hl,(ScratchA)
  ld a,(MainNm)
  cp ' '         ; Blanks mean no MAIN
                 ; in TED.PRJ.
  jr nz,bldNa1   ; MAIN stands, so there
                 ; is no pending name
                 ; to promote.
  ld de,SesPmn   ; Pending MAIN is
                 ; promoted only after
                 ; a successful build.
  ld bc,11
  ldir

; Restore the source-name pointer after
; LDIR. The next copy records NAME.COM
; for the following startup.

  ld hl,(ScratchA)

bldNa1:
  ld de,SesBlt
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
  ld hl,(ScratchA)
  ld de,SesGod   ; The source, for F5's
                 ; test of a current
                 ; build.
  ld bc,11
  ldir
  xor a          ; An old message goes
                 ; with the old build.
  ld (SesTln),a
  ld a,(StLine)  ; The run flag, kept
                 ; over the save.
  ld b,a         ; B holds it while the
                 ; flags are read.
  ld hl,SesFlg
  ld a,(hl)
  and $FE        ; Bit 0: the result
                 ; isn't known yet.

; Building, and a build is held.

  or SFBUSY+SFBLD
  or b           ; The run-pending bit,
                 ; or nothing.
  ld (hl),a
  call sesWri    ; A failed write shows,
                 ; and the chain goes
                 ; on.

; Chains the line at Dma by function 47,
; which doesn't return unless it
; refused. Takes the line at Dma.
; Returns only to the main loop, on
; Chain refused.

bldChn:
  call bldCh0    ; Comes back only on a
                 ; refusal.

; Shows the refusal and stays in
; this buffer.

bldFin:
  ld a,STACHA    ; Function 47 came
                 ; back: the message.
  ld (Status),a
  call render    ; The chain's exit
                 ; cleared the screen.
  jp mainLoop    ; The key is over and
                 ; the buffer stays.

; A name that can't go on a line, by a
; jump: stays on No source.

bldNoq:
  ld a,STANOS    ; The message for a
                 ; name that can't be
                 ; used.
  jp bldSta

; Leaves the screen as a quit does and
; chains. Takes the line at Dma. Returns
; only on a refusal, with the building
; and run-pending flags cleared in
; memory, and TED.ERR left so the next
; start says the build didn't finish.
; Changes all.

bldCh0:
  call comEx1    ; Restore console
                 ; state before the
                 ; CCP command chain.
  ld c,47        ; On success nothing
                 ; here runs again.
  call callBdos  ; Still here: a
                 ; refusal, or no
                 ; function 47.
  ld hl,SesFlg
  ld a,(hl)
  and $9F        ; Clears bits 5 and 6,
                 ; building and run
                 ; pending.
  ld (hl),a
  ret            ; To the key, which
                 ; reports the refusal.
