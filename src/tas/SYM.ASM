; Symbols. A hash index leads to records in the heap, which comes down from the
; top of the TPA. A global record holds its name at its own length. A private's
; is a fixed block from a pool, reused once its scope has closed. An undefined
; symbol's value word heads a chain of pending references.

; ALLOCF takes a block from the free list whose head is at HL, or from the heap
; if the list is empty. Takes BC the block's size for that case. Returns HL.
ALLOCF:	LD	E,(HL)		; DE is the list's head.
	INC	HL
	LD	D,(HL)
	LD	A,D		; Zero head: the list is empty.
	OR	E
	JR	Z,ALLOC		; An empty list falls through to the heap.
	LD	A,(DE)		; Unlink the first block: its first word is
	DEC	HL		; the next one, which becomes the head.
	LD	(HL),A		; HL points back at the head's low byte.
	INC	DE
	LD	A,(DE)
	INC	HL
	LD	(HL),A		; The head word is rewritten in two steps.
	DEC	DE
	EX	DE,HL		; The block is returned in HL.
	RET

; ALLOC takes BC bytes from the heap. Returns HL at them. A heap that reaches
; the image goes to the window's hook, which keeps HL.
ALLOC:	LD	HL,(HEAPLO)	; The heap's low end moves down by BC.
	OR	A
	SBC	HL,BC
	LD	(HEAPLO),HL	; The new low end is the block itself.
	LD	A,(PTR+1)	; A page's margin, tested by page, is enough;
	INC	A		; the line's room check holds the rest back.
	CP	H
	JP	NC,FULLAL	; The window's hook keeps HL, so ALLOC returns.
	RET

; LOOKUP finds the name in NAMBUF, in the private list if PRIVF says so, else
; through the hash index, and makes a record if it is new. Returns HL at the
; record and A its flags.
LOOKUP:	LD	A,(NAMLEN)	; The key is the length less one, as a record
	DEC	A		; stores it. A long name's first byte has
	AND	FLLEN		; bit 7, so its key needs no meaning.
	LD	C,A
	LD	A,(PRIVF)	; A private name uses its own list.
	OR	A
	JR	NZ,LOOKP
	LD	A,(HASHV)	; A bucket from the hash, as a word's offset.
	AND	HASHMSK		; HASHMSK buckets on one page.
	ADD	A,A
	LD	L,A
	LD	H,HIGH(HASHT)	; A bucket is a word in a page-aligned table.
	LD	(BUCKET),HL	; Kept in case the record must be made.
.walk:	LD	A,(HL)		; HL at a link: the record it points to, or 0.
	INC	HL		; HL takes the next record's address.
	LD	H,(HL)
	LD	L,A
	OR	H		; A zero link ends the chain.
	JR	Z,.new
	CALL	NAMEEQ		; Z: this record is the name.
	JR	NZ,.walk
	JR	RECFLAG		; The caller wants the flags.
.new:	LD	A,(NAMLEN)	; A record is the fixed part and the name.
	ADD	A,RNAME
	LD	B,0		; B is 0: BC is the record's size.
	PUSH	BC		; The key is kept over ALLOC.
	LD	C,A
	CALL	ALLOC
	POP	BC		; C is the key again.
	EX	DE,HL		; The new record goes at the bucket's head:
	LD	HL,(BUCKET)	; its next is the old head.
	LD	A,(HL)
	LD	(DE),A
	LD	(HL),E
	INC	HL
	LD	A,(HL)		; The bucket's high byte comes through A.
	LD	(HL),D		; The bucket's high byte.
	INC	DE
	LD	(DE),A
	DEC	DE
	EX	DE,HL		; HL is the new record again.
	JR	RECFILL

; LOOKP does LOOKUP's work for a private name: a list walked in full, since a
; scope holds few names. A private name before any global label is an error.
LOOKP:	LD	A,(SCOPE)
	OR	A
	JP	Z,ERSCOP	; No global label yet: refused.
	LD	HL,(PRIVH)	; HL walks the scope's private list.
.walk:	LD	A,H
	OR	L		; A zero link ends the list.
	JR	Z,.new
	CALL	NAMEEQ		; Compares length, then characters.
	JR	Z,RECFLAG
	LD	A,(HL)
	INC	HL		; On to the next private record.
	LD	H,(HL)
	LD	L,A
	JR	.walk
.new:	PUSH	BC		; A new block, from the pool if one is free.
	LD	HL,VFREE
	LD	BC,PRIVSZ	; Blocks have room for the longest name.
	CALL	ALLOCF
	POP	BC		; C is the key again.
	LD	DE,(PRIVH)
	LD	(HL),E		; This block's next is the old head.
	INC	HL
	LD	(HL),D
	DEC	HL
	LD	A,D		; The first in a scope becomes the list's tail,
	OR	E		; and stays so, as later blocks go at the head.
	JR	NZ,.link
	LD	(PRIVT),HL
.link:	LD	(PRIVH),HL	; This block is the new head.
	LD	DE,(PUNDEF)	; It stays undefined until DEFINE sees it.
	INC	DE
	LD	(PUNDEF),DE
	LD	A,C		; Its flags mark it private until then.
	OR	FLPRIV
	LD	C,A

; RECFILL fills a new record at HL with key C: an empty pending chain and the
; name from NAMBUF. Goes on to return its flags.
RECFILL:
	PUSH	HL
	INC	HL
	INC	HL		; HL at the value word.
	XOR	A		; The value word starts at zero: no pending.
	LD	(HL),A
	INC	HL
	LD	(HL),A
	INC	HL
	LD	(HL),C		; Bit 7 clear: undefined.
	INC	HL
	EX	DE,HL
	LD	HL,NAMBUF	; The name is stored as it stands in NAMBUF.
	LD	A,(NAMLEN)
	LD	C,A
	LD	B,0
	LDIR
	POP	HL		; The record, back in HL.

; RECFLAG returns A, the flags of the record at HL. Keeps HL.
RECFLAG:
	PUSH	HL		; HL must come back unchanged.
	LD	DE,RFLAG
	ADD	HL,DE		; The flags sit at a fixed offset.
	LD	A,(HL)
	POP	HL		; HL is unchanged for the caller.
	RET

; NAMEEQ compares the record at HL with NAMBUF: Z if the same. C is the key,
; which screens out most records by length alone. Keeps HL and C.
NAMEEQ:	PUSH	HL
	LD	DE,RFLAG
	ADD	HL,DE
	LD	A,(HL)
	AND	FLLEN		; Name bits only: the rest change.
	CP	C
	JR	NZ,.out		; Different length or key: no match.
	LD	A,(NAMLEN)
	LD	B,A
	LD	DE,NAMBUF
.loop:	INC	HL
	LD	A,(DE)		; NAMBUF's next character.
	CP	(HL)		; Different character: no match.
	JR	NZ,.out
	INC	DE		; DE can pass NAMBUF for a long name.
	DJNZ	.loop
	XOR	A		; Z: every character matched.
.out:	POP	HL		; Z or NZ survives the POP.
	RET

; DEFINE gives the record at HL the value DE, top byte C, and patches every
; field waiting on it. B is the kind, with bit 7 set for a label. Defining a
; name twice is an error. A private name leaves the undefined count.
DEFINE:	LD	(DEFV),DE	; PATCH reads these for every pending entry.
	LD	A,C
	LD	(DEFX),A
	LD	A,B
	AND	3		; Bit 7 of B is not the kind: it marks a label.
	LD	(DEFK),A
	LD	DE,RFLAG	; HL moves to the flags.
	ADD	HL,DE
	LD	A,(HL)		; The flags are one byte past the value word.
	BIT	7,A
	JP	NZ,ERDUP	; A symbol has one definition.
	BIT	3,A		; Bit 3 of a new record marks a private.
	JR	Z,.global
	LD	DE,(PUNDEF)	; PUNDEF counts a scope's undefined privates.
	DEC	DE
	LD	(PUNDEF),DE
.global:
	AND	~FLPRIV&255	; From here bit 3 will mean a label.
	OR	FLDEF		; Defined, from now on.
	INC	C		; A nonzero top byte means a negative value.
	DEC	C		; C is 0 or FFh, the value's top byte.
	JR	Z,.pos
	OR	FLNEG
.pos:	BIT	7,B		; DOLABEL sets this; an equate does not.
	JR	Z,.equ
	OR	FLPRIV
.equ:	LD	E,A
	LD	A,(DEFK)	; The kind goes in bits 4-5.
	RLCA
	RLCA			; Four rotates put the kind in bits 4-5.
	RLCA
	RLCA
	OR	E		; The new flags are written once.
	LD	(HL),A
	DEC	HL		; Pick up the pending chain from the value
	LD	B,(HL)		; word, and leave the value there.
	LD	A,(DEFV+1)
	LD	(HL),A
	DEC	HL
	LD	C,(HL)		; The value word holds the chain's low byte.
	LD	A,(DEFV)
	LD	(HL),A
.chain:	LD	A,B		; BC walks the chain of pending references.
	OR	C
	RET	Z		; End of the chain: all fields are patched.
	PUSH	BC
	POP	IX		; IX addresses the pending entry.
	CALL	PATCHH		; The window's hook finds the field first.
	LD	C,(IX+PNEXT)
	LD	B,(IX+PNEXT+1)	; The next entry, before this one is reused.
	LD	HL,(PFREE)	; The block goes back on the free list.
	LD	(IX+PNEXT),L
	LD	(IX+PNEXT+1),H
	LD	(PFREE),IX	; It heads the free list.
	JR	.chain

; PATCH fills the field of the pending reference at IX from the symbol's value
; plus the addend, with each field kind's own range check. A failure is reported
; at the reference, not at the definition.
PATCH:	LD	A,(IX+PADD)	; Sign-extend the addend to 24 bits in D:E.
	LD	E,A		; E is the addend's low byte.
	RLCA
	SBC	A,A
	LD	D,A		; D is its sign, for both upper bytes.
	LD	HL,(DEFV)	; Add it to the symbol's value: C:HL.
	LD	A,L
	ADD	A,E
	LD	L,A		; Low byte of the sum.
	LD	A,H
	ADC	A,D		; Middle byte, with carry.
	LD	H,A
	LD	A,(DEFX)
	ADC	A,D		; Top byte, with carry.
	LD	C,A
	OR	A		; The sum must stay in the word range, as the
	JR	Z,.ok		; expression would have had to if known.
	INC	A		; Only FFh is a legal top byte otherwise.
	JR	NZ,.range
	BIT	7,H		; Then bit 15 must be set.
	JR	Z,.range
.ok:	LD	E,(IX+PADDR)	; The field's memory place.
	LD	D,(IX+PADDR+1)
	LD	A,(IX+PKIND)	; A chain of DEC A takes the field kind 1, 2,
	DEC	A		; 3, 4; A is then 1, 2 or 3 for kinds 5 to 7.
	JR	Z,.byte		; Kind 1: a range-checked byte.
	DEC	A
	JR	Z,.word		; Kind 2: a word.
	DEC	A
	JR	Z,.rel		; Kind 3: relative.
	DEC	A
	JR	Z,.disp		; Kind 4: an index displacement.
	CP	3		; Kind 7 is HIGH.
	JR	Z,.high
	LD	A,L		; Kinds 5 and 6 take the low byte.
.put:	LD	(DE),A		; The field gets its one byte.
.mark:	LD	A,(DEFK)	; Now a driver may need a mark for this field.
	LD	B,A		; The value's kind and the field's kind.
	LD	A,(IX+PKIND)
	JP	MARKF		; MARKF does nothing unless in a driver.
.byte:	LD	A,H		; Kind 1 must fit a byte exactly.
	OR	C
	JR	NZ,.range	; Above 255 or negative: refused.
	LD	A,L
	JR	.put
.word:	LD	A,L
	LD	(DE),A		; Words are little-endian in the image.
	INC	DE
	LD	A,H
	LD	(DE),A
	DEC	DE		; DE back at the field for the mark.
	JR	.mark
.high:	LD	A,H		; Bits 8 to 15.
	JR	.put
.disp:	LD	A,L		; Kind 4 is a signed byte, all 24 bits of it.
	RLCA
	SBC	A,A
	CP	H
	JR	NZ,.range	; The middle byte must be the sign.
	CP	C
	JR	NZ,.range	; The top byte too.
	LD	A,L
	JR	.put
.rel:	PUSH	DE		; Kind 3 is the distance from the byte after
	PUSH	HL		; the field; DE's field in memory becomes its
	LD	HL,(DELTA)	; address through DELTA.
	EX	DE,HL
	OR	A		; HL holds the field's address.
	SBC	HL,DE
	INC	HL		; One past the field.
	EX	DE,HL
	POP	HL
	OR	A
	SBC	HL,DE		; Distance from the end of the field.
	POP	DE
	LD	A,L		; The distance must be a signed byte.
	RLCA
	SBC	A,A
	CP	H
	LD	A,L		; Keeps Z of the compare.
	JR	Z,.put
	CALL	ATPLACE		; Out of range: report at the reference.
	JP	ERFAR
.range:	CALL	ATPLACE		; Out of range: report at the reference.
	JP	ERRNG

; ATPLACE points the error report at the pending reference IX: its file, line
; and column. LINEP goes to 0 so that ERRP is the column by itself.
ATPLACE:
	LD	L,(IX+PFILE)
	LD	H,(IX+PFILE+1)
	LD	(CURNAME),HL	; Errors will name this file,
	LD	L,(IX+PLINE)
	LD	H,(IX+PLINE+1)
	LD	(LINENO),HL	; this line,
	LD	L,(IX+PCOL)
	LD	H,0
	DEC	HL		; and this column, counted from one by ERROR.
	LD	(ERRP),HL
	LD	HL,0
	LD	(LINEP),HL	; LINEP of 0 means ERRP is the column alone.
	RET

; PENDV queues a field on a symbol. Takes A the field's kind, DE the field, HL
; the symbol, C the addend, B the column. The current file and line are stored
; too, so that an error at the patch can name this reference.
PENDV:	PUSH	HL
	PUSH	BC
	PUSH	DE
	PUSH	AF
	LD	HL,PFREE	; All the parts wait on the stack for the block.
	LD	BC,PENDSZ
	CALL	ALLOCF		; A block from the free list, or the heap.
	PUSH	HL
	POP	IY		; IY addresses the new entry.
	POP	AF
	LD	(IY+PKIND),A	; The kind decides how it is patched.
	POP	DE
	LD	(IY+PADDR),E
	LD	(IY+PADDR+1),D	; The field, as memory or address.
	POP	BC
	LD	(IY+PADD),C
	LD	(IY+PCOL),B	; Addend and column.
	LD	DE,(CURNAME)	; Pending entries carry the file's record.
	LD	(IY+PFILE),E
	LD	(IY+PFILE+1),D	; Its name, for errors at the patch.
	LD	DE,(LINENO)
	LD	(IY+PLINE),E
	LD	(IY+PLINE+1),D	; The line, for errors at the patch.
	POP	HL		; The symbol: its value word heads the chain.
	INC	HL
	INC	HL
	LD	E,(HL)		; The old chain head.
	LD	(IY+PNEXT),E
	INC	HL
	LD	D,(HL)
	LD	(IY+PNEXT+1),D	; The old head follows this entry.
	PUSH	IY		; The new entry becomes the head.
	POP	DE
	LD	(HL),D
	DEC	HL
	LD	(HL),E		; The chain's head word now names this entry.
	RET

; CLOSESC closes the private scope at a global label. A private still undefined
; is an error here, as in Atom. All the scope's blocks go to the free pool.
CLOSESC:
	LD	HL,(PUNDEF)
	LD	A,H
	OR	L		; Any undefined in this scope?
	JP	NZ,ERPRIV
	LD	HL,(PRIVH)
	LD	A,H		; An empty scope has nothing to free.
	OR	L
	RET	Z
	CALL	DBGPRIV		; The debug file gets the scope's symbols.
	LD	DE,(VFREE)	; Splice the whole list onto the free list:
	LD	HL,(PRIVT)	; the scope's first block is the list's tail.
	LD	(HL),E
	INC	HL		; The tail's next is the old free list.
	LD	(HL),D
	LD	HL,(PRIVH)
	LD	(VFREE),HL	; The scope's head heads the free list.
	LD	HL,0
	LD	(PRIVH),HL	; The scope is empty now.
	RET

; FINISH runs at the root file's end. Anything still undefined is an error at
; its first reference, the earliest symbol first as Atom reports it; otherwise
; the output is written.
FINISH:	LD	HL,(PUNDEF)
	LD	A,H
	OR	L		; Any private undefined at the end?
	JR	Z,.global
	LD	HL,(PRIVH)
.pw:	CALL	RECFLAG		; PUNDEF says there is one: find it.
	BIT	7,A
	JR	Z,ERUNDEF	; Report this one at its first reference.
	LD	A,(HL)
	INC	HL
	LD	H,(HL)
	LD	L,A		; On along the list.
	JR	.pw
.global:
	LD	HL,0		; earliest undefined is at the highest address.
	LD	(BUCKET),HL	; BUCKET now holds the highest undefined.
	LD	HL,HASHT
	LD	B,HASHMSK+1	; One count per bucket.
.bucket:
	PUSH	BC
	PUSH	HL		; The bucket's address is kept for the next.
.walk:	LD	A,(HL)
	INC	HL
	LD	H,(HL)
	LD	L,A
	OR	H		; A zero link ends this bucket.
	JR	Z,.nextb	; End of this bucket's chain.
	CALL	RECFLAG
	BIT	7,A
	JR	NZ,.walk	; Skip defined records.
	EX	DE,HL		; Is this one above the best so far?
	LD	HL,(BUCKET)
	OR	A
	SBC	HL,DE
	EX	DE,HL		; The record back in HL.
	JR	NC,.walk	; Not above the best: next.
	LD	(BUCKET),HL	; Above: this is now the best.
	JR	.walk
.nextb:	POP	HL
	INC	HL		; Next bucket, a word further.
	INC	HL
	POP	BC
	DJNZ	.bucket		; On through every bucket.
	LD	HL,(BUCKET)
	LD	A,H
	OR	L
	JP	Z,SEAL		; No undefined symbol: the output is next.

; ERUNDEF reports the undefined symbol at HL, at its first reference: chains
; grow at the head, so that is the chain's last entry.
ERUNDEF:
	LD	(UNDEFR),HL
	INC	HL
	INC	HL
	LD	E,(HL)		; The chain's head from the value word.
	INC	HL
	LD	D,(HL)
.tail:	PUSH	DE		; IX walks the chain.
	POP	IX
	LD	E,(IX+PNEXT)
	LD	D,(IX+PNEXT+1)
	LD	A,D
	OR	E		; A zero link is the first reference.
	JR	NZ,.tail	; Until an entry with no next.
	CALL	ATPLACE		; Point errors at that first reference.
	JP	ERUND
