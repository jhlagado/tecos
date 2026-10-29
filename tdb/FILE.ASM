; Loading: the program, its page zero, and its debug file's indexes; the
; record cache and the stream cursor the listing reads hints and comments
; with.
;
; The arena, from its base: a jump to the filter, TDB's own command tail
; (129 bytes), the block table and the regions growing up, then the
; resident globals when they fit, and the scratch space the scope's
; privates are read into; the downward list of private groups and part
; lengths; the globals' index; the record cache at the top.

NCACHE      EQU     4                   ; Records in the cache.
CSLOT       EQU     130                 ; A slot: record number, 128 bytes.

;@ROUTINE
; Load NAME.COM and NAME.DBG, and set the program up as the CCP would.

ldAll: ; Load everything.
    CALL setPage0                       ; Its name, tail and FCBs first.
    LD   A,'C'                          ; NAME.COM:
    LD   HL,'O'*256+'M'                 ; the type
    CALL nameAs                         ; in workFcb.
    CALL fOpen                          ; Open it.
    JR   C,.noCom                       ; Not there.
    LD   HL,TPA                         ; Read it to 0100h,
.rec: ; one record at a time.
    PUSH HL                             ; Keep the address.
    EX   DE,HL                          ; The DMA.
    LD   C,26                           ; Set it.
    CALL bdos                           ; Set.
    LD   DE,workFcb                     ; Read one.
    LD   C,20                           ; Sequentially.
    CALL bdos                           ; Read.
    POP  HL                             ; The address.
    OR   A                              ; The end?
    JR   NZ,.loaded                     ; Yes.
    LD   DE,128                         ; The next record.
    ADD  HL,DE                          ; There.
    CALL outside                        ; Still the program's?
    JR   NC,.rec                        ; Yes: on.
    CALL say                            ; Too big for the TPA left.
    DB   "too big",0                    ; Say so.
.loaded: ; Its registers.
    LD   (comEnd),HL                    ; The COM's end, by whole records.
    LD   DE,rImg                        ; Clear the registers, from the
    LD   B,RCLEAR                       ; image to the interrupt flag.
.clr: ; One byte.
    XOR  A                              ; Zero.
    LD   (DE),A                         ; Cleared.
    INC  DE                             ; Next.
    DJNZ .clr                           ; All.
    LD   HL,TPA                         ; PC.
    LD   (rPC),HL                       ; At 0100h.
    LD   HL,DEFTAIL                     ; The DMA address,
    LD   (pDma),HL                      ; 0080h, as the CCP leaves it.
    LD   HL,(arBase)                    ; SP: below the arena,
    DEC  HL                             ; with the return
    LD   DE,tdbRet                      ; into TDB
    LD   (HL),D                         ; on it,
    DEC  HL                             ; as the CCP's
    LD   (HL),E                         ; return would be.
    LD   (rSP),HL                       ; SP.
    XOR  A                              ; A stop, not an exit.
    LD   (why),A                        ; Kept.
    CALL dfClear                        ; No symbols until one is read.
    JP   dfLoad                         ; Then the debug file.
.noCom: ; No program.
    CALL say                            ; Say so.
    DB   "no COM",0                     ; The message.
    JP   cmdQ                           ; Nothing to debug: leave.

;@ROUTINE IN A,HL
; Name workFcb as the program with type A, H, L ('C','O','M'), cleared.

nameAs: ; The program's name with a type.
    PUSH AF                             ; Keep the first letter.
    PUSH HL                             ; And the other two.
    LD   HL,nameFcb                     ; Drive and name.
    LD   DE,workFcb                     ; Into the work FCB.
    LD   BC,9                           ; Nine bytes.
    LDIR                                ; Copied.
    POP  HL                             ; The last two letters.
    POP  AF                             ; The first.
    LD   (DE),A                         ; Type, first.
    INC  DE                             ; Second.
    LD   A,H                            ; It.
    LD   (DE),A                         ; Stored.
    INC  DE                             ; Third.
    LD   A,L                            ; It.
    LD   (DE),A                         ; Stored.
    INC  DE                             ; The rest.
    LD   B,24                           ; Cleared.
    XOR  A                              ; Zero.
.clr: ; One byte.
    LD   (DE),A                         ; Cleared.
    INC  DE                             ; Next.
    DJNZ .clr                           ; All.
    RET                                 ; Return.

;@ROUTINE OUT CARRY
; Open workFcb; carry if it is not there.

fOpen: ; Open.
    LD   DE,workFcb                     ; The file.
    LD   C,15                           ; Open.
    CALL bdos                           ; Try.
    INC  A                              ; $FF means not found:
    SCF                                 ; carry
    RET  Z                              ; if so.
    OR   A                              ; Found.
    RET                                 ; No carry.

;@ROUTINE
; The program's command tail at 0080h and its FCBs at 005Ch and 006Ch, from
; what followed its name in TDB's own tail, as the CCP builds them.

setPage0: ; Page zero for the program.
    CALL tailAt                         ; Our tail's text,
    LD   DE,nameFcb                     ; past the program's name,
    CALL fcbName                        ; parsed again.
.tail: ; HL is the program's tail, from its leading space.
    PUSH HL                             ; Keep it.
    LD   DE,DEFTAIL+1                   ; Copy it to 0081h.
    LD   B,0                            ; Count it.
.copy: ; One character.
    LD   A,(HL)                         ; It.
    OR   A                              ; The end?
    JR   Z,.counted                     ; Yes.
    LD   (DE),A                         ; Copied.
    INC  HL                             ; Next.
    INC  DE                             ; Next.
    INC  B                              ; Counted.
    JR   .copy                          ; Again.
.counted: ; Its length.
    XOR  A                              ; Ended by zero too.
    LD   (DE),A                         ; As the CCP leaves it.
    LD   A,B                            ; The count
    LD   (DEFTAIL),A                    ; at 0080h.
    LD   HL,DEFFCB                      ; Blank both FCBs.
    LD   B,36                           ; 005Ch to 007Fh.
.blank: ; One byte.
    LD   (HL),0                         ; Zero, then
    INC  HL                             ; the names
    DJNZ .blank                         ; set below.
    POP  HL                             ; The tail.
    LD   DE,DEFFCB                      ; The first name,
    CALL fcbName                        ; into 005Ch.
    LD   DE,DEFFCB2                     ; The second,
    JR   fcbName                        ; into 006Ch.

;@ROUTINE OUT HL
; TDB's own command tail, kept in the arena at tailCp: HL its text, ended
; by a zero.

tailAt: ; The tail.
    LD   HL,(tailCp)                    ; Its count:
    LD   E,(HL)                         ; the text after it
    LD   D,0                            ; ends there,
    INC  HL                             ; from the byte after.
    PUSH HL                             ; Keep its start.
    ADD  HL,DE                          ; Its end,
    LD   (HL),0                         ; marked.
    POP  HL                             ; The text.
    RET                                 ; Return.

;@ROUTINE IN HL,DE OUT HL
; Parse one file name at HL (after spaces) into the FCB at DE: drive, name
; and type, space-padded, * as ?s. HL ends after it.

fcbName: ; One name.
    CALL skipSp                         ; Its start.
    PUSH DE                             ; Keep the FCB.
    INC  DE                             ; Name and type: blanks first.
    LD   B,11                           ; Eleven.
    LD   A,' '                          ; Spaces.
.pad: ; One.
    LD   (DE),A                         ; Blank.
    INC  DE                             ; Next.
    DJNZ .pad                           ; All.
    POP  DE                             ; The FCB.
    LD   A,(HL)                         ; Anything?
    OR   A                              ; The end?
    RET  Z                              ; Leave it blank.
    INC  HL                             ; A drive?
    LD   A,(HL)                         ; ':' second
    DEC  HL                             ; means so.
    CP   ':'                            ; Test.
    JR   NZ,.noDrive                    ; No.
    LD   A,(HL)                         ; The letter.
    SUB  '@'                            ; A is 1.
    LD   (DE),A                         ; The drive byte.
    INC  HL                             ; Past the letter
    INC  HL                             ; and the colon.
.noDrive: ; The name, up to 8.
    INC  DE                             ; Its field.
    LD   B,8                            ; Eight.
    CALL .field                         ; Filled.
    LD   A,(HL)                         ; A type?
    CP   '.'                            ; Test.
    JR   NZ,.skip                       ; No.
    INC  HL                             ; Past the dot.
.skip: ; The type's field is 3 on from wherever the name stopped.
    LD   B,3                            ; Three.
.field: ; Fill B bytes at DE from HL: letters, or ? for *.
    LD   A,(HL)                         ; One character.
    OR   A                              ; The end?
    JR   Z,.fill                        ; Pad the rest.
    CP   ' '                            ; A space?
    JR   Z,.fill                        ; Pad.
    CP   '.'                            ; The dot?
    JR   Z,.fill                        ; Pad the name.
    CP   '*'                            ; A wildcard?
    JR   Z,.star                        ; Fill with ?.
    LD   (DE),A                         ; The character.
    INC  HL                             ; Next.
    INC  DE                             ; Next.
    DJNZ .field                         ; The field.
.over: ; Skip whatever is left of an over-long part.
    LD   A,(HL)                         ; One character.
    OR   A                              ; End?
    RET  Z                              ; Yes.
    CP   ' '                            ; Space?
    RET  Z                              ; Yes.
    CP   '.'                            ; Dot?
    RET  Z                              ; Yes.
    INC  HL                             ; Skip.
    JR   .over                          ; Again.
.star: ; * fills the rest with ?.
    INC  HL                             ; Past it.
    LD   A,'?'                          ; Question marks.
    JR   .put                           ; Filled.
.fill: ; Spaces, already there: just step DE.
    LD   A,' '                          ; Space.
.put: ; Fill B bytes with A.
    LD   (DE),A                         ; One.
    INC  DE                             ; Next.
    DJNZ .put                           ; All.
    RET                                 ; Return.

;@ROUTINE
; Load NAME.DBG's header and check it against the image; then scan the
; stream once, building the arena's indexes. Without a matching file the
; program is debugged without symbols.

dfLoad: ; The debug file.
    LD   A,'D'                          ; NAME.DBG.
    LD   HL,'B'*256+'G'                 ; The type.
    CALL nameAs                         ; In workFcb.
    CALL fOpen                          ; Open it.
    RET  C                              ; None: no symbols.
    LD   HL,workFcb                     ; Keep its FCB
    LD   DE,dbgFcb                      ; for random reads
    LD   BC,36                          ; while the work FCB
    LDIR                                ; serves the sources.
    LD   DE,dbgFcb                      ; Its size in records,
    LD   C,35                           ; computed by the BDOS
    CALL bdos                           ; into the random field.
    LD   HL,(dbgFcb+33)                 ; The record count.
    DEC  HL                             ; The last record, the header.
    CALL cRec                           ; Read.
    PUSH HL                             ; Keep it.
    LD   DE,dbgSig                      ; TDBG and version 1.
    LD   B,5                            ; Five bytes.
.sig: ; One byte.
    LD   A,(DE)                         ; Expected.
    CP   (HL)                           ; Same?
    JR   NZ,.bad                        ; Not a debug file of ours.
    INC  HL                             ; Next.
    INC  DE                             ; Next.
    DJNZ .sig                           ; All.
    POP  HL                             ; The header.
    LD   DE,6                           ; Its words:
    ADD  HL,DE                          ; origin, end, sum, globals'
    LD   DE,hdOrg                       ; record and
    LD   BC,10                          ; global count.
    LDIR                                ; Kept.
    LD   HL,(hdOrg)                     ; Sum the image
    LD   DE,0                           ; from origin
.sum: ; to end.
    LD   BC,(hdEnd)                     ; At the end?
    LD   A,L                            ; Compare
    CP   C                              ; low bytes,
    JR   NZ,.add                        ; and
    LD   A,H                            ; high
    CP   B                              ; bytes.
    JR   Z,.summed                      ; Done.
.add: ; One more byte.
    LD   A,(HL)                         ; It.
    ADD  A,E                            ; Into the sum.
    LD   E,A                            ; Low.
    JR   NC,.nc                         ; No carry.
    INC  D                              ; Carry.
.nc: ; Next.
    INC  HL                             ; On.
    JR   .sum                           ; Again.
.summed: ; The COM as long as the image, in whole records?
    LD   HL,(hdEnd)                     ; The image's end
    LD   BC,127                         ; rounded up
    ADD  HL,BC                          ; to a record:
    LD   A,L                            ; 0100h is
    AND  $80                            ; a record's
    LD   L,A                            ; start.
    LD   BC,(comEnd)                    ; The COM's end.
    OR   A                              ; Compare.
    SBC  HL,BC                          ; The same?
    JR   NZ,.stale                      ; No: a stale debug file.
    LD   HL,(hdSum)                     ; The sum, the same as the header's?
    OR   A                              ; Clear carry.
    SBC  HL,DE                          ; Compare.
    JR   Z,dfScan                       ; Good: scan it.
.stale: ; The image is not the debug file's.
    PUSH HL                             ; As the header below.
.bad: ; Not ours, or stale.
    POP  HL                             ; Drop the header.
    CALL say                            ; Say so.
    DB   "DBG not used",13,10,0         ; The message.
    JP   dfClear                        ; No symbols.
dbgSig: DB   "TDBG",1                   ; The signature.

;@ROUTINE
; The load scan. It lays out the arena: the block index (5 bytes a 512-byte
; block: the address in force before its first entry, and that entry's
; record and offset), the regions upwards after it (kind, address), and the
; private groups (8 bytes: tag 2, position, count, and the lowest label,
; which grOwn replaces with the owner's value) and part lengths (4 bytes: tag 3, part, length) downwards from the
; globals' index, which sits under the record cache at the arena's top.

dfScan: ; Build the indexes.
    LD   HL,(hdN)                       ; The globals' records:
    LD   DE,15                          ; sixteen to a record,
    ADD  HL,DE                          ; rounded up.
    LD   B,4                            ; Divide by 16.
.div: ; Halve.
    SRL  H                              ; High.
    RR   L                              ; Low.
    DJNZ .div                           ; HL records.
    LD   (gRecs),HL                     ; Kept.
    ADD  HL,HL                          ; Two bytes each.
    EX   DE,HL                          ; DE their index's size.
    LD   HL,(cache)                     ; Below the cache.
    OR   A                              ; Clear carry.
    SBC  HL,DE                          ; The index.
    LD   (gIndex),HL                    ; Kept.
    LD   (downEnd),HL                   ; The downward list starts there
    LD   (downPtr),HL                   ; and grows down.
    LD   HL,(hdGRec)                    ; The stream's blocks:
    INC  HL                             ; its records over four,
    INC  HL                             ; rounded
    INC  HL                             ; up.
    SRL  H                              ; Halve.
    RR   L                              ; And
    SRL  H                              ; again.
    RR   L                              ; HL blocks.
    LD   (nBlk),HL                      ; Kept.
    LD   D,H                            ; Five bytes each.
    LD   E,L                            ; Times
    ADD  HL,HL                          ; two,
    ADD  HL,HL                          ; four,
    ADD  HL,DE                          ; five.
    EX   DE,HL                          ; DE the table's size.
    LD   HL,(arFree)                    ; From the arena's free start.
    LD   (blkTab),HL                    ; The block table,
    ADD  HL,DE                          ; to its end,
    PUSH DE                             ; which must
    LD   DE,(downPtr)                   ; not pass the
    EX   DE,HL                          ; downward list,
    OR   A                              ; the globals'
    SBC  HL,DE                          ; index, the cache.
    POP  DE                             ; The size.
    JP   C,arFull                       ; A small arena: no room.
    LD   HL,(blkTab)                    ; From its start.
    PUSH DE                             ; Keep its size.
.mark: ; Every entry unset: FFh bytes, so that a block
    LD   A,D                            ; no entry starts in
    OR   E                              ; is passed over.
    JR   Z,.marked                      ; All marked.
    LD   (HL),$FF                       ; One byte.
    INC  HL                             ; Next.
    DEC  DE                             ; Counted.
    JR   .mark                          ; Again.
.marked: ; The regions after it.
    POP  DE                             ; The size.
    LD   HL,(blkTab)                    ; From the table
    ADD  HL,DE                          ; to its end.
    LD   (rgTab),HL                    ; Their start.
    LD   (rgEnd),HL                    ; And end, growing.
    LD   HL,0                           ; The stream from its start:
    LD   (sLast),HL                     ; address 0,
    XOR  A                              ; offset 0
    CALL sSeek                          ; of record 0.
    XOR  A                              ; Not at
    LD   (pEof),A                       ; its end.
    DEC  HL                             ; No block yet.
    LD   (curBlk),HL                    ; Kept.
    INC  A                              ; nxtEnt notes blocks,
    LD   (scanOn),A                     ; groups and parts.
.entry: ; One entry.
    CALL nxtEnt                         ; Read up to its body.
    LD   A,(pEof)                       ; The end?
    OR   A                              ; Test.
    JR   NZ,.ended                      ; Yes.
    CALL eRead                          ; Its body.
    OR   A                              ; A hint or a comment?
    JP   P,.entry                       ; Nothing to keep.
    LD   HL,(rgEnd)                     ; A region: room for one?
    LD   DE,3                           ; Three bytes.
    ADD  HL,DE                          ; Past it.
    LD   DE,(downPtr)                   ; Below the downward list?
    SBC  HL,DE                          ; Carry clear from the ADD.
    JR   NC,arFull                      ; No room.
    LD   HL,(rgEnd)                     ; Append
    LD   A,C                            ; its kind
    AND  7                              ; and
    LD   (HL),A                         ; its
    INC  HL                             ; address.
    LD   DE,(pAddr)                     ; The address.
    CALL stDE                           ; Kept.
    LD   (rgEnd),HL                     ; The next.
    JR   .entry                         ; The next entry.
.ended: ; The stream is read: the globals.
    XOR  A                              ; The scan
    LD   (scanOn),A                     ; is over.
    CALL gLoad                          ; The globals: resident or indexed.
    CALL grOwn                          ; Each group's owner.
    LD   A,1                            ; The file is usable.
    LD   (dbgOk),A                      ; Kept.
    RET                                 ; Loaded.

;@ROUTINE IN HL,DE OUT HL PRESERVES BC,DE
; Store DE at HL; HL ends past it.

stDE: ; Store a word.
    LD   (HL),E                         ; Low.
    INC  HL                             ; High.
    LD   (HL),D                         ; Kept.
    INC  HL                             ; Past it.
    RET                                 ; Return.

;@ROUTINE IN HL OUT DE,HL PRESERVES BC
; Load DE from HL; HL ends past it.

ldDE: ; Load a word.
    LD   E,(HL)                         ; Low.
    INC  HL                             ; High.
    LD   D,(HL)                         ; Kept.
    INC  HL                             ; Past it.
    RET                                 ; Return.

;@ROUTINE
; While scanning, note the block the next entry starts in: the first entry
; of a 512-byte block gets the block's entry, the address in force before
; it and the entry's position.

blkNote: ; A new block?
    LD   HL,(sRec)                      ; The record,
    SRL  H                              ; over four,
    RR   L                              ; is
    SRL  H                              ; the
    RR   L                              ; block.
    LD   DE,(curBlk)                    ; The current one?
    CALL cpHD                           ; Compare.
    RET  Z                              ; Yes.
    LD   (curBlk),HL                    ; It is current now.
    LD   D,H                            ; Five bytes an entry:
    LD   E,L                            ; HL times
    ADD  HL,HL                          ; two,
    ADD  HL,HL                          ; four,
    ADD  HL,DE                          ; five.
    LD   DE,(blkTab)                    ; Into the table.
    ADD  HL,DE                          ; Its entry.
    LD   DE,(sLast)                     ; The address in force,
    CALL stDE                           ; kept.
    LD   DE,(sRec)                      ; The entry's record,
    CALL stDE                           ; kept,
    LD   A,(sOff)                       ; and its offset.
    LD   (HL),A                         ; Kept.
    RET                                 ; Return.

;@ROUTINE IN HL OUT HL
; Take HL (negative) bytes from the bottom of the downward list; HL is the
; new entry. Out of room fails the load.

downNew: ; A downward entry.
    LD   DE,(downPtr)                   ; The list's bottom.
    ADD  HL,DE                          ; Lower by the size.
    LD   (downPtr),HL                   ; The new bottom.
    LD   DE,(rgEnd)                    ; Above the regions?
    CALL cpHD                           ; Compare.
    RET  NC                             ; Room.
arFull: ; The arena cannot hold the file's indexes.
    CALL say                            ; No room.
    DB   "arena full",13,10,0           ; Say so.
    CALL dfClear                        ; No symbols.
    JP   cmdLoop                        ; Without the rest of the file.

;@ROUTINE OUT A PRESERVES BC,DE,HL
; The stream's next byte, through the cache. sPtr points at it while no
; slot has been refilled since it was set: sGen is cGen then.

sByte: ; One byte.
    PUSH HL                             ; Keep HL.
    LD   HL,cGen                        ; Has a slot been refilled?
    LD   A,(sGen)                       ; Compare
    CP   (HL)                           ; with sGen.
    LD   HL,(sPtr)                      ; If not, the byte is here.
    JR   Z,.have                        ; Not.
    PUSH BC                             ; Keep BC.
    PUSH DE                             ; Keep DE.
    LD   HL,(sRec)                      ; The record,
    CALL cRec                           ; through the cache.
    LD   A,(sOff)                       ; The offset
    CALL addA                           ; in it.
    LD   A,(cGen)                       ; Valid until
    LD   (sGen),A                       ; a refill.
    POP  DE                             ; Restore DE.
    POP  BC                             ; Restore BC.
.have: ; Read it.
    LD   A,(HL)                         ; The byte.
    INC  HL                             ; The next.
    LD   (sPtr),HL                      ; Kept.
    PUSH AF                             ; Keep the byte.
    LD   HL,sOff                        ; The offset,
    INC  (HL)                           ; one on.
    BIT  7,(HL)                         ; Past the record?
    JR   Z,.same                        ; No.
    LD   (HL),0                         ; The next record's start.
    LD   HL,(sRec)                      ; Its number,
    INC  HL                             ; one on.
    LD   (sRec),HL                      ; Kept.
    CALL sStale                         ; Fetch it next time.
.same: ; Return it.
    POP  AF                             ; The byte.
    POP  HL                             ; Restore HL.
    RET                                 ; Return.

;@ROUTINE PRESERVES BC,DE,HL
; Make sByte fetch its record again.

sStale: ; Stale.
    LD   A,(cGen)                       ; Anything
    DEC  A                              ; but cGen.
    LD   (sGen),A                       ; Kept.
    RET                                 ; Return.

;@ROUTINE OUT HL PRESERVES BC,DE
; The stream's next word.

sWord: ; A word.
    CALL sByte                          ; Low.
    LD   L,A                            ; Kept.
    CALL sByte                          ; High.
    LD   H,A                            ; Kept.
    RET                                 ; Return.

;@ROUTINE IN A OUT HL PRESERVES BC,DE
; An entry's address, from its first byte A: a delta, or FFh and the word.
; sLast follows it.

sAddr: ; An address.
    CP   $FF                            ; Absolute?
    JR   Z,.abs                         ; Yes.
    LD   HL,(sLast)                     ; The last address,
    ADD  A,L                            ; plus
    LD   L,A                            ; the delta,
    JR   NC,.keep                       ; with
    INC  H                              ; carry.
    JR   .keep                          ; Kept.
.abs: ; The word.
    CALL sWord                          ; It.
.keep: ; The address in force.
    LD   (sLast),HL                     ; Kept.
    RET                                 ; Return.

;@ROUTINE IN HL,DE OUT A
; Read record HL of the debug file into the 128 bytes at DE; A is 0 when
; it was read. With bit 15 set, HL is a source part's record instead: bits
; 14 to 9 the part, which is the one open in workFcb, and 8 to 0 the record.

rdRec: ; A random read.
    PUSH DE                             ; Keep the place.
    LD   DE,dbgFcb                      ; The debug file,
    BIT  7,H                            ; or
    JR   Z,.file                        ; a part's,
    LD   A,H                            ; whose record
    AND  1                              ; is the low
    LD   H,A                            ; nine bits.
    LD   DE,workFcb                     ; Its FCB.
.file: ; DE the FCB.
    PUSH DE                             ; Keep it.
    EX   DE,HL                          ; HL the FCB.
    LD   BC,33                          ; The random field:
    ADD  HL,BC                          ; the record,
    CALL stDE                           ; low,
    LD   (HL),B                         ; overflow.
    POP  HL                             ; The FCB.
    POP  DE                             ; The DMA.
    PUSH HL                             ; Keep the FCB.
    LD   C,26                           ; Set the DMA.
    CALL bdos                           ; Set.
    POP  DE                             ; The FCB.
    LD   C,33                           ; Read random.
    JP   bdos                           ; Read.

;@ROUTINE IN HL OUT HL,CARRY
; Record HL, of the debug file or a part as rdRec numbers them, through the
; cache: HL is its 128 bytes; carry if it cannot be read.

cRec: ; A cached record.
    EX   DE,HL                          ; DE the record.
    LD   HL,(cache)                     ; The slots.
    LD   B,NCACHE                       ; All of them.
.find: ; This slot?
    LD   A,(HL)                         ; Its record, low.
    CP   E                              ; Same?
    INC  HL                             ; High.
    JR   NZ,.next                       ; No.
    LD   A,(HL)                         ; High.
    CP   D                              ; Same?
    JR   NZ,.next                       ; No.
    INC  HL                             ; Its data.
    RET                                 ; Found; no carry from CP.
.next: ; The next slot.
    PUSH DE                             ; Keep the record.
    LD   DE,CSLOT-1                     ; One slot on.
    ADD  HL,DE                          ; There.
    POP  DE                             ; The record.
    DJNZ .find                          ; All.
    LD   HL,cGen                        ; A slot is refilled:
    INC  (HL)                           ; pointers into it are stale.
    LD   A,(cNext)                      ; The next victim,
    INC  A                              ; in turn.
    CP   NCACHE                         ; Wrapped?
    JR   C,.vic                         ; No.
    XOR  A                              ; From the first.
.vic: ; Slot A.
    LD   (cNext),A                      ; Kept.
    LD   HL,(cache)                     ; Its address:
    LD   BC,CSLOT                       ; slot times
.step: ; the slot's size.
    OR   A                              ; This one?
    JR   Z,.at                          ; Yes.
    ADD  HL,BC                          ; One on.
    DEC  A                              ; Counted.
    JR   .step                          ; Again.
.at: ; Read into it.
    CALL stDE                           ; Its record.
    PUSH HL                             ; Keep it.
    EX   DE,HL                          ; HL the record, DE the data.
    CALL rdRec                          ; Read.
    POP  HL                             ; The data.
    OR   A                              ; Read?
    RET  Z                              ; Yes: no carry.
    DEC  HL                             ; No: the slot
    LD   (HL),$FF                       ; holds
    DEC  HL                             ; nothing,
    LD   (HL),$FF                       ; record FFFFh.
    SCF                                 ; Failed.
    RET                                 ; Return.

;@ROUTINE
; The globals: resident when they fit below the downward list, with a
; record's slack, else read through the cache; either way the index holds
; each record's first value.

gLoad: ; Load and index the globals.
    LD   HL,(hdN)                       ; Their bytes:
    ADD  HL,HL                          ; eight
    ADD  HL,HL                          ; each,
    ADD  HL,HL                          ; then
    LD   DE,128                         ; a record
    ADD  HL,DE                          ; of slack.
    EX   DE,HL                          ; DE needed.
    LD   HL,(downPtr)                   ; Room above the regions:
    LD   BC,(rgEnd)                     ; the downward list's bottom
    OR   A                              ; less
    SBC  HL,BC                          ; the regions' end.
    SBC  HL,DE                          ; Enough?
    SBC  A,A                            ; Paged, 0, if not;
    INC  A                              ; else resident, 1.
    LD   (gRes),A                       ; Kept.
    LD   HL,(rgEnd)                     ; At the regions' end,
    LD   (gBase),HL                     ; where resident ones go.
    LD   DE,(hdGRec)                    ; From their first record,
    LD   BC,(gRecs)                     ; every record,
    LD   IX,(gIndex)                    ; indexed.
.rec: ; One record.
    LD   A,B                            ; Any left?
    OR   C                              ; Test.
    JR   Z,.done                        ; Done.
    PUSH BC                             ; Keep the count.
    PUSH DE                             ; And the record.
    LD   A,(gRes)                       ; Resident?
    OR   A                              ; Test.
    JR   Z,.paged                       ; No.
    PUSH HL                             ; Keep the place.
    EX   DE,HL                          ; HL the record, DE the place.
    CALL rdRec                          ; Read it there.
    POP  HL                             ; The place.
    PUSH HL                             ; Its first value
    JR   .first                         ; is there.
.paged: ; Through the cache.
    PUSH HL                             ; Keep the place.
    EX   DE,HL                          ; The record.
    CALL cRec                           ; Its bytes.
.first: ; HL the record's bytes.
    LD   DE,syValue                     ; Its first value.
    ADD  HL,DE                          ; There.
    LD   A,(HL)                         ; Low,
    LD   (IX+0),A                       ; indexed,
    INC  HL                             ; and
    LD   A,(HL)                         ; high.
    LD   (IX+1),A                       ; Kept.
    INC  IX                             ; The next
    INC  IX                             ; entry.
    POP  HL                             ; The place.
    LD   DE,128                         ; One record on.
    ADD  HL,DE                          ; There.
    POP  DE                             ; The record.
    INC  DE                             ; The next.
    POP  BC                             ; The count.
    DEC  BC                             ; One fewer.
    JR   .rec                           ; Again.
.done: ; The scratch space follows: after the resident globals, or the
    LD   A,(gRes)                       ; regions when the globals are paged.
    OR   A                              ; Resident?
    JR   NZ,.scr                        ; HL is past them.
    LD   HL,(rgEnd)                     ; Else the regions' end.
.scr: ; Kept.
    LD   (scBase),HL                    ; The scratch space.
    RET                                 ; Return.

syValue     EQU     6                   ; A symbol record's value.

;@ROUTINE IN HL OUT HL
; The address of global HL's 8-byte record, resident or through the cache.

gPtr: ; A global's record.
    LD   A,(gRes)                       ; Resident?
    OR   A                              ; Test.
    JR   Z,.paged                       ; No.
    ADD  HL,HL                          ; Eight bytes each:
    ADD  HL,HL                          ; times
    ADD  HL,HL                          ; eight.
    LD   DE,(gBase)                     ; From the base.
    ADD  HL,DE                          ; There.
    RET                                 ; Return.
.paged: ; Record i / 16, offset (i % 16) * 8.
    LD   A,L                            ; The offset:
    AND  15                             ; i % 16,
    ADD  A,A                            ; times
    ADD  A,A                            ; eight,
    ADD  A,A                            ; kept
    PUSH AF                             ; aside.
    SRL  H                              ; The record: i / 16.
    RR   L                              ; Halve,
    SRL  H                              ; four
    RR   L                              ; times.
    SRL  H                              ; Three,
    RR   L                              ; and
    SRL  H                              ; four.
    RR   L                              ; Done.
    LD   DE,(hdGRec)                    ; From the globals' first record.
    ADD  HL,DE                          ; The record.
    CALL cRec                           ; Its bytes.
    POP  AF                             ; The offset.
    ADD  A,L                            ; Added
    LD   L,A                            ; to the
    RET  NC                             ; pointer.
    INC  H                              ; With carry.
    RET                                 ; Return.

;@ROUTINE
; No debug file: no globals, regions, groups or parts, the arena empty.

dfClear: ; Forget the debug file.
    LD   HL,(arBase)                    ; The arena's top:
aPat1       EQU     $+1                 ; The loader sets the arena's size.
    LD   DE,CACHEAT                     ; the cache
    ADD  HL,DE                          ; below it.
    LD   (cache),HL                     ; Kept.
    LD   B,NCACHE                       ; Every slot empty:
    LD   DE,CSLOT-1                     ; record FFFFh.
.empty: ; One slot.
    LD   (HL),$FF                       ; Low byte.
    INC  HL                             ; High byte.
    LD   (HL),$FF                       ; Empty.
    ADD  HL,DE                          ; The next.
    DJNZ .empty                         ; All.
    LD   HL,cGen                        ; Every pointer
    INC  (HL)                           ; stale.
    LD   HL,dfZero                      ; None of anything:
    LD   B,DFZLEN                       ; globals, blocks,
.zero: ; privates held, parts.
    LD   (HL),0                         ; One byte.
    INC  HL                             ; Next.
    DJNZ .zero                          ; All.
    LD   HL,$FFFF                       ; No scope
    LD   (scVal),HL                     ; held.
    LD   HL,(arFree)                    ; No regions,
    LD   (rgTab),HL                     ; their
    LD   (rgEnd),HL                     ; table empty,
    LD   (scBase),HL                    ; the scratch space there.
    LD   HL,(arBase)                    ; The downward list
aPat2       EQU     $+1                 ; The loader sets the arena's size.
    LD   DE,ARENA                       ; empty
    ADD  HL,DE                          ; at the arena's
    LD   (downPtr),HL                   ; top.
    LD   (downEnd),HL                   ; Kept.
    LD   A,$FF                          ; No part
    LD   (cPart),A                      ; open.
    RET                                 ; Return.

;@ROUTINE PRESERVES AF,BC,DE
; Keep the stream's place; sRest goes back to it.

sSave: ; Keep the place.
    LD   HL,(sRec)                      ; The record,
    LD   (svRec),HL                     ; kept.
    LD   HL,(sLast)                     ; The address in force,
    LD   (svLast),HL                    ; kept.
    LD   HL,sOff                        ; The offset,
    PUSH AF                             ; with A
    LD   A,(HL)                         ; kept
    LD   (svOff),A                      ; aside.
    POP  AF                             ; Restore A.
    RET                                 ; Return.

;@ROUTINE
; Back to the place sSave kept.

sRest: ; Go back.
    LD   HL,(svLast)                    ; The address in force.
    LD   (sLast),HL                     ; Restored.
    LD   HL,(svRec)                     ; The record
    LD   A,(svOff)                      ; and offset.

;@ROUTINE IN HL,A
; Set the stream to record HL, offset A.

sSeek: ; Set the place.
    LD   (sRec),HL                      ; The record.
    LD   (sOff),A                       ; The offset.
    JP   sStale                         ; sByte reads it.

;@ROUTINE IN HL,DE OUT CARRY,ZERO PRESERVES BC,DE,HL
; Compare HL with DE: carry when below, zero when equal.

cpHD: ; Compare.
    PUSH HL                             ; Keep HL.
    OR   A                              ; Clear carry.
    SBC  HL,DE                          ; HL - DE.
    POP  HL                             ; Restore HL.
    RET                                 ; Flags set.
