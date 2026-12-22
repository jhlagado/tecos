SRLEFT    EQU   FWORK+0
SRRIGHT   EQU   FWORK+2
SRTOP     EQU   FWORK+6
SRBEST    EQU   FWORK+8
SRVISIT   EQU   FWORK+10
SRMASK    EQU   FWORK+12
SRWANT    EQU   FWORK+13
SRBLEN    EQU   FWORK+14
SROFF     EQU   FWORK+15
AR_SUB:
  ld d,h
  ld e,l
  push hl
  call F32I16
  pop hl
  inc hl
  bit 7,(hl)
  jp nz,ARIQ
  ret
AR_DIM:
  call ARSAVE
  ld a,(hl)
  inc hl
  or (hl)
  jp nz,ARREDIM
  xor a
  jp ARALLOC
AR_ONE:
  ld b,h
  ld c,l
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  or h
  jr z,ARONEGEN
  ld a,(hl)
  dec a
  jr nz,ARONEGEN
  inc hl
  inc hl
  ld a,e
  sub (hl)
  inc hl
  ld a,d
  sbc a,(hl)
  jr nc,ARONEGEN
  inc hl
  ex de,hl
  add hl,hl
  add hl,de
  ret
ARONEGEN:
  ld h,b
  ld l,c
  bit 7,d
  jp nz,ARIQ
  ld (ARWORD),de
  ld de,ARWORD
  ld bc,$0102
AR_ADR:
  call ARSAVE
  dec b
  jr nz,ARAGEN
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  or h
  jr z,ARAGEN
  ld a,(hl)
  dec a
  jr nz,ARAGEN
  ld b,h
  ld c,l
  inc hl
  inc hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ex de,hl
  scf
  sbc hl,de
  jr c,ARAGEN
  ld h,d
  ld l,e
  add hl,hl
  ld a,(ARSIZE)
  cp 3
  jr c,ARAONE
  add hl,de
  jr z,ARAONE
  add hl,de
ARAONE:
  add hl,bc
  ld bc,4
  add hl,bc
  ret
ARAGEN:
  ld hl,(ARCELL)
  ld a,(hl)
  inc hl
  or (hl)
  ld a,1
  call z,ARALLOC
  ld hl,(ARCELL)
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld (ARBLOCK),de
  ld a,(de)
  ld hl,ARN
  cp (hl)
  jp nz,ARBAD
  ld hl,0
  ld (ARACC),hl
  ld b,a
  ld c,b
ARAFOLD:
  dec c
  push bc
  call ARSLOTK
  push de
  call ARSIZEK
  pop de
  push hl
  or a
  sbc hl,de
  pop hl
  jp c,ARBAD
  jp z,ARBAD
  push de
  ex de,hl
  ld hl,(ARACC)
  ld a,h
  or l
  call nz,ARMUL
  pop de
  add hl,de
  ld (ARACC),hl
  pop bc
  djnz ARAFOLD
  ld hl,(ARACC)
  ld d,h
  ld e,l
  add hl,hl
  ld a,(ARSIZE)
  cp 3
  jr c,ARAOFF
  add hl,de
  jr z,ARAOFF
  add hl,de
ARAOFF:
  ex de,hl
  ld a,(ARN)
  ld l,a
  ld h,0
  inc hl
  add hl,hl
  add hl,de
  ld de,(ARBLOCK)
  add hl,de
  ret
ARSAVE:
  ld (ARCELL),hl
  ld (ARSLOT),de
  ld a,b
  ld (ARN),a
  ld a,c
  ld (ARSIZE),a
  ret
ARSLOTK:
  ld l,c
  ld h,0
  ld e,l
  ld d,h
  add hl,hl
  add hl,hl
  add hl,de
  ld de,(ARSLOT)
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ret
ARSIZEK:
  ld l,c
  ld h,0
  add hl,hl
  inc hl
  inc hl
  ld de,(ARBLOCK)
  add hl,de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ret
ARALLOC:
  ld (ARAUTO),a
  ld hl,1
  ld (ARACC),hl
  ld a,(ARN)
  ld c,a
ARCOUNT:
  dec c
  call ARSIZEC
  push bc
  ld hl,(ARACC)
  call ARMUL
  pop bc
  jp c,outMem
  ld (ARACC),hl
  inc c
  dec c
  jr nz,ARCOUNT
  ld a,(ARSIZE)
  ld e,a
  ld d,0
  call ARMUL
  jp c,outMem
  ld a,(ARN)
  ld e,a
  ld d,0
  inc de
  ex de,hl
  add hl,hl
  add hl,de
  jp c,outMem
  ld (ARBYTES),hl
  xor a
  ld (ARTRIED),a
ARROOM:
  ld hl,(RT_CTX+10)
  ld de,(ARBYTES)
  add hl,de
  jr c,ARGC
  ex de,hl
  ld hl,(RT_CTX+12)
  or a
  sbc hl,de
  jr nc,ARFITS
ARGC:
  ld a,(ARTRIED)
  or a
  jp nz,outMem
  inc a
  ld (ARTRIED),a
  call ST_GC
  jr ARROOM
ARFITS:
  ld hl,(RT_CTX+10)
  ld (ARBLOCK),hl
  ld (RT_CTX+10),de
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,(ARBYTES)
  dec bc
  ldir
  ld hl,(ARBLOCK)
  ld a,(ARN)
  ld (hl),a
  inc hl
  ld a,(ARSIZE)
  ld (hl),a
  ld c,0
ARHEAD:
  inc hl
  push hl
  call ARSIZEC   ; preserves C
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc c
  ld a,(ARN)
  cp c
  jr nz,ARHEAD
  ld hl,(ARCELL)
  ld de,(ARBLOCK)
  ld (hl),e
  inc hl
  ld (hl),d
  ret
ARSIZEC:
  ld de,11
  ld a,(ARAUTO)
  or a
  ret nz
  push bc
  call ARSLOTK
  pop bc
  inc de
  ret
ARMUL:
  ld b,h
  ld c,l
  ld hl,0
  ld a,16
ARMLOOP:
  add hl,hl
  ret c
  ex de,hl
  add hl,hl
  ex de,hl
  jr nc,ARMSKIP
  add hl,bc
  ret c
ARMSKIP:
  dec a
  jr nz,ARMLOOP
  ret
ARIQ      EQU   QHOOK
ARBAD:
  call rtMsg
          DB    14,9
          DB    "?BAD SUBSCRIPT"
ARREDIM:
  call rtMsg
          DB    14,10
          DB    "?REDIM'D ARRAY"
