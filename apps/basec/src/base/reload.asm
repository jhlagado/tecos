; The last two records of BASE.COM
; occupy scratch during execution.
; Reload them only on Ctrl-B. Reject
; an incomplete or mismatched copy.

edBuild:
  ld hl,Self
  ld de,FileFCB
  ld bc,12
  ldir
  ld a,($50)
  ld (FileFCB),a
  call ioRead
  ld a,158
  ld de,bcLaunch
  call bcLoad
  ld a,159
  ld de,$5080
  call bcLoad
  ld hl,bcLaunch
  ld bc,0
bcSum:
  ld a,c
  add a,(hl)
  ld c,a
  inc hl
  add a,d
  ld d,a
  djnz bcSum
  ld b,d
BcStamp   EQU   $+1
  ld hl,0        ; build fills sum
  or a
  sbc hl,bc
  jp nz,ioError
  jp bcLaunch
bcLoad:
  ld (FileFCB+33),a
  ld c,33
  call ioDma
  or a
  jp nz,ioError
  ld d,0
  ret
Self:     DB    0,"BASE    COM"
