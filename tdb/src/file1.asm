; Loading: the program, its page zero,
; and its debug file's indexes; the
; record cache and the stream cursor the
; listing reads hints and comments with.
;
; The arena, from its base: a jump to
; the filter, TDB's own command tail
; (129 bytes), the block table and the
; regions growing up, then the resident
; globals when they fit, and the scratch
; space the scope's privates are read
; into; the downward list of private
; groups and part lengths; the globals'
; index; the record cache at the top.

; Records in the cache.

NCACHE    EQU   4

; A slot: record number, 128 bytes.

CSLOT     EQU   130

;@ROUTINE
; Load NAME.COM and NAME.DBG, and set
; the program up as the CCP would.
;
; Load everything.

ldAll:
  call setPage0  ; Its name, tail and
                 ; FCBs first.
  ld a,'C'       ; NAME.COM:

; the type

  ld hl,'O'*256+'M'
  call nameAs    ; in workFcb.
  call fOpen     ; Open it.
  jr c,.noCom    ; Not there.
  ld hl,TPA      ; Read it to 0100h,

; one record at a time.

.rec:
  push hl        ; Keep the address.
  ex de,hl       ; The DMA.
  ld c,26        ; Set it.
  call bdos      ; Set.
  ld de,workFcb  ; Read one.
  ld c,20        ; Sequentially.
  call bdos      ; Read.
  pop hl         ; The address.
  or a           ; The end?
  jr nz,.loaded  ; Yes.
  ld de,128      ; The next record.
  add hl,de      ; There.
  call outside   ; Still the program's?
  jr nc,.rec     ; Yes: on.
  call say       ; Too big for the TPA
                 ; left.

; Say so.

  DB "too big",0

; Its registers.

.loaded:
%IF TBGSVC
ldImage EQU $
%ENDIF

; The COM's end, by whole records.

  ld (comEnd),hl
  ld de,rImg     ; Clear the registers,
                 ; from the
  ld b,RCLEAR    ; image to the
                 ; interrupt flag.

; One byte.

.clr:
  xor a          ; Zero.
  ld (de),a      ; Cleared.
  inc de         ; Next.
  djnz .clr      ; All.
  ld hl,TPA      ; PC.
  ld (rPC),hl    ; At 0100h.
  ld hl,DEFTAIL  ; The DMA address,
  ld (pDma),hl   ; 0080h, as the CCP
                 ; leaves it.

; SP: below the resident image, or below the standalone arena.

%IF TBGSVC
  ld hl,hdr
%ELSE
  ld hl,(arBase)
%ENDIF
  dec hl         ; with the return
  ld de,tdbRet   ; into TDB
  ld (hl),d      ; on it,
  dec hl         ; as the CCP's
  ld (hl),e      ; return would be.
  ld (rSP),hl    ; SP.
  xor a          ; A stop, not an exit.
  ld (why),a     ; Kept.
  call dfClear   ; No symbols until one
                 ; is read.
%IF TBGSVC
  ld hl,(svcEnd)
  ld a,h
  or l
  ret nz         ; A prepared launch has no debugger filename.
%ENDIF
  jp dfLoad      ; Then the debug file.

; No program.

.noCom:
  call say       ; Say so.
  DB "no COM",0  ; The message.
  jp cmdQ        ; Nothing to debug:
                 ; leave.

;@ROUTINE IN A,HL
; Name workFcb as the program with type
; A, H, L ('C','O','M'), cleared.
;
; The program's name with a type.

nameAs:
  push af        ; Keep the first
                 ; letter.
  push hl        ; And the other two.
  ld hl,nameFcb  ; Drive and name.
  ld de,workFcb  ; Into the work FCB.
  ld bc,9        ; Nine bytes.
  ldir           ; Copied.
  pop hl         ; The last two letters.
  pop af         ; The first.
  ld (de),a      ; Type, first.
  inc de         ; Second.
  ld a,h         ; It.
  ld (de),a      ; Stored.
  inc de         ; Third.
  ld a,l         ; It.
  ld (de),a      ; Stored.
  inc de         ; The rest.
  ld b,24        ; Cleared.
  xor a          ; Zero.

; One byte.

.clr:
  ld (de),a      ; Cleared.
  inc de         ; Next.
  djnz .clr      ; All.
  ret            ; Return.

;@ROUTINE OUT CARRY
; Open workFcb; carry if it is
; not there.
;
; Open.

fOpen:
  ld de,workFcb  ; The file.
  ld c,15        ; Open.
  call bdos      ; Try.
  inc a          ; $FF means not found:
  scf            ; carry
  ret z          ; if so.
  or a           ; Found.
  ret            ; No carry.

;@ROUTINE
; The program's command tail at 0080h
; and its FCBs at 005Ch and 006Ch, from
; what followed its name in TDB's own
; tail, as the CCP builds them.
;
; Page zero for the program.

setPage0:
  call tailAt    ; Our tail's text,
  ld de,nameFcb  ; past the program's
                 ; name,
  call fcbName   ; parsed again.

; HL is the program's tail, from its
; leading space.

.tail:
  push hl        ; Keep it.

; Copy it to 0081h.

  ld de,DEFTAIL+1
  ld b,0         ; Count it.

; One character.

.copy:
  ld a,(hl)      ; It.
  or a           ; The end?
  jr z,.counted  ; Yes.
  ld (de),a      ; Copied.
  inc hl         ; Next.
  inc de         ; Next.
  inc b          ; Counted.
  jr .copy       ; Again.

; Its length.

.counted:
  xor a          ; Ended by zero too.
  ld (de),a      ; As the CCP leaves it.
  ld a,b         ; The count

; at 0080h.

  ld (DEFTAIL),a
  ld hl,DEFFCB   ; Blank both FCBs.
  ld b,36        ; 005Ch to 007Fh.

; One byte.

.blank:
  ld (hl),0      ; Zero, then
  inc hl         ; the names
  djnz .blank    ; set below.
  pop hl         ; The tail.
  ld de,DEFFCB   ; The first name,
  call fcbName   ; into 005Ch.
  ld de,DEFFCB2  ; The second,
  jr fcbName     ; into 006Ch.

;@ROUTINE OUT HL
; TDB's own command tail, kept in the
; arena at tailCp: HL its text, ended by
; a zero.
;
; The tail.

tailAt:

; Its count:

  ld hl,(tailCp)
  ld e,(hl)      ; the text after it
  ld d,0         ; ends there,
  inc hl         ; from the byte after.
  push hl        ; Keep its start.
  add hl,de      ; Its end,
  ld (hl),0      ; marked.
  pop hl         ; The text.
  ret            ; Return.

;@ROUTINE IN HL,DE OUT HL
; Parse one file name at HL (after
; spaces) into the FCB at DE: drive,
; name and type, space-padded, * as ?s.
; HL ends after it.
;
; One name.

fcbName:
  call skipSp    ; Its start.
  push de        ; Keep the FCB.
  inc de         ; Name and type: blanks
                 ; first.
  ld b,11        ; Eleven.
  ld a,' '       ; Spaces.

; One.

.pad:
  ld (de),a      ; Blank.
  inc de         ; Next.
  djnz .pad      ; All.
  pop de         ; The FCB.
  ld a,(hl)      ; Anything?
  or a           ; The end?
  ret z          ; Leave it blank.
  inc hl         ; A drive?
  ld a,(hl)      ; ':' second
  dec hl         ; means so.
  cp ':'         ; Test.

; No.

  jr nz,.noDrive
  ld a,(hl)      ; The letter.
  sub '@'        ; A is 1.
  ld (de),a      ; The drive byte.
  inc hl         ; Past the letter
  inc hl         ; and the colon.

; The name, up to 8.

.noDrive:
  inc de         ; Its field.
  ld b,8         ; Eight.
  call .field    ; Filled.
  ld a,(hl)      ; A type?
  cp '.'         ; Test.
  jr nz,.skip    ; No.
  inc hl         ; Past the dot.

; The type's field is 3 on from wherever
; the name stopped.

.skip:
  ld b,3         ; Three.

; Fill B bytes at DE from HL: letters,
; or ? for *.

.field:
  ld a,(hl)      ; One character.
  or a           ; The end?
  jr z,.fill     ; Pad the rest.
  cp ' '         ; A space?
  jr z,.fill     ; Pad.
  cp '.'         ; The dot?
  jr z,.fill     ; Pad the name.
  cp '*'         ; A wildcard?
  jr z,.star     ; Fill with ?.
  ld (de),a      ; The character.
  inc hl         ; Next.
  inc de         ; Next.
  djnz .field    ; The field.

; Skip whatever is left of an
; over-long part.

.over:
  ld a,(hl)      ; One character.
  or a           ; End?
  ret z          ; Yes.
  cp ' '         ; Space?
  ret z          ; Yes.
  cp '.'         ; Dot?
  ret z          ; Yes.
  inc hl         ; Skip.
  jr .over       ; Again.

; * fills the rest with ?.

.star:
  inc hl         ; Past it.
  ld a,'?'       ; Question marks.
  jr .put        ; Filled.

; Spaces, already there: just step DE.

.fill:
  ld a,' '       ; Space.

; Fill B bytes with A.

.put:
  ld (de),a      ; One.
  inc de         ; Next.
  djnz .put      ; All.
  ret            ; Return.

;@ROUTINE
; Load NAME.DBG's header and check it
; against the image; then scan the
; stream once, building the arena's
; indexes. Without a matching file the
; program is debugged without symbols.
;
; The debug file.

dfLoad:
%IF TBGSVC
  ld e,$FF
  ld c,32
  call bdos
  ld (symUser),a
  ld a,'T'
%ELSE
  ld a,'D'       ; NAME.DBG.
%ENDIF

; The type.

  ld hl,'B'*256+'G'
  call nameAs    ; In workFcb.
  call fOpen     ; Open it.
  ret c          ; None: no symbols.
  ld hl,workFcb  ; Keep its FCB
  ld de,dbgFcb   ; for random reads
  ld bc,36       ; while the work FCB
  ldir           ; serves the sources.
  ld de,dbgFcb   ; Its size in records,
  ld c,35        ; computed by the BDOS
  call bdos      ; into the random
                 ; field.

; The record count.

  ld hl,(dbgFcb+33)
%IF TBGSVC
  ld a,(dbgFcb+35)
  or a
  ret nz
  ld a,h
  or l
  ret z
  bit 7,h
  ret nz
%ENDIF
  dec hl         ; The last record, the
                 ; header.
%IF TBGSVC
  ld (tbgHdr),hl
%ENDIF
  call cRec      ; Read.
%IF TBGSVC
  ret c
%ENDIF
  push hl        ; Keep it.
  ld de,dbgSig   ; TDBG and version 1.
  ld b,5         ; Five bytes.

; One byte.

.sig:
  ld a,(de)      ; Expected.
  cp (hl)        ; Same?
  jp nz,.bad     ; Not a debug file of
                 ; ours.
  inc hl         ; Next.
  inc de         ; Next.
  djnz .sig      ; All.
  pop hl         ; The header.
  ld de,6        ; Its words:
  add hl,de      ; origin, end, sum,
                 ; globals'
  ld de,hdOrg    ; record and
  ld bc,10       ; global count.
  ldir           ; Kept.
%IF TBGSVC
  ld hl,(hdOrg)
  ld de,TPA
  or a
  sbc hl,de
  jr nz,.stale
  ld hl,(hdEnd)
  or a
  sbc hl,de
  jr c,.stale
  jr z,.stale
  ld hl,(comEnd)
  ld de,(hdEnd)
  or a
  sbc hl,de
  jr c,.stale
%ENDIF
  ld hl,(hdOrg)  ; Sum the image
  ld de,0        ; from origin

; to end.

.sum:
  ld bc,(hdEnd)  ; At the end?
  ld a,l         ; Compare
  cp c           ; low bytes,
  jr nz,.add     ; and
  ld a,h         ; high
  cp b           ; bytes.
  jr z,.summed   ; Done.

; One more byte.

.add:
  ld a,(hl)      ; It.
  add a,e        ; Into the sum.
  ld e,a         ; Low.
  jr nc,.nc      ; No carry.
  inc d          ; Carry.

; Next.

.nc:
  inc hl         ; On.
  jr .sum        ; Again.

; The COM as long as the image, in
; whole records?

.summed:
  ld hl,(hdEnd)  ; The image's end
  ld bc,127      ; rounded up
  add hl,bc      ; to a record:
  ld a,l         ; 0100h is
  and $80        ; a record's
  ld l,a         ; start.

; The COM's end.

  ld bc,(comEnd)
  or a           ; Compare.
  sbc hl,bc      ; The same?
  jr nz,.stale   ; No: a stale debug
                 ; file.
  ld hl,(hdSum)  ; The sum, the same as
                 ; the header's?
  or a           ; Clear carry.
  sbc hl,de      ; Compare.
%IF TBGSVC
  jr nz,.stale
  ; The global table must fit entirely before the header.
  ld hl,(hdN)
  ld de,15
  add hl,de
  jr c,.stale
  ld b,4
.records:
  srl h
  rr l
  djnz .records
  ld de,(hdGRec)
  add hl,de
  jr c,.stale
  ld de,(tbgHdr)
  or a
  sbc hl,de
  ret c
  ret z
%ELSE
  jr z,dfScan    ; Good: scan it.
%ENDIF

; The image is not the debug file's.

.stale:
  push hl        ; As the header below.

; Not ours, or stale.

.bad:
  pop hl         ; Drop the header.
%IF TBGSVC
  xor a
  ld (hdN),a
  ld (hdN+1),a
  ret
%ELSE
  call say       ; Say so.

; The message.

  DB "DBG not used",13,10,0
  jp dfClear     ; No symbols.

; The signature.

dbgSig:   DB    "TDBG",1
%ENDIF
%IF TBGSVC
dbgSig:   DB    "TDBG",2
tbgHdr: DW 0
symUser: DB 0
%ENDIF
