; CMDR.COM, Commander. It renames,
; copies, moves and deletes files on
; two volumes on the 20 x 4 LCD. Up and
; Down move. Ctrl with them pages, Ctrl
; with Left and Right goes to the first
; and last file. Space marks and
; advances, Shift with Up or Down marks
; a range and Escape clears the marks.
; Tab swaps panels, Left and Right pick
; one. F7 picks a panel's volume.
; F3 views and F4 edits. F2 renames one
; file, F5 copies and F6 moves to the
; other panel. Ctrl or Shift with F3 to
; F6 asks for the name first. F8
; deletes files. Enter
; opens a file and Ctrl-Enter opens a
; command line. F10 quits.
; A directory that fails to
; read shows Read error and nothing of
; what was read. Picking that panel
; again reads it again.
; Build it with node tools/tc.mjs.

%INCLUDE "abi.inc"

BDOS      EQU   $0005
CURDSK    EQU   $0004
LOADDRV   EQU   $0050
ARG1      EQU   $005C
ARG2      EQU   $006C
DEFDMA    EQU   $0080
LF        EQU   10
CR        EQU   13
ESC       EQU   27
TAB       EQU   9
SPACE     EQU   32
LCDARR    EQU   $7E       ; A00 arrow

; Each panel holds up to CAP files of
; ESIZE bytes: eleven name bytes and a
; 24-bit end record. One spare slot
; takes the candidate while a scan
; checks for its name.

CAP       EQU   512
ESIZE     EQU   14

; Keys as getKey decodes them.

KUP       EQU   $80
KDOWN     EQU   $81
KRIGHT    EQU   $82
KLEFT     EQU   $83
KPGUP     EQU   KUP+4      ; with Ctrl
KPGDN     EQU   KDOWN+4
KEND      EQU   KRIGHT+4
KHOME     EQU   KLEFT+4
SHIFT     EQU   12
KSUP      EQU   KUP+SHIFT
KSDN      EQU   KDOWN+SHIFT
KHELP     EQU   $90
KREN      EQU   KHELP+1
KVIEW     EQU   KHELP+2
KEDIT     EQU   KHELP+3
KCOPY     EQU   KHELP+4
KMOVE     EQU   KHELP+5
KVOL      EQU   KHELP+6
KDEL      EQU   KHELP+7
KQUIT     EQU   KHELP+9
KNONE     EQU   $FF

; Notes, ten bytes each in Notes. A
; panel's state picks one of the first
; three for an empty panel. Shown 2
; and up shows one on the bottom row.

NREAD     EQU   2
NSAME     EQU   3
NCANC     EQU   4
NSAVE     EQU   5
NROOM     EQU   6
NTEXT     EQU   7
NGONE     EQU   8
NNODRV    EQU   9
NMAP      EQU   10

; A panel's record, from IX: its drive,
; container index (FFh none), first
; column, state (0 unread, 1 read, 2
; failed), count, cursor, top row,
; table, marks, volume id and label.
; Past both records, and as far from
; each, are its rows on the screen: the
; band its cursor was drawn in, bit 0
; set for its last band too and FFh
; for all of them, and the top row.

PDRV      EQU   0
PIDX      EQU   1
PCOL      EQU   2
PSCN      EQU   3
PCNT      EQU   4
PCUR      EQU   6
PTOP      EQU   8
PTAB      EQU   10
PMRK      EQU   12
PID       EQU   14
PLBL      EQU   18
PSIZE     EQU   29
PBND      EQU   PSIZE*2
PLTOP     EQU   PBND+1

  ORG $0100

; Check the ABI, the console and the
; room before any write, using only
; the caller's stack, then note
; where TC came from, find both
; volumes, borrow the panel and its
; glyphs and read the first panel.
; The tail's first two words choose
; the left and right drives. A file
; name on one makes its panel active
; with the cursor on that file, so
; PROG!CMDR B: C:PROG.COM comes back to
; where PROG was started.

start:
  ld hl,ABITAB
  ld de,Sig
  ld b,3

.sig:
  ld a,(de)
  cp (hl)        ; "TNA"
  jr nz,.abi
  inc hl
  inc de
  djnz .sig
  ld a,(hl)
  cp 6           ; major 6
  jr nz,.abi
  inc hl
  ld a,(hl)
  cp 12          ; minor 12: TN_ROW B=0
  jr nc,.room

.abi:
  ld de,AbiMsg
  jr .no

.room:
  ld c,TN_INFO
  call TEC_SVC   ; B: the devices
  ld a,b
  and HWBLCD+HWBGLCD+HWBVDC
  ld de,TtyMsg
  jr z,.no       ; no display console
  call wsRoom    ; HL: the room left
  ld de,MemMsg
  jr nc,.fits    ; tables fit

.no:
  jp sayDE       ; nothing written

.fits:
  ld (SavSp),sp  ; the caller's stack
  ld sp,StkTop   ; a private stack
  call scrSet
  ld a,(LOADDRV)
  call drvOf     ; 0 current, 1 A:
  ld (ExeDrv),a
  ld e,$FF
  ld c,32
  call BDOS
  ld (Usr),a     ; the user, kept
  ld c,29
  call BDOS
  ld (InitRO),a
  ld hl,ARG2
  ld a,(hl)
  or a
  jr nz,.args
  dec (hl)       ; FFh: no drive asked

.args:
  call vols
  ld a,(Pan0+PIDX)
  inc a
  jr z,.plain    ; no such left
  ld a,(ARG2)
  inc a
  jr z,.found    ; no right asked
  dec a
  dec a
  ld hl,Pan1+PDRV
  cp (hl)
  jr z,.found    ; and it is there

; A drive asked for is not mounted:
; start as with no tail at all.

.plain:
  xor a
  ld (ARG1),a
  dec a
  ld (ARG2),a
  ld a,SPACE
  ld (ARG1+1),a
  ld (ARG2+1),a
  call vols
  ld de,VolMsg
  ld a,(Pan0+PIDX)
  inc a
  jp z,fail      ; current one unknown

.found:
  call dmaDef    ; entries at 0080h
  call isTerm
  jr z,.lcd
  call clear
  jr .glyphs     ; the LCD untouched

.lcd:
  ld b,0         ; save and lend
  call lcdSv
  jr c,.busy     ; the panel kept
  call cgSave
  jr nc,.glyphs
  call lcdBack

.busy:
  ld de,LcdMsg
  jp fail

; The CCP starts each program with the
; default error mode, 0. Disk errors
; return to TC until Q sets it again.

.glyphs:
  call cgPut     ; slots 2, 4 and 6
  ld e,$FF       ; errors return
  ld c,45
  call BDOS
  xor a
  ld (AncOn),a   ; no range
  ld (Pend),a    ; no split rename
  ld (Place),a   ; renew: the first
  ld de,ARG1+1
  ld hl,ARG2+1
  ld a,(hl)
  cp SPACE
  ld a,0
  jr z,.side     ; no name there
  ex de,hl
  inc a          ; the right panel

.side:
  push de
  call goPan     ; and read it
  pop de
  ld a,(ix+PSCN)
  dec a
  jr nz,.two     ; not read: none
  call look      ; the file named
  jr c,.two
  call panAt     ; under the cursor
  xor a
  ld (Shown),a   ; all four rows

.two:
  call readTwo   ; the other's files

; Draw, then act on one key. Any key
; takes the orientation row off; Tab,
; Left and Right put it back. A key but
; Shift with Up or Down ends a range.

main:
  call draw
  call c,volOut
  call getKey
  cp KHELP
  jr nz,.act
  ld hl,HelpTC   ; browser key list
  ld b,TcHRows
  call help
  jr main        ; redraw as before

.act:
  ld hl,0
  ld (Shown),hl  ; and Left
  ld (Left1),hl  ; and Bat
  ld (Keys),hl   ; no chord yet
  cp KSUP
  jr z,.key
  cp KSDN
  jr z,.key
  ld hl,AncOn
  ld (hl),0

.key:
  call dispatch
  jr main

; Run key A's handler from KeyTab, or
; from table HL at keyIn, with IX the
; active panel and A the key. The entry
; for 0 ends a table and takes every
; other key: here they only redraw.

dispatch:
  ld hl,KeyTab

keyIn:
  ld b,a

.find:
  ld a,(hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE: the handler
  inc hl
  or a
  jr z,.run      ; not a key here
  cp b
  jr nz,.find

.run:
  ex de,hl
  ld a,b
  jp (hl)

; F10: the default error mode, then
; the glyphs and the screen back to
; their owners.

quitKey:
  call leave

done:
  ld sp,(SavSp)
  ret

leave:
  ld e,0         ; the CCP's mode
  ld c,45
  call BDOS
  call isTerm
  jp nz,clear    ; the terminal's
  call cgFree    ; the prior CGRAM

; The LCD's text and modes given back,
; or saved for B=0. CY: busy.

lcdBack:
  ld b,1

lcdSv:
  ld hl,LcdSave
  ld c,TN_LSAV
  jp TEC_SVC

; Refuse with message DE on the
; caller's stack, which SavSp holds.

fail:
  ld sp,(SavSp)

sayDE:
  ld c,9
  jp BDOS        ; returns to the caller

; The next record of Fcb's file, or
; function C on Fcb.

fcbRd:
  ld c,20

fcbDo:
  ld de,Fcb
  jr dosCall

; TC's user again, then the DMA to
; 0080h, or to DE from dmaSet.

user:
  ld a,(Usr)
  ld e,a
  ld c,32
  call dosCall

dmaDef:
  ld de,DEFDMA

dmaSet:
  ld c,26

; BDOS function C with IX kept.

dosCall:
  push ix
  call BDOS
  pop ix
  ret

; Fill both panel records from the
; container: panel 0 on ARG1's drive
; or the current one, panel 1 on
; ARG2's or the lowest other mounted
; drive, or a second view of panel
; 0's volume when none is. A failed
; read ends the list early.

vols:
  ld hl,Pan0     ; both records
  ld b,PSIZE*2
  call zero
  ld hl,Pan0+PLBL
  call spaces    ; blank labels
  ld hl,Pan1+PLBL
  call spaces
  ld a,(ARG1)
  call drvOf     ; the drive asked for
  ld (Pan0+PDRV),a
  ld a,$FF       ; no volume found
  ld (Pan0+PIDX),a
  ld (Pan1+PIDX),a
  ld (Pan1+PDRV),a
  xor a
  ld (DescIx),a  ; container index 0

.desc:
  call getDesc
  jr c,.last     ; past the last
  ld a,(Desc+14)    ; drive or FFh
  ld ix,Pan0
  cp (ix+PDRV)
  jr nz,.right
  call setPan    ; the left's
  ld a,(Desc+14)

; The right panel takes the drive
; asked for, the left's too, or else
; the lowest that is not the left's.

.right:
  ld ix,Pan1
  ld hl,ARG2
  ld c,a
  inc a
  cp (hl)
  ld a,c
  jr z,.take     ; the drive asked for
  ld a,(ix+PDRV)
  inc a
  cp (hl)
  ld a,c
  jr z,.next     ; which it has
  ld hl,Pan0+PDRV
  cp (hl)
  jr z,.next     ; the left's own
  cp (ix+PDRV)   ; below the lowest?
  jr nc,.next

.take:
  call setPan

.next:
  ld hl,DescIx
  inc (hl)       ; the next volume
  jr nz,.desc

.last:
  ld a,(Pan1+PDRV)
  inc a
  jr nz,.tables  ; a second drive
  ld hl,Pan0
  ld de,Pan1
  ld bc,PSIZE
  ldir           ; the same volume

.tables:
  ld hl,Tab0     ; each its own table
  ld (Pan0+PTAB),hl
  ld hl,Mrk0
  ld (Pan0+PMRK),hl
  ld hl,Tab1
  ld (Pan1+PTAB),hl
  ld hl,Mrk1
  ld (Pan1+PMRK),hl
  jp cols        ; where each shows

; Drive A less 1, or the current one
; when that is not 0 to 15.

drvOf:
  dec a
  cp 16
  ret c
  ld a,(CURDSK)
  and $0F
  ret

; Panel IX on drive A shows volume
; (DescIx), described in Desc.

setPan:
  ld (ix+PDRV),a    ; its drive
  ld a,(DescIx)
  ld (ix+PIDX),a    ; its identity
  push ix
  pop hl
  ld bc,PID
  add hl,bc
  ex de,hl       ; DE: the record's id
  ld hl,Desc     ; volume id
  ld bc,4
  ldir
  ld hl,Desc+16  ; label, after the id
  jp name11

; Scr all spaces. LDIR, as every draw
; pays for it.

clrScr:
  ld hl,Scr
  ld de,Scr+1
  ld bc,79
  ld (hl),SPACE
  ldir
  ret

; Eleven spaces at HL.

spaces:
  ld b,11

; B spaces at HL.

fill:
  ld (hl),SPACE
  inc hl
  djnz fill

noKey:
  ret            ; for a key unused

; Make panel A (0 or 1) active with its
; orientation row shown. Read its
; directory until a read succeeds,
; showing the target first. The keys
; come through goPan.

pick:
  ld (Active),a
  call act
  ld a,1
  ld (Shown),a   ; orientation shown
  ld a,(ix+PSCN)
  dec a
  ret z          ; cached
  ld (ix+PSCN),0    ; Reading
  call stale
  call draw      ; before the wait

; Read IX's directory: every entry of
; the current user but SYS ones, one
; row a name, its end record the
; highest of its extents, as DIR
; counts. The chains by name hash live
; only during the scan. A returned
; disk error, FFh with H nonzero, keeps
; no files, marks the panel failed and
; resets its drive: a failed login can
; leave it logged with no entries.

scan:
  call escKey    ; no marks, B: 0
  ld hl,Heads
  call zero      ; 128 empty chains
  push ix
  pop hl
  ld de,PCNT
  add hl,de
  ld b,6         ; no files yet and
  call zero      ; cursor and top 0
  ld hl,Fcb
  ld a,(ix+PDRV)
  inc a
  ld (hl),a      ; the panel's drive
  inc hl
  ld b,12

.any:
  ld (hl),'?'    ; any name, any EX
  inc hl
  djnz .any
  ld b,23
  call zero      ; the FCB's rest
  ld c,17        ; the first entry

.entry:
  call fcbDo
  inc a
  jr z,.end      ; FFh: end or error
  dec a          ; slot 0 to 3
  rrca
  rrca
  rrca           ; slot times 32
  add a,LOW(DEFDMA)
  ld l,a
  ld h,0         ; HL: the entry
  call addEnt
  ld c,18        ; the next entry
  jr .entry

.end:
  or h           ; H: 0 at the end
  ld a,1         ; read
  jr z,.state
  xor a
  ld (ix+PCNT),a
  ld (ix+PCNT+1),a  ; nothing kept
  ld a,(ix+PDRV)
  call reset     ; log in again next
  ld a,2         ; failed

.state:
  ld (ix+PSCN),a
  ret

; B zeros at HL, 256 for B=0.

zero:
  ld (hl),0
  inc hl
  djnz zero
  ret

; Directory entry HL into IX's table.
; The name, masked, goes into the next
; free slot. A known name keeps its
; highest end record; a new one keeps
; the slot unless the table is full.

addEnt:
  push hl
  ld de,10       ; to T2
  add hl,de
  bit 7,(hl)     ; SYS: hidden
  pop hl
  ret nz
  push hl
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  call entAddr   ; the next free slot
  ld (Slot),hl
  ex de,hl       ; DE: the slot
  pop hl
  inc hl         ; past the user
  ld b,11
  xor a          ; the hash so far

.key:
  ld c,a
  add a,a
  add a,a
  add a,c        ; the hash times 5
  ld c,a
  ld a,(hl)
  and $7F        ; no attributes
  ld (de),a
  add a,c        ; plus the byte
  inc hl
  inc de
  djnz .key
  call recEnd    ; HL at EX, DE record
  ld de,(Slot)
  call find
  jr nc,maxRec   ; the same name
  call atCap
  ret c          ; full: dropped
  sbc hl,de      ; the count again
  push hl
  add hl,hl
  ld de,Links
  add hl,de
  ld (hl),0      ; it ends its chain
  inc hl
  ld (hl),0
  pop hl
  inc hl         ; the new count
  ld (ix+PCNT),l
  ld (ix+PCNT+1),h
  ex de,hl
  ld hl,(Link)
  ld (hl),e      ; file number + 1
  inc hl
  ld (hl),d
  ret

; CY: IX's table is full. HL: its count
; less CAP, DE: -CAP.

atCap:
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  ld de,-CAP
  add hl,de
  ret

; The file IX lists by the 11 bytes at
; DE, whose hash is A, through the 128
; chains scan left. NC: BC its number,
; HL and DE past the two names. CY:
; none, and (Link) its chain's end.

find:
  and $7F
  add a,a        ; a word each
  ld c,a
  ld b,0
  ld hl,Heads
  add hl,bc      ; its chain's head

.walk:
  ld (Link),hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; file number + 1
  or h
  scf
  ret z          ; the chain's end
  dec hl
  push hl
  push de
  call entAddr
  pop de
  push de
  ld b,11
  call same
  pop bc         ; the name
  jr z,.hit
  ld d,b
  ld e,c
  pop hl
  add hl,hl
  ld bc,Links
  add hl,bc      ; its next link
  jr .walk

.hit:
  pop bc
  ret            ; NC from cp

; The higher of the 24-bit records at
; HL and DE into HL's.

maxRec:
  push hl
  push de
  ld b,3
  or a

.sub:
  ld a,(de)
  sbc a,(hl)
  inc hl
  inc de
  djnz .sub
  pop hl
  pop de
  ret c          ; DE's was lower
  ld bc,3
  ldir
  ret

; HL at an entry's EX. Write its end
; record ((S2&63)*32+(EX&31))*128+RC
; at DE, as SHELL's DIR does. Keeps A.

recEnd:
  push af
  push de
  ld a,(hl)
  and $1F
  ld d,a
  ld e,0
  srl d          ; EX bits 1..4
  rr e           ; EX bit 0 at bit 7
  inc hl
  inc hl
  ld a,(hl)
  and $3F        ; S2
  rlca
  rlca
  rlca
  rlca
  ld c,a
  and $F0
  or d
  ld d,a         ; the middle byte
  ld a,c
  and 3
  ld b,a         ; the high byte
  inc hl
  ld a,(hl)      ; RC
  add a,e
  ld e,a
  jr nc,.put
  inc d
  jr nz,.put
  inc b

.put:
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),b
  pop af
  ret

; HL = IX's entry for its cursor, for
; file (Src) or for file HL: the table
; plus 14 times it. Changes DE.

curEnt:
  call panLd
  jr entAddr

srcEnt:
  ld hl,(Src)

entAddr:
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,hl      ; NC: 512 files
  sbc hl,de      ; times 7
  add hl,hl      ; times 14
  ld e,(ix+PTAB)
  ld d,(ix+PTAB+1)
  add hl,de
  ret

; HL = the byte of IX's marks for file
; HL, A its bit. Changes B and DE.

markAt:
  ld a,l
  and 7
  ld b,a
  inc b
  ld a,$80

.bit:
  rlca
  djnz .bit
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld l,h
  ld h,b         ; file / 8
  ld e,(ix+PMRK)
  ld d,(ix+PMRK+1)
  add hl,de
  ret

; HL = cursor, DE = count and BC = top
; of IX's panel. Z, and A zero: no
; files. NC.

panLd:
  ld l,(ix+PCUR)
  ld h,(ix+PCUR+1)
  ld e,(ix+PCNT)
  ld d,(ix+PCNT+1)
  ld c,(ix+PTOP)
  ld b,(ix+PTOP+1)
  ld a,d
  or e
  ret

; Moves. Each leaves the cursor in HL
; and a top row in BC for panFix.

upKey:
  call panLd
  ld a,h
  or l
  ret z          ; at the first
  dec hl
  jr panFix

markKey:
  call panLd
  ret z          ; no files
  call markAt
  xor (hl)       ; toggle it
  ld (hl),a

downKey:
  call panLd
  inc hl
  sbc hl,de      ; NC from panLd
  ret nc         ; at the last
  add hl,de
  jr panFix

pgUpKey:
  call panLd
  call less4
  push hl
  ld h,b
  ld l,c
  call less4
  ld b,h
  ld c,l
  pop hl
  jr panFix

pgDnKey:
  call panLd
  ret z          ; no files
  ld a,(Page)

.pg:
  inc hl
  inc bc
  dec a
  jr nz,.pg      ; a page on
  sbc hl,de      ; NC from panLd
  add hl,de
  jr c,panFix
  jr endAt       ; the last file

homeKey:
  ld hl,0
  jr panAt

endKey:
  call panLd
  ret z          ; no files

endAt:
  ex de,hl
  dec hl         ; the last file

; The same with the top row kept, or
; HL's when HL is out of view.

panTo:
  ld c,(ix+PTOP)
  ld b,(ix+PTOP+1)
  push hl
  or a
  sbc hl,bc
  call past
  pop hl
  jr nc,panFix

; The same with HL the top row too.

panAt:
  ld b,h
  ld c,l

; Store cursor HL with a top row that
; keeps it in view, the screen full
; where the files allow: at most the
; count less a page, then moved to the
; cursor.

panFix:
  push hl
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  call less4     ; the highest top
  or a
  sbc hl,bc
  jr nc,.low     ; BC is no higher
  add hl,bc
  ld b,h
  ld c,l

.low:
  pop hl
  ld d,h
  ld e,l         ; DE: the cursor
  or a
  sbc hl,bc
  jr c,.up       ; above the top
  call past
  jr nc,.store   ; on the screen
  push de
  ex de,hl
  inc hl
  call less4
  pop de
  ld b,h
  ld c,l         ; on the last row
  jr .store

.up:
  ld b,d
  ld c,e         ; cursor on row 0

.store:
  ld (ix+PCUR),e
  ld (ix+PCUR+1),d
  ld (ix+PTOP),c
  ld (ix+PTOP+1),b
  ret

; CY: HL rows from the top is out of
; view.

past:
  ld a,h
  or a
  scf
  ret nz
  ld a,(Page)
  dec a
  cp l
  ret

; HL less a page, or zero. Changes A
; and DE.

less4:
  ld a,(Page)
  neg
  ld e,a
  ld d,$FF       ; minus a page
  add hl,de
  ret c
  ld hl,0
  ret

; Row DE for file HL of IX's panel, in
; blank cells: on the LCD one marker,
; NAME.EXT in twelve cells, a gap and
; the size in six. On a terminal the
; cursor and the mark have a cell each
; and the name's end meets the size. A
; row past the last file stays blank.

drawRow:
  ld (RowPtr),de
  ld c,(ix+PCNT)
  ld b,(ix+PCNT+1)
  or a
  sbc hl,bc
  ret nc         ; past the last
  add hl,bc
  push hl
  call markAt
  and (hl)
  ld c,0
  jr z,.cur
  ld c,2         ; the small mark

.cur:
  pop hl
  push hl
  ld a,(ix+PCUR)
  cp l
  jr nz,.cell
  ld a,(ix+PCUR+1)
  cp h
  jr nz,.cell
  set 2,c        ; the triangle, 4 or 6

.cell:
  ld hl,(RowPtr)
  ld a,(Term)
  or a
  jr z,.one      ; the LCD's one cell
  bit 2,c
  jr z,.star
  ld (hl),4      ; the cursor's cell
  res 2,c

.star:
  inc hl

.one:
  ld a,c
  or a
  jr z,.name     ; left a space
  ld (hl),a

.name:
  inc hl
  ex (sp),hl     ; keep the name cells
  call entAddr   ; HL: the file's entry
  pop de         ; DE: the name cells
  push hl
  call nameAt
  pop hl
  ld bc,11
  add hl,bc
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)      ; CDE: records
  ld hl,(RowPtr)
  ld a,c
  or a
  jr nz,.kilo
  push hl
  ld hl,-7813    ; a million bytes
  add hl,de
  pop hl
  jr c,.kilo
  xor a
  srl d
  rr e
  rra            ; times 128
  ld (NumV),a
  ld (NumV+1),de
  ld bc,20
  add hl,bc
  jr putNum

; A million bytes or more: kilobytes,
; rounded up, and K.

.kilo:
  push hl
  ld hl,7
  add hl,de
  jr nc,.k8
  inc c

.k8:
  ld b,3

.shr:
  srl c
  rr h
  rr l
  djnz .shr      ; records / 8
  call setNum
  pop hl
  ld bc,19
  add hl,bc
  ld (hl),'K'

; NumV in decimal, its last digit in
; the cell before HL. Changes all.

putNum:
  push hl
  call div10
  pop hl
  dec hl
  add a,'0'
  ld (hl),a
  ld a,(NumV)
  ld de,(NumV+1)
  or d
  or e
  jr nz,putNum
  ret

; NumV divided by 10, the remainder in
; A. Changes BC, DE and HL.

div10:
  ld hl,(NumV)
  ld a,(NumV+2)
  ld e,a
  xor a
  ld b,24

.bit:
  add hl,hl
  rl e
  rla
  cp 10
  jr c,.next
  sub 10
  inc l          ; a quotient bit

.next:
  djnz .bit
  ld (NumV),hl
  ld c,a
  ld a,e
  ld (NumV+2),a
  ld a,c
  ret

; Ten bytes of note A to DE.

note:
  ld l,a
  ld h,0
  ld b,h
  ld c,l
  add hl,hl
  add hl,hl
  add hl,bc
  add hl,hl      ; ten bytes each
  ld bc,Notes
  add hl,bc
  ld bc,10
  ldir
  ret

; (Src)'s NAME.EXT to DE.

srcAt:
  push de
  call srcEnt
  pop de

; NAME.EXT of the entry at HL to DE,
; DE left past it.

nameAt:
  ld b,8
  call copyNs    ; the name
  ld a,(hl)
  cp SPACE
  ret z          ; no type
  ld a,'.'
  ld (de),a
  inc de
  ld b,3

; B bytes from HL to DE, spaces left
; out. HL moves on B.

copyNs:
  ld a,(hl)
  inc hl
  cp SPACE
  jr z,.skip
  ld (de),a
  inc de

.skip:
  djnz copyNs
  ret

; The orientation: the left volume at
; the left of the bottom row, the right
; at its right, the arrow on the
; active one. Two long names take the
; bottom two rows.

orient:
  ld a,(Active)
  or a
  ld hl,Pan0
  ld de,VolL
  call volArr
  ld (LenL),a
  ld a,(Active)
  dec a
  ld hl,Pan1
  ld de,VolR
  call volArr
  ld c,a         ; right's length
  ld a,(LenL)
  add a,c
  ld hl,Scr+60
  ld b,20
  cp 21
  jr c,.rows     ; one row holds both
  ld hl,Scr+40
  ld b,40

.rows:
  push hl
  call fill
  pop de         ; the left one's row
  ld hl,VolL
  push bc
  ld a,(LenL)
  ld c,a
  ldir           ; B is zero
  pop bc         ; C: right's length
  ld hl,Scr+80
  or a
  sbc hl,bc
  ex de,hl       ; right-aligned
  ld hl,VolR
  ldir
  ret

; Marker A, drive and trimmed label of
; panel HL at DE. Returns A its length.
; volArr: the arrow for Z, else space.

volArr:
  ld a,LCDARR
  jr z,volName
  ld a,SPACE

volName:
  push de
  ld (de),a
  inc de
  ld a,(hl)      ; PDRV
  call drvAt
  ld bc,PLBL
  add hl,bc
  call name11
  ld b,11

.trim:
  dec de
  ld a,(de)
  cp SPACE
  jr nz,.end
  djnz .trim
  dec de

.end:
  inc de
  pop hl
  ex de,hl
  or a
  sbc hl,de
  ld a,l
  ret

%INCLUDE "tckey.asm"

; CGRAM, through the ports as LIVE does
; it. Save its 64 bytes in either entry
; direction: after a discarded read,
; each byte goes to the address the
; controller reports. Carry: busy or
; stalled.

cgSave:
  ld d,$40
  call cgAddr
  in a,(LCDDAT)  ; prime the register
  ld d,0         ; the discarded one
  ld b,64

.save:
  call cgWait
  ret c

.addr:
  in a,(LCDCMD)
  and 63
  cp d           ; AC may lag busy
  jr nz,.read
  dec e
  jr nz,.addr
  scf
  ret

.read:
  ld d,a
  ld hl,CgBuf
  add a,l
  ld l,a
  jr nc,.in
  inc h

.in:
  in a,(LCDDAT)
  ld (hl),a
  djnz .save
  or a
  ret

; Slots 2, 4 and 6 hold the mark,
; hollow triangle and filled triangle.

cgPut:
  call isTerm
  ret nz         ; not on the terminal
  ld d,$50
  ld hl,Glyphs

.glyph:
  ld bc,8*256+LCDDAT

.row:
  call cgAddr
  inc d
  outi
  jr nz,.row
  ld a,d
  add a,8        ; skip the next slot
  ld d,a
  jp p,.glyph
  jr cgDone

; The saved 64 bytes back.

cgFree:
  ld hl,CgBuf
  ld d,$40
  ld bc,64*256+LCDDAT

; B bytes from HL to CGRAM from D, on
; the LCD only.

cgSlots:
  call isTerm
  ret nz

cgWrite:
  call cgAddr
  inc d
  outi
  jr nz,cgWrite

cgDone:
  ld d,$80       ; display RAM again

; Command D once the controller is
; ready. Carry: still busy.

cgAddr:
  call cgWait
  ld a,d
  out (LCDCMD),a

cgWait:
  ld e,0

.wait:
  in a,(LCDCMD)
  rlca
  ret nc
  dec e
  jr nz,.wait
  ret

Glyphs:   DB    0,0,24,28,24,0,0,0
  DB 16,24,20,18,20,24,16,0
  DB 16,24,28,30,28,24,16,0

KeyTab:   DB    SPACE
  DW markKey
  DB TAB
  DW tabKey
  DB KLEFT
  DW leftKey
  DB KRIGHT
  DW rightKey
  DB KSUP
  DW shUpKey
  DB KSDN
  DW shDnKey
  DB ESC
  DW escKey
  DB KVIEW
  DW f3Key
  DB KEDIT
  DW f3Key
  DB KREN
  DW renKey
  DB KCOPY
  DW copyKey
  DB KMOVE
  DW copyKey
  DB KDEL
  DW delKey
  DB KVOL
  DW volKey
  DB KQUIT
  DW quitKey
  DB CR
  DW runKey
MoveTab:  DB    KUP
  DW upKey
  DB KDOWN
  DW downKey
  DB KPGUP
  DW pgUpKey
  DB KPGDN
  DW pgDnKey
  DB KHOME
  DW homeKey
  DB KEND
  DW endKey
  DB 0
  DW noKey

Sig:      DB    "TNA"
Notes:    DB    "Reading   "
  DB "No files  "
  DB "Read error"
  DB "Unchanged "
  DB "Cancelled "
  DB "Not saved "
  DB "No room   "
  DB "Not text  "
  DB "Changed   "
  DB "No drive  "
  DB "Not mapped"

%INCLUDE "tccopy.asm"

AbiMsg:   DB    "CMDR needs Tecos ABI 6.12"
  DB CR,LF,"$"
MemMsg:   DB    "CMDR: not enough memory"
  DB CR,LF,"$"
LcdMsg:   DB    "CMDR: LCD busy",CR,LF,"$"
TtyMsg:   DB    "CMDR needs the LCD, GLCD or VDP.",CR,LF
          DB    "Use SHELL on the serial terminal.",CR,LF,"$"
VolMsg:   DB    "CMDR: no volume"
  DB CR,LF,"$"

%INCLUDE "tcload.asm"
%INCLUDE "tcsel.asm"
%INCLUDE "tcvol.asm"
%INCLUDE "tcsave.asm"
%INCLUDE "tcops.asm"
%INCLUDE "tcrun.asm"
%INCLUDE "tcclip.asm"
%INCLUDE "tchelp.asm"
%INCLUDE "tcfind.asm"
%INCLUDE "tcscr.asm"
%INCLUDE "tcnew.asm"
%INCLUDE "tctall.asm"
%INCLUDE "tced.inc"
%INCLUDE "tcws.inc"
