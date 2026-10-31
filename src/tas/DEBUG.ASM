; The debug file, format 2, described in docs/format.md. Statements and regions
; are streamed to a work file as they are assembled, private groups as scopes
; close and part lengths as files end. At the end come the part names, the
; sorted globals and the header. The work file is renamed only with the output.

; DBGOPEN makes the work file NAME.$$D, NAME being the source's, and readies the
; stream. Called once the source has opened. Changes all registers but HL.
DBGOPEN:
	PUSH	HL
	LD	HL,FRAMES	; The root's drive and name.
	LD	DE,DBGFCB
	LD	BC,9		; Drive, then eight of name.
	LDIR
	LD	HL,TXTDBGW	; With the work file's type.
	LD	C,3		; The type's three.
	LDIR
	LD	DE,DBGFCB	; An old one left by a reset goes.
	LD	C,FBDEL
	CALL	BDOS
	LD	DE,DBGFCB
	LD	C,FBMAKE	; A fresh work file.
	CALL	BDOS
	INC	A		; FFh: the directory is full.
	JP	Z,ERDISK
	LD	HL,DBGBUF	; An empty buffer.
	LD	(DBGP),HL
	LD	A,$FF		; No region yet, and no part: the first
	LD	(DBGKIND),A	; byte starts one of each.
	LD	(DBGPART),A
	POP	HL		; The caller's place in the source.
	RET

TXTDBGW:
	DB	"$$D"
TXTDBG:
	DB	"DBG"

; DBGPUT adds A to the stream. A full record goes to the work file; DBGBUF ends
; page 0, so a low byte of zero shows when it is full. Keeps all registers but A
; and the flags.
DBGPUT:	PUSH	HL
	LD	HL,(DBGP)	; The next free byte.
	LD	(HL),A
	INC	L
	LD	(DBGP),HL	; Its successor.
	LD	A,L		; 128 bytes held?
	OR	A
	POP	HL
	RET	NZ
	PUSH	HL		; All registers survive the write.
	PUSH	DE
	PUSH	BC
	LD	DE,DBGBUF
	LD	(DBGP),DE	; The buffer starts again.
	LD	C,FBDMA
	CALL	WBDOS		; The record is sent from the buffer's start.
	LD	DE,DBGFCB
	LD	C,FBWRITE	; Sequential, after the last record.
	CALL	WBDOS
	OR	A		; Non-zero: the disk is full.
	JP	NZ,ERDISK
	LD	HL,(DBGRECS)	; Counted, for the header.
	INC	HL
	LD	(DBGRECS),HL
	POP	BC		; The caller's registers come back.
	POP	DE
	POP	HL
	RET

; DBGWORD adds the word HL to the stream, low byte first. Keeps HL.
DBGWORD:
	LD	A,L		; The low byte first.
	CALL	DBGPUT
	LD	A,H		; And the high byte, by a tail call.
	JR	DBGPUT

; DBGTAG adds a tagged entry's opening: 00h, then the tag in A.
DBGTAG:	PUSH	AF		; The tag waits for the zero.
	XOR	A		; The opening zero.
	CALL	DBGPUT
	POP	AF
	JR	DBGPUT		; Sent by a tail call.

; DBGITEM records that bytes of kind A are about to be emitted at the cursor. A
; new kind, or a break in the addresses, starts a region, and the first bytes of
; a line start a statement. Keeps BC, DE and HL.
DBGITEM:
	PUSH	HL		; The caller's registers are saved.
	PUSH	DE
	PUSH	BC
	LD	HL,DBGKIND
	CP	(HL)		; The same kind, going on from the last?
	LD	(HL),A
	PUSH	AF		; The answer waits; HERE changes the flags.
	CALL	HERE
	EX	DE,HL		; HL is the address of the first byte.
	POP	AF
	JR	Z,.state
	ADD	A,$20		; Tag 20h + kind, then the address.
	CALL	DBGTAG
	CALL	DBGWORD
.state:	LD	A,(DBGDONE)	; This line has its statement already?
	OR	A
	JR	NZ,.out
	INC	A		; Now it will have.
	LD	(DBGDONE),A
	CALL	DBGSTMT
.out:	POP	BC		; Each saved register comes back.
	POP	DE
	POP	HL
	RET

; DBGSTMT writes a statement at address HL, for the current line: one byte if
; address and line each move by 1 to 15, longer if not, and an entry of its own
; if the part has changed. Changes all registers.
DBGSTMT:
	LD	DE,(DBGADDR)	; The step from the last statement's address.
	LD	(DBGADDR),HL	; The next step counts from this one.
	OR	A
	SBC	HL,DE		; The difference, in HL.
	EX	DE,HL		; NIBBLE takes it in DE.
	CALL	NIBBLE		; A is the step, or 0 if it does not fit.
	ADD	A,A		; It makes the byte's high half.
	ADD	A,A
	ADD	A,A
	ADD	A,A
	LD	C,A
	LD	HL,(LINENO)	; The same for the line.
	LD	DE,(DBGLINE)
	LD	(DBGLINE),HL
	OR	A
	SBC	HL,DE		; The line's step this time.
	EX	DE,HL
	CALL	NIBBLE		; A is that step, or 0.
	LD	B,A		; The low half, kept apart for the test below.
	LD	HL,(CURNAME)	; This file's part number, in its record.
	INC	HL		; Past the record's link and state.
	INC	HL
	INC	HL
	LD	E,(HL)
	LD	A,(DBGPART)	; The part of the last statement.
	CP	E		; A change of part has its own form.
	JR	NZ,.part
	LD	A,B		; The statement byte, both halves.
	OR	C
	JR	Z,.tag		; Neither fits: the tagged form.
	CALL	DBGPUT		; The byte itself.
	LD	HL,(DBGADDR)	; An address that did not fit follows.
	INC	C		; A zero high half means no address fitted.
	DEC	C
	CALL	Z,DBGWORD
	LD	HL,(DBGLINE)	; So does a line that did not fit.
	INC	B		; A zero low half means no line fitted.
	DEC	B
	CALL	Z,DBGWORD
	RET
.part:	LD	A,E		; Tag 10h carries part, address and line.
	LD	(DBGPART),A
	LD	A,$10
	CALL	DBGTAG		; The tag's opening.
	LD	A,(DBGPART)	; Then the part's number.
	CALL	DBGPUT
	JR	.both		; The address and line are the common tail.
.tag:	LD	A,$01		; Tag 01h carries address and line.
	CALL	DBGTAG		; The tag's opening.
.both:	LD	HL,(DBGADDR)
	CALL	DBGWORD		; The address, in full.
	LD	HL,(DBGLINE)	; The line, in full.
	JP	DBGWORD

; NIBBLE tests the step DE: A is its value if it is from 1 to 15, otherwise 0.
NIBBLE:	LD	A,D		; A high byte puts it out of reach,
	OR	A
	LD	A,0		; LD leaves the flags: NZ still means too far.
	RET	NZ
	LD	A,E		; as does a low byte above 15.
	CP	16		; 16 and above do not fit.
	RET	C
	XOR	A		; Zero steps and long ones both give 0.
	RET

; DBGSYM adds an 8-byte symbol record for the record at HL, its name packed in
; RADIX-40. Takes A the format's flags, bit 7 for a private. Keeps HL.
DBGSYM:	PUSH	HL
	LD	DE,RFLAG	; The flags and name follow the value.
	ADD	HL,DE		; HL at the flags byte.
	LD	C,(HL)
	OR	$40		; The format's "defined" bit.
	BIT	6,C		; A negative equate has bit 5.
	JR	Z,.pos
	OR	$20
.pos:	BIT	3,C		; DEFINE left this bit for a label.
	JR	Z,.equ
	OR	$10
.equ:	LD	(DBGFLG),A
	LD	A,C		; B counts the name's characters.
	AND	FLLEN		; Length less one is held in the flags.
	INC	A		; Now the true length.
	LD	B,A
	LD	C,3		; Three characters in each of two words,
	CALL	.word
	LD	C,3		; Three more for the second word,
	CALL	.word
	LD	C,2		; and two in the third.
	CALL	.pack
	LD	A,E		; Its high bits share a byte with the flags.
	CALL	DBGPUT
	LD	A,(DBGFLG)	; The record's flags byte.
	OR	D		; With bits 2 to 0 from the word.
	CALL	DBGPUT
	POP	HL		; The value comes last.
	PUSH	HL
	INC	HL		; Past the link to the value.
	INC	HL
	LD	A,(HL)		; Its low byte.
	INC	HL
	LD	H,(HL)		; Its high byte, in H.
	LD	L,A
	CALL	DBGWORD		; Two bytes of value end the record.
	POP	HL		; The caller's record again.
	RET
.word:	CALL	.pack		; A word goes straight out.
	EX	DE,HL
	CALL	DBGWORD		; Sent, keeping the name's place in HL.
	EX	DE,HL		; HL at the name again.
	RET
.pack:	LD	DE,0		; DE becomes C characters in base 40.
.char:	PUSH	HL
	LD	H,D		; Forty times what is there:
	LD	L,E		; five times,
	ADD	HL,HL		; Twice, then four times.
	ADD	HL,HL
	ADD	HL,DE		; Five times: HL plus the old DE.
	ADD	HL,HL		; then eight times that.
	ADD	HL,HL
	ADD	HL,HL
	EX	DE,HL		; DE holds the product.
	POP	HL		; The place in the name returns.
	XOR	A		; Past the name, the pad is 0.
	INC	B		; Are any characters left?
	DEC	B
	JR	Z,.add
	DEC	B		; One fewer now.
	INC	HL		; HL starts at the flags, before the name.
	LD	A,(HL)
	SUB	'A'-1		; Letters are 1 to 26,
	JR	C,.digit
	CP	27
	JR	C,.add
	LD	A,37		; underscore is 37,
	JR	.add
.digit:	ADD	A,$2B		; and digits 27 to 36.
.add:	ADD	A,E		; In with the word so far.
	LD	E,A
	JR	NC,.nc
	INC	D
.nc:	DEC	C		; The word's next character.
	JR	NZ,.char
	RET

; DBGPRIV writes the private group of the scope closing: a count, then a record
; for each. Called only with at least one private. Changes all registers.
DBGPRIV:
	LD	A,$30		; The group's tag.
	CALL	DBGTAG
	LD	HL,(PRIVH)	; Count along the list.
	LD	DE,0
.cnt:	INC	DE
	LD	A,(HL)		; The record's link, low byte.
	INC	HL
	LD	H,(HL)		; And its high byte.
	LD	L,A		; HL at the next record.
	OR	H		; A zero link ends the scope's list?
	JR	NZ,.cnt
	EX	DE,HL
	CALL	DBGWORD		; The count first.
	LD	HL,(PRIVH)
.rec:	LD	A,$80		; The format's private bit.
	CALL	DBGSYM
	LD	A,(HL)		; The next private.
	INC	HL		; Its link, high byte.
	LD	H,(HL)		; HL at the next record.
	LD	L,A
	OR	H		; A zero link ends the group.
	JR	NZ,.rec
	RET

; DBGLEN writes a file's length, up to its first ^Z, as the file ends. The ^Z is
; found afresh in the window, since a comment's search can pass one. Takes the
; file's place from RECS and the window. Changes all registers.
DBGLEN:	LD	A,$60
	CALL	DBGTAG		; The tag of a part's length.
	LD	HL,(CURNAME)	; This file's number is in its record.
	INC	HL
	INC	HL
	INC	HL
	LD	A,(HL)
	CALL	DBGPUT		; The part's number.
	LD	HL,WBUF		; The first ^Z; the sentinel stops the search.
	LD	A,EOFCH		; What CPIR looks for.
	LD	BC,0		; A count that cannot run out first.
	CPIR
	DEC	HL		; HL is at it.
	EX	DE,HL
	LD	HL,(WEND)	; The window's bytes past it, or none if
	OR	A		; that was the sentinel.
	SBC	HL,DE		; Bytes from the ^Z to the window's end.
	JR	NC,.in
	LD	HL,0
.in:	EX	DE,HL
	LD	HL,(RECS)	; A:HL becomes RECS*128: the file so far.
	XOR	A		; A collects the bit shifted out.
	SRL	H
	RR	L
	RRA			; Bit 0 of RECS lands in bit 7.
	LD	C,H		; The top byte.
	LD	H,L		; The middle byte.
	LD	L,A		; The low byte.
	OR	A
	SBC	HL,DE		; Less what lies past the end of text.
	LD	A,C
	SBC	A,0
	LD	C,A
	CALL	DBGWORD		; Three bytes, low first.
	LD	A,C
	JP	DBGPUT

; SEAL ends the source. The last private group, the part names and the end entry
; finish the stream. The image's sum and end are taken now, before a driver's
; bytes change. Goes on to the output.
SEAL:	LD	HL,(PRIVH)	; The last scope's privates, if any.
	LD	A,H
	OR	L
	CALL	NZ,DBGPRIV	; Written while the scope's list is still whole.
	LD	A,$50		; The parts, by number.
	CALL	DBGTAG
	LD	A,(NPARTS)	; The number of names to come.
	CALL	DBGPUT
	LD	HL,(NAMEL)	; Newest first: turn the list round.
	LD	DE,0		; The new list starts empty.
.turn:	LD	C,(HL)		; The next file.
	INC	HL		; Link's high byte; BC keeps the old link.
	LD	B,(HL)
	LD	(HL),D		; This file's link goes backward.
	DEC	HL
	LD	(HL),E
	EX	DE,HL
	LD	H,B		; On to the next file.
	LD	L,C
	LD	A,H		; A zero link ends the old list.
	OR	L
	JR	NZ,.turn
	EX	DE,HL		; HL is the root now.
.part:	PUSH	HL
	LD	DE,NNAME	; Eleven bytes of name and type.
	ADD	HL,DE		; HL at the name.
	LD	B,11
.nm:	LD	A,(HL)
	CALL	DBGPUT
	INC	HL
	DJNZ	.nm		; All eleven.
	POP	HL		; The record's start again.
	LD	A,(HL)		; The next file along.
	INC	HL
	LD	H,(HL)		; Its high byte.
	LD	L,A		; HL at the next file.
	OR	H		; A zero link ends the list.
	JR	NZ,.part	; Round for the next name.
	LD	A,$FF		; The end entry.
	CALL	DBGTAG
	CALL	DBGPAD		; The globals start on a record.
	LD	HL,(DBGRECS)	; The header records which one.
	LD	(DBGGREC),HL
	CALL	HERE		; The image's end, exclusive.
	LD	(DBGENDA),DE
	LD	HL,(PTR)	; Sum what is still in memory; a slide has
	LD	DE,(IMGBASE)	; summed the rest.
	OR	A
	SBC	HL,DE		; HL is the bytes the window still holds.
	LD	B,H		; BC counts them for SUMIMG.
	LD	C,L
	CALL	SUMIMG		; The sum is whole now.
	JP	OUTHOOK		; A driver's work comes next, then the output.

; SUMIMG adds BC bytes at DE to the image's sum. Keeps nothing but the sum.
SUMIMG:	LD	HL,(DBGSUM)
.loop:	LD	A,B
	OR	C
	JR	Z,.end		; BC at zero: all bytes are in.
	LD	A,(DE)		; The next byte of the image.
	ADD	A,L		; Into the low half of the sum.
	LD	L,A
	JR	NC,.nc		; The carry reaches the high half.
	INC	H
.nc:	INC	DE
	DEC	BC
	JR	.loop
.end:	LD	(DBGSUM),HL	; The sum is kept.
	RET

; SUMAT adds the byte at HL to the image's sum: for a field patched in the file.
; Keeps HL.
SUMAT:	PUSH	HL
	LD	E,(HL)		; The byte, widened to a word.
	LD	D,0
	LD	HL,(DBGSUM)
	ADD	HL,DE
	LD	(DBGSUM),HL	; The sum is kept.
	POP	HL
	RET

; DBGPAD fills the current record with zeros.
DBGPAD:	LD	A,(DBGP)	; The buffer's start shows it empty.
	CP	DBGBUF&255
	RET	Z		; An empty buffer needs nothing.
	XOR	A		; A zero byte.
	CALL	DBGPUT		; DBGPUT writes the record when it fills.
	JR	DBGPAD		; Until the buffer is empty again.

; DBGGLOB finishes the file: the globals sorted by value, then the header, then
; the close. Runs after a driver's labels are read, since it relinks the
; symbols. Changes all registers.
DBGGLOB:
	LD	HL,HASHT	; Every chain of the hash index.
	LD	B,HASHMSK+1	; Each bucket is a word.
.bkt:	PUSH	BC		; The count survives the walk.
	LD	E,(HL)		; DE is the bucket's first record.
	INC	HL
	LD	D,(HL)
	INC	HL
	PUSH	HL		; The bucket's place survives too.
.rec:	LD	A,D		; A zero link ends the chain.
	OR	E
	JR	Z,.next		; On to the next bucket.
	PUSH	DE
	LD	HL,RFLAG	; A name never defined stays out of the file,
	ADD	HL,DE		; as a driver's absent DEPS would be.
	LD	A,(HL)
	CPL			; Bit 7 set now means undefined.
	INC	HL		; So does a long name, by its first byte.
	OR	(HL)
	POP	HL		; HL is this record.
	LD	E,(HL)		; The next record, before the link changes.
	INC	HL
	LD	D,(HL)		; Its high byte.
	DEC	HL		; HL at the record's start.
	OR	A		; The sign flag shows bit 7.
	JP	M,.rec		; Left out: on to the next record.
	PUSH	DE
	LD	DE,(DBGNGL)	; A global counted,
	INC	DE
	LD	(DBGNGL),DE
	CALL	BINADD		; and sorted.
	POP	DE		; The chain goes on from DE.
	JR	.rec
.next:	POP	HL		; The bucket's place returns.
	POP	BC		; The bucket count returns.
	DJNZ	.bkt		; Until no bucket is left.
	LD	HL,SBINS	; Merge the bins together.
	LD	DE,0		; An empty list to merge into.
	LD	B,SBINCNT
.all:	PUSH	BC		; The count survives the merge.
	LD	C,(HL)		; This bin's list, perhaps empty.
	INC	HL
	LD	B,(HL)
	INC	HL
	PUSH	HL		; The bin's place survives.
	LD	H,B
	LD	L,C		; HL is that list.
	CALL	MERGE
	EX	DE,HL		; DE is the list so far.
	POP	HL		; The bin's place returns.
	POP	BC		; The bin count returns.
	DJNZ	.all		; Every bin in turn.
	EX	DE,HL		; HL is the whole list, by value.
.out:	LD	A,H		; A zero link ends the list.
	OR	L
	JR	Z,.head
	XOR	A		; A global has no private bit.
	CALL	DBGSYM
	LD	A,(HL)		; Follow the link.
	INC	HL
	LD	H,(HL)		; Its high byte.
	LD	L,A		; HL at the next global.
	JR	.out		; Round for the next.
.head:	CALL	DBGPAD		; The header starts a record of its own.
	LD	HL,TXTTDBG	; Signature, version 2, flags 0.
	LD	B,6		; Six bytes in all.
.sig:	LD	A,(HL)
	CALL	DBGPUT		; Sent one at a time.
	INC	HL
	DJNZ	.sig		; Round for the next byte.
	LD	HL,(IMGBASE)	; The image's first address, as OUTPUT
	LD	DE,(DELTA)	; takes it.
	OR	A
	SBC	HL,DE		; The window's base less the delta.
	CALL	DBGWORD		; Header word: first.
	LD	HL,(DBGENDA)	; The address SEAL recorded.
	CALL	DBGWORD		; Header word: end.
	LD	HL,(DBGSUM)	; The sum SEAL completed.
	CALL	DBGWORD		; Header word: sum.
	LD	HL,(DBGGREC)	; Where the globals started.
	CALL	DBGWORD		; Header word: globals record.
	LD	HL,(DBGNGL)	; How many went out.
	CALL	DBGWORD		; Header word: count.
	CALL	DBGPAD		; Zeros to the file's end.
	LD	DE,DBGFCB
	LD	C,FBCLOSE	; The close puts the directory right.
	CALL	BDOS		; It answers in A.
	INC	A		; FFh: the close failed.
	JP	Z,ERDISK
	RET

TXTTDBG:
	DB	"TDBG",2,0

; DBGSHIP renames the work file to NAME.DBG once the output is in place.
DBGSHIP:
	LD	HL,DBGFCB	; A rename FCB has the new name at offset 16.
	LD	DE,DBGFCB+16
	LD	BC,9		; Drive and eight of name.
	LDIR
	LD	HL,TXTDBG
	LD	C,3		; The type's three.
	LDIR
	LD	DE,DBGFCB+16	; An earlier NAME.DBG goes only now.
	LD	C,FBDEL
	CALL	BDOS
	LD	DE,DBGFCB
	LD	C,FBREN		; Old name first, new name at offset 16.
	JP	BDOS		; The final name is on the disk.

; BINADD merges the one record at HL into the sort's bins, where bin n holds a
; sorted list of 2^n records or nothing: the same steps as adding 1 to a binary
; count, each carry being a merge. Changes all registers.
BINADD:	LD	(HL),0		; A list of one.
	INC	HL		; The link's high byte too.
	LD	(HL),0
	DEC	HL		; HL at the record again.
	EX	DE,HL		; DE is the carry.
	LD	HL,SBINS	; HL at bin 0.
.bin:	LD	A,(HL)		; This bin's list.
	INC	HL		; Both bytes of the head: zero is empty.
	OR	(HL)
	JR	Z,.put		; Empty: the carry stops here.
	LD	A,(HL)		; Fetch it,
	LD	(HL),0		; emptying the bin.
	DEC	HL		; Down to the link's low byte.
	LD	C,(HL)		; C is its low byte.
	LD	(HL),0		; And that byte is cleared too.
	PUSH	HL		; The bin's place survives the merge.
	LD	H,A		; HL is the bin's list.
	LD	L,C
	CALL	MERGE		; Merged with the carry, it is the carry.
	EX	DE,HL		; DE is the carry.
	POP	HL		; The bin's place returns.
	INC	HL		; On to the next bin.
	INC	HL
	JR	.bin
.put:	LD	(HL),D		; The carry settles in this bin.
	DEC	HL
	LD	(HL),E		; Low byte too.
	RET

; MERGE merges the sorted lists at HL and DE by unsigned value, either of which
; may be empty. Returns HL at the result. It works through the links alone, so
; sorting needs no memory but the bins. Changes A, BC and DE.
MERGE:	LD	BC,MHEAD	; MHEAD acts as a link before the first.
	LD	(MTAIL),BC	; The first record links in there.
.loop:	LD	A,H
	OR	L		; A zero head: empty.
	JR	Z,.deres	; HL's list has run out.
	LD	A,D
	OR	E		; A zero head: empty.
	JR	Z,.link		; So has DE's: both end the same way.
	PUSH	HL		; Both places survive the compare.
	PUSH	DE
	INC	HL		; BC takes the value of HL's first record.
	INC	HL		; Past the link.
	LD	C,(HL)
	INC	HL		; Value's low byte, then the high.
	LD	B,(HL)
	EX	DE,HL		; HL takes the value of DE's.
	INC	HL
	INC	HL		; Past the link.
	LD	A,(HL)
	INC	HL		; Value's low byte.
	LD	H,(HL)
	LD	L,A		; HL is its value.
	OR	A		; Carry if DE's first is the smaller.
	SBC	HL,BC
	POP	DE		; The two heads come back.
	POP	HL
	JR	NC,.take
	EX	DE,HL		; The list to take from is always HL.
.take:	CALL	.tie		; The chosen record joins the result.
	LD	(MTAIL),HL	; Its link is where the next one goes.
	LD	A,(HL)		; HL moves along its list.
	INC	HL
	LD	H,(HL)		; Its high byte.
	LD	L,A		; HL at its next record.
	JR	.loop		; Round until a list runs out.
.deres:	EX	DE,HL		; What is left of the other list.
.link:	CALL	.tie		; The rest joins the result whole.
	LD	HL,(MHEAD)	; The whole list.
	RET
.tie:	LD	BC,(MTAIL)	; Link the result's last record to HL.
	LD	A,L
	LD	(BC),A
	INC	BC		; The other byte of the link.
	LD	A,H
	LD	(BC),A
	RET
