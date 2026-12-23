; Run a BIN or Intel HEX program through resident MON3.
%INCLUDE "../../../src/abi.inc"
%INCLUDE "mon3.inc"

BDOS EQU $0005
CMDTAIL EQU $0080

  ORG $0100
Start:
  ld sp,StackTop
  ld a,(CMDTAIL)
  and $7F
  ld b,a
  ld hl,CMDTAIL+1
  ld de,Tail

; Copy the counted tail before the loader gets control. Trim leading
; spaces and normalize ASCII case for the service's filename parser.
.trim:
  ld a,b
  or a
  jr z,Usage
  ld a,(hl)
  cp ' '
  jr nz,.copy
  inc hl
  djnz .trim
  jr Usage

.copy:
  ld a,(hl)
  cp 'a'
  jr c,.put
  cp 'z'+1
  jr nc,.put
  and $DF
.put:
  ld (de),a
  inc de
  inc hl
  djnz .copy
  xor a
  ld (de),a

  ld a,(ABIMAJ)
  ld hl,TEC_SVC
  cp 6
  jr z,.find
  ld hl,TEC_OLD
  cp 5
  jr nz,NeedMon3
.find:
  ld (TecCall+1),hl
  ld de,Mon3Name
  ld bc,M3_VER*256+TN_FIND
  call TecCall
  jr c,NeedMon3
  ld (Table),hl

  ld ix,(Table)
  ld de,M3_BAND
  add ix,de
  ld hl,Tail
  ld de,CMDTAIL
  ld bc,($0006)    ; use the current TPA ceiling
  ld iy,RunEnd  ; exclude our code, tail and loader stack
  call CallEnt
  jr c,LoadErr

  push hl
  ld ix,(Table)
  call CallEnt  ; Activate is at table offset zero
  pop hl
  jr c,BusyErr

; Return through Tecos warm boot, also used by a guest's MON-3 reset.
  ld sp,MON3_SP
  ld de,0
  push de
  ld c,0
  jp (hl)

TecCall:
  jp 0

CallEnt:
  jp (ix)

Usage:
  ld de,UsageMsg
  jr Fail
NeedMon3:
  ld de,NeedMsg
  jr Fail
LoadErr:
  ld de,LoadMsg
  jr Fail
BusyErr:
  ld de,BusyMsg
Fail:
  ld c,9
  call BDOS
  jp 0

Mon3Name: DB "MON3    "
UsageMsg: DB "MRUN name.BIN [hex address] or name.HEX [hex address]",13,10,"$"
NeedMsg: DB "Install MON3.SVC with interface version 2 or later.",13,10,"$"
LoadMsg: DB "MON3 could not load the image at the requested address.",13,10,"$"
BusyMsg: DB "MON3 could not activate RST 10h.",13,10,"$"

Table: DW 0
Tail: DS 128
  DS 128            ; stack during the ROM and file-loader calls
StackTop:
RunEnd:
