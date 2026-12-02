; A startup service whose INIT buffers a
; key through BDOS 11, then warm boots.
; Its position-independent INIT also
; runs as a COM for the ordinary exit.

%INCLUDE "../../src/abi.inc"

  ORG $0100
  DB 'D',SVCFMT,0,1
  DW 0,0,0,0
  DB 0,0,0
  DW 0
  DB "KEYBOOT "

INIT:
  ld c,11        ; poll without consuming
  call 5
  or a
  jr z,INIT
  jp 0           ; leave input to the CCP

REMOVE:
  xor a
  ret
