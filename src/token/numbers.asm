DM128:
  ld b,20
  jr DMCOUNT
fTimes:
  ld hl,FNUM
  ld b,22
  xor a
DMCOUNT:
  push hl
  pop ix
  ld c,a
DMLOOP:
  ld l,(ix+0)
  ld h,0
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,de
  add hl,hl
  ld e,c
  add hl,de
  ld (ix+0),l
  ld c,h
  inc ix
  djnz DMLOOP
  ld a,c
  or a
  ret z
  scf
  ret
DL128:
  ld a,20
DLSPAN:
  or a
  inc b
  dec b
  ret z
DLBIT:
  push hl
  ld c,a
  or a
DLLOOP:
  rl (hl)
  inc hl
  dec c
  jr nz,DLLOOP
  pop hl
  ret c
  djnz DLBIT
  ret
DGSPAN:
  ld c,a
  ld b,0
  dec bc
  add hl,bc
  ex de,hl
  add hl,bc
  ex de,hl
  ld b,a
DGLOOP:
  ld a,(de)
  ld c,a
  ld a,(hl)
  cp c
  ret nz
  dec hl
  dec de
  djnz DGLOOP
  ret
DSSPAN:
  ld b,a
  or a
DSLOOP:
  ld a,(de)
  ld c,a
  ld a,(hl)
  sbc a,c
  ld (hl),a
  inc hl
  inc de
  djnz DSLOOP
  ret
DB128:
  ld de,19
  add hl,de
  ld bc,160
DBSEEK:
  ld a,(hl)
  or a
  jr nz,DBBYTE
  dec hl
  ld a,c
  sub 8
  ld c,a
  ret z
  jr DBSEEK
DBBYTE:
  add a,a
  ret c
  dec c
  jr DBBYTE
DPEEK:
  ld hl,(DINPUT)
  ld a,(DREM)
  or a
  ret z
  ld a,(hl)
  cp ' '
  jr z,DPSPACE
  cp 9
  jr nz,DPMAP
  ld a,(DOPT)
  bit 1,a
  jr z,DPTAB
DPSPACE:
  call DADV
  jr DPEEK
DPTAB:
  ld a,9
  ret
DPMAP:
  cp $AA
  jr z,DPTOK
  cp $AB
  ret nz
DPTOK:
  ld c,a
  ld a,(DOPT)
  bit 0,a
  ld a,c
  ret z
  sub $AA
  jr z,DPTPLUS
  ld a,'-'
  ret
DPTPLUS:
  ld a,'+'
  ret
DADV:
  ld hl,(DINPUT)
  inc hl
  ld (DINPUT),hl
  ld a,(DREM)
  dec a
  ld (DREM),a
  ret
; Decimal input accepts up to nine
; digits from the first nonzero digit
; and three exponent digits. Excess
; digits raise OVERFLOW.

F32DEC:
  push ix
  ld (DINPUT),hl
  ld (DRESULT),de
  ld a,b
  ld (DREM),a
  ld a,c
  and 3
  ld (DOPT),a
  xor a
  ld (DSIGN),a
  ld (DFRACT),a
  ld (DSIGS),a
  ld hl,0
  ld (DPOWER),hl
  ld hl,DNUM
  ld b,20
dzLoop:
  ld (hl),a
  inc hl
  ld (hl),a
  inc hl
  djnz dzLoop
  ld a,1
  ld (DDEN),a
  call DPEEK
  cp '-'
  jr nz,DPPLUS
  ld a,$80
  ld (DSIGN),a
  call DADV
  jr DPMANT
DPPLUS:
  cp '+'
  call z,DADV
DPMANT:
  call DPEEK
  cp '0'
  jr c,DPNODIG
  cp '9'+1
  jr nc,DPNODIG
  sub '0'
  ld c,a
  ld a,(DSIGS)
  or c
  jr z,DPFRAC
  ld hl,DSIGS
  ld a,(hl)
  cp 9
  jp nc,TRAP_FOV
  inc (hl)
  srl a
  inc a
  ld b,a
  ld a,c
  ld hl,DNUM
  call DMCOUNT
DPFRAC:
  ld a,(DOPT)
  bit 2,a
  jr z,DPDIGEND
  ld a,(DFRACT)
  inc a
  ld (DFRACT),a
DPDIGEND:
  call DADV
  jr DPMANT
DPNODIG:
  cp '.'
  jr nz,DPEXPO
  ld a,(DOPT)
  bit 2,a
  jr nz,DPEND
  set 2,a
  ld (DOPT),a
  call DADV
  jr DPMANT
DPEXPO:
  ld hl,DSTEP
  ld (hl),4
  cp 'E'
  jr nz,DPEND
  call DADV
  call DPEEK
  cp '-'
  jr nz,DPEPLUS
  ld a,(DSIGN)
  set 0,a
  ld (DSIGN),a
  call DADV
  jr DPEDIG
DPEPLUS:
  cp '+'
  call z,DADV
DPEDIG:
  call DPEEK
  cp '0'
  jr c,DPEXEND
  cp '9'+1
  jr nc,DPEXEND
  sub '0'
  ld c,a
  ld hl,(DPOWER)
  ld a,(DSTEP)
  dec a
  jp z,TRAP_FOV
  ld (DSTEP),a
DPEMUL:
  add hl,hl
  ld e,l
  ld d,h
  add hl,hl
  add hl,hl
  add hl,de
  ld e,c
  ld d,0
  add hl,de
DPESTORE:
  ld (DPOWER),hl
  call DADV
  jr DPEDIG
DPEXEND:
  ld a,(DSIGN)
  bit 0,a
  jr z,DPEND
  ld de,(DPOWER)
  ld hl,0
  or a
  sbc hl,de
  ld (DPOWER),hl
DPEND:
DROUND:
  ld a,(DSIGS)
  or a
  jp z,DZERO
  ld hl,(DPOWER)
  ld a,h
  or l
  jr nz,DRLONG
  ld a,(DFRACT)
  or a
  jr nz,DRLONG
  ld a,(DSIGS)
  cp 8
  jr nc,DRLONG
  ld hl,(DNUM)
  ld a,(DNUM+2)
  ld b,23
DRWHOLE:
  bit 7,a
  jr nz,DRWDONE
  add hl,hl
  rla
  dec b
  jr DRWHOLE
DRWDONE:
  ld (DQUOT),hl
  ld (DQUOT+2),a
  ld l,b
  ld h,0
  jp DRBIAS
DRLONG:
  ld a,(DFRACT)
  ld e,a
  ld d,0
  ld hl,(DPOWER)
  or a
  sbc hl,de
  ld (DPOWER),hl
  ld a,(DSIGS)
  dec a
  ld e,a
  ld d,0
  add hl,de
  ld de,39
  add hl,de
  bit 7,h
  jp nz,DZERO
  ld de,79
  or a
  sbc hl,de
  jp nc,DFOV
  ld a,(DPOWER)  ; bounded by decimal range
  ld de,DNUM
  or a
  jr z,DRBITS
  jp p,tens
  neg
  ld de,DDEN
tens:
  push af
  push de
  ex de,hl
  xor a
  call DM128
  pop de
  pop af
  dec a
  jr nz,tens
DRBITS:
  ld hl,DNUM
  call DB128
  ld (DPOWER),bc
  ld hl,DDEN
  call DB128
  ld hl,(DPOWER)
  or a
  sbc hl,bc
  ld (DPOWER),hl
  ld a,l
  ld hl,DDEN
  jr nc,align
  neg
  ld hl,DNUM
align:
  ld b,a
  call DL128
  ld hl,DDEN
  call DB128
  ld a,c
  rrca
  rrca
  rrca
  and $1F
  inc a
  ld (DOPT),a
  call compare
  ld hl,(DPOWER)
  ld a,24
  jr nc,bounds
  dec hl
  inc a
bounds:
  bit 7,h
  jr z,positive
  ld b,a
  ld a,l
  cp $81
  jp c,DZERO
  ld a,b
  jr nz,divInit
  inc hl
  dec a
  jr divInit
positive:
  bit 7,l
  jp nz,DFOV
divInit:
  ld (DPOWER),hl
  ld (DSTEP),a
  ld hl,0
  ld (DQUOT),hl
  ld (DQUOT+2),hl
divide:
  call compare
  jr c,noBit
  ld hl,DNUM
  ld de,DDEN
  ld a,(DOPT)
  call DSSPAN
  scf
  jr setBit
noBit:
  or a
setBit:
  ld hl,DQUOT
  ld b,3
qloop:
  rl (hl)
  inc hl
  djnz qloop
  ld hl,DNUM
  ld a,(DOPT)
  ld b,1
  call DLSPAN
  ld hl,DSTEP
  dec (hl)
  jr nz,divide
  call compare
  ld hl,DQUOT
  call fRound
DRPACK:
  ld a,(DQUOT+3)
  or a
  jr z,DRHIDDEN
  ld a,$80
  ld (DQUOT+2),a
  ld hl,DPOWER
  inc (hl)
  jr nz,DRHIDDEN
  inc hl
  inc (hl)
DRHIDDEN:
  ld a,(DQUOT+2)
  bit 7,a
  jr z,DZERO
  ld hl,(DPOWER)
  ld a,h
  or a
  jr nz,DRBIAS
  ld a,l
  cp 128
  jr nc,DFOV
DRBIAS:
  ld de,127
  add hl,de
  ld a,l
  rrca
  and $80
  ld c,a
  ld a,(DQUOT+2)
  and $7F
  or c
  ld e,a
  ld a,l
  srl a
  ld d,a
  ld a,(DSIGN)
  and $80
  or d
  ld d,a
  ld hl,(DQUOT)
  jr DFINISH
DFOV:
  jp TRAP_FOV
DZERO:
  ld hl,0
  ld de,0
DFINISH:
  ld bc,(DRESULT)
  call FLSTORE
  ld hl,(DINPUT)
  ld a,(DREM)
  ld b,a
  pop ix
  ret
compare:
  ld hl,DNUM
  ld de,DDEN
  ld a,(DOPT)
  jp DGSPAN
FNUM      EQU   FWORK
FDEN      EQU   FWORK+22
FTMP      EQU   FWORK+44
FQUOT     EQU   FWORK+66
FDEC      EQU   FWORK+70
FSIGN     EQU   FWORK+71
FCOUNT    EQU   FWORK+72
FDIGLEN   EQU   FWORK+72
FTEXT     EQU   FWORK+44
F32FMT:
  push ix
  call F32LOAD
  or a
  jp z,FZEROV
  ld c,a
  ld a,d
  and $80
  ld (FSIGN),a
  set 7,e
  ld d,0
  ld (FNUM),hl
  ld (FNUM+2),de
  ld hl,FNUM+4
  ld b,40
  xor a
FZINIT:
  ld (hl),a
  inc hl
  djnz FZINIT
  inc a
  ld (FDEN),a
  ld a,c
  sub 150
  ld hl,FNUM
  jr nc,FDSHIFT
  neg
  ld hl,FDEN
FDSHIFT:
  ld b,a
  ld a,22
  call DLSPAN
FNORM:
  xor a
  ld (FDEC),a
  call fDenCmp
  jr c,FDOWN
FUP:
  call fCopy
  ld b,22
  xor a
  call DMCOUNT
  call fTmpCmp
  jr c,FPRECI
  ld hl,FTMP
  ld de,FDEN
  ld bc,22
  ldir
  ld hl,FDEC
  inc (hl)
  jr FUP
FDOWN:
  call fTimes
  ld hl,FDEC
  dec (hl)
  call fDenCmp
  jr c,FDOWN
FPRECI:
  ld a,6
  ld (FCOUNT),a
FMULT:
  call fTimes
  ld hl,FCOUNT
  dec (hl)
  jr nz,FMULT
  call fCopy
  ld a,22
  ld b,24
  call DLSPAN
  ld hl,0
  ld (FQUOT),hl
  ld (FQUOT+2),hl
  ld a,25
  ld (FCOUNT),a
FQDIV:
  call fTmpCmp
  jr c,FBIT0
  ld hl,FNUM
  ld de,FTMP
  ld a,22
  call DSSPAN
  scf
  jr FQBIT
FBIT0:
  or a
FQBIT:
  ld hl,FQUOT
  ld b,4
FQLOOP:
  rl (hl)
  inc hl
  djnz FQLOOP
  ld hl,FTMP+21
  ld b,22
  or a
fHalf:
  rr (hl)
  dec hl
  djnz fHalf
  ld hl,FCOUNT
  dec (hl)
  jr nz,FQDIV
  ld hl,FNUM
  ld a,22
  ld b,1
  call DLSPAN
  call fDenCmp
  ld hl,FQUOT
  call fRound
FDCARRY:
  ld hl,(FQUOT)
  ld de,$9680
  or a
  sbc hl,de
  jr nz,FDIGITS
  ld a,(FQUOT+2)
  cp $98
  jr nz,FDIGITS
  ld hl,$4240
  ld (FQUOT),hl
  ld hl,$000F
  ld (FQUOT+2),hl
  ld hl,FDEC
  inc (hl)
FDIGITS:
  ld hl,(FQUOT)
  ld a,(FQUOT+2)
  ld e,a
  ld ix,FNUM+6
  ld c,7
fDigit:
  ld b,24
  xor a
fDiv10:
  add hl,hl
  rl e
  rla
  cp 10
  jr c,fLess
  sub 10
  inc l
fLess:
  djnz fDiv10
  add a,'0'
  ld (ix+0),a
  dec ix
  dec c
  jr nz,fDigit
  ld hl,FNUM+6
  ld b,7
FTRIM:
  ld a,(hl)
  cp '0'
  jr nz,FTRIMEND
  dec hl
  djnz FTRIM
FTRIMEND:
  ld a,b
  ld (FDIGLEN),a
  jr FFORM
FZEROV:
  xor a
  ld (FSIGN),a
  ld (FDEC),a
  ld a,'0'
  ld (FNUM),a
  ld a,1
  ld (FDIGLEN),a
FFORM:
  ld de,FTEXT
  ld a,(FSIGN)
  or a
  ld a,' '
  jr z,FSIGNOUT
  ld a,'-'
FSIGNOUT:
  ld (de),a
  inc de
  ld a,(FDEC)
  bit 7,a
  jr nz,FNEG
  cp 7
  jr nc,FSCI
  inc a
  ld c,a
  ld a,(FDIGLEN)
  ld b,a
  ld hl,FNUM
FPOS:
  ld a,b
  or a
  ld a,'0'
  jr z,FPOSPUT
  ld a,(hl)
  inc hl
  dec b
FPOSPUT:
  ld (de),a
  inc de
  dec c
  jr nz,FPOS
  ld a,b
  or a
  jp z,FFINISH
  ld a,'.'
  ld (de),a
  inc de
  jr FPRDIG
FNEG:
  cp $FE
  jr c,FSCI
  ld a,'.'
  ld (de),a
  inc de
  jr nz,FNDIG
  ld a,'0'
  ld (de),a
  inc de
FNDIG:
  ld a,(FDIGLEN)
  ld b,a
  ld hl,FNUM
FPRDIG:
  ld c,b
  ld b,0
  ldir
  jr FFINISH
FSCI:
  ld hl,FNUM
  ld a,(hl)
  ld (de),a
  inc de
  inc hl
  ld a,(FDIGLEN)
  dec a
  ld b,a
  jr z,FEXP
  ld a,'.'
  ld (de),a
  inc de
FSCIDIG:
  ld c,b
  ld b,0
  ldir
FEXP:
  ld a,'E'
  ld (de),a
  inc de
  ld a,(FDEC)
  ld c,'+'
  bit 7,a
  jr z,FEXPTENS
  neg
  ld c,'-'
FEXPTENS:
  ex de,hl
  ld (hl),c
  inc hl
  ex de,hl
  ld b,'0'
FEXPDIV:
  cp 10
  jr c,FEXPDONE
  sub 10
  inc b
  jr FEXPDIV
FEXPDONE:
  ld c,a
  ld a,b
  ld (de),a
  inc de
  ld a,c
  add a,'0'
  ld (de),a
  inc de
FFINISH:
  xor a
  ld (de),a
  ld hl,FTEXT
  ld a,e
  sub l
  ld b,a
  pop ix
  ret
fRound:
  ret c
  jr nz,fInc
  bit 0,(hl)
  ret z
fInc:
  inc (hl)
  ret nz
  inc hl
  jr fInc

fDenCmp:
  ld de,FDEN+21
  jr fCmp
fTmpCmp:
  ld de,FTMP+21
fCmp:
  ld hl,FNUM+21
  ld b,22
  jp DGLOOP

fCopy:
  ld hl,FDEN
  ld de,FTMP
  ld bc,22
  ldir
  ld hl,FTMP
  ret
FMTEND:
F32CMP:
  dec a
  cp 7
  jp nc,TRAP_IQ
  inc a
  exx
  push bc
  push de
  push hl
  exx
  push hl
  push af
  push de
  call F32LOAD
  exx
  pop hl
  call F32LOAD
  exx
  ld a,d
  exx
  xor d
  exx
  and $80
  jr nz,CMPSIGN
  ld a,d
  exx
  cp d
  exx
  jr nz,CMPDIFF
  ld a,e
  exx
  cp e
  exx
  jr nz,CMPDIFF
  ld a,h
  exx
  cp h
  exx
  jr nz,CMPDIFF
  ld a,l
  exx
  cp l
  exx
  jr nz,CMPDIFF
  ld a,2
  jr CMPTEST
CMPDIFF:
  ld a,1
  jr nc,CMPMAG
  ld a,4
CMPMAG:
  bit 7,d
  jr z,CMPTEST
  xor 5
  jr CMPTEST
CMPSIGN:
  ld a,1
  bit 7,d
  jr z,CMPTEST
  ld a,4
CMPTEST:
  ld b,a
  pop af
  and b
  ld de,0
  ld hl,0
  jr z,CMPSTORE
  ld de,$BF80
CMPSTORE:
  pop bc
  ld a,l
  ld (bc),a
  inc bc
  ld a,h
  ld (bc),a
  inc bc
  ld a,e
  ld (bc),a
  inc bc
  ld a,d
  ld (bc),a
  exx
  pop hl
  pop de
  pop bc
  exx
  ret
CMPEND:
F32FLO:
  push hl
  call FLCALC
  pop bc
  jp FLSTORE
F32ADR:
  scf
  jr FIKIND
F32I16:
  or a
FIKIND:
  push af
  push de
  push hl
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld h,b
  ld l,c
  bit 7,d
  jr z,FIPOS
  ld a,d
  cp $BF
  jr nz,FIFLOOR
  ld a,e
  xor $80
  or h
  or l
  jr nz,FIFLOOR
  pop hl
  ld hl,$FFFF
  jr FIWRITE
FIFLOOR:
  pop hl
  call FLCALC
  jr FIHAVE
FIPOS:
  pop af
FIHAVE:
  ld b,d         ; only bit 7 is used
  ld a,e
  rla
  ld a,d
  adc a,a        ; unsigned exponent
  jr z,FIZERO
  cp 142
  jr c,FIMAG
  jp nz,TRAP_IQ
  bit 7,b
  jr nz,FIMIN
  ld c,e
  pop de
  pop af
  push af
  push de
  ld e,c
  jp nc,TRAP_IQ
  ld a,142
  jr FIMAG
FIMIN:
  ld a,e
  or h
  or l
  jp nz,TRAP_IQ
  ld hl,$8000
  jr FIWRITE
FIMAG:
  ld c,a
  ld a,150
  sub c
  cp 24
  jr nc,FIZERO
  set 7,e
  cp 16
  jr c,FIBYTE
  ld l,e
  ld h,0
  ld e,h
  sub 16
FIBYTE:
  cp 8
  jr c,FIBITS
  ld l,h
  ld h,e
  ld e,0
  sub 8
FIBITS:
  or a
  jr z,FISIGN
  ld c,a
FISHIFT:
  srl e
  rr h
  rr l
  dec c
  jr nz,FISHIFT
FISIGN:
  bit 7,b
  jr z,FIWRITE
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a
  jr FIWRITE
FIZERO:
  ld hl,0
FIWRITE:
  pop de
  pop af
  ld a,l
  ld (de),a
  inc de
  ld a,h
  ld (de),a
  ret
I16F32:
  ld c,(hl)
  inc hl
  ld h,(hl)
  ld l,c
ipValue:
  push de
ipWord:          ; target on stack
  ld a,h
  and $80
  ld b,a
  jr z,IPMAG
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a
IPMAG:
  ld de,0
  ld a,h
  or l
  jr z,IPOUT
  ld a,h
  or a
  ld a,142
  jr nz,IPBYTE
  ld h,l
  ld l,e
  ld a,134
IPBYTE:
  ld e,h
  ld h,l
  ld l,0
IPNORM:
  bit 7,e
  jr nz,IPPACK
  add hl,hl
  rl e
  dec a
  jr IPNORM
IPPACK:
  res 7,e
  bit 0,a
  jr z,IPEXP
  set 7,e
IPEXP:
  srl a
  or b
  ld d,a
IPOUT:
  pop bc
  jp FLSTORE
I16MUL:
  call WDIMUL
  ret nc
IMBIG:
  jp TRAP_IQ
WDIMUL:
  ld a,h
  xor d
  ld c,a
  bit 7,h
  jr z,imFirst
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a
imFirst:
  ex de,hl
  bit 7,h
  jr z,imSecond
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a
imSecond:
  ld a,h
  or a
  jr z,imShort
  ex de,hl
  ld a,h
  or a
  scf
  ret nz
imShort:
  ld a,l
  ld hl,0
  ld b,4
imStep:
  add hl,hl
  ret c
  add a,a
  jr nc,imEven
  add hl,de
  ret c
imEven:
  add hl,hl
  ret c
  add a,a
  jr nc,imNext
  add hl,de
  ret c
imNext:
  djnz imStep
  bit 7,c
  jr nz,imMinus
  ld a,h
  rlca
  ret
imMinus:
  bit 7,h
  jr nz,imLimit
  call IMNEG
  or a
  ret
imLimit:
  ld a,h
  xor $80
  or l
  ret z
  scf
  ret
IMPLUS:
  bit 7,h
  jr nz,IMBIG
  ret
IMABS:
  bit 7,h
  ret z
IMNEG:
  xor a
  sub l
  ld l,a
  sbc a,a
  sub h
  ld h,a
  ret
IDCORE:
  ld a,h
  ld c,a
  xor d
  ld b,a
  push bc
  call IMABS
  ex de,hl
  call IMABS
  ex de,hl
  ld a,h
  ld c,l
  ld hl,0
  ld b,16
IDSTEP:
  sla c
  rla
  adc hl,hl
  sbc hl,de
  jr nc,IDGOES
  add hl,de
  jr IDNEXT
IDGOES:
  inc c
IDNEXT:
  djnz IDSTEP
  ld d,a
  ld e,c
  ex de,hl
  pop bc
  ret
I16DIV:
  call IDCORE
  bit 7,b
  jr z,IMPLUS
  call IMNEG
  ld a,d
  or e
  ret z
  dec hl
  ret
I16IDV:
  call IDCORE
  bit 7,b
  jr z,IMPLUS
  jr IMNEG
I16MOD:
  call IDCORE
  ex de,hl
  bit 7,c
  ret z
  jr IMNEG
pairI16:
  ex de,hl
  push de
  ld de,LOGWORK+2
  call F32I16
  pop hl
  ld de,LOGWORK
  call F32I16
  ld de,(LOGWORK+2)
  ret
F32IDM:
  push af
  push hl
  call pairI16
  ld a,d
  or e
  jr z,IDZERO
  pop bc
  pop af
  push bc
  or a
  jr nz,IDREM
  call I16IDV
  jr IDSTORE
IDREM:
  call I16MOD
IDSTORE:
  pop de
  call ipValue
  or a
  ret
IDZERO:
  pop hl
  pop af
  scf
  ret
IDWORK    EQU   FWORK
FLCALC:
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld h,b
  ld l,c
  ld a,e
  rla            ; low exponent bit
  ld a,d
  adc a,a        ; shift out the sign
  jr z,FLZERO
  cp $FF
  jp z,TRAP_IQ
  cp 150
  ret nc
  cp 127
  jr c,FLSMALL
  ld c,a
  ld a,150
  sub c
  ld c,a
  push af
  ld a,d
  and $80
  ld b,a
FLRIGHT:
  srl d
  rr e
  rr h
  rr l
  jr nc,RFLNEXT
  set 0,b
RFLNEXT:
  dec c
  jr nz,FLRIGHT
  pop af
  ld c,a
  bit 7,b
  jr z,FLLEFT
  bit 0,b
  jr z,FLLEFT
  inc hl
  ld a,h
  or l
  jr nz,FLLEFT
  inc de
FLLEFT:
  add hl,hl
  rl e
  rl d
  dec c
  jr nz,FLLEFT
  ret
FLSMALL:
  bit 7,d
  jr z,FLZERO
  ld de,$BF80
  ld hl,0
  ret
FLZERO:
  ld de,0
  ld hl,0
  ret
FLSTORE:
  ld a,l
  ld (bc),a
  inc bc
  ld a,h
  ld (bc),a
  inc bc
  ld a,e
  ld (bc),a
  inc bc
  ld a,d
  ld (bc),a
  ret
F32LOG:
  cp 4
  jp nc,TRAP_IQ
  push hl
  push af
  or a
  jr z,LNOT
  call pairI16
  pop af
  dec a
  jr z,LAND
  dec a
  jr z,LOR
  call iaXor
  jr LSTORE
LOR:
  call iaOr
  jr LSTORE
LAND:
  call iaBits
  jr LSTORE
LNOT:
  ld de,LOGWORK
  call F32I16
  pop af
  ld a,l
  cpl
  ld l,a
  ld a,h
  cpl
  ld h,a
LSTORE:
  jp ipWord
LOGEND:
