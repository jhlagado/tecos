ST_CAT:
  ld (SRLEFT),hl
  ld (SRRIGHT),de
  ld a,(de)
  add a,(hl)
  jp c,STLONG
  call STALLOC
  push hl        ; new string
  ex de,hl
  ld hl,(SRLEFT)
  call STCOPY
  ld hl,(SRRIGHT)
  call STCOPY
  jp STSDONE
ST_CHR:
  ld (SRLEFT),hl
  ld c,(hl)
  ld b,1
  jr STGMAKE
ST_STG:
  ld (SRLEFT),hl
  ld b,(hl)
  ex de,hl
  ld c,(hl)
  or a
  jr z,STGMAKE
  inc c
  dec c
  jp z,STIQ
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld c,(hl)
STGMAKE:
  push bc
  ld a,b
  call STALLOC
  pop bc
  ex de,hl
  ld hl,(SRLEFT)
  ld (hl),b
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc b
  dec b
  ret z
STGFILL:
  ld a,c
  ld (de),a
  inc de
  djnz STGFILL
  ret
ST_KEY:
  ld (SRLEFT),de
  call getPoll
  ld c,a
  ld b,1
  or a
  jr nz,STGMAKE
  ld b,a
  jr STGMAKE
ST_SUB:
  ld (SRLEFT),hl
  ld (SRRIGHT),de
  ld c,(hl)
  ld b,a
  ld a,(de)
  ld l,a
  ld a,b
  cp 2
  jr nc,STSMID
  ld a,l
  cp c
  jr c,STSN
  ld a,c
STSN:
  ld e,a
  ld d,0
  dec b
  jr nz,STSTAKE
  ld a,c
  sub e
  ld d,a
  jr STSTAKE
STSMID:
  ld a,l
  or a
  jp z,STIQ
  dec a
  ld d,a
  ld e,255
  ld a,b
  cp 3
  jr z,STSCLIP
  push de
  ld hl,(SRRIGHT)
  ld de,5
  add hl,de
  pop de
  ld e,(hl)
STSCLIP:
  ld a,c
  sub d
  jr nc,STSROOM
  xor a
STSROOM:
  cp e
  jr nc,STSTAKE
  ld e,a
STSTAKE:
  ld a,d
  ld (SROFF),a
  ld a,e
  call STALLOC
  ex de,hl
  ld hl,(SRLEFT)
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld a,(SROFF)
  ld c,a
  ld b,0
  add hl,bc
STTAKE:
  push de
  ld a,(SRWANT)
  ld c,a
  or a
  jr z,STSDONE
  ldir
STSDONE:
  pop de
  ld hl,(SRLEFT)
  ld a,(SRWANT)
  ld (hl),a
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  ret
STIQ      EQU   QHOOK
ST_MAKE:
  ld (SRLEFT),de
  ld (SRRIGHT),hl
  ld a,b
  call STALLOC
  ex de,hl
  ld hl,(SRRIGHT)
  ld b,0
  jr STTAKE
STCOPY:
  ld c,(hl)
  ld b,0
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld a,c
  or a
  ret z
  ldir
  ret
ST_CMP:
  ld (SRLEFT),hl
  ld (SRMASK),a
  ld b,(hl)
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl
  ld c,(hl)
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl
STCLOOP:
  ld a,b
  or a
  jr z,STCLEND
  ld a,c
  or a
  jr z,STCGT
  ld a,(de)
  cp (hl)
  jr c,STCGT
  jr nz,STCLT
  inc hl
  inc de
  dec b
  dec c
  jr STCLOOP
STCLEND:
  ld a,c
  or a
  ld a,2
  jr z,STCSET
STCLT:
  ld a,4
  jr STCSET
STCGT:
  ld a,1
STCSET:
  ld hl,SRMASK
  and (hl)
  add a,$FF      ; carry on true
  sbc a,a
  ld hl,(SRLEFT)
  dec hl
  ld (hl),2
  inc hl
  ld (hl),a
  inc hl
  ld (hl),a
  ret
STALLOC:
  ld (SRWANT),a
  ld hl,0
  or a
  ret z
  call STTRY
  ret nc
  call ST_GC
  ld a,(SRWANT)
  call STTRY
  ret nc
  jp outMem
STTRY:
  ld e,a
  ld d,0
  ld hl,(RT_CTX+12)
  or a
  sbc hl,de
  ret c
  ex de,hl
  ld hl,(RT_CTX+10)
  or a
  sbc hl,de
  jr z,STTFIT
  ccf
  ret c
STTFIT:
  ex de,hl
  ld (RT_CTX+12),hl
  ret
STLONG:
  call rtMsg
          DB    16,15
          DB    "?STRING TOO LONG"
ST_GC:
  ld hl,(Clip)
  ld (SRTOP),hl
STGLOOP:
  ld hl,0
  ld (SRBEST),hl
  ld hl,STFIND
  ld (SRVISIT),hl
  call STWALK
  ld hl,(SRBEST)
  ld a,h
  or l
  jr z,STGDONE
  ld a,(SRBLEN)
  ld c,a
  ld b,0
  ld hl,(SRTOP)
  or a
  sbc hl,bc
  ld (SRTOP),hl
  ex de,hl
  ld hl,(SRBEST)
  or a
  sbc hl,de
  jr z,STGFIX
  add hl,de
  add hl,bc
  dec hl
  ex de,hl
  add hl,bc
  dec hl
  ex de,hl
  lddr
STGFIX:
  ld hl,STREPT
  ld (SRVISIT),hl
  call STWALK
  jr STGLOOP
STGDONE:
  ld hl,(SRTOP)
  ld (RT_CTX+12),hl
  ret
STWALK:
  ld hl,(StrBase)
  ld de,(StrLen)
STWCELL:
  ld a,d
  or e
  jr z,STWSLOT
  call STVISIT
  inc hl
  inc hl
  inc hl
  dec de
  dec de
  dec de
  jr STWCELL
STWSLOT:
  ld hl,VStk
STWSLP:
  ex de,hl
  ld hl,(RT_CTX+8)
  or a
  sbc hl,de
  ex de,hl
  jr z,STWARR
  jr c,STWARR
  ld a,(hl)
  inc hl
  dec a
  call z,STVISIT
  ld de,4
  add hl,de
  jr STWSLP
STWARR:
  ld hl,(RT_CTX+20)
  ld a,h
  or l
  ret z
STWBLK:
  ex de,hl
  ld hl,(RT_CTX+10)
  or a
  sbc hl,de
  ex de,hl
  ret z
  ld b,(hl)
  inc hl
  ld c,(hl)
  inc hl
  ld de,1
STWDIM:
  push bc
  ld a,(hl)
  inc hl
  push hl
  ld h,(hl)
  ld l,a
  call ARMUL
  ex de,hl
  pop hl
  inc hl
  pop bc
  djnz STWDIM
  ld a,c
  cp 3
  jr nz,STWSKIP
STWELEM:
  ld a,d
  or e
  jr z,STWBLK
  call STVISIT
  inc hl
  inc hl
  inc hl
  dec de
  jr STWELEM
STWSKIP:
  push hl
  ex de,hl
  ld e,c
  ld d,0
  call ARMUL
  pop de
  add hl,de
  jr STWBLK
STVISIT:
  push hl
  push de
  push bc
  call STCALL
  pop bc
  pop de
  pop hl
  ret
STCALL:
  push hl
  ld hl,(SRVISIT)
  ex (sp),hl
  ret
STFIND:
  ld a,(hl)
  or a
  ret z
  ld c,a
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld hl,(RT_CTX+12)
  ex de,hl
  or a
  sbc hl,de
  ret c
  add hl,de
  ex de,hl
  ld hl,(SRTOP)
  scf
  sbc hl,de
  ret c
  ld hl,(SRBEST)
  scf
  sbc hl,de
  ret nc
  ld (SRBEST),de
  ld a,c
  ld (SRBLEN),a
  ret
STREPT:
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  push hl
  ld hl,(SRBEST)
  or a
  sbc hl,de
  pop hl
  ret nz
  ld de,(SRTOP)
  ld (hl),d
  dec hl
  ld (hl),e
  ret
