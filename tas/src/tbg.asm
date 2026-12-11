; The program file, version 3, described
; in docs/tbg3.md: the statements as TAS
; reads them, then the privates and the
; index from a spool file, then the
; names and their values, then the
; header. Comments go in only with /C on
; the command line.

; tbgArgs looks for /C in the command
; tail, before the first record
; overwrites it. Changes A, B and HL.

tbgArgs:
  ld hl,DEFDMA   ; The tail's length.
  ld b,(hl)

.next:
  ld a,b         ; Past the tail: no /C.
  or a
  ret z
  dec b
  inc hl
  ld a,(hl)
  cp '/'
  jr nz,.next
  inc hl         ; The letter after it.
  ld a,(hl)
  dec hl
  and $DF        ; Either case.
  cp 'C'
  jr nz,.next
  ld a,$FF       ; Comments go in.
  ld (TBGC),a
  ret

; fcb2Q answers Z when the command names
; no output: its second name is blank,
; or is the option.

fcb2Q:
  ld a,(FCB2+1)
  cp '/'
  ret z
  cp ' '
  ret

; tbgOpen makes the spool NAME.$$S
; beside the work file, and starts the
; statements with the source's own
; record. Called after dbgOpen. Keeps
; HL.

tbgOpen:
  push hl
  ld hl,DBGFCB   ; The work file's drive
                 ; and name.
  ld de,SPLFCB
  ld bc,TxtSpl
  call namTyp
  call splNew
  ld hl,SPLBUF   ; An empty buffer.
  ld (SPLP),hl
  ld a,32        ; A checkpoint at the
                 ; first statement.
  ld (SINCE),a
  ld a,$FF       ; No comment goes on.
  ld (UNDER),a
  ld hl,HDBUF
  ld (HDP),hl
  ld a,1         ; The source is file 0.
  ld (FILEN),a

; Its name, from its FCB.

  ld hl,FLDBUF+2
  ld de,FRAMES+1
  ld b,8
  call .part
  ld (hl),'.'
  inc hl
  ld de,FRAMES+9
  ld b,3
  call .part
  ld (FLDP),hl
  ld de,FLDBUF+2
  or a
  sbc hl,de
  ld a,l         ; The name's count.
  ld (FLDBUF+1),a
  xor a          ; File 0.
  ld (FLDBUF),a
  call fdByte    ; No path.
  call tsIncR
  pop hl
  ret

; Up to B bytes of FCB name at DE to HL,
; blanks dropped.

.part:
  ld a,(de)
  inc de
  and $7F
  cp ' '
  jr z,.skip
  ld (hl),a
  inc hl

.skip:
  djnz .part
  ret

TxtSpl:
  DB "$$S"

; splNew deletes any old spool and makes
; it afresh.

splNew:
  ld de,SPLFCB
  ld c,FBDEL
  call BDOS
  call splClr
  ld de,SPLFCB
  ld c,FBMAKE
  call BDOS
  inc a          ; FFh: the directory is
                 ; full.
  jp z,erDisk
  ret

; splClr zeros the spool FCB past its
; name, for a fresh open.

splClr:
  ld hl,SPLFCB+12
  ld b,36-12

.zero:
  ld (hl),0
  inc hl
  djnz .zero
  ret

; splPut adds A to the spool. Keeps all
; registers but A and the flags.

splPut:
  push hl
  ld hl,(SPLP)
  ld (hl),a
  inc hl
  ld (SPLP),hl
  ld a,l         ; 128 bytes held?
  cp LOW(SPLBUF+128)
  pop hl
  ret nz
  push hl
  push de
  push bc
  ld de,SPLBUF
  ld (SPLP),de
  ld c,FBDMA
  call wBdos
  ld de,SPLFCB
  ld c,FBWRITE
  call wBdos
  or a           ; Non-zero: the disk is
                 ; full.
  jp nz,erDisk
  pop bc
  pop de
  pop hl
  ret

; spl16 adds the tag in A, then 16 bytes
; from HL, to the spool. Keeps DE and
; BC.

spl16:
  call splPut
  push bc
  ld b,16

.byte:
  ld a,(hl)
  call splPut
  inc hl
  djnz .byte
  pop bc
  ret

; tPut adds A to the statements and
; counts it. Keeps all registers but A
; and the flags.

tPut:
  push hl
  ld hl,TPOS
  inc (hl)
  jr nz,.put
  inc hl
  inc (hl)
  jr nz,.put
  inc hl
  inc (hl)

.put:
  pop hl
  jp dbgPut

; hdByte adds A to the record's head;
; hdWord adds HL. Both keep all
; registers but A.

hdWord:
  ld a,l
  call hdByte
  ld a,h

hdByte:
  push hl
  ld hl,(HDP)
  ld (hl),a
  inc hl
  ld (HDP),hl
  pop hl
  ret

; hdCount adds the count HL to the head:
; a byte, or 255 and a word.

hdCount:
  ld a,h
  or a
  jr nz,.big
  ld a,l
  cp 255
  jr nz,hdByte

.big:
  ld a,255
  call hdByte
  jr hdWord

; fdByte adds A to the record's fields;
; fdWord adds HL. Both keep all
; registers but A.

fdWord:
  ld a,l
  call fdByte
  ld a,h

fdByte:
  push hl
  ld hl,(FLDP)
  ld (hl),a
  inc hl
  ld (FLDP),hl
  pop hl
  ret

; fdText adds the text from HL to DE,
; less than 255 bytes, to the fields
; with its count. Changes A, B and HL.

fdText:
  push de
  ex de,hl
  or a
  sbc hl,de      ; L: its length.
  ld a,l
  ld b,l
  call fdByte
  ex de,hl       ; HL at the text.
  pop de
  inc b
  jr .next

.char:
  ld a,(hl)
  call fdByte
  inc hl

.next:
  djnz .char
  ret

; tsText ends the record with the text
; from HL to DE, at most 240 bytes; the
; rest goes in records of its own, each
; as long. Changes all registers.

tsText:
  push de        ; The text's end.

.part:
  pop de
  push de
  ex de,hl
  or a
  sbc hl,de      ; HL: what is left.
  ld bc,241
  sbc hl,bc
  jr c,.last
  ld hl,240
  add hl,de
  ex de,hl
  call fdText    ; HL past the part.
  push hl
  call tsRec
  ld a,18        ; The text goes on.
  call hdByte
  xor a
  call hdByte
  pop hl
  jr .part

.last:
  ex de,hl
  pop de
  call fdText
  jp tsRec

; tsRec writes a record, its length then
; the head from HDBUF and the fields
; from FLDBUF; then both are empty.
; Changes all registers.

tsRec:
  ld hl,(HDP)
  ld de,HDBUF
  or a
  sbc hl,de
  ld b,l         ; B: the head's bytes.
  ld hl,(FLDP)
  ld de,FLDBUF
  or a
  sbc hl,de      ; HL: the fields'.
  push hl
  ld e,b
  ld d,0
  add hl,de      ; HL: the body's.
  ld a,h
  or a
  jr nz,.long
  ld a,l
  cp 255
  jr nc,.long
  inc a          ; Its length, this byte
                 ; too.
  call tPut
  jr .head

.long:
  xor a          ; 0, then a word.
  call tPut
  inc hl
  inc hl
  inc hl
  ld a,l
  call tPut
  ld a,h
  call tPut

.head:
  ld hl,HDBUF

.hd:
  ld a,(hl)
  call tPut
  inc hl
  djnz .hd
  pop bc         ; The fields' bytes.
  ld hl,FLDBUF

.fd:
  ld a,b
  or c
  jr z,.done
  ld a,(hl)
  call tPut
  inc hl
  dec bc
  jr .fd

.done:
  ld hl,FLDBUF   ; Both start again.
  ld (FLDP),hl
  ld hl,HDBUF
  ld (HDP),hl
  ret

; tsMark notes that the next line's
; records start here, after a record
; that is no comment.

tsMark:
  ld hl,(TPOS)
  ld (LSTART),hl
  ld a,(TPOS+2)
  ld (LSTART+2),a
  ret

; tsLine0 starts a line, HL at its first
; character past blanks. Keeps all
; registers.

tsLine0:
  push af
  ld (LINEB),hl
  xor a
  ld (LINEF),a
  ld (PCTL),a
  pop af

; tsNext starts a statement, on a line
; or after \. Keeps all registers.

tsNext:
  push hl
  push de
  call here      ; The address it starts
                 ; at.
  ld (STA),de
  ld hl,0        ; No name defined yet.
  ld (DEFR),hl
  ld hl,FLDBUF
  ld (FLDP),hl
  pop de
  pop hl
  ret

; tsName notes the line's first name,
; which a label or equate defines. Keeps
; all registers.

tsName:
  push hl
  ld hl,(NAMEAT)
  ld (DEFSP),hl
  pop hl
  ret

; tsOp takes the statement's operation,
; DE at its entry in the table. A label
; beside an instruction, or a directive
; other than data, goes first in a
; record of its own. Keeps all
; registers.

tsOp:
  push af
  push de
  push hl
  ld a,(de)
  or a
  ld a,0         ; An instruction.
  jp p,.kind
  ld a,(de)
  and $7F
  ld e,a
  ld d,0
  ld hl,DKIND
  add hl,de
  ld a,(hl)

.kind:
  ld (STKIND),a
  dec a          ; DB to DS are data,
                 ; kinds 1 to 6.
  cp 6
  call nc,tsLabR
  pop hl
  pop de
  pop af
  ret

; The statement kind of each directive,
; by its number in DIRTAB.

DKIND:
  DB 0,8,1,2,6,7,3,4,5,0,9

; tsEqu takes an equate. Keeps all
; registers.

tsEqu:
  push af
  ld a,10
  ld (STKIND),a
  pop af
  ret

; tsLabR writes the label the line
; defines, if it does, as a record of
; its own. Changes A, BC, DE.

tsLabR:
  push hl
  ld hl,(DEFR)
  ld a,h
  or l
  jr z,.out
  ld a,(STKIND)
  push af
  ld a,11
  ld (STKIND),a
  call tsEnd0
  pop af
  ld (STKIND),a

.out:
  pop hl
  ret

; colOf gives A the column of HL on its
; line, tabs taken to multiples of
; eight, at most 255. Keeps all
; registers but A.

colOf:
  push hl
  push de
  push bc
  ex de,hl
  ld hl,(LINEP)
  ld c,0

.next:
  ld a,l
  cp e
  jr nz,.go
  ld a,h
  cp d
  jr z,.done

.go:
  ld a,(hl)
  inc hl
  cp 9
  jr nz,.one
  ld a,c
  or 7
  ld c,a

.one:
  inc c
  jr nz,.next
  dec c          ; 255 at most.
  jr .next

.done:
  ld a,c
  pop bc
  pop de
  pop hl
  ret

; tsDef notes HL the record a label or
; equate defines. Keeps all registers.

tsDef:
  ld (DEFR),hl
  ret

; tsLabel ends a line that is a label
; alone. Keeps HL.

tsLabel:
  ld a,11
  ld (STKIND),a

; tsEnd writes the statement's record.
; Keeps HL.

tsEnd:
  push hl
  call tsEnd0
  pop hl
  ret

; tsEnd0 writes it. Changes all
; registers.

tsEnd0:
  call here
  ld hl,(STA)
  ex de,hl
  or a
  sbc hl,de
  push hl        ; Its bytes.
  call tsChk
  ld a,(STKIND)
  ld b,a
  ld hl,(DEFR)
  ld a,h
  or l
  jr z,.nodef
  set 5,b

.nodef:
  ld a,b
  call hdByte
  pop hl
  ld a,(STKIND)  ; A label's record
                 ; places nothing.
  cp 11
  jr nz,.count
  ld hl,0

.count:
  call hdCount
  ld hl,(DEFR)
  ld a,h
  or l
  jr z,.emit
  ld de,(DEFSP)
  call hdRef
  ld a,(STKIND)  ; An equate has no
                 ; scope.
  cp 10
  jr z,.emit
  ld hl,(DEFR)   ; Nor a private label.
  ld de,RNUM+1
  add hl,de
  bit 7,(hl)
  jr nz,.emit
  ld hl,(PBASE)
  call hdWord

.emit:
  call tsRec
  call tsMark
  ld hl,(STNUM)
  inc hl
  ld (STNUM),hl
  ld hl,SINCE
  inc (hl)
  ld hl,LINEF
  set 0,(hl)
  ld hl,0
  ld (DEFR),hl
  ret

; tsChk writes an index entry to the
; spool before a line's first statement,
; 32 statements or 512 bytes of records
; after the last.

tsChk:
  ld a,(SINCE)
  cp 32
  jr nc,.make
  ld hl,(LSTART)
  ld de,(LCHK)
  or a
  sbc hl,de
  ld a,(LCHK+2)
  ld b,a
  ld a,(LSTART+2)
  sbc a,b
  jr nz,.make
  ld a,h
  cp 2
  ret c

.make:
  ld hl,(LSTART)
  ld (LCHK),hl
  ld a,(LSTART+2)
  ld (LCHK+2),a
  xor a
  ld (SINCE),a
  ld hl,(NCHK)
  inc hl
  ld (NCHK),hl
  ld hl,CHKBUF
  push hl
  ld de,(STA)
  call .word
  ld de,(LSTART)
  call .word
  ld a,(LSTART+2)
  ld (hl),a
  inc hl
  ld de,(PBASE)
  call .word
  ld de,(STNUM)
  call .word
  call fileNo
  ld (hl),a
  pop hl
  ld a,'I'
  jp spl16

.word:
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ret

; fileNo gives A the number of the file
; being read.

fileNo:
  push hl
  push de
  ld a,(DEPTH)
  ld e,a
  ld d,0
  ld hl,FSTK
  add hl,de
  ld a,(hl)
  pop de
  pop hl
  ret

; maskOf gives A the case of the B
; characters at DE: bit n set for a
; small letter at n. Changes B and DE.

maskOf:
  push hl
  ld hl,1        ; L: the bit, H: the
                 ; mask.
  ld h,0

.char:
  ld a,(de)
  inc de
  sub 'a'
  cp 26
  jr nc,.cap
  ld a,h
  or l
  ld h,a

.cap:
  sla l
  djnz .char
  ld a,h
  pop hl
  ret

; refOf gives BC the reference to the
; record at HL as spelt at DE, and A its
; case, NZ when that differs from the
; name's. Keeps HL.

refOf:
  push hl
  push de
  call nameLen   ; B: its length.
  pop de
  call maskOf
  ld de,RNUM
  add hl,de
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  cp (hl)        ; RCASE.
  pop hl
  ret z
  set 6,b
  ret

; hdRef adds to the head the reference
; to HL spelt at DE; fdRef adds it to
; the fields.

hdRef:
  call refOf
  push af
  ld a,c
  call hdByte
  ld a,b
  call hdByte
  pop af
  ret z
  jp hdByte

fdRef:
  call refOf
  push af
  ld a,c
  call fdByte
  ld a,b
  call fdByte
  pop af
  ret z
  jp fdByte

; recNum numbers a new record at HL,
; global or private as C's FLPRIV says,
; and notes its case as spelt at NAMEAT.
; Keeps HL and C.

recNum:
  push hl
  ld de,RNUM
  add hl,de
  ex de,hl
  ld hl,GNUM
  bit 3,c
  jr z,.glob
  ld hl,PNUM

.glob:
  ld a,(hl)      ; The next number.
  ld (de),a
  inc de
  inc (hl)
  inc hl
  ld a,(hl)
  jr nz,.same
  inc (hl)

.same:
  bit 3,c
  jr z,.high
  or $80         ; A private's.

.high:
  ld (de),a
  inc de
  push de
  ld a,(NAMLEN)
  ld b,a
  ld de,(NAMEAT)
  call maskOf
  pop de
  ld (de),a
  pop hl
  ret

; tsClr empties the record being built.
; Keeps HL.

tsClr:
  push hl
  ld hl,FLDBUF
  ld (FLDP),hl
  ld hl,HDBUF
  ld (HDP),hl
  pop hl
  ret

; tsLineE ends a line, HL at its ; or
; its end: its comment, or its blank,
; and what the next comment line needs.
; Keeps HL.

tsLineE:
  push hl
  ld a,(PCTL)    ; A line kept whole is
                 ; written.
  or a
  jp nz,.out
  ld a,(hl)
  cp ';'
  jr z,.cmt
  cp EOFCH       ; Nothing past the last
                 ; line ending.
  jr nz,.eol
  ld de,(LINEP)
  sbc hl,de
  add hl,de
  jr z,.out

.eol:
  ld a,$FF       ; Nothing goes on.
  ld (UNDER),a
  ld a,(LINEF)
  and 1
  jr nz,.code
  ld de,(WEND)   ; A line ended by the
                 ; window's own line
                 ; feed is not the
                 ; text's.
  or a
  sbc hl,de
  add hl,de
  jr z,.out
  ld a,(LBLANK)  ; A run of blanks is
                 ; one.
  or a
  jr nz,.out
  dec a
  ld (LBLANK),a
  ld a,16
  call tsBare
  jr .out

.code:
  xor a
  ld (LBLANK),a
  jr .out

.cmt:
  xor a
  ld (LBLANK),a
  ld a,(LINEF)
  and 1
  jr z,.line
  push hl        ; A trailing comment:
                 ; one right of the
                 ; code's start goes on
                 ; it.
  ld hl,(LINEB)
  call colOf
  inc a
  ld (UNDER),a
  pop hl
  ld c,$FF
  ld a,15
  call tsCmt
  jr .out

.line:
  call colOf     ; A comment line: does
                 ; it go on the one
                 ; before?
  ld c,0
  or a
  jr z,.place
  ld b,a
  ld a,(UNDER)
  cp $FF
  jr z,.place
  ld e,a
  ld a,b
  cp e
  jr c,.place
  inc c
  jr .write

.place:
  ld a,$FF
  ld (UNDER),a

.write:
  ld a,14
  call tsCmt

.out:
  pop hl
  ret

; tsBare writes a record of kind A with
; nothing after it, only with comments.

tsBare:
  ld b,a
  ld a,(TBGC)
  or a
  ret z
  call tsClr
  ld a,b
  call hdByte
  xor a
  call hdByte
  jp tsRec

; tsCmt writes a comment record of kind
; A, with a place byte C unless FFh, its
; text after the ; at HL. Only with
; comments. Keeps HL.

tsCmt:
  ld b,a
  ld a,(TBGC)
  or a
  ret z
  push hl
  call tsClr
  ld a,b
  call hdByte
  xor a
  call hdByte
  ld a,c
  inc a
  jr z,.text
  dec a
  call hdByte

.text:
  pop hl
  push hl
  inc hl
  call txtEnd
  call tsText
  pop hl
  ret

; txtEnd gives DE the end of the text at
; HL on its line, less blanks at its
; end. Keeps HL.

txtEnd:
  ld d,h
  ld e,l

.fwd:
  ld a,(de)
  cp LF
  jr z,.back
  cp CR
  jr z,.back
  cp EOFCH
  jr z,.back
  inc de
  jr .fwd

.back:
  ld a,e
  cp l
  jr nz,.chk
  ld a,d
  cp h
  ret z

.chk:
  dec de
  ld a,(de)
  cp ' '
  jr z,.back
  cp 9
  jr z,.back
  inc de
  ret

; tsVerb writes the line at LINEP as it
; is: a %IF, %ELSE or %ENDIF, or a line
; not assembled. Keeps all registers.

tsVerb:
  push af
  push bc
  push de
  push hl
  ld a,$FF
  ld (PCTL),a
  ld (UNDER),a
  xor a
  ld (LBLANK),a
  ld a,(TBGC)
  or a
  jr z,.out
  call tsClr
  ld a,17
  call hdByte
  xor a
  call hdByte
  ld hl,(LINEP)
  push hl

.lead:
  ld a,(hl)      ; A line of % from its
                 ; %.
  inc hl
  cp ' '
  jr z,.lead
  cp 9
  jr z,.lead
  dec hl
  cp '%'
  jr nz,.whole
  ex (sp),hl

.whole:
  pop hl
  call txtEnd
  call tsText

.out:
  pop hl
  pop de
  pop bc
  pop af
  ret

; tsPath builds an include's record, HL
; past the closing quote of the path at
; PATHS: the file's number to come, the
; name after any /, and the path with
; comments. Keeps HL.

tsPath:
  ld a,(DEPTH)   ; To see if it is
                 ; opened.
  ld (DEP0),a
  push hl
  call tsClr
  dec hl
  ex de,hl       ; DE: the path's end.
  ld hl,(PATHS)
  ld b,h
  ld c,l

.scan:
  ld a,l
  cp e
  jr nz,.char
  ld a,h
  cp d
  jr z,.got

.char:
  ld a,(hl)
  inc hl
  cp '\\'
  jr z,.dir
  cp '/'
  jr nz,.scan

.dir:
  ld b,h         ; The name starts after
                 ; it.
  ld c,l
  jr .scan

.got:
  xor a          ; The file's number,
                 ; later.
  call fdByte
  ld h,b
  ld l,c
  call fdText
  ld hl,(PATHS)
  ld a,(TBGC)
  or a
  jr nz,.path
  ld h,d         ; No path.
  ld l,e

.path:
  call fdText
  pop hl
  ret

; tsIncQ writes the include's record if
; its file was opened: not one already
; read. Keeps HL.

tsIncQ:
  ld a,(DEPTH)
  ld b,a
  ld a,(DEP0)
  cp b
  ret z
  jr tsInc

; tsInc writes the include's record once
; its file is open. Keeps HL.

tsInc:
  push hl
  ld a,(FILEN)
  ld (FLDBUF),a
  ld b,a
  inc a
  ld (FILEN),a
  ld a,(DEPTH)
  ld e,a
  ld d,0
  ld hl,FSTK
  add hl,de
  ld (hl),b
  call tsIncR
  pop hl
  ret

; tsIncR writes a file's start from the
; fields.

tsIncR:
  ld a,12
  call hdByte
  xor a
  call hdByte
  call tsRec

; tsFresh marks a record that is no
; comment, after which no comment goes
; on.

tsFresh:
  call tsMark
  ld a,$FF
  ld (UNDER),a
  xor a
  ld (LBLANK),a
  ret

; tsFEnd writes the end of the file
; being read. Changes all registers.

tsFEnd:
  call tsClr
  ld a,13
  call hdByte
  xor a
  call hdByte
  call fileNo
  call fdByte
  call tsRec
  jr tsFresh

; tsScope counts the scope's privates
; and puts them in the spool in their
; order: the list, newest first, is
; turned round. Changes all registers.

tsScope:
  ld hl,(PBASE)
  ld de,(PNUM)
  add hl,de
  ld (PBASE),hl
  ld hl,0
  ld (PNUM),hl
  ld hl,(PRIVH)
  ld a,h
  or l
  ret z
  ld (PRIVT),hl  ; The head will be the
                 ; tail.
  ld de,0

.turn:
  ld c,(hl)
  inc hl
  ld b,(hl)
  ld (hl),d
  dec hl
  ld (hl),e
  ld d,h
  ld e,l
  ld h,b
  ld l,c
  ld a,h
  or l
  jr nz,.turn
  ld (PRIVH),de
  ex de,hl

.each:
  push hl
  call nmEnt
  ld hl,NMBUF
  ld a,'P'
  call spl16
  pop hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  or h
  jr nz,.each
  ret

; nmEnt builds at NMBUF the 16 bytes of
; the name record HL: its name, value,
; flags and case. Keeps HL.

nmEnt:
  push hl
  ld de,NMBUF
  ld b,16
  xor a

.zero:
  ld (de),a
  inc de
  djnz .zero
  push hl
  ld de,RNAME
  add hl,de
  ld de,NMBUF

.name:
  ld a,(hl)
  inc hl
  ld b,a
  and $7F
  ld (de),a
  inc de
  bit 7,b
  jr z,.name
  pop hl
  inc hl
  inc hl
  ld a,(hl)      ; The value.
  ld (NMBUF+8),a
  inc hl
  ld a,(hl)
  ld (NMBUF+9),a
  inc hl
  ld c,(hl)      ; The flags.
  xor a
  bit 7,c
  jr z,.und
  ld a,8         ; Defined.

.und:
  bit 3,c
  jr z,.lab
  or 1           ; A label.

.lab:
  bit 0,c
  jr z,.dat
  or 2           ; Data.

.dat:
  bit 6,c
  jr z,.neg
  or 4           ; Negative.

.neg:
  ld (NMBUF+10),a
  inc hl
  inc hl
  inc hl
  ld a,(hl)      ; The case.
  ld (NMBUF+11),a
  pop hl
  ret
