  ORG 100H
  ld de,MSG      ; The greeting.
  ld c,9         ; Print to the $.
  call 5
  ret
%INCLUDE "msg.asm"
