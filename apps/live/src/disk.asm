          ORG   $0100
DISK      EQU   1
SAVE      EQU   0
LIVEX     EQU   0
EDITOR    EQU   0
Hdr:      DB    'D',0,0,1
          DW    0,0,XTRA,0
          DB    0,0,0
          DW    0
          DB    "LIVEDSK "
Record:   DW    0
          DB    "LIVFILE ",3
          DW    entry

init:
  ld hl,Record

remove:
  xor a
  ret
%INCLUDE "dkpair.asm"
PjOrg:    DW    $0100
FCBTYPE:  DB    "COM"
PairId:   DB    "LIVEpair"
TgtName:  DS    8,' '
PjOpen:   DB    0
BDOS      EQU   5
%INCLUDE "dkproj.asm"
%INCLUDE "files.asm"
%INCLUDE "dkimp1.asm"
%INCLUDE "dkimp2.asm"
%INCLUDE "cache.asm"
%INCLUDE "dkimage.asm"
%INCLUDE "work.asm"
%INCLUDE "txwork.asm"
%INCLUDE "dkfit.asm"
