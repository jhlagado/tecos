; The listing: the program printed by the rebuilding rules of format.md in
; listing mode, with its source comments.
;
; A line is a statement: its address and its text, after its labels and
; any comments of their own. The regions, the stream's hints and comments
; and the scope are each followed by a cursor that moves up as the listing
; does. The stream's cursor starts at the block before the address, so an
; ORG that goes backwards loses the hints and comments it passes over.

LISTL       EQU     20                  ; Lines an L lists.
CTRLZ       EQU     $1A                 ; The end of a text file.
NCMT        EQU     4                   ; Comments held for one line.

;@ROUTINE
; L [address] [,n]: n lines from the address, or on from the last listing.

cmdL: ; List.
    CALL argPeek                        ; An address?
    LD   HL,(lsNext)                    ; Else on, when there is
    OR   A                              ; none,
    JR   Z,.go                          ; or
    CP   ','                            ; only
    JR   Z,.go                          ; a count.
    CALL getAddr                        ; The address.
    JP   C,cmdBad                       ; Unreadable.
.go: ; How many lines?
    PUSH HL                             ; Keep the address.
    CALL getAddr                        ; A count?
    LD   B,L                            ; Up to 255,
    POP  HL                             ; the address.
    JR   C,.dflt                        ; None given.
    INC  B                              ; Zero
    DEC  B                              ; is
    JR   NZ,listN                       ; the default.
.dflt: ; Twenty.
    LD   B,LISTL                        ; The count.

;@ROUTINE IN HL,B
; List B statements from HL.

listN: ; List.
    LD   (lsAt),HL                      ; From here.
    LD   A,B                            ; The count.
    LD   (lsN),A                        ; Kept.
    LD   A,(wnRows)                     ; A window, with PUTAT:
    LD   (wnLeft),A                     ; its rows,
    LD   A,1                            ; from row 1.
    LD   (wnRow),A                      ; Kept.
    CALL wnClr                          ; The line empty.
    CALL lsSeek                         ; The cursors.
.line: ; One statement.
    CALL lsLine                         ; Listed.
    LD   HL,lsN                         ; Counted.
    DEC  (HL)                           ; One fewer.
    JR   NZ,.line                       ; More.
.blank: ; The window's rows left, blank.
    LD   A,(wnLeft)                     ; Any?
    OR   A                              ; Test.
    JR   Z,.done                        ; No.
    LD   A,10                           ; An empty line.
    CALL putc                           ; Drawn.
    JR   .blank                         ; On.
.done: ; Where the next L goes on.
    LD   HL,(lsAt)                      ; Where the next L goes on.
    LD   (lsNext),HL                    ; Kept.
    RET                                 ; Done.

;@ROUTINE
; Set the cursors to lsAt: the scope, the region and the stream.

lsSeek: ; Seek.
    LD   HL,(lsAt)                      ; The scope there.
    CALL scopeOf                        ; Its owner.
    LD   (lsScope),DE                   ; Kept.
    CALL scGet                          ; Its privates.
    LD   HL,(hdEnd)                     ; The image's end,
    LD   A,(dbgOk)                      ; with a debug file;
    OR   A                              ; without one
    JR   NZ,.end                        ; there is no end,
    LD   H,A                            ; and
    LD   L,A                            ; code everywhere.
.end: ; Kept.
    LD   (lsEnd),HL                     ; The end.
    LD   (lsKind),A                     ; Before any region: bytes, or code.
    LD   HL,(rgTab)                     ; The regions from the first.
    LD   (lsReg),HL                     ; Kept.
    CALL rgStep                         ; The one in force.
    LD   A,1                            ; The stream: none
    LD   (pEof),A                       ; without a file.
    LD   A,(dbgOk)                      ; A file?
    OR   A                              ; Test.
    RET  Z                              ; No.
    LD   HL,(blkTab)                    ; The last block whose address
    LD   (lsBlk),HL                     ; is below lsAt; block 0 at least.
    LD   BC,(nBlk)                      ; Every block.
.blk: ; One.
    LD   A,B                            ; Any left?
    OR   C                              ; Test.
    JR   Z,.pick                        ; No.
    PUSH HL                             ; Keep the entry.
    CALL ldDE                           ; The address before it.
    LD   A,(HL)                         ; Its record: FFFFh
    INC  HL                             ; when no entry
    AND  (HL)                           ; starts in the block.
    POP  HL                             ; The entry.
    INC  A                              ; Unset?
    JR   Z,.skip                        ; Pass over it.
    PUSH HL                             ; Keep it.
    LD   HL,(lsAt)                      ; lsAt - address - 1:
    SCF                                 ; carry when
    SBC  HL,DE                          ; the address >= lsAt.
    POP  HL                             ; The entry.
    JR   C,.pick                        ; Too far: the one before.
    LD   (lsBlk),HL                     ; A candidate.
.skip: ; The next block.
    LD   DE,5                           ; Five bytes on.
    ADD  HL,DE                          ; There.
    DEC  BC                             ; One fewer.
    JR   .blk                           ; Again.
.pick: ; Start the stream there.
    LD   HL,(lsBlk)                     ; The block.
    CALL ldDE                           ; The address in force,
    LD   (sLast),DE                     ; kept.
    CALL ldDE                           ; Its first entry's record,
    LD   A,(HL)                         ; and offset.
    EX   DE,HL                          ; There.
    CALL sSeek                          ; Set.
    XOR  A                              ; The stream
    LD   (pEof),A                       ; has entries.
    JR   nxtEnt                         ; The first.

;@ROUTINE
; Move the region cursor up to lsAt: lsKind the kind in force, lsReg the
; next region.

rgStep: ; The region in force.
    LD   HL,(lsReg)                     ; The next region.
.one: ; One.
    LD   DE,(rgEnd)                     ; Compare
    CALL cpHD                           ; the end.
    JR   NC,.done                       ; Yes.
    LD   C,(HL)                         ; Its kind.
    INC  HL                             ; Its address,
    CALL ldDE                           ; low
    PUSH HL                             ; Keep it.
    LD   HL,(lsAt)                      ; Above lsAt?
    OR   A                              ; Compare:
    SBC  HL,DE                          ; carry if so.
    POP  HL                             ; The next.
    JR   C,.back                        ; Not in force yet.
    LD   A,C                            ; In force:
    LD   (lsKind),A                     ; its kind.
    JR   .one                           ; On.
.back: ; This one is next.
    DEC  HL                             ; Back
    DEC  HL                             ; three
    DEC  HL                             ; bytes.
.done: ; Kept.
    LD   (lsReg),HL                     ; The next region.
    RET                                 ; Return.

;@ROUTINE
; The stream's next entry with an address: pAddr and pFlags, its body not
; read; pEof at the end. Tagged records are passed over, and while the load
; scan runs they are kept: groups and part lengths in the downward list,
; the parts' place; and each block's first entry is noted.

nxtEnt: ; The next entry.
    LD   A,(scanOn)                     ; Scanning?
    OR   A                              ; Test.
    CALL NZ,blkNote                     ; Note its block.
    CALL sByte                          ; Its first byte.
    CP   $FE                            ; Tagged?
    JR   Z,.tag                         ; Yes.
    CALL sAddr                          ; Its address.
    LD   (pAddr),HL                     ; Kept.
    CALL sByte                          ; Its flags.
    LD   (pFlags),A                     ; Kept.
    RET                                 ; Return.
.tag: ; Which?
    CALL sByte                          ; The tag.
    CP   $FF                            ; The end?
    JP   Z,.end                         ; Yes.
    CP   $60                            ; A part's length?
    JR   Z,.plen                        ; Yes.
    CP   $50                            ; The parts?
    JP   Z,.parts                       ; Yes.
    CALL sWord                          ; A group: its count.
    PUSH HL                             ; Kept.
    LD   HL,(sRec)                      ; Its records' place:
    LD   (grRec),HL                     ; record
    LD   A,(sOff)                       ; and
    LD   (grOff),A                      ; offset.
    POP  DE                             ; The count.
    PUSH DE                             ; Kept.
    LD   HL,$FFFF                       ; Lowest label so far: none.
    LD   (gLow),HL                      ; Kept.
.rec: ; Each record of the group.
    LD   A,D                            ; Any left?
    OR   E                              ; Test.
    JR   Z,.grpDone                     ; Done.
    LD   B,6                            ; Skip the name to its flags.
.flags: ; Six bytes.
    CALL sByte                          ; One.
    DJNZ .flags                         ; The last is the flags.
    LD   C,A                            ; Kept.
    CALL sWord                          ; The value.
    BIT  4,C                            ; A label?
    JR   Z,.next                        ; No.
    PUSH DE                             ; Keep the count.
    LD   DE,(gLow)                      ; Below
    CALL cpHD                           ; the lowest?
    POP  DE                             ; The count.
    JR   NC,.next                       ; No.
    LD   (gLow),HL                      ; The lowest.
.next: ; The next record.
    DEC  DE                             ; One fewer.
    JR   .rec                           ; Again.
.grpDone: ; Keep it while scanning: tag 2, place, count, lowest label.
    CALL .scan                          ; Scanning?
    POP  DE                             ; The count.
    JR   Z,nxtEnt                       ; No.
    PUSH DE                             ; Keep it.
    LD   HL,-8                          ; Its entry, downwards.
    CALL downNew                        ; HL the entry.
    LD   (HL),2                         ; Tag 2.
    INC  HL                             ; The place.
    LD   DE,(grRec)                     ; Record,
    CALL stDE                           ; kept.
    LD   A,(grOff)                      ; Offset,
    LD   (HL),A                         ; kept.
    INC  HL                             ; The count.
    POP  DE                             ; It.
    CALL stDE                           ; Kept.
    LD   DE,(gLow)                      ; The lowest label.
    CALL stDE                           ; Kept.
    JP   nxtEnt                         ; On.
.plen: ; A part's length: tag 3, part, length.
    CALL sByte                          ; The part.
    LD   C,A                            ; Kept.
    CALL sWord                          ; The length.
    EX   DE,HL                          ; In DE.
    CALL .scan                          ; Scanning?
    JP   Z,nxtEnt                       ; No.
    PUSH DE                             ; Keep the length.
    LD   HL,-4                          ; Four bytes, downwards.
    CALL downNew                        ; HL the entry.
    LD   (HL),3                         ; Tag 3.
    INC  HL                             ; The part.
    LD   (HL),C                         ; Kept.
    INC  HL                             ; The length.
    POP  DE                             ; It.
    CALL stDE                           ; Kept.
    JP   nxtEnt                         ; On.
.parts: ; The parts' names: where they are, then past them.
    CALL sByte                          ; Their count.
    LD   (nParts),A                     ; Kept.
    LD   HL,(sRec)                      ; Their place:
    LD   (partRec),HL                   ; record
    LD   A,(sOff)                       ; and
    LD   (partOff),A                    ; offset.
    LD   A,(nParts)                     ; Past every name.
    CALL sNames                         ; Skipped.
    JP   nxtEnt                         ; The next.
.end: ; No more.
    LD   A,1                            ; The end.
    LD   (pEof),A                       ; Kept.
    RET                                 ; Return.
.scan: ; NZ while scanning.
    LD   A,(scanOn)                     ; The flag.
    OR   A                              ; Test.
    RET                                 ; Return.

;@ROUTINE IN A
; Skip A part names in the stream, eleven bytes each.

sNames: ; Skip names.
    LD   L,A                            ; Eleven bytes
    LD   H,0                            ; a name:
    LD   D,H                            ; keep
    LD   E,L                            ; the count,
    ADD  HL,HL                          ; 2,
    ADD  HL,HL                          ; 4,
    ADD  HL,DE                          ; 5,
    ADD  HL,HL                          ; 10,
    ADD  HL,DE                          ; 11.
.skip: ; Skip HL bytes.
    LD   A,H                            ; Any left?
    OR   L                              ; Test.
    RET  Z                              ; No.
    CALL sByte                          ; One.
    DEC  HL                             ; Counted.
    JR   .skip                          ; Again.

;@ROUTINE IN HL
; Take the stream's entries at HL into the hints and comments, passing over
; those below it.

gather: ; Entries at HL.
    LD   (gAt),HL                       ; The address.
.one: ; The pending entry.
    LD   A,(pEof)                       ; Any?
    OR   A                              ; Test.
    RET  NZ                             ; No.
    LD   HL,(pAddr)                     ; Its address,
    LD   DE,(gAt)                       ; against the one wanted.
    CALL cpHD                           ; Compare.
    JR   Z,.take                        ; At it.
    RET  NC                             ; Beyond it: later.
    CALL eRead                          ; Below: passed over.
    JR   .next                          ; On.
.take: ; At it: by type.
    CALL eRead                          ; Its body.
    OR   A                              ; A hint?
    JR   Z,.hint                        ; Yes.
    JP   M,.next                        ; A region: nothing more.
    LD   A,(cNum)                       ; A comment: room for it?
    CP   NCMT                           ; Test.
    JR   NC,.next                       ; No: dropped.
    INC  A                              ; One more.
    LD   (cNum),A                       ; Kept.
    DEC  A                              ; Its slot,
    ADD  A,A                            ; four
    ADD  A,A                            ; bytes
    LD   HL,cTab                        ; each.
    LD   BC,4                           ; Kind, part, offset.
    JR   .keep                          ; Kept.
.hint: ; Operand oo's slot.
    LD   A,C                            ; The operand,
    RRCA                                ; from
    RRCA                                ; bits
    RRCA                                ; 5 and
    RRCA                                ; 4.
    AND  3                              ; 0 to 2.
    LD   E,A                            ; Five
    ADD  A,A                            ; bytes
    ADD  A,A                            ; a
    ADD  A,E                            ; slot.
    LD   HL,hTab                        ; There.
    LD   BC,5                           ; Form, hash, addend.
.keep: ; Copy the body to slot A at HL.
    CALL addA                           ; The slot.
    EX   DE,HL                          ; DE the slot.
    LD   HL,eTmp                        ; The body.
    LDIR                                ; Kept.
.next: ; The next entry.
    CALL nxtEnt                         ; Read.
    JR   .one                           ; Again.

;@ROUTINE OUT A,C
; Read the pending entry's body into eTmp: a hint's form, hash and addend,
; or a comment's kind, part and offset. A is its type: 0 a hint, 40h a
; comment, 80h a region; C its flags.

eRead: ; An entry's body.
    LD   A,(pFlags)                     ; The flags.
    LD   C,A                            ; Kept.
    AND  $C0                            ; The type.
    RET  M                              ; A region has none.
    LD   HL,eTmp                        ; The body.
    JR   Z,.hint                        ; A hint.
    LD   A,C                            ; A comment: its kind,
    RRCA                                ; from
    RRCA                                ; bits
    RRCA                                ; 5 and
    RRCA                                ; 4,
    AND  3                              ; to 1 and 0.
    LD   (HL),A                         ; Kept.
    INC  HL                             ; Then part and offset.
    LD   B,3                            ; Three bytes.
    CALL .bytes                         ; Read.
    LD   A,$40                          ; A comment.
    RET                                 ; Return.
.hint: ; Form, hash, addend.
    LD   A,C                            ; The form,
    AND  7                              ; 1, 2 or 3.
    LD   E,A                            ; Kept.
    LD   (HL),A                         ; Stored.
    INC  HL                             ; Hash and addend:
    PUSH HL                             ; zero
    LD   B,4                            ; unless
.zero: ; read.
    LD   (HL),0                         ; One.
    INC  HL                             ; Next.
    DJNZ .zero                          ; All.
    POP  HL                             ; The hash.
    CP   3                              ; A literal?
    JR   NC,.done                       ; Has nothing more.
    LD   B,2                            ; The hash.
    CALL .bytes                         ; Read.
    LD   A,E                            ; An addend?
    CP   2                              ; Test.
    JR   NZ,.done                       ; No.
    CALL sByte                          ; A byte,
    LD   (HL),A                         ; low,
    INC  HL                             ; signed:
    RLA                                 ; its sign
    SBC  A,A                            ; extended.
    LD   (HL),A                         ; High.
    BIT  3,C                            ; Or two bytes?
    JR   Z,.done                        ; One.
    CALL sByte                          ; The high byte.
    LD   (HL),A                         ; Read.
.done: ; A hint.
    XOR  A                              ; Type 0.
    RET                                 ; Return.
.bytes: ; Read B bytes to HL.
    CALL sByte                          ; One.
    LD   (HL),A                         ; Kept.
    INC  HL                             ; Next.
    DJNZ .bytes                         ; All.
    RET                                 ; Return.

;@ROUTINE IN A,HL OUT HL PRESERVES BC,DE
; HL plus A.

addA: ; Add.
    ADD  A,L                            ; Low.
    LD   L,A                            ; Kept.
    RET  NC                             ; No carry.
    INC  H                              ; Carry.
    RET                                 ; Return.

;@ROUTINE
; One statement at lsAt: its comments of their own, its labels, then its
; text and the comments after it. lsAt moves past it.

lsLine: ; One line.
    CALL rgStep                         ; The region in force.
    LD   A,(dbgOk)                      ; Past the image's end
    OR   A                              ; the regions say nothing:
    JR   Z,.in                          ; list it as code.
    LD   HL,(lsAt)                      ; Past it?
    LD   DE,(lsEnd)                     ; Compare
    SBC  HL,DE                          ; with the end; no carry from OR.
    JR   C,.in                          ; No.
    XOR  A                              ; Code.
    LD   (lsKind),A                     ; Kept.
.in: ; The entries here.
    CALL hClr                           ; No hints yet.
    XOR  A                              ; No comments.
    LD   (cNum),A                       ; Yet.
    LD   HL,(lsAt)                      ; The entries here.
    CALL gather                         ; Taken.
    XOR  A                              ; Comments of their own
    CALL cKind                          ; before the labels.
    CALL lbls                           ; The labels; the limit.
    LD   A,2                            ; Comments after a label
    CALL cKind                          ; alone, on lines of their own.
    LD   HL,(lsAt)                      ; The address.
    CALL hex4                           ; Printed.
    LD   B,4                            ; Four spaces,
    CALL spN                            ; then the text.
    LD   A,(lsKind)                     ; By kind.
    OR   A                              ; Code?
    JR   NZ,.data                       ; No.
    CALL stCode                         ; An instruction.
    JR   .after                         ; Its comments.
.data: ; Data.
    DEC  A                              ; Bytes?
    JR   Z,.bytes                       ; Yes.
    DEC  A                              ; Words?
    JR   NZ,.text                       ; No: text.
    LD   HL,(lsLim)                     ; Two bytes left at least?
    DEC  HL                             ; Test.
    LD   A,H                            ; Zero
    OR   L                              ; when one.
    JR   Z,.bytes                       ; One: a byte.
    CALL stWords                        ; Words.
    JR   .after                         ; Its comments.
.text: ; Text.
    CALL stText                         ; Quoted.
    JR   .after                         ; Its comments.
.bytes: ; Bytes.
    CALL stBytes                        ; Listed.
.after: ; The rest of the comments, the first on this line.
    LD   A,3                            ; Every kind.

;@ROUTINE IN A
; Print the held comments of kind A not yet printed, each on a line of its
; own and marked printed. A 3 takes every kind, after the statement: the
; first follows its text, and the line ends.

cKind: ; Comments of one kind.
    LD   C,A                            ; The kind.
    LD   HL,cNum                        ; How many held,
    LD   B,(HL)                         ; each.
    INC  HL                             ; From the first.
    INC  B                              ; None
    JR   .next                          ; at all?
.one: ; One.
    LD   A,(HL)                         ; Its kind.
    INC  A                              ; Printed already?
    JR   Z,.skip                        ; Yes.
    DEC  A                              ; The kind.
    CP   C                              ; This one,
    JR   Z,.take                        ; or
    LD   A,C                            ; every one
    CP   3                              ; after the statement?
    JR   C,.skip                        ; No.
.take: ; Print it.
    LD   (HL),$FF                       ; Printed, or refused.
    PUSH BC                             ; Keep the counts.
    CALL cOk                            ; Shown?
    POP  BC                             ; The counts.
    JR   C,.skip                        ; No.
    LD   A,C                            ; After the statement,
    CP   3                              ; the first
    JR   NZ,.own                        ; follows
    LD   C,4                            ; its text.
    CALL say                            ; Two
    DB   "  ",0                         ; spaces.
    JR   .show                          ; Then it.
.own: ; A line of its own.
    CP   4                              ; After the first?
    CALL Z,crlf                         ; Then a new line.
    PUSH BC                             ; Keep the counts.
    LD   B,8                            ; Indented
    CALL spN                            ; eight.
    POP  BC                             ; The counts.
.show: ; The text.
    PUSH BC                             ; Keep the counts.
    PUSH HL                             ; And the place.
    CALL cShow                          ; Printed.
    POP  HL                             ; The place.
    POP  BC                             ; The counts.
    LD   A,C                            ; Of one kind,
    CP   3                              ; each
    CALL C,crlf                         ; ends its line.
.skip: ; The next.
    LD   A,4                            ; Four bytes on.
    CALL addA                           ; There.
.next: ; Any more?
    DJNZ .one                           ; Yes.
    LD   A,C                            ; After the statement
    CP   3                              ; the line
    RET  C                              ; ends.
    JP   crlf                           ; Ended.

;@ROUTINE
; No hints: every operand's slot empty.

hClr: ; Clear the hints.
    LD   HL,hTab                        ; The slots.
    LD   B,15                           ; Three of five bytes.
.one: ; One byte.
    LD   (HL),0                         ; Zero.
    INC  HL                             ; Next.
    DJNZ .one                           ; All.
    RET                                 ; Return.

;@ROUTINE
; Print the labels at lsAt, globals then the scope's privates, moving the
; scope; then lsLim, the distance to the nearest stop above lsAt: the next
; label, the next region or the image's end; FFFFh when there is none.

lbls: ; The labels here.
    LD   HL,$FFFF                       ; No stop yet: nearly all room.
    LD   (lsLim),HL                     ; Kept.
    LD   HL,(lsAt)                      ; The globals at lsAt.
    CALL runFrst                        ; A run of them.
.glob: ; One.
    CALL runNext                        ; The next.
    JR   C,.above                       ; No more.
    CALL isLabel                        ; A label?
    JR   Z,.glob                        ; No: an equate.
    CALL lblLine                        ; Its line.
    LD   HL,(lsAt)                      ; The scope
    LD   (lsScope),HL                   ; is here now.
    JR   .glob                          ; Again.
.above: ; The next global label: from the first global past the run.
    LD   HL,(rnI)                       ; The run's end.
    DEC  HL                             ; That global.
.glbl: ; One.
    LD   DE,(hdN)                       ; Past the last?
    CALL cpHD                           ; Compare.
    JR   NC,.ends                       ; None.
    PUSH HL                             ; Keep it.
    CALL gPtr                           ; Its record.
    CALL isLabel                        ; A label?
    JR   NZ,.glim                       ; Yes.
    POP  HL                             ; The index.
    INC  HL                             ; The next.
    JR   .glbl                          ; Again.
.glim: ; Its value.
    CALL recVal                         ; It.
    CALL limTo                          ; Nearer?
    POP  HL                             ; Drop the index.
.ends: ; The image's end and the next region.
    LD   HL,(lsEnd)                     ; The end.
    CALL limTo                          ; Nearer?
    LD   HL,(lsReg)                     ; The next region:
    LD   DE,(rgEnd)                     ; is there
    CALL cpHD                           ; one?
    JR   NC,.priv                       ; No.
    INC  HL                             ; Its address,
    LD   A,(HL)                         ; low
    INC  HL                             ; and
    LD   H,(HL)                         ; high.
    LD   L,A                            ; Complete.
    CALL limTo                          ; Nearer?
.priv: ; The scope's private labels: here, or above as stops.
    LD   DE,(lsScope)                   ; The scope.
    CALL scGet                          ; Its privates.
    LD   IY,.pl                         ; Each.
    JP   pvEach                         ; Walked.
.pl: ; A label here, or a stop above.
    CALL isLabel                        ; A label?
    JR   Z,.on                          ; No.
    PUSH HL                             ; Keep the record.
    CALL recVal                         ; Its value.
    LD   DE,(lsAt)                      ; Here?
    CALL cpHD                           ; Compare.
    JR   NZ,.plim                       ; No: a stop, if above.
    POP  HL                             ; The record.
    CALL lblLine                        ; Its line.
    JR   .on                            ; On.
.plim: ; Above or below.
    CALL limTo                          ; Nearer?
    POP  HL                             ; The record.
.on: ; NZ: the walk goes on.
    OR   $FF                            ; So.
    RET                                 ; Return.

;@ROUTINE IN HL PRESERVES BC
; Print the record at HL as a label line.

lblLine: ; name:
    CALL nmPrint                        ; The name.
    LD   A,':'                          ; The colon.
    CALL putc                           ; Printed.
    JP   crlf                           ; Its line.

;@ROUTINE IN HL PRESERVES BC
; A stop at HL: lsLim becomes HL - lsAt when HL is above lsAt and nearer.

limTo: ; Nearer?
    LD   DE,(lsAt)                      ; The distance:
    OR   A                              ; HL
    SBC  HL,DE                          ; less lsAt.
    RET  C                              ; Below:
    RET  Z                              ; not a stop.
    LD   DE,(lsLim)                     ; Nearer than the nearest?
    CALL cpHD                           ; Compare.
    RET  NC                             ; No.
    LD   (lsLim),HL                     ; Yes.
    RET                                 ; Return.

;@ROUTINE
; An instruction at lsAt, or DB for bytes that are none or that would run
; past the limit.

stCode: ; Code.
    LD   HL,(lsAt)                      ; Decode
    LD   IX,decRec                      ; into the record.
    CALL TDECODE                        ; Its length in A, carry if none.
    JR   C,stDb1                        ; None.
    LD   E,A                            ; The length.
    LD   D,0                            ; As a word.
    LD   HL,(lsLim)                     ; Within the room?
    OR   A                              ; Compare:
    SBC  HL,DE                          ; carry when not.
    JR   C,stDb1                        ; It runs past.
    LD   A,(decRec+1)                   ; The mnemonic.
    LD   HL,mnTab                       ; Its name.
    CALL tabStr                         ; Printed; B its length.
    LD   A,(decRec+4)                   ; Operands?
    OR   A                              ; Test.
    JR   Z,.done                        ; None.
    LD   A,5                            ; Pad to four, then a space.
    SUB  B                              ; Spaces.
    JR   Z,.one                         ; At least
    JR   NC,.pad                        ; one:
.one: ; one for a long name.
    LD   A,1                            ; One.
.pad: ; Spaces.
    LD   B,A                            ; Their count.
    CALL spN                            ; Printed.
    LD   IX,decRec+5                    ; The first operand.
    LD   C,0                            ; Operand 0.
.op: ; One operand.
    LD   A,C                            ; The first?
    OR   A                              ; Test.
    LD   A,','                          ; A comma
    CALL NZ,putc                        ; between.
    PUSH BC                             ; Keep the count.
    CALL opPrint                        ; Printed.
    POP  BC                             ; The count.
    LD   DE,4                           ; The next operand.
    ADD  IX,DE                          ; There.
    INC  C                              ; Its number.
    LD   A,(decRec+4)                   ; All?
    CP   C                              ; Test.
    JR   NZ,.op                         ; No.
.done: ; Past it.
    LD   A,(decRec)                     ; The length.
    JR   stPast                         ; On.

;@ROUTINE
; DB of the one byte at lsAt.

stDb1: ; One byte.
    CALL sayDB                          ; DB, padded.
    LD   HL,(lsAt)                      ; The byte.
    LD   A,(HL)                         ; It.
    CALL hexA                           ; As $xx.
    LD   A,1                            ; One byte.

;@ROUTINE
; Print DB and its padding.

sayDB: ; DB.
    CALL say                            ; DB,
    DB   "DB   ",0                      ; padded.
    RET                                 ; Return.

;@ROUTINE IN A
; Move lsAt past A bytes.

stPast: ; On.
    LD   HL,(lsAt)                      ; The address.
    CALL addA                           ; Plus A.
    LD   (lsAt),HL                      ; Kept.
    RET                                 ; Return.

;@ROUTINE IN A
; Print A as $xx.

hexA: ; A byte in hex.
    PUSH AF                             ; Keep it.
    LD   A,'$'                          ; The prefix.
    CALL putc                           ; Printed.
    POP  AF                             ; The byte.
    JP   hex2                           ; Printed.

;@ROUTINE
; DB of up to 16 bytes from lsAt, within the room.

stBytes: ; Bytes.
    CALL sayDB                          ; DB, padded.
    LD   C,0                            ; Items printed.
.item: ; One byte.
    CALL dItem                          ; Its hints; a comma between.
    LD   HL,(lsAt)                      ; The byte,
    LD   A,(HL)                         ; as
    LD   (opRec+2),A                    ; an imm8
    XOR  A                              ; operand.
    LD   (opRec+3),A                    ; Its high byte.
    LD   A,2                            ; imm8.
    CALL dPrint                         ; Printed.
    LD   A,1                            ; One byte on.
    CALL dPast                          ; Room left, and fewer than 16?
    JR   NZ,.item                       ; Yes: another.
    RET                                 ; Done.

;@ROUTINE
; DW of up to 16 words from lsAt, within the room.

stWords: ; Words.
    CALL say                            ; DW,
    DB   "DW   ",0                      ; padded.
    LD   C,0                            ; Items printed.
.item: ; One word.
    CALL dItem                          ; Its hints; a comma between.
    LD   HL,(lsAt)                      ; The word,
    LD   A,(HL)                         ; as
    LD   (opRec+2),A                    ; an
    INC  HL                             ; imm16
    LD   A,(HL)                         ; operand.
    LD   (opRec+3),A                    ; Its high byte.
    LD   A,3                            ; imm16.
    CALL dPrint                         ; Printed.
    LD   A,2                            ; Two bytes on.
    CALL dPast                          ; Room left, and fewer than 16?
    RET  Z                              ; No.
    LD   HL,(lsLim)                     ; Room for a whole word?
    DEC  HL                             ; At least
    LD   A,H                            ; two
    OR   L                              ; bytes?
    JR   NZ,.item                       ; Yes: another.
    RET                                 ; Done.

;@ROUTINE IN C
; Before data item C: the entries at its address (the first's are taken),
; and a comma after the first.

dItem: ; An item's start.
    LD   A,C                            ; The first?
    OR   A                              ; Test.
    RET  Z                              ; Its entries are taken.
    LD   A,','                          ; A comma.
    CALL putc                           ; Printed.
    PUSH BC                             ; Keep the count.
    CALL hClr                           ; Its own hints.
    LD   HL,(lsAt)                      ; Its address.
    CALL gather                         ; Taken.
    POP  BC                             ; The count.
    RET                                 ; Return.

;@ROUTINE IN A,C PRESERVES C
; Print the data operand of kind A in opRec as operand 0.

dPrint: ; One item.
    LD   (opRec),A                      ; Its kind.
    PUSH BC                             ; Keep the count.
    LD   IX,opRec                       ; The operand.
    LD   C,0                            ; Operand 0.
    CALL opPrint                        ; Printed.
    POP  BC                             ; The count.
    RET                                 ; Return.

;@ROUTINE IN A,C OUT C,ZERO
; Move past an item of A bytes; NZ while there is room and fewer than 16
; items.

dPast: ; On.
    PUSH AF                             ; Keep the size.
    CALL stPast                         ; lsAt on.
    POP  AF                             ; The size.
    LD   HL,(lsLim)                     ; The room
    LD   E,A                            ; less
    LD   D,0                            ; the
    OR   A                              ; item's
    SBC  HL,DE                          ; size.
    LD   (lsLim),HL                     ; Kept.
    INC  C                              ; One more item.
    LD   A,H                            ; No room?
    OR   L                              ; Z when none.
    RET  Z                              ; Then stop.
    LD   A,C                            ; Sixteen?
    CP   16                             ; Z if so.
    RET                                 ; Return.

;@ROUTINE
; Text from lsAt: printable characters other than " and \ quoted, the
; rest as $xx, at most 48 bytes, within the room.

stText: ; Text.
    CALL sayDB                          ; DB, padded.
    LD   BC,0                           ; B quoting, C parts printed.
    LD   E,48                           ; At most 48 bytes.
.byte: ; One.
    PUSH DE                             ; Keep the count.
    PUSH BC                             ; And the state.
    LD   HL,(lsAt)                      ; Its entries:
    CALL gather                         ; comments only matter.
    POP  BC                             ; The state.
    LD   HL,(lsAt)                      ; The byte.
    LD   A,(HL)                         ; It.
    CP   ' '                            ; Printable?
    JR   C,.num                         ; No.
    CP   $7F                            ; Test.
    JR   NC,.num                        ; No.
    CP   '"'                            ; A quote
    JR   Z,.num                         ; is not.
    CP   $5C                            ; Nor a backslash.
    JR   Z,.num                         ; A number.
    INC  B                              ; Quoting already?
    DEC  B                              ; Test.
    JR   NZ,.char                       ; Yes.
    CALL .comma                         ; A comma after a part.
    LD   B,1                            ; Quoting now,
    CALL .quote                         ; with a quote.
.char: ; In the quotes.
    CALL putc                           ; Printed.
    JR   .on                            ; On.
.num: ; A number.
    CALL .close                         ; End any quotes.
    CALL .comma                         ; A comma after a part.
    CALL hexA                           ; $xx.
.on: ; The next byte.
    LD   A,1                            ; One on.
    CALL stPast                         ; Past it.
    POP  DE                             ; The count.
    LD   HL,(lsLim)                     ; The room,
    DEC  HL                             ; one less.
    LD   (lsLim),HL                     ; Kept.
    LD   A,H                            ; Any left?
    OR   L                              ; Test.
    JR   Z,.close                       ; No: end.
    DEC  E                              ; Forty-eight?
    JR   NZ,.byte                       ; No: another.
.close: ; End the quotes.
    INC  B                              ; Quoting?
    DEC  B                              ; Test.
    RET  Z                              ; No.
    LD   B,0                            ; Not now.
.quote: ; A quote, A kept.
    PUSH AF                             ; Keep A.
    LD   A,'"'                          ; The quote.
    CALL putc                           ; Printed.
    POP  AF                             ; Restore A.
    RET                                 ; Return.
.comma: ; A comma after the first part; the part counted.
    PUSH AF                             ; Keep A.
    LD   A,C                            ; The first?
    INC  C                              ; Counted.
    OR   A                              ; Test.
    JR   Z,.first                       ; No comma before it.
    LD   A,','                          ; The comma.
    CALL putc                           ; Printed.
.first: ; Done.
    POP  AF                             ; Restore A.
    RET                                 ; Return.
