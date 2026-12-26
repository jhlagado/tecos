; LIVEDBG: the Debugger. It shows the
; stopped program on the character LCD
; and takes keys from the matrix,
; leaving the console and the 9918 to
; the program.

          ORG   $0100
TEC_SVC   EQU   $BF40
TN_LSAV   EQU   27  ; LCD save and
                    ; restore.

; BDOS 47 uses the first 128 bytes for
; the chain command. After launch, help
; and labels read one disk record there,
; and labels a name's record in the
; next 128. ARTOP holds the other work
; buffers.

HSIZE     EQU   13  ; Keep Code pan.
HDEPTH    EQU   4   ; Esc history.
NACT      EQU   12  ; Active breakpoint
                    ; slots.

; NameFcb, WorkFcb, then DecRec and
; LsAt.

ARTOP     EQU   12+36+8

; The work lies between the session and
; the image.

SESSION   EQU   $-21*256
StopTag   EQU   SESSION+55
StopEnd   EQU   SESSION+512
SVCGAP    EQU   128
PROJSIZE  EQU   4864

Hdr:      DB    'D',0,0,1
          DW    0,0,0,0
          DB    0,0,0
          DW    0
          DB    "LIVEDBG "

Record:   DW    0
          DB    "LIVFILE ",3
          DW    entry

LiveSp    EQU   SESSION+27
LiveDisk  EQU   SESSION+29
SvcUser   EQU   SESSION+30
SvcEnd:   DW    0

init:
  ld hl,Record

remove:
  xor a          ; no retained hooks
  ret

; Keep the service entry in page 0.

entry:
  jp checkRun

liveInit:
  ld sp,TdbStk
  jp idxSetup

idxSnap:
  call insSnap   ; Image in RAM.

debug:
  call initArgs
  jp tdbBody     ; fresh service image

initArgs:
  ld de,DEFFCB
  ld b,164       ; 005Ch..00FFh
  call zFill
  ld hl,DEFFCB+1
  ld de,DEFFCB2+1
  ld b,11

.blank:
  ld a,' '
  ld (hl),a
  ld (de),a
  inc hl
  inc de
  djnz .blank
  ret

; Vectors are back. Restore prompt
; I/O before returning the result.

liveBack:
  di
  push af
  call ioReset
  ld a,(SvcUser)
  ld e,a
  ld c,32
  call BDOSV
  ld a,(LiveDisk)
  ld e,a
  ld c,14
  call BDOSV
  pop af
  cp 'N'
  jp z,offer

doneIO:
  push af
  call ioReset
  ld de,DEFTAIL
  call setDma

; The RAM choice still draws on the
; borrowed panel. Give it back last,
; including on refusal or Quit.

  call lcdGuest
  pop af
  ld sp,(LiveSp)
  ret

; The guest stack stays below the BDOS
; jump. The record lives above the
; caller's SP. PC, SP, main and
; alternate sets, I, interrupt enable,
; DMA, drive, user, error mode, end,
; then 005Ch..00FFh.

SRegs     EQU   SESSION+256
SIff      EQU   SRegs+25
SDma      EQU   SIff+1
SDrive    EQU   SDma+2
SUser     EQU   SDrive+1
SErr      EQU   SUser+1
SLimit    EQU   SErr+1
SArgs     EQU   SLimit+2

; Only a stop inside this COM and a
; stack with 64 bytes of headroom.
; The exit word binds the stack to
; this layout and debugger address.

stopTest:
  ld hl,(SLimit)
  call cpEnd
  scf
  ret nz
  ld hl,(SRegs)
  call cpHD
  ccf
  ret c
  ld a,h
  or a
  scf
  ret z
  ld hl,(SRegs+2)
  ld de,SESSION-192
  call cpHD
  ret c
  ld de,SESSION-4
  call cpHD
  ccf
  ret c
  ld hl,(SESSION-5)
  ld de,tdbRet
  call cpHD
  scf
  ret nz
  ld a,(SIff)
  and $F7        ; DI or EI
  cp $F3
  scf
  ret nz

.ok:
  or a
  ret

; Publish only after copying the stop.
; An ended program can only restart.

stopSave:
  xor a
  ld (StopTag),a
  call whyA
  ret nz

; Shared register image.

  ld a,(resIe)
  ld (SIff),a
  ld hl,(SvcEnd)
  ld (SLimit),hl
  call stopTest
  ret c
  ld a,(ErrMode)
  ld (SErr),a
  ld hl,DEFFCB
  ld de,SArgs
  ld bc,164      ; 005Ch..00FFh
  ldir
  ld c,25
  call bdos
  ld (SDrive),a
  ld e,$FF
  call bpUser
  ld (SUser),a
  ld a,'S'
  ld (StopTag),a
  ret

; The new service already owns the
; vectors. Restore arguments here.
; Never initialise the live SP.

stopLoad:
  xor a
  ld (StopTag),a

; Shared program end and registers.

  ld a,(SIff)
  ld (resIe),a
  ld a,(SDrive)
  ld e,a
  ld c,14
  call bdos
  ld a,(SUser)
  ld e,a
  call bpUser
  ld a,(SErr)
  ld (ErrMode),a
  ld e,a
  call bpErr
  ld hl,SArgs
  ld de,DEFFCB
  ld bc,164      ; 005Ch..00FFh
  ldir
  jp dmaBack

%INCLUDE "dbmanage.asm"

; Snapshot bytes are live only while
; Edit owns the session. Debug reads
; them back before openLive and saves
; them after the last breakpoint I/O.
; The intervening DMA record fits in
; the 164-byte argument copy.

SvcArena  EQU   SArgs
%INCLUDE "dbmain.asm"
%INCLUDE "dbcon.asm"
%INCLUDE "dbrun.asm"
%INCLUDE "dbcmds.asm"
%INCLUDE "dbfile.asm"
%INCLUDE "dblist.asm"
%INCLUDE "dbdecode.asm"
%INCLUDE "dbkeys.asm"
%INCLUDE "dbviews.asm"
%INCLUDE "dbproj.asm"
%INCLUDE "dbnames.asm"
%INCLUDE "dbguide.asm"
%INCLUDE "dblcd.asm"
%INCLUDE "dbcode.asm"
%INCLUDE "dbinsp.asm"
%INCLUDE "dbfind.asm"
%INCLUDE "dbsyms.asm"
%INCLUDE "dbdata.asm"
