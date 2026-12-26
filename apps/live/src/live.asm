; LIVE.SVC: the part that stays. It
; loads one child at a time, the Disk,
; the Debugger, the Editor or the
; writer, and passes the session between
; them. The CCP enters it as a command,
; LIVE NAME.

; Tecos: the service table, calls and
; results that LIVE uses.

ABITAB    EQU   $C003
TEC_SVC   EQU   $BF40
SVCFMT    EQU   4
TN_FIND   EQU   13
TN_PARSE  EQU   18
TN_RES    EQU   29
TN_EBAD   EQU   1
RES_UNLD  EQU   1
RES_TOP   EQU   2
EXRMV     EQU   2

BDOS      EQU   5
FCBONE    EQU   $005C
DEFDMA    EQU   $0080
CR        EQU   13
LF        EQU   10
SPACE     EQU   32

MinPage   EQU   $7A+47

          ORG   $0100
HDR:      DB    'D',SVCFMT,0,1
          DW    0,0,0,0
          DB    0,0,0
          DW    0
          DB    "LIVE    "
          DB    "EX",1
Ready:    DB    2
          DW    41
ExName:   DS    8,' '
          DB    0,1
  jr Entry

; Require the Tecos services. Publish
; the name it was installed as last.

INIT:
  push bc        ; loaded name
  ld hl,ABITAB
  ld de,Tag
  ld b,4
  call match
  pop bc
  jr nz,.bad
  ld a,(hl)      ; ABIMIN
  cp 8
  jr c,.bad
  ld h,b
  ld l,c
  ld de,ExName
  ld bc,8
  ldir
  ld hl,Ready
  set 0,(hl)
  ld h,b         ; LDIR exhausted BC.
  ld l,c
  xor a
  ret

.bad:
  ld a,TN_EBAD
  scf
  ret

REMOVE:
  ld hl,Ready
  res 0,(hl)
  xor a
  ret

; CCP ignores parse errors in default
; FCBs. Parse the complete tail again.
; A second record uses 0100h before
; any project image has been loaded.

Entry:
  di
  call ownTop
  jr nz,liveBad
  ld hl,Ready
  set EXRMV,(hl)
  ld a,d         ; HDR page
  cp MinPage
  jr c,liveBad

; Keep the initial ownership pair.
; Swap rechecks it before loading.

  ex de,hl
  ld (BootRoot),hl
  ld (BootTop),hl
  ld a,b
  ld (BootGen),a
  ld hl,DEFDMA+1
  call skip
  ld de,FCBONE
  ld c,TN_PARSE
  call TEC_SVC
  jr c,.bad
  call skip
  or a
  jr nz,.bad
  ld hl,FCBONE
  cp (hl)        ; A=0, current drive
  jr nz,.bad
  inc hl
  ld a,(hl)
  cp SPACE
  jr z,.bad
  ld bc,8
  ld a,'?'
  cpir
  jr z,.bad

; A stem alone names the project.
; Any extension is a usage error.

  ld a,(hl)
  cp SPACE
  jr z,named

.bad:
  ld de,Usage
  jr report

; Z only if LIVE is still newest. Never
; remove a child that stays.

ownTop:
  ld bc,RES_TOP*256+TN_RES
  call TEC_SVC
  or a           ; query returns 0 or
                 ; TN_EBAD
  ret nz
  ld de,HDR
  sbc hl,de
  ret

liveRun:
  call supRun
  jp nc,0
  call ownTop
  jr z,liveBad
  ld hl,Ready    ; stale or retained
  res EXRMV,(hl)

liveBad:
  ld de,BadMsg

report:
  ld c,9
  call BDOS
  ld de,255*256
  ld c,108       ; command failure
  call BDOS
  rst 0          ; Warm boot after
                 ; reporting.

; The session starts with the service
; that was newest, then the newest and
; its generation.

SUP_ROOT  EQU   2
SUP_TOP   EQU   4
SUP_GEN   EQU   6
SUP_SIZE  EQU   55

VISITS    EQU   SUP_SIZE

LIVEBASE  EQU   HDR-68*256
LIVEEND   EQU   LIVEBASE+256
PROJECT   EQU   LIVEBASE+92
ROUTE     EQU   PROJECT+10

LIVEFCB   EQU   LIVEBASE+VISITS+1

%INCLUDE "lvroute.asm"

match:
  ld a,(de)
  cp (hl)
  ret nz
  inc hl
  inc de
  djnz match
  ret

skip:
  ld a,(hl)
  cp SPACE
  ret nz
  inc hl
  jr skip

Tag:      DB    "TNA",6
BadMsg:   DB    "LIVE failed$"
Usage:    DB    "Usage:",CR,LF
          DB    "LIVE <project name>$"
OVTYPE:   DB    "SVC"

%INCLUDE "lvswap.asm"
