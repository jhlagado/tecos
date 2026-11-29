; The start-up part, in the shadow
; screens, past the workspace in
; the COM.

  DS WORLIM-$    ; The COM's filler, up
                 ; to the workspace's
                 ; end.

; The resident document code, past the
; workspace and before the screens.

%INCLUDE "pdoc.asm"
%INCLUDE "rowmove.asm"
%INCLUDE "sel.asm"
%INCLUDE "edits.asm"
  DS (WORLIM+PDSIZE-$)>>15
  DS WORLIM+PDSIZE-$

; The startup overlay uses the future
; shadow-screen storage. run calls it
; before render overwrites that storage.
; This file defines startup variables,
; execution order and command-tail
; parsing. The remaining parts are in
; startprj.asm, startses.asm,
; startpro.asm and startplc.asm.

; Variables of the start-up, all gone
; with the overlay.

; The end of the name in the tail.

StWend:   DW    0

; TED.PRJ's bad line,
; 0 while it is valid.

StBad:    DW    0

; The line being read in TED.PRJ.

StPno:    DW    0

; The end of TED.PRJ's text in memory.

StPend:   DW    0

; The error's column, 0 for none.

StCol:    DB    0

; A bit for each key the file has given.

StSeen:   DB    0

; 1 when TED.PRJ exists.

StPhas:   DB    0

; 1 restores the place,
; 2 goes to the error.

StRest:   DB    0

; The keys added to the file so far.

StCoun:   DB    0

; 1 when TED.ERR was there to read.

StErrf:   DB    0

; The message for the first draw.

StSta:    DB    0

StTail0:
  DB 0           ; 1 when the tail named
                 ; a file.

; TED.PRJ's ARGS value, 0 for none.

StaRgs:   DW    0

; The tail's drive,
; 1 for A:, 0 for none.

StDrvt:   DB    0

; MAIN's drive, likewise.

StMdrv:   DB    0

; Writes RST 1 to RST 5 for TED's most
; called routines, each call one byte
; where a CALL is three. They are the
; running program's: TED saves nothing,
; and the warm boot it ends with, or
; the one a chain goes through, sweeps
; them (Origo KD-434). Runs from entry,
; while this overlay is whole. Changes
; BC, DE, HL.

rstIn:
  ld hl,rstImg
  ld de,$0008
  ld bc,40
  ldir
  ret

; The five slots as TED puts them: each
; routine's first instructions, or all
; of TRACAL, then a jump on.

rstImg:

; RST 1, 0008h: trmRaw.

  ld (TrmSav),hl
  jp trmRaw
  DS rstImg+8-$

; RST 2, 0010h: staByt.

  ld c,a
  ld a,(Columns)
  jp staByt
  DS rstImg+16-$

; RST 3, 0018h: TRACAL, whole.

  ld de,TraFcb
  jp callBdos
  DS rstImg+24-$

; RST 4, 0020h: docReaBy.

  ld de,(Length)
  or a
  jp docReaBy
  DS rstImg+32-$

; RST 5, 0028h: layBou1.

  add a,a
  ld e,a
  ld d,0
  jp layBou1
  DS rstImg+40-$

; staRtup validates the command tail
; before file access or build-result
; processing. An invalid tail ends the
; run at that point. Recovery runs
; before TED.PRJ is read. Takes the
; command tail. Returns carry with an
; error code in A on failure, or carry
; clear with the file loaded. Changes
; all registers.

staRtup:
  call stTail    ; Takes the line number
                 ; out of the tail.
  call preCom    ; Edit's own check of
                 ; what is left.
  ret c          ; Carry: refused, and
                 ; no file has been
                 ; touched.
  call stRecv    ; A rewrite cut short
                 ; is finished here.
  call stPrj     ; TED.PRJ's keys, read
                 ; before the session.
  call stSes     ; The record every
                 ; later step reads.
  call stRes     ; After the session,
                 ; whose flags it
                 ; changes.
  ld hl,(StBad)  ; Set when TED.PRJ has
                 ; a bad line.
  ld a,h         ; Invalid TED.PRJ
                 ; blocks pending-MAIN
                 ; promotion.
  or l
  call z,stProm
  call stChos    ; The file, its line
                 ; and the message.
  call stDrvs    ; The project's drive,
                 ; into the Fcb.
  call stRun     ; A run key's program
                 ; may take over here.
  call loadFile  ; The chosen file, or
                 ; an empty buffer.
  jp c,stLoaf    ; Message and session
                 ; are dealt with there.
  ld hl,Fcb
  call pdPrep
  jp c,stLoaf
  call pdBind    ; The loaded file is
                 ; the document's piece.
  ld a,(StSta)   ; The message chosen
                 ; above, the file now
                 ; in.
  ld (Status),a
  call stPlac    ; Line, column or saved
                 ; place in the text.
  call stLdrv    ; The load drive, now
                 ; that StLine is free.
  call stWait    ; Only after a run
                 ; key's program.
  xor a          ; This start has used
                 ; the chain and place
                 ; flags.
  ld (SesFl2),a
  call stZfil    ; The record's bytes in
                 ; their final form.
  call stSwer    ; Writes the session,
                 ; then drops TED.ERR.
  or a
  ret

; stSwer writes the session before
; deleting TED.ERR. If the write fails,
; TED.ERR remains for the next startup.
; Deleting it first could make the saved
; building flag indicate success after
; a reset. Takes nothing. Changes A,
; BC, DE, HL.

stSwer:
  call sesWrf
  ld a,(Status)  ; sesWrf left STASES
                 ; here if the write
                 ; failed.
  cp STASES      ; The write's failure
                 ; shows as this
                 ; message.
  ret z          ; TED.ERR stays, read
                 ; again at the next
                 ; start.
  ld a,(StErrf)
  or a           ; No TED.ERR this
                 ; start, so nothing to
                 ; delete.
  ret z
  ld hl,ErrTyp   ; TED.ERR, whose
                 ; result the session
                 ; now holds.
  jp stDel       ; Returns to stSwer's
                 ; caller.

; stZfil pads unused session-text bytes
; with ^Z. Takes nothing. Changes A, B,
; DE, HL.

stZfil:
  ld a,(SesTln)
  ld e,a         ; The length as an
                 ; offset into the text.
  ld d,0
  ld hl,SesTxt   ; The text's field in
                 ; the record.
  add hl,de      ; HL at the first byte
                 ; after the text.
  ld b,a
  ld a,SOTMAX    ; The bytes left of the
                 ; 46.
  sub b
  ret z          ; A full text leaves
                 ; none.
  ld b,a

; One ^Z for each byte left.

.zfi1:
  ld (hl),$1A    ; ^Z marks the rest of
                 ; the field as unused.
  inc hl
  djnz .zfi1
  ret

; A run key's build came back good: the
; program runs, then TED. A name on the
; tail, a bad TED.PRJ or a failed build
; ends the run key. Takes nothing.
; Returns only if the run isn't due or
; the chain was refused, with StSta set
; in that case. Changes A, BC, DE, HL.

stRun:
  ld hl,SesFlg   ; The flags, kept in HL
                 ; through the tests.
  bit 6,(hl)     ; Run pending?
  ret z          ; No run was asked for.
  res 6,(hl)     ; Used once, whatever
                 ; comes of it.
  ld a,(StTail0)
  or a           ; A name on the tail
                 ; ends it.
  ret nz         ; stRun returns and the
                 ; named file opens.
  ld de,(StBad)
  ld a,d         ; So does a bad
                 ; TED.PRJ.
  or e
  ret nz         ; Invalid TED.PRJ
                 ; blocks use of ARGS.
  bit 0,(hl)     ; The result: a failed
                 ; build shows its
                 ; error.
  ret z          ; Bit 0 clear: the
                 ; build failed.
  set 7,(hl)     ; The next TED waits
                 ; for a key before it
                 ; draws.
  call sesWrf    ; On disk before the
                 ; chain, for the next
                 ; TED.
  ld hl,SesBlt   ; The name of what was
                 ; built.
  ld (ScratchA),hl
  call stLdrv    ; The load drive, for
                 ; this chain alone.
  ld hl,StTplr   ; Code 2: the name
                 ; without its type.
  ld de,Dma      ; Function 47 takes its
                 ; line from the Dma.
  call bldTxt
  call staRg     ; After the name,
                 ; TED.PRJ's ARGS.
  ld hl,StTplt   ; The way back after
                 ; the program.
  call bldTxt    ; Then !TED, to come
                 ; back.
  ld c,47        ; Doesn't return unless
                 ; it refuses.
  call callBdos  ; Function 47 uses the
                 ; line at the Dma.

; Refused: the work file opens, with
; the message.

  ld hl,SesFlg   ; The wait flag was set
                 ; for the program's
                 ; end.
  res 7,(hl)     ; No program ran, so
                 ; there is nothing to
                 ; read.
  xor a          ; StLine's high byte
                 ; back to 0 for stPlac.
  ld (LdrVl),a
  ld a,STACHA    ; The message for the
                 ; first draw.
  ld (StSta),a
  ret

; Adds ARGS after the program's name: up
; to a comment, a control, or a ! or an
; & after a blank, which would split the
; line. 100 at most, with no blanks left
; at the end.
; Takes DE at the line's end so far.
; Returns DE after what it added.
; Changes A, B, DE, HL.

staRg:

; Set by stVal at the ARGS line.

  ld hl,(StaRgs)
  ld a,h         ; The address is 0 with
                 ; no ARGS line.
  or l           ; Zero if TED.PRJ gave
                 ; no ARGS.
  ret z
  ld a,' '       ; The blank between the
                 ; name and the
                 ; arguments.
  ld (de),a
  inc de
  ld b,100       ; The most ARGS that
                 ; goes on the line.
                 ; Copies the value, up
                 ; to any byte that ends
                 ; it.

.rg1:
  ld a,(hl)
  cp ';'         ; A comment.
  jr z,.rg2      ; Ends the value, and
                 ; so do the next two.
  cp ' '         ; CR, LF or ^Z: the
                 ; value's line has
                 ; ended.
  jr c,.rg2
  ld (de),a      ; Kept only if DE then
                 ; moves past it.
  call bldSep    ; A ! or an & after a
                 ; blank would split the
                 ; chained line.
  jr z,.rg2
  inc de
  inc hl
  djnz .rg1      ; Stops at 100 even in
                 ; mid-value. Back over
                 ; blanks, an empty
                 ; value's included.

.rg2:
  dec de
  ld a,(de)
  cp ' '         ; A blank at the end
                 ; would reach the
                 ; program.
  jr z,.rg2      ; Keeps going back
                 ; while blanks remain.
  inc de         ; After the last byte
                 ; that counts.
  ret            ; DE at the place for
                 ; the next text.

; After Run, waits for a key before the
; draw, so that the program's output can
; be read. Takes nothing. Changes A, BC,
; DE, HL.

stWait:
  ld hl,SesFlg
  bit 7,(hl)     ; The wait flag, set by
                 ; the run key's start.
  ret z          ; Not after a run: no
                 ; wait.
  res 7,(hl)     ; It holds for this
                 ; start alone.
  ld de,StWatx   ; The prompt Press a
                 ; key, at the cursor.
  ld c,9         ; Print to the $.
  call callBdos

; Function 6 with E FF: a key, or 0
; for none.

.wai1:
  ld e,$FF
  ld c,6         ; Raw console I/O,
                 ; which doesn't echo.
  call callBdos
  or a
  jr z,.wai1     ; No key yet.
  ret            ; The key itself is
                 ; thrown away.

; A failed load clears SesWrk for
; StRest=1 or the error place and text
; for StRest=2, only with StTail0=0.
; Session persistence is attempted.
; staRtup jumps here with an error in A.
; Return to run with carry set and the
; error code in A. Clobber BC/DE/HL.

stLoaf:
  push af        ; runError prints this
                 ; code.

; Was the file named on the tail?

  ld a,(StTail0)
  or a
  jr nz,.lof2    ; A file named on the
                 ; tail wasn't the
                 ; session's.
  ld a,(StRest)
  dec a          ; 1, the work file at
                 ; its place.
  jr z,.lof1     ; StRest 1: the work
                 ; file is what failed.
  dec a          ; 2, the error's file.
  jr nz,.lof2    ; StRest 0: nothing of
                 ; the session's was
                 ; used.
  ld hl,SesFlg   ; StRest 2: the error's
                 ; file failed.
  res 4,(hl)     ; No error place is
                 ; held any more.
  xor a          ; And its text goes
                 ; with it.
  ld (SesTln),a
  jr .lof2       ; The rest of the flags
                 ; as for every failure.
                 ; The work file failed:
                 ; it is no longer one.

.lof1:
  ld hl,SesWrk   ; Blanks make it absent
                 ; for the next start.
  call stClrn

; Every failure drops what was to
; happen next.

.lof2:
  ld hl,SesFlg
  ld a,(hl)
  and $3F        ; Clears bits 6 and 7,
                 ; run pending and wait.
  ld (hl),a
  xor a          ; No chain or place
                 ; holds for the next
                 ; start.
  ld (SesFl2),a
  call stZfil    ; The record's bytes in
                 ; their final form.
  call stSwer    ; The session, and
                 ; TED.ERR's delete
                 ; after it.
  pop af         ; The error's code, for
                 ; runError.
  scf            ; run goes to runError.
  ret

; Puts blanks over the 11 bytes at HL,
; which makes a name absent. Takes HL.
; Returns HL after them. Changes B, HL.

stClrn:
  ld b,11        ; A name is always 11
                 ; bytes in Fcb form.


.clr1:
  ld (hl),' '    ; Blank means absent,
                 ; byte by byte.
  inc hl
  djnz .clr1
  ret

; Passes over the blanks and tabs at HL.
; Takes HL. Returns HL at the next byte
; and A that byte. Changes A, HL.

stBlk:
  ld a,(hl)      ; The byte under the
                 ; scan.
  cp ' '
  jr z,.blk1     ; A blank: one more to
                 ; pass.
  cp 9           ; Tab, which TED.PRJ
                 ; may use for a blank.
  ret nz         ; Any byte but a tab
                 ; stops the scan. On to
                 ; the next byte.

.blk1:
  inc hl
  jr stBlk

; Reads a decimal at HL. Takes HL.
; Returns DE the number and HL after it,
; or carry past 65,535, past 5 digits or
; with no digit. Changes A, C, DE, HL.

stDec:
  ld de,0        ; The number so far.
  ld c,0         ; Counts the digits.
                 ; One digit each time
                 ; round.

.dec1:
  ld a,(hl)
  sub '0'
  cp 10          ; A wraps above 9 for
                 ; anything but a digit.
  jr nc,.dec9    ; Not a digit: the
                 ; number ends here.
  push hl        ; HL is needed for the
                 ; sum.
  ld h,d
  ld l,e         ; HL is a copy of DE,
                 ; the number so far.
  add hl,hl      ; Times 2, then 4.
  jr c,.dec8     ; Each carry below
                 ; means past 65,535.
  add hl,hl
  jr c,.dec8
  add hl,de      ; Times 5, then 10.
  jr c,.dec8     ; A 16-bit overflow
                 ; here too.
  add hl,hl
  jr c,.dec8     ; Past 65,535.
  ld e,a         ; The digit joins it.
  ld d,0
  add hl,de
  jr c,.dec8     ; The digit overflowed
                 ; it.
  ex de,hl       ; The total stays in
                 ; DE.
  pop hl
  inc hl
  inc c
  ld a,c
  cp 6           ; Under 6 digits so
                 ; far: go on.
  jr c,.dec1
  scf            ; A sixth digit is too
                 ; many.
  ret

; Too big: the saved pointer goes first.

.dec8:
  pop hl
  scf            ; Carry set: past
                 ; 65,535.
  ret

; The first byte past the digits.

.dec9:
  ld a,c
  cp 1           ; Carry only when there
                 ; were no digits.
  ret            ; A is the count of
                 ; digits, carry if
                 ; none.

; The line argument: cut from the tail
; into StLine, or left there for preCom
; to refuse. Only a valid number after
; the name is cut. Takes the command
; tail. Returns COMLEN at the name's end
; when it cut one. Changes A, BC,
; DE, HL.

stTail:
  ld a,(COMLEN)  ; The tail's length,
                 ; kept at 0080h.
  cp 127         ; Too long to hold the
                 ; 0: left for preCom.
  ret nc
  ld e,a
  ld d,0
  ld hl,COMSTA
  add hl,de      ; HL at the byte after
                 ; the tail.
  ld (hl),0      ; A 0 ends the tail for
                 ; the scans below.
  ld hl,COMSTA
  call stBlk     ; Any blanks ahead of
                 ; the name.
  call stDrvp    ; A drive before it?
  or a
  jr z,.tai1     ; None.
  ld (StDrvt),a  ; Kept for stDrvs.
  dec hl         ; Blanks over the X: so
                 ; preCom
  ld (hl),' '    ; sees the name alone.
  dec hl
  ld (hl),' '    ; The letter too.
  inc hl
  inc hl         ; Back at the name.
                 ; Scan the first word
                 ; as the filename.

.tai1:
  ld a,(hl)
  or a
  ret z          ; No more than a name:
                 ; no line to cut.
  cp ' '         ; The blank after the
                 ; name.
  jr z,.tai2
  inc hl
  jr .tai1

; Something may follow the name.

.tai2:

; The length the tail takes if a
; number follows.

  ld (StWend),hl
  call stBlk
  or a
  ret z          ; Only blanks follow.
  call stDec     ; Line number, DE, HL
                 ; after it.
  ret c          ; Not a number that
                 ; fits: preCom refuses
                 ; it.
  call stBlk     ; The byte after the
                 ; number's blanks.
  or a
  ret nz         ; More after the
                 ; number: refused too.
  ld a,d
  or e
  ret z          ; Line 0 is refused as
                 ; well.

; The line for stPlac.

  ld (StLine),de

; Cuts the tail back to the name alone.

  ld hl,(StWend)
  ld de,COMSTA   ; The tail's start, to
                 ; take from the end.
  or a
  sbc hl,de      ; The name's end less
                 ; the tail's start.
  ld a,l
  ld (COMLEN),a  ; preCom sees the name
                 ; alone.
  ret

; Reads a drive before a name: A: to P:,
; folded. Takes HL at the name. Returns
; A the drive, 1 for A:, and HL past the
; colon, or A 0 and HL as it was.
; Changes A.

stDrvp:
  inc hl
  ld a,(hl)
  dec hl
  cp ':'         ; A colon second: a
                 ; drive letter first.
  jr nz,.drp0
  ld a,(hl)
  call stFold
  sub 'A'
  cp 16          ; A to P.
  jr nc,.drp0
  inc hl         ; Past the letter and
                 ; the colon.
  inc hl
  inc a          ; A: is drive 1.
  ret

; Not a drive: the name as it stands.

.drp0:
  xor a          ; No drive.
  ret

; The project's drive: the tail's when a
; name was typed, else MAIN's when the
; session has none, else the session's.
; Every file TED opens and every chained
; line takes it. Takes StTail0, StDrvt,
; StMdrv and the session. Returns the
; session's drive set and the Fcb's
; drive byte. Changes A.

stDrvs:
  ld a,(StTail0)
  or a
  jr z,.drs1     ; A bare start.
  ld a,(StDrvt)  ; A typed name: its
                 ; drive, or the
                 ; current.
  jr .drs2

; A bare start keeps what the
; session holds.

.drs1:
  ld a,(SesDrv)
  or a
  jr nz,.drs3    ; The session's drive
                 ; stands.
  ld hl,(StBad)
  ld a,h
  or l
  jr nz,.drs3    ; A bad TED.PRJ gives
                 ; no drive.
  ld a,(StMdrv)  ; MAIN's, if TED.PRJ
                 ; gave one. The drive
                 ; chosen becomes the
                 ; session's.

.drs2:
  ld (SesDrv),a

; And the Fcb's, whatever opens.

.drs3:
  ld a,(SesDrv)
  ld (Fcb),a     ; Read by loadFile and
                 ; by save.
  ld a,(StTail0)
  or a
  ret nz         ; A typed name keeps
                 ; its drive.
  ld hl,(StBad)
  ld a,h
  or l
  ret z          ; TED.PRJ is valid:
                 ; nothing more.
  xor a          ; A bare start opens a
                 ; bad TED.PRJ,
  ld (Fcb),a     ; which is on the
                 ; current drive.
  ret

; stLdrv records TED's load drive for
; chained commands. It reads the CCP
; byte at 0050h, where 1 means A:. A
; zero selects the startup drive using
; BDOS function 25. Returns LdrVl set,
; with 1 for A:. Changes A, BC, DE, HL.

stLdrv:
  ld a,($50)     ; The CCP's load drive,
                 ; or 0.
  or a
  jr nz,.ldr1    ; The CCP named the
                 ; drive.
  ld c,25        ; The current drive, 0
                 ; for A:.
  call callBdos
  inc a          ; 1 for A:, as 0050h
                 ; has it. The drive,
                 ; kept for bldTxt's
                 ; code 3.

.ldr1:
  ld (LdrVl),a
  ret
