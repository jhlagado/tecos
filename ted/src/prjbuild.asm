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
; of its build line.

.loo:
  ld a,(hl)
  or a
  jr z,.non      ; The table's 0: not a
                 ; source.
  push de        ; The type, for the
                 ; next row.
  ld bc,$0300    ; B counts the three,
                 ; C gathers the
                 ; differences.

.cmp:
  ld a,(de)
  xor (hl)       ; Zero for a byte that
                 ; matches.
  or c
  ld c,a
  inc hl         ; INC and DJNZ keep the
                 ; flags of the OR.
  inc de
  djnz .cmp
  pop de
  ret z          ; All three matched. HL
                 ; at the build word.
  inc hl         ; Over the word to the
                 ; next row.
  inc hl
  jr .loo

; A is 0 here: one makes zero clear.

.non:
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
  jr z,.wr3      ; No file: make one.

; The type's first byte.

  ld a,(TraFcb+9)
  rlca           ; Its top bit marks a
                 ; read-only file.
  jr c,.wrx      ; Writing it would end
                 ; the program in the
                 ; BDOS.

; Its records: one already there needs
; no close.

  ld a,(TraFcb+15)
  jr .wr1        ; Write the existing
                 ; file. Its record
                 ; count controls
                 ; whether close is
                 ; required.

.wr3:
  ld c,22        ; Make the file.
  rst $18
  inc a          ; 255 again: the
                 ; directory is full.
  jr z,.wrx
  xor a          ; A new file: its entry
                 ; needs the close.
                 ; Writes, then closes a
                 ; file that had no
                 ; record.

.wr1:
  push af        ; The old file's record
                 ; count, or 0.
  ld c,21        ; One sequential write.
  rst $18
  or a           ; Any nonzero result
                 ; means it wasn't
                 ; written.
  pop bc         ; B the count; POP
                 ; leaves the flags.
  jr nz,.wrx
  inc b          ; Tests B for 0,
                 ; leaving A alone.
  dec b
  jr nz,.wr2     ; Rewritten in place:
                 ; the directory stands.
  ld c,16        ; The close.
  rst $18
  inc a          ; 255: the close
                 ; failed, with the same
                 ; message.
  jr nz,.wr2     ; Closed: the session
                 ; is on disk. Every
                 ; failure ends here, as
                 ; No session.

.wrx:
  ld a,STASES
  ld (Status),a  ; Later keys read
                 ; Status for this
                 ; failure. Restore
                 ; the Dma address
                 ; before returning.

.wr2:
  ld de,Dma      ; Every other read
                 ; and write needs it
                 ; back.
  jp setDma

; Called for a good save. The session
; is written, unless a key saved, since
; the key writes it. Takes nothing.
; Returns and changes as sesWri does.

sesSav:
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
  jr c,.sa1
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

.sa1:
  pop hl         ; The key won't go on.
  scf            ; Carry makes comCom
                 ; ring the bell.
  jp comCom      ; Rings, and the
                 ; failure's message
                 ; shows.

; Selects the build's source, the root,
; into BldNam. The root builds at once
; when it is the buffer and its file
; opens. Otherwise Build: or Run: asks,
; filled in with the root if its file
; opens, else the buffer's name if it
; is a source, else nothing. A name
; with no type takes .ASM. Takes
; StLine, the run flag. Returns BldNam
; set, or goes to the main loop with
; nothing changed on Esc, No name or No
; source. Changes all.

bldAsk:
  ld hl,Dma
  ld (hl),0      ; An empty answer, if
                 ; nothing fills it.
  call rotOpn
  jr z,.buf      ; No root that opens.
  ld hl,SesRot
  ld de,Fcb+1
  ld b,11
  call comExtLo  ; Zero if the buffer
                 ; is the root.
  push af
  ld hl,SesRot
  call dmaNam    ; The root's name, for
                 ; the prompt or the
                 ; parse.
  pop af
  jr z,.par      ; The root itself: no
                 ; prompt.
  jr .ask

; No root that opens: the buffer's
; name, if it's a source.

.buf:
  call sesLan
  ld hl,Fcb+1    ; LD keeps the zero
                 ; flag sesLan gave.
  call z,dmaNam

.ask:
  ld de,BldPro
  ld a,(StLine)  ; The run flag picks
  or a           ; the prompt.
  jr z,.as1
  ld de,RunPro

.as1:
  ld hl,Dma
  ld a,1         ; The first key typed
                 ; replaces the name.
  call litFst
  jr c,.esc      ; Esc: nothing is
                 ; saved or changed.

; The answer, parsed beside the
; buffer's name, which stays whole for
; the save.

.par:
  ld hl,Dma
  ld b,(hl)      ; The answer's length,
                 ; its text after it.
  inc hl
  call comSkiSp
  ld ix,BldNam
  call comNamX   ; Edit's name rule.
  ld a,STAUNNAM
  jr c,.end      ; No name, or one the
                 ; rule refuses.
  ld hl,BldNam+8
  ld a,(hl)
  cp ' '         ; No type: .ASM.
  jr nz,.typ
  ld (hl),'A'
  inc hl
  ld (hl),'S'
  inc hl
  ld (hl),'M'

.typ:
  call bldLin    ; Its line, as a test.
  ld a,STANOS
  jr c,.end      ; A ! or & in the name
                 ; would split it.
  ret z          ; A source: built.
                 ; Any other type ends
                 ; on No source.

.end:
  ld (Status),a

; Drops the key's return and ends the
; key.

.esc:
  pop hl
  jp comRen

; Opens the root on the session's
; drive. Takes nothing. Returns zero
; clear if the root is set and its file
; opens. Changes A, BC, DE, HL.

rotOpn:
  ld hl,SesRot
  ld a,(hl)
  cp ' '         ; Blanks: no root.
  ret z
  ld de,TraFcb+1
  ld bc,11
  ldir
  ld a,(SesDrv)
  ld (TraFcb),a
  xor a          ; The Fcb's other 24
                 ; bytes go to zero.
  ld b,24
  call cleFcbTa
  ld c,15        ; Open: is it there?
  rst $18
  inc a          ; 255, not found, goes
                 ; to zero.
  ret

; Expands BldNam's build line into the
; Dma, by its type's row in LanTab.
; Takes BldNam. Returns zero clear for a
; type not in the table, else carry for
; a name with a ! or & that would split
; the line. Changes A, BC, DE, HL.

bldLin:
  ld hl,BldNam
  ld (ScratchA),hl
  ld de,BldNam+8
  call lanFnd
  ret nz         ; Not a source.
  ld a,(hl)      ; The build line's
                 ; template.
  inc hl
  ld h,(hl)
  ld l,a
  ld de,Dma      ; Function 47 takes its
                 ; line from the Dma.
  jp bldTxt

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

; F5: builds the root, then runs the
; program. The next TED runs it after
; a good build and waits for a key.
; Takes nothing. Leaves as comBld does.

comRun:
  ld a,SFRUN     ; The flag bldGo adds
                 ; to the session's.
  jr bldGo       ; The rest of the key
                 ; is the same.

; F9: asks for the root if need be,
; saves, writes TED.ERR then the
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
  call bldAsk    ; BldNam, before
                 ; anything is saved.
  call keySav
  call bldLin    ; The chained line, now
                 ; at the Dma: bldAsk
                 ; tried it.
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
  ld hl,BldNam   ; Saved, and TED.ERR
                 ; written: the root,
  ld de,SesRot   ; with the chain.
  ld bc,11
  ldir
  ld hl,BldNam   ; NAME.COM, for the
                 ; run.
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
