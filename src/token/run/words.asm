ARWORD    EQU   FWORK+16
ARCELL    EQU   FWORK+18
ARSLOT    EQU   FWORK+20
ARBLOCK   EQU   FWORK+22
ARACC     EQU   FWORK+24
ARBYTES   EQU   FWORK+26
ARN       EQU   FWORK+28
ARSIZE    EQU   FWORK+29
ARAUTO    EQU   FWORK+30
ARTRIED   EQU   FWORK+31
; RND borrows the work of SQR for its
; argument and result, as neither runs
; inside the other.

RndIn     EQU   MQ
RndOut    EQU   MQ+4

; RND updates the argument at HL.

RN_FN:
  ld (MFDST),hl
  ld de,RndIn
  call copy4
  call FRND
  ld hl,RndOut
  ld de,(MFDST)
  jp copy4
FRND:
  ld hl,(RndIn+2)
  ld a,l
  and $80
  ld b,a
  ld a,h
  and $7F
  or b
  jr z,MRNDR
  bit 7,h
  jr z,MRNDNZ
  ld hl,RndIn+3
  ld a,(hl)
  push af
  res 7,(hl)
  ld hl,RndIn
  ld de,RT_CTX+24
  ld b,4
MRNDS:
  ld a,(hl)
  xor $A5
  ld (de),a
  inc hl
  inc de
  djnz MRNDS
  pop af
  ld (RndIn+3),a
  jr MRNDNZ
MRNDR:
  ld a,r
  ld b,a         ; retain R bit 7
  add a,15       ; 15 fewer fetches
  xor b
  and $7F
  xor b
  ld hl,RT_CTX+27
  xor (hl)
  ld (hl),a
MRNDNZ:
  ld hl,(RT_CTX+24)
  ld a,h
  or l
  ld hl,(RT_CTX+26)
  or h
  or l
  jr nz,MRNDGO
  ld a,1
  ld (RT_CTX+24),a
MRNDGO:
  ld hl,(RT_CTX+24)
  ld a,(RT_CTX+26)
  ld d,a
  ld e,h
  ld h,l
  ld l,0
  call rShift
  ld hl,(RT_CTX+26)
  srl h
  rr l
  ld de,(RT_CTX+24)
  ld a,l
  xor e
  ld l,a
  ld a,h
  xor d
  ld h,a
  ld (RT_CTX+24),hl
  ld de,(RT_CTX+26)
  call rShift
  ld hl,(RT_CTX+25)
  ld a,(RT_CTX+27)
  ld c,a
  ld b,126
  ld a,c
  or h
  or l
  jr z,MRZERO
MRNORM:
  bit 7,c
  jr nz,MRPACK
  add hl,hl
  rl c
  dec b
  jr MRNORM
MRZERO:
  ld b,0
  ld c,b
MRPACK:
  ld (RndOut),hl
  ld a,c
  and $7F
  srl b
  jr nc,MRP2
  or $80
MRP2:
  ld (RndOut+2),a
  ld a,b
  ld (RndOut+3),a
  ld hl,(RndIn+2)
  bit 7,h
  ret nz
  ld de,$3F80
  or a
  sbc hl,de
  ret c
  jr nz,rRange
  ld hl,(RndIn)
  ld a,h
  or l
  ret z
rRange:
  ld hl,RndIn
  call F32FLO
  ld hl,RndOut
  ld de,RndIn
  ld a,2
  call F32BIN
  ld hl,RndOut
  call F32FLO
  ld hl,RndOut
  ld de,oneF
  xor a
  jp F32BIN
rShift:
  ld b,5
rSl:
  add hl,hl
  rl e
  rl d
  djnz rSl
  ld bc,(RT_CTX+24)
  ld a,c
  xor l
  ld l,a
  ld a,b
  xor h
  ld h,a
  ld (RT_CTX+24),hl
  ld hl,(RT_CTX+26)
  ld a,l
  xor e
  ld l,a
  ld a,h
  xor d
  ld h,a
  ld (RT_CTX+26),hl
  ret
WD_OP:
  push bc
  push hl
  push de
  ld a,(de)
  ld c,a
  inc de
  ld a,(de)
  ld d,a
  ld e,c
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld a,b
  cp $E0
  jr nc,WDREL
  cp $AA
  jr z,WDADD
  cp $AB
  jr z,RWDSUB
  cp $AC
  jr z,WDMUL
  cp 175
  jr z,WDAND
  cp $B0
  jr z,WDOR
  cp $DC
  jr z,WDXOR
  ld a,d
  or e
  jr z,WDZERO
  ld a,d
  and e
  inc a
  jr nz,WDDIV
  ld a,h
  xor $80
  or l
  jr z,WDOVF
WDDIV:
  ld a,b
  cp $5C
  jr z,WDIDV
  call I16MOD
  jr RWDPUT
WDIDV:
  call I16IDV
  jr RWDPUT
WDAND:
  call iaBits
  jr RWDPUT
WDOR:
  call iaOr
  jr RWDPUT
WDXOR:
  call iaXor
  jr RWDPUT
WDADD:
  or a
  adc hl,de
  jp pe,WDOVF
  jr RWDPUT
RWDSUB:
  or a
  sbc hl,de
  jp pe,WDOVF
  jr RWDPUT
WDMUL:
  call WDIMUL
  jr c,WDOVF
  jr RWDPUT
WDREL:
  and 7
  ld c,a
  ld a,h
  xor $80
  ld h,a
  ld a,d
  xor $80
  ld d,a
  or a
  sbc hl,de
  ld b,2
  jr z,WDRHAVE
  ld b,4
  jr c,WDRHAVE
  ld b,1
WDRHAVE:
  ld a,c
  and b
  ld hl,0
  jr z,RWDPUT
  dec hl
RWDPUT:
  pop de
  pop de
  pop bc
  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
  pop hl
  ret
WDZERO:
  jp DHOOK
WDOVF:
  pop de
  pop hl
  pop bc
  jp promote
WD_F32:
  dec hl
  ld a,(hl)
  inc hl
  cp 2
  ret nz
  push bc
  push de
  push hl
  dec hl
  ld (hl),0
  inc hl
  ld d,h
  ld e,l
  call I16F32
  pop hl
  pop de
  pop bc
  ret
WD_NEG:
  dec hl
  ld a,(hl)
  inc hl
  cp 2
  jr nz,WDNEGF
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  ld a,d
  xor $80
  or e
  jr z,WDNEGF
  ex de,hl
  call WDNEGHL
  ex de,hl
  ld (hl),e
  inc hl
  ld (hl),d
  ret
WDNEGF:
  call WD_F32
  xor a
  jp F32UNA
WD_NOT:
  dec hl
  ld a,(hl)
  inc hl
  cp 2
  ld a,0
  jp nz,F32LOG
  ld a,(hl)
  cpl
  ld (hl),a
  inc hl
  ld a,(hl)
  cpl
  ld (hl),a
  ret
WDNEGHL   EQU   IMNEG
MFFLOOR   EQU   F32FLO
MFI16     EQU   F32ADR
BZRTEND:

; Copy an f32 from HL to DE. A is kept.

copy4:
  ld bc,4
  ldir
  ret
