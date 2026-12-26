; LIVESAV: every save of NAME.COM and
; NAME.TBG. LIVE loads it after the Disk
; makes a new project and for each save.

          ORG   $0100
DISK      EQU   0
SAVE      EQU   1
LIVEX     EQU   0
EDITOR    EQU   0
Hdr:      DB    'D',0,0,1
          DW    0,0,XTRA,0
          DB    0,0,0
          DW    0
          DB    "LIVESAV "
Record:   DW    0
          DB    "LIVFILE ",3
          DW    entry

init:
  ld hl,Record

remove:
  xor a
  ret
%INCLUDE "svpair.asm"

; Byte 133: C publishes the seeded
; project, W saves and K saves then
; quits. Follow the active file set.

operate:
  ld hl,(Context)
  ld l,92
  ld de,TgtName
  ld bc,8
  ldir
  ld l,133
  ld a,(hl)
  push af
  bit 1,(ix+120)
  call nz,otherSet
  pop af
  cp 'C'
  jr z,.make
  ld hl,Saving
  cp 'K'
  jr z,.save
  cp 'W'
  jr z,.save
  xor a          ; unknown request
  ret

.save:
  jp diskBusy

.make:
  call asPlain
  ld a,'O'       ; Disk imports it
  ret nc
  jp failed      ; leave no project

PjOrg:    DW    $0100
PairId:   DB    "LIVEpair"
TgtName:  DS    8,' '
PjOpen:   DB    0
ComType:  DB    "COM"
BDOS      EQU   5
%INCLUDE "files.asm"
%INCLUDE "svtbg.asm"
%INCLUDE "svwalk.asm"
%INCLUDE "svsrc1.asm"
%INCLUDE "svsrc2.asm"
%INCLUDE "cache.asm"
%INCLUDE "list.asm"
%INCLUDE "svstr.asm"
%INCLUDE "forms.asm"
%INCLUDE "work.asm"
%INCLUDE "txwork.asm"
MkField:  DB    0,1,3,2,4
TbFcb:    DS    FCBLEN
ImFcb:    DS    FCBLEN

; Stage the checked working set as X08
; and X07, then install both. A plain
; project's statements come from its
; rows. Any other keeps its source.

Reading:  DB    0

publish:
  call flags
  bit 0,(hl)
  jr nz,asPlain
  call wSave
  ret c
  jr install

asPlain:
  ld a,1
  ld (Reading),a
  call pjLoad
  ret c
  ld a,(LineBuf+H_FLAGS)
  ld hl,(PjFlt)
  or h
  or l
  scf
  ret nz         ; pending or faults
  ld hl,(PjLen)
  ld a,h
  or l
  scf
  ret z          ; nothing to run
  call exInit
  ret c
  call exTbg
  ret c
  ld hl,NextT
  call wrClose
  ret c
  call packBp
  ret c
  call wrOpen
  ret c
  call wrTgt
  ret c
  ld hl,NextC
  call wrClose
  ret c

install:
  call wStaged
  ret c
  call flags
  res 2,(hl)     ; Now a saved pair.
  or a
  ret
