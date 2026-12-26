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
; tools/lib/cmdr.mjs builds it.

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

; Commander's restart vectors, the
; slots of vectors.asm. RST 2 at 0010h is
; MON3's and Commander leaves it alone.

isTerm    EQU   $08
subDE     EQU   $18
panLd     EQU   $20
name11    EQU   $28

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
KINFO     EQU   KHELP+8
KQUIT     EQU   KHELP+9
KNONE     EQU   $FF

; Notes, texts in the table Notes. A
; panel's state picks one of the first
; three for an empty panel. Shown 2
; and up shows one on the bottom row.

NREAD     EQU   2
NSAME     EQU   3
NCANC     EQU   4
NSAVE     EQU   5
NLARGE    EQU   28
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
; where CMDR came from, find both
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
  ld hl,VecTab   ; the vectors
  ld de,isTerm
  ld bc,VECLEN
  ldir           ; the first
  ld e,subDE     ; past RST 2
  ld c,VEC3LEN
  ldir           ; the other three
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
  rst isTerm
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
; return to CMDR until Q sets it again.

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
  call getKey
  cp KHELP
  jr nz,.act
  ld hl,HelpTC   ; browser key list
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
  rst isTerm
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

; CMDR, then message DE.

sayDE:
  push de
  ld de,NameTx
  call .out
  pop de

.out:
  ld c,9
  jp BDOS        ; returns to the caller

; The next record of Fcb's file, or
; function C on Fcb, as diskDo.

fcbRd:
  ld c,20

fcbDo:
  ld de,Fcb
  jp diskDo

; CMDR's user again, then the DMA to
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

; BDOS function C with IX kept. CY: A is
; FFh.

dosCall:
  push ix
  call BDOS
  pop ix
  cp $FF
  ccf
  ret

%INCLUDE "dir.asm"
%INCLUDE "panel.asm"
%INCLUDE "keys.asm"
%INCLUDE "glyphs.asm"
%INCLUDE "copy.asm"
%INCLUDE "transfer.asm"
%INCLUDE "disk.asm"
%INCLUDE "messages.asm"
%INCLUDE "vectors.asm"
%INCLUDE "load.asm"
%INCLUDE "open.asm"
%INCLUDE "select.asm"
%INCLUDE "volume.asm"
%INCLUDE "info.asm"
%INCLUDE "save.asm"
%INCLUDE "recover.asm"
%INCLUDE "batch.asm"
%INCLUDE "rename.asm"
%INCLUDE "run.asm"
%INCLUDE "clip.asm"
%INCLUDE "help.asm"
%INCLUDE "find.asm"
%INCLUDE "screen.asm"
%INCLUDE "new.asm"
%INCLUDE "draw.asm"
%INCLUDE "bar.asm"
%INCLUDE "edit.asm"
%INCLUDE "move.asm"
%INCLUDE "view.asm"
%INCLUDE "work.inc"
