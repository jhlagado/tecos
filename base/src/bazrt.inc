RT_RSW    EQU   $0198
RT_PRINT  EQU   $010C
RT_EOL    EQU   $0103
RT_CTX    EQU   $01C8
RT_COL    EQU   $01DA
RT_FAIL   EQU   $015B
RT_EXIT   EQU   $0153
RT_BDS    EQU   $0191
RT_EVB    EQU   $0137
GORAIS    EQU   $01E4
          DB    33,10,1,6,2,24,2,13
          DB    10,120,183,200,197,229,126,205
          DB    27,1,225,35,193,16,245,201
          DB    50,199,1,95,14,6,254,255
          DB    204,143,1,196,115,1,58,199
          DB    1,254,13,40,30,254,10,40
          DB    26,58,218,1,60,254,80,48
          DB    4,50,218,1,201,30,13,14
          DB    6,205,115,1,30,10,14,6
          DB    205,115,1,175,50,218,1,201
  jp edDone
; Fill the unused tails after the
; exit jumps without moving RT_BDS.

Dirty:    DB    0
Running:  DB    0
Cursor:   DW    0
          DS    RT_FAIL-$
  jp edFault
Builder:  DB    "BASEC "
DocName:  DB    "Untitled$"
          DS    6
          DB    221,229,253,229,8,245,8,217
          DB    197,213,229,217,205,5,0,217
          DB    225,209,193,217,8,241,8,253
          DB    225,221,225,201,14,2,205,152
          DB    1,205,115,1,175,197,213,33
          DB    8,0,17,184,1,6,5,197
          DB    6,3,26,78,119,121,18,35
          DB    19,16,247,1,5,0,9,193
          DB    16,237,209,193,201

; Swap the five jumps for the OS vectors.

  jp expr
  jp numTop
  jp varCell
  jp dropSlot
  jp rstEnd
          DB    0
          DS    24
          DW    $1234,$5A4A
  jp raiseNow
QHOOK:
  ld de,QHOOKM
  ld b,27
  ld hl,(RT_CTX)
  jp GORAIS
QHOOKM:   DB    "?ILLEGAL QUANTITY ERROR IN "
DHOOK:
  ld de,DHOOKM
  ld b,27
  ld hl,(RT_CTX)
  jp GORAIS
DHOOKM:   DB    "?DIVISION BY ZERO ERROR IN "
OHOOK:
  ld de,OHOOKM
  ld b,19
  ld hl,(RT_CTX)
  jp GORAIS
OHOOKM:   DB    "?OVERFLOW ERROR IN "
F32LOAD:
          DB    78,35,70,35,94,35,86,96
          DB    105,122,230,127,135,203,123,40
          DB    1,60,183,40,6,254,255,202
          DB    231,1,201,17,0,0,33,0
          DB    0,201
F32UNA:
          DB    254,3,210,231,1,229,245,205
          DB    81,2,241,183,40,24,61,40
          DB    33,122,179,180,181,40,29,66
          DB    17,128,63,33,0,0,203,120
          DB    40,18,203,250,24,14,122,179
          DB    180,181,40,8,122,238,128,87
          DB    24,2,203,186,193,125,2,3
          DB    124,2,3,123,2,3,122,2
          DB    201
ACORE:
          DB    253,33,233,5,217,205,215,2
          DB    253,119,5,122,230,128,253,119
          DB    7,217,253,33,229,5,205,215
          DB    2,253,119,8,122,230,128,253
          DB    119,10,201,123,23,122,143,71
          DB    40,25,123,246,128,31,253,119
          DB    3,124,31,253,119,2,125,31
          DB    253,119,1,62,0,31,253,119
          DB    0,120,201,253,119,0,253,119
          DB    1,253,119,2,253,119,3,201
          DB    253,110,0,253,102,1,253,94
          DB    2,253,86,3,122,179,180,181
          DB    40,104,6,0,203,122,32,9
          DB    4,41,203,19,203,18,242,28
          DB    3,203,125,40,28,125,230,127
          DB    32,4,203,68,40,19,36,32
          DB    16,28,32,13,20,32,10,22
          DB    128,253,52,13,32,3,253,52
          DB    14,253,126,13,253,110,14,144
          DB    48,1,45,198,1,48,1,44
          DB    71,125,183,250,126,3,32,32
          DB    120,254,255,40,27,183,32,10
          DB    122,163,164,60,32,20,87,95
          DB    103,60,203,34,203,63,203,26
          DB    253,182,12,108,99,90,87,201
          DB    55,201,175,95,103,111,253,182
          DB    12,87,201,122,230,127,79,217
          DB    122,230,127,79,217,125,217,149
          DB    217,124,217,156,217,123,217,155
          DB    217,121,217,153,217,48,12,213
          DB    229,217,227,235,193,227,235,197
          DB    217,225,209,217,123,135,122,143
          DB    217,200,79,123,135,122,143,71
          DB    145,254,26,208,79,122,217,170
          DB    230,128,87,217,122,230,128,87
          DB    121,217,203,251,1,0,0,254
          DB    8,56,14,245,121,176,79,241
          DB    69,108,99,30,0,214,8,24
          DB    238,183,40,15,203,59,203,28
          DB    203,29,203,24,48,2,203,193
          DB    61,32,241,121,183,40,2,203
          DB    192,203,122,217,203,251,32,39
          DB    125,217,133,217,111,124,217,140
          DB    217,103,123,217,139,217,95,48
          DB    66,203,27,203,28,203,29,217
          DB    203,24,48,2,203,192,217,4
          DB    120,60,32,47,195,51,2,217
          DB    175,144,71,217,125,217,157,217
          DB    111,124,217,156,217,103,123,217
          DB    155,217,95,180,181,217,176,217
          DB    40,58,203,123,32,13,217,203
          DB    32,217,237,106,203,19,5,32
          DB    241,24,41,217,120,217,254,128
          DB    56,22,32,4,203,69,40,16
          DB    44,32,13,36,32,10,28,32
          DB    7,30,128,4,120,60,40,180
          DB    203,187,203,56,48,2,203,251
          DB    120,178,87,201,17,0,0,98
          DB    106,201,217,122,238,128,87,217
          DB    195,135,3,205,180,2,253,126
          DB    10,253,174,11,253,119,12,253
          DB    126,9,183,40,103,79,253,126
          DB    8,183,40,96,6,0,129,48
          DB    1,4,214,127,48,1,5,253
          DB    119,13,253,112,14,123,246,128
          DB    79,235,175,103,111,217,213,229
          DB    203,251,6,24,125,183,32,9
          DB    108,99,95,120,214,8,71,24
          DB    243,175,183,203,69,217,40,2
          DB    25,137,31,203,28,203,29,217
          DB    203,27,203,28,203,29,16,234
          DB    253,119,3,124,181,40,2,203
          DB    195,253,115,0,225,209,217,253
          DB    117,1,253,116,2,205,4,3
          DB    208,195,51,2,253,126,12,230
          DB    128,87,30,0,99,107,201,205
          DB    180,2,253,126,9,183,202,13
          DB    2,253,126,10,253,174,11,253
          DB    119,12,253,126,8,253,150,9
          DB    111,159,103,17,131,0,25,253
          DB    117,13,253,116,14,253,110,2
          DB    253,102,3,253,94,6,253,86
          DB    7,217,213,229,253,110,0,253
          DB    102,1,253,94,4,253,86,5
          DB    217,62,27,183,217,237,82,217
          DB    237,82,48,5,217,25,217,237
          DB    90,63,217,203,17,203,16,217
          DB    203,17,203,16,217,41,217,237
          DB    106,61,32,224,124,181,217,180
          DB    181,40,2,203,193,253,113,0
          DB    253,112,1,225,209,217,253,113
          DB    2,120,230,7,253,119,3,205
          DB    4,3,208,195,51,2
F32BIN:
          DB    254,4,210,231,1,253,229,217
          DB    197,213,229,217,229,245,213,205
          DB    81,2,217,225,205,81,2,217
          DB    241,183,40,11,61,40,13,61
          DB    40,15,205,19,5,24,13,205
          DB    135,3,24,8,205,134,4,24
          DB    3,205,143,4,205,90,2,193
          DB    125,2,3,124,2,3,123,2
          DB    3,122,2,217,225,209,193,217
          DB    253,225,201
LdStack:
FWORK:    DS    73
CtA:      DB    0
CtBc:     DW    0
CtDe:     DW    0
CtHl:     DW    0
Craf:     DW    0
Crbc:     DW    0
Crde:     DW    0
Crhl:     DW    0
DecBuf    EQU   FWORK
Varend:   DW    0
LetSrc:   DW    0
StrLen:   DW    0
CurLine:  DW    0
BodyAt:   DW    0
ForCell:  DW    0
NxPtr:    DW    0
ForKind:  DB    0
LastTag:  DB    0
VarBase:  DW    0
StrBase:  DW    0
FnTpl:    DW    0
limitF:   DS    4
RdKind:   DB    0
DtPtr:    DW    0
DtScan:   DW    0
DtNextL:  DW    0
DtCurN:   DW    0
DtLNum:   DW    0
Rdadr:    DW    0
RdVal:    DS    4
RdWord:   DW    0
TgTop:    DW    0
ClCell:   DW    0
ClSrc:    DW    0
ClaTab:   DS    12

; NEXT and CALL never overlap.

FORWRD    EQU   ClaTab
FORCTMP   EQU   ClaTab+2
CLnAdr:   DB    0
ClrOff:   DB    0
VStk:     DS    103
LoadTop:
          DS    57
VStkEnd:
DWORK     EQU   FWORK
LOGWORK   EQU   FWORK
TRAP_IQ   EQU   QHOOK
TRAP_FOV  EQU   OHOOK
MFBINARY  EQU   F32BIN
DNUM      EQU   DWORK
DDEN      EQU   DWORK+20
DTMP      EQU   DWORK+40
DQUOT     EQU   DWORK+40
DPOWER    EQU   DWORK+44
DSIGN     EQU   DWORK+46
DINPUT    EQU   DWORK+47
DRESULT   EQU   DWORK+49
DFRACT    EQU   DWORK+51
DSIGS     EQU   DWORK+52
DREM      EQU   DWORK+53
DOPT      EQU   DWORK+54
DSTEP     EQU   DWORK+55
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
  ld de,STLNG
  ld b,STLNGN
  jp rtError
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
          DB    15
STLNG:    DB    "?STRING TOO LONG"
STLNGN    EQU   $-STLNG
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
  ld de,ARBADM
  ld b,ARBADN
  jp rtError
ARREDIM:
  ld de,ARREDM
  ld b,ARREDN
  jp rtError
          DB    9
ARBADM:   DB    "?BAD SUBSCRIPT"
ARBADN    EQU   $-ARBADM
          DB    10
ARREDM:   DB    "?REDIM'D ARRAY"
ARREDN    EQU   $-ARREDM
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
; The maths functions: SQR, LOG, EXP,
; COS, SIN, TAN, ATN and ^. RND is
; linked separately. These functions
; are built on the f32 operations of the
; binary adapter and the floor. SQR is
; correctly rounded, the series are
; within 4 ULP and ^ loses accuracy as
; y*LOG(x) grows, see differences.md.
; The maths routines follow the loader
; and share these cell numbers.

; The work is done in 4-byte f32 cells
; from MVBASE: eight work cells, then
; the constants. The argument goes into
; VX and the result comes out of VR.
; Most sequences are scripts of 3-byte
; steps, the operation, the destination
; cell and the source cell, which MFRUN
; runs until an FFh byte.

; Every routine here may change the main
; registers. The adapters keep IX, IY
; and the alternates, and so does this
; code. The cells are static, so a call
; must finish before another starts. An
; error goes through GORAIS, which never
; returns.

; Cell numbers in the scripts.

VX        EQU   0
VY        EQU   1
VR        EQU   2
VA        EQU   3
VB        EQU   4
VC        EQU   5
VZ        EQU   6
VS        EQU   7
KONE      EQU   8
KHALF     EQU   9
KTWO      EQU   10
KLOG2E    EQU   11
KLN2HI    EQU   12
KLN2LO    EQU   13
KSQRT2    EQU   14
KTAN15    EQU   15
KSQRT3    EQU   16
KPI6      EQU   17
KPI2      EQU   18
KTWOOPI   EQU   19
KQUART    EQU   20
KFOUR     EQU   21
KMAXEXP   EQU   22
KMINEXP   EQU   23
KP1       EQU   24
KP2       EQU   25
KP3       EQU   26
KPI4M     EQU   27
K64       EQU   28

; Script operations: the first four are
; F32BIN's own numbers.

OADD      EQU   0
OSUB      EQU   1
OMUL      EQU   2
ODIV      EQU   3
OMOV      EQU   4
OFLR      EQU   5

; RND updates the argument at HL.

RN_FN:
  ld (MFDST),hl
  ld de,MVBASE
  ld bc,4
  ldir
  call FRND
  ld hl,MVBASE+4*VR
  ld de,(MFDST)
  ld bc,4
  ldir
  ret
FRND:
  ld hl,(MVBASE+2)
  ld a,l
  and $80
  ld b,a
  ld a,h
  and $7F
  or b
  jr z,MRNDR
  bit 7,h
  jr z,MRNDNZ
  ld hl,MVBASE+3
  ld a,(hl)
  push af
  res 7,(hl)
  ld hl,MVBASE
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
  ld (MVBASE+3),a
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
  ld (MVBASE+4*VR),hl
  ld a,c
  and $7F
  srl b
  jr nc,MRP2
  or $80
MRP2:
  ld (MVBASE+4*VR+2),a
  ld a,b
  ld (MVBASE+4*VR+3),a
  ld hl,(MVBASE+2)
  bit 7,h
  ret nz
  ld de,$3F80
  or a
  sbc hl,de
  ret c
  jr nz,rRange
  ld hl,(MVBASE)
  ld a,h
  or l
  ret z
rRange:
  ld hl,MVBASE
  call F32FLO
  ld hl,MVBASE+8
  ld de,MVBASE
  ld a,2
  call F32BIN
  ld hl,MVBASE+8
  call F32FLO
  ld hl,MVBASE+8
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
