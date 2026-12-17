; TC.COM, Tec Commander. F5 copies a
; file between two volumes on
; the 20 x 4 LCD. Up and Down move. Fn
; with them pages, Fn with Left and
; Right goes to the first and last
; file. Space marks and advances, Shift
; with Up or Down marks a range and
; Escape clears the marks. Tab swaps
; panels, Left and Right pick one. F7
; picks a panel's volume. F3 views and
; F4 edits the current file through
; TCEDIT.OVL. F5 copies one file to the
; other panel. F10 quits. A directory
; that fails to read shows Read error
; and nothing of what was read. Picking
; that panel again reads it again.
; Build it with node tools/tc.mjs.

%INCLUDE "../../src/abi.inc"
%INCLUDE "tcovl.inc"

BDOS      EQU   $0005
CURDSK    EQU   $0004
LOADDRV   EQU   $0050
DEFDMA    EQU   $0080
LF        EQU   10
CR        EQU   13
ESC       EQU   27
TAB       EQU   9
SPACE     EQU   32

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
KHOME     EQU   $84
KEND      EQU   $85
KPGUP     EQU   $86
KPGDN     EQU   $87
KF10      EQU   $88
KF3       EQU   $89
KF4       EQU   $8A
KF7       EQU   $8B
KF5       EQU   $97
SHIFT     EQU   12
KSUP      EQU   KUP+SHIFT
KSDN      EQU   KDOWN+SHIFT
KNONE     EQU   $FF

; Notes, ten bytes each in Notes. A
; panel's state picks one of the first
; three for an empty panel. Shown 2
; and up shows one on the bottom row.

NREAD     EQU   2
NSAME     EQU   3
NCANC     EQU   4
NSAVE     EQU   5
NBADR     EQU   6
NNOED     EQU   7
NBADE     EQU   8
NROOM     EQU   9
NTEXT     EQU   10
NGONE     EQU   11
NNODRV    EQU   12
NMAP      EQU   13

; A panel's record, from IX: its drive,
; container index (FFh none), flags,
; state (0 unread, 1 read, 2 failed),
; count, cursor, top row, table, marks,
; volume id and label.

PDRV      EQU   0
PIDX      EQU   1
PFLG      EQU   2
PSCN      EQU   3
PCNT      EQU   4
PCUR      EQU   6
PTOP      EQU   8
PTAB      EQU   10
PMRK      EQU   12
PID       EQU   14
PLBL      EQU   18
PSIZE     EQU   29

  ORG $0100

; Check the ABI and the room before
; any write or stack use, then note
; where TC came from, find both
; volumes, borrow the panel and its
; glyphs and read the first panel.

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
  cp 6           ; minor 6: the loan
  jr nc,.room

.abi:
  ld de,AbiMsg
  jr .no

.room:
  ld hl,(BDOS+1)    ; the TPA's end
  ld de,WsEnd
  or a
  sbc hl,de
  ld de,MemMsg
  jr nc,.fits    ; tables fit

.no:
  ld c,9         ; nothing written,
  jp BDOS        ; SP as it came

.fits:
  ld (SavSp),sp  ; the caller's stack
  ld sp,StkTop   ; a private stack
  ld a,(LOADDRV)
  dec a          ; 0 current, 1 A:
  cp 16
  jr c,.drv
  ld a,(CURDSK)
  and $0F

.drv:
  ld (ExeDrv),a
  ld e,$FF
  ld c,32
  call BDOS
  ld (Usr),a     ; the user, kept
  ld c,29
  call BDOS
  ld (InitRO),a
  call vols
  ld de,VolMsg
  ld a,(Pan0+PIDX)
  inc a
  jp z,fail      ; current one unknown
  ld de,DEFDMA
  ld c,26        ; entries at 0080h
  call dosCall
  ld b,0         ; save and lend
  ld hl,LcdSave
  ld c,TN_LSAV
  call TEC_SVC
  ld de,LcdMsg
  jp c,fail      ; the panel kept
  call cgSave
  jr nc,.glyphs
  ld b,1         ; give it back
  ld hl,LcdSave
  ld c,TN_LSAV
  call TEC_SVC
  ld de,LcdMsg
  jp fail

; The CCP starts each program with the
; default error mode, 0. Disk errors
; return to TC until F10 sets it again.

.glyphs:
  call cgPut     ; slots 2, 4 and 6
  ld e,$FF       ; errors return
  ld c,45
  call BDOS
  xor a
  ld (AncOn),a   ; no range
  call pick      ; the first panel

; Draw, then act on one key. Any key
; takes the orientation row off; Tab,
; Left and Right put it back. A key but
; Shift with Up or Down ends a range.

main:
  call draw
  call getKey
  ld hl,0
  ld (Shown),hl  ; and Left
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
; active panel. Other keys only redraw.

dispatch:
  ld hl,KeyTab

keyIn:
  ld b,a

.find:
  ld a,(hl)
  or a
  ret z          ; not a key here
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  cp b
  jr nz,.find
  ex de,hl
  jp (hl)

; F10: the default error mode, then
; the glyphs and the screen back to
; their owners.

quitKey:
  ld e,0         ; the CCP's mode
  ld c,45
  call BDOS
  call cgFree    ; the prior CGRAM
  ld b,1
  ld hl,LcdSave
  ld c,TN_LSAV
  call TEC_SVC   ; text and modes

done:
  ld sp,(SavSp)
  ret

; Refuse with message DE on the
; caller's stack, which SavSp holds.

fail:
  ld sp,(SavSp)
  ld c,9
  jp BDOS        ; returns to the caller

; BDOS function C with IX kept.

dosCall:
  push ix
  call BDOS
  pop ix
  ret

; Fill both panel records from the
; container: panel 0 on the current
; drive, panel 1 on the lowest other
; mounted drive, or a second view of
; panel 0's volume when none is. Note
; the identity of TC's own volume. A
; failed read ends the list early.

vols:
  ld hl,Pan0     ; both records
  ld b,PSIZE*2

.clear:
  ld (hl),0
  inc hl
  djnz .clear
  ld hl,Pan0+PLBL
  call spaces    ; blank labels
  ld hl,Pan1+PLBL
  call spaces
  ld a,(CURDSK)
  and $0F        ; the current drive
  ld (Pan0+PDRV),a
  ld a,$FF       ; no volume found
  ld (Pan0+PIDX),a
  ld (Pan1+PIDX),a
  ld (Pan1+PDRV),a
  ld (ExeIx),a
  xor a
  ld (DescIx),a  ; container index 0

.desc:
  call getDesc
  jr c,.last     ; past the last
  ld hl,ExeDrv
  ld a,(Desc+14)    ; drive or FFh
  cp (hl)
  jr nz,.pan
  ld a,(DescIx)
  ld (ExeIx),a   ; TC's volume
  ld hl,Desc
  ld de,ExeId
  ld bc,4
  ldir
  ld a,(Desc+14)

.pan:
  ld ix,Pan0
  cp (ix+PDRV)
  jr z,.take
  ld ix,Pan1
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
  ret

; Panel IX on drive A shows volume
; (DescIx), described in Desc.

setPan:
  ld (ix+PDRV),a    ; its drive
  ld a,(DescIx)
  ld (ix+PIDX),a    ; its identity
  ld a,(Desc+13)
  ld (ix+PFLG),a    ; read-only flag
  push ix
  pop hl
  ld bc,PID
  add hl,bc
  ex de,hl       ; DE: the record's id
  ld hl,Desc     ; volume id
  ld bc,4
  ldir
  ld hl,Desc+16  ; label, after the id
  ld c,11
  ldir
  ret

; Scr all spaces.

clrScr:
  ld hl,Scr
  ld b,80
  jr fill

; Eleven spaces at HL.

spaces:
  ld b,11

; B spaces at HL.

fill:
  ld (hl),SPACE
  inc hl
  djnz fill
  ret

; Make panel A (0 or 1) active with its
; orientation row shown. Read its
; directory until a read succeeds,
; showing the target first.

tabKey:
  ld a,(Active)
  xor 1          ; the other one
  jr pick

leftKey:
  xor a          ; the left panel
  jr pick

rightKey:
  ld a,1         ; the right panel

pick:
  ld (Active),a
  call act
  ld a,1
  ld (Shown),a   ; orientation shown
  ld a,(ix+PSCN)
  dec a
  ret z          ; cached
  ld (ix+PSCN),0    ; Reading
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
  ld l,(ix+PMRK)
  ld h,(ix+PMRK+1)
  ld b,64
  call zero      ; no marks
  ld hl,Heads
  ld b,0
  call zero      ; 128 empty chains
  ld (ix+PCNT),b    ; no files yet
  ld (ix+PCNT+1),b
  ld (ix+PCUR),b    ; cursor, top: 0
  ld (ix+PCUR+1),b
  ld (ix+PTOP),b
  ld (ix+PTOP+1),b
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
  ld de,Fcb
  call dosCall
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
  and $7F        ; 128 chains
  call recEnd    ; HL at EX, DE record
  ld l,a
  ld h,0
  add hl,hl      ; a word each
  ld de,Heads
  add hl,de      ; its chain's head

.walk:
  ld (Link),hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; file number + 1
  or h
  jr z,.new      ; the chain's end
  dec hl
  push hl
  call entAddr
  ld de,(Slot)
  ld b,11

.cmp:
  ld a,(de)
  cp (hl)
  jr nz,.diff
  inc hl
  inc de
  djnz .cmp
  pop bc         ; the same name
  jr maxRec

.diff:
  pop hl
  add hl,hl
  ld de,Links
  add hl,de      ; its next link
  jr .walk

.new:
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  ld de,-CAP
  add hl,de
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

; HL = IX's entry for file HL: the
; table plus 14 times it. Changes DE.

entAddr:
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,hl
  or a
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
  srl h
  rr l
  srl h
  rr l
  srl h
  rr l           ; file / 8
  ld e,(ix+PMRK)
  ld d,(ix+PMRK+1)
  add hl,de
  ret

; HL = cursor, DE = count and BC = top
; of IX's panel.

panLd:
  ld l,(ix+PCUR)
  ld h,(ix+PCUR+1)
  ld e,(ix+PCNT)
  ld d,(ix+PCNT+1)
  ld c,(ix+PTOP)
  ld b,(ix+PTOP+1)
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
  ld a,d
  or e
  ret z          ; no files
  call markAt
  xor (hl)       ; toggle it
  ld (hl),a

downKey:
  call panLd
  inc hl
  or a
  sbc hl,de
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
  ld a,d
  or e
  ret z          ; no files
  inc hl
  inc hl
  inc hl
  inc hl
  or a
  sbc hl,de
  add hl,de
  jr c,.room
  ex de,hl
  dec hl         ; the last file

.room:
  inc bc
  inc bc
  inc bc
  inc bc
  jr panFix

homeKey:
  ld hl,0
  ld b,h
  ld c,l
  jr panFix

endKey:
  call panLd
  ld a,d
  or e
  ret z          ; no files
  ex de,hl
  dec hl         ; the last file
  ld b,h
  ld c,l

; Store cursor HL with a top row that
; keeps it in view, the screen full
; where the files allow: at most the
; count less four, then moved to the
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
  ld a,h
  or a
  jr nz,.down
  ld a,l
  cp 4
  jr c,.store    ; on the screen

.down:
  ld hl,-3
  add hl,de
  ld b,h
  ld c,l         ; cursor on row 3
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

; HL less four, or zero. Changes DE.

less4:
  ld de,-4
  add hl,de
  ret c
  ld hl,0
  ret

; Build the four rows in Scr, add the
; orientation or a note as Shown says
; and send them through TN_LCD.

draw:
  call clrScr
  ld a,(ix+PCNT)
  or (ix+PCNT+1)
  jr nz,.files
  ld a,(ix+PSCN)    ; no rows: its note
  ld de,Scr+1
  call note
  jr .over

.files:
  ld l,(ix+PTOP)
  ld h,(ix+PTOP+1)
  ld de,Scr
  ld b,4

.row:
  push bc
  push hl
  push de
  call drawRow
  pop hl
  ld de,20
  add hl,de
  ex de,hl       ; the next row
  pop hl
  inc hl         ; the next file
  pop bc
  djnz .row

.over:
  ld a,(Shown)
  cp NREAD
  jr c,.ori
  ld hl,Scr+60
  ld b,20
  call fill
  ld de,Scr+61
  call note      ; on the bottom row
  call remains   ; any copy left
  jr lcdOut

.ori:
  or a
  call nz,orient

; Scr's four rows to the LCD.

lcdOut:
  ld hl,Scr
  ld b,0

.send:
  push bc
  ld c,TN_LCD
  call TEC_SVC   ; HL advances 20
  pop bc
  inc b
  ld a,b
  cp 4
  jr nz,.send
  ret

; Row DE for file HL of IX's panel: one
; marker, NAME.EXT in twelve cells, a
; gap and the size in six. A row past
; the last file stays blank.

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
  set 2,c        ; the pointer, 4 or 6

.cell:
  ld a,c
  or a
  jr nz,.put
  ld a,SPACE

.put:
  ld hl,(RowPtr)
  ld (hl),a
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
  ld (NumV),hl
  xor a
  ld (NumV+2),a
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
  ld c,a
  add a,a
  add a,a
  add a,c
  add a,a        ; ten bytes each
  ld l,a
  ld h,0
  ld bc,Notes
  add hl,bc
  ld bc,10
  ldir
  ret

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
; at its right, the pointer on the
; active one. Two long names take the
; bottom two rows.

orient:
  ld a,(Active)
  or a
  ld a,4
  jr z,.left
  ld a,SPACE

.left:
  ld hl,Pan0
  ld de,VolL
  call volName
  ld (LenL),a
  ld a,(Active)
  or a
  ld a,SPACE
  jr z,.right
  ld a,4

.right:
  ld hl,Pan1
  ld de,VolR
  call volName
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

volName:
  push de
  ld (de),a
  inc de
  ld a,(hl)      ; PDRV
  add a,'A'
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
  ld bc,PLBL
  add hl,bc
  ld bc,11
  ldir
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

; One key from the console. An escape
; sequence becomes one of the K codes,
; KNONE when unknown or modified.

getKey:
  call conIn
  cp ESC
  ret nz
  call escIn
  jr c,.esc      ; Escape alone
  ld hl,0
  ld (KeyNum),hl    ; and KeyMod
  cp '['
  jr z,.param
  cp 'O'
  jr nz,.none
  call escIn
  jr c,.none
  jr .final

.param:
  call escIn
  jr c,.none
  cp ';'
  jr z,.semi
  cp '0'
  jr c,.final
  cp '9'+1
  jr nc,.final
  sub '0'
  ld c,a
  ld a,(KeyNum)
  ld b,a
  add a,a
  add a,a
  add a,b
  add a,a        ; times 10
  add a,c
  ld (KeyNum),a
  jr .param

.semi:
  ld (KeyMod),a  ; a modifier
  xor a
  ld (KeyNum),a  ; its number next
  jr .param

; Shift, modifier 2, adds SHIFT to the
; code of a final letter: Up and Down
; become KSUP and KSDN, the rest keys
; TC ignores. Other modifiers and any
; modified ~ key are unknown.

.final:
  ld c,0
  ld b,a
  ld a,(KeyMod)
  or a
  jr z,.plain
  ld a,(KeyNum)
  cp 2
  jr nz,.none    ; later steps' keys
  ld a,b
  cp '~'
  jr z,.none     ; not its number
  ld c,SHIFT

.plain:
  ld a,b
  ld hl,FinTab
  ld b,8
  cp '~'
  jr nz,.look
  ld a,(KeyNum)
  ld hl,TilTab
  ld b,5

.look:
  cp (hl)
  inc hl
  jr z,.hit
  inc hl
  djnz .look

.none:
  ld a,KNONE
  ret

.hit:
  ld a,(hl)
  add a,c        ; Shift's
  ret

.esc:
  ld a,ESC
  ret

; Wait for a console byte.

conIn:
  ld e,$FF
  ld c,6
  call dosCall
  or a
  jr z,conIn
  ret

; A sequence's next byte. Carry when
; none comes within 256 polls.

escIn:
  ld b,0

.poll:
  push bc
  ld e,$FF
  ld c,6
  call dosCall
  pop bc
  or a
  ret nz
  djnz .poll
  scf
  ret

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

; Slots 2, 4 and 6: the mark, the
; hollow pointer and their union.

cgPut:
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
  add a,8
  ld d,a
  jp p,.glyph
  jr cgDone

; The saved 64 bytes back.

cgFree:
  ld hl,CgBuf
  ld d,$40
  ld bc,64*256+LCDDAT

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
  DB KF3
  DW f3Key
  DB KF4
  DW f4Key
  DB KF5
  DW copyKey
  DB KF7
  DW volKey
  DB KF10
  DW quitKey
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

FinTab:   DB    "A",KUP,"B",KDOWN
  DB "C",KRIGHT,"D",KLEFT
  DB "H",KHOME,"F",KEND
  DB "R",KF3,"S",KF4
TilTab:   DB    5,KPGUP,6,KPGDN
  DB 18,KF7,21,KF10
  DB 15,KF5
Sig:      DB    "TNA"
Notes:    DB    "Reading   "
  DB "No files  "
  DB "Read error"
  DB "Unchanged "
  DB "Cancelled "
  DB "Not saved "
  DB "Bad return"
  DB "No editor "
  DB "Bad editor"
  DB "No room   "
  DB "Not text  "
  DB "Changed   "
  DB "No drive  "
  DB "Not mapped"

%INCLUDE "tccopy.asm"

AbiMsg:   DB    "TC needs Tecos ABI 6.6"
  DB CR,LF,"$"
MemMsg:   DB    "TC: not enough memory"
  DB CR,LF,"$"
LcdMsg:   DB    "TC: LCD busy",CR,LF,"$"
VolMsg:   DB    "TC: no volume"
  DB CR,LF,"$"

%INCLUDE "tcload.asm"
%INCLUDE "tcsel.asm"
%INCLUDE "tcvol.asm"

; The workspace follows the image. The
; stack sits below the two tables and
; TCEDIT.OVL loads at WsEnd, where F7
; keeps its list while it runs.

ImageEnd:
SavSp     EQU   ImageEnd
Active    EQU   SavSp+2
Shown     EQU   Active+1
Left      EQU   Shown+1
KeyNum    EQU   Left+1
KeyMod    EQU   KeyNum+1
Link      EQU   KeyMod+1
Slot      EQU   Link+2
RowPtr    EQU   Slot+2
NumV      EQU   RowPtr+2
LenL      EQU   NumV+3
DescIx    EQU   LenL+1
Usr       EQU   DescIx+1
InitRO    EQU   Usr+1
ExeDrv    EQU   InitRO+1
ExeIx     EQU   ExeDrv+1
ExeId     EQU   ExeIx+1
Mode      EQU   ExeId+4
Recs      EQU   Mode+1
Text      EQU   Recs+2
Len       EQU   Text+2
TxtCap    EQU   Len+2
OvSp      EQU   TxtCap+2
OvLen     EQU   OvSp+2
Anc       EQU   OvLen+2
AncOn     EQU   Anc+2
Tgt       EQU   AncOn+1
VList     EQU   Tgt+1
Base      EQU   VList+PTAB
Pan0      EQU   Base+64
Pan1      EQU   Pan0+PSIZE
Fcb       EQU   Pan1+PSIZE
Desc      EQU   Fcb+36
Src       EQU   Desc+32
Room      EQU   Src+2
Todo      EQU   Room+2
Off       EQU   Todo+2
NmEnd     EQU   Off+2
Sd        EQU   NmEnd+2
Dd        EQU   Sd+1
Nm        EQU   Dd+1
Tmp       EQU   Nm+11
Dst       EQU   Tmp+11
LcdSave   EQU   Dst+36
CgBuf     EQU   LcdSave+81
Scr       EQU   CgBuf+64
VolL      EQU   Scr+80
VolR      EQU   VolL+14
Heads     EQU   VolR+14
Links     EQU   Heads+256
StkBase   EQU   Links+CAP*2
StkTop    EQU   StkBase+64
Tab0      EQU   StkTop
Mrk0      EQU   Tab0+(CAP+1)*ESIZE
Tab1      EQU   Mrk0+64
Mrk1      EQU   Tab1+(CAP+1)*ESIZE
WsEnd     EQU   Mrk1+64
VolTab    EQU   WsEnd

; TCEDIT.OVL's header fields, its entry
; and the least the text needs.

OvLenW    EQU   WsEnd+OHLEN
OvSumW    EQU   WsEnd+OHSUM
OvEntry   EQU   WsEnd+OHSIZE
OvLeast   EQU   WsEnd+TXTMIN
