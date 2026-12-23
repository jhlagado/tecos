; The workspace of F32DEC, the decimal
; to f32 converter: 400 bytes at DWORK,
; bound by the caller clear of the
; text, the result, code and the live
; stack. The three buffers are 1024-bit
; unsigned integers, little-endian.
; Several fields change meaning from
; one phase of the conversion to the
; next:
;
; DNUM    the digits as an integer N,
;         then N scaled, then the
;         remainder of N / D
; DDEN    the denominator D, from 1
; DTMP    a shifted copy of N or D
; DQUOT   the quotient, 25 bits
; DPOWER  the E exponent, the decimal
;         scale, its count of tens,
;         then the binary exponent
; DSIGN   bit 7 the number's sign, bit
;         0 the E exponent's
; DINPUT  the text cursor
; DRESULT the result's address
; DFRACT  digits after the point
; DSIGS   significant digits
; DREM    bytes of text left
; DOPT    the options, then the side
;         that 10^k scales, then the
;         division span in bytes
; DSTEP   quotient bits left

DNUM      EQU   DWORK
DDEN      EQU   DWORK+128
DTMP      EQU   DWORK+256
DQUOT     EQU   DWORK+384
DPOWER    EQU   DWORK+388
DSIGN     EQU   DWORK+390
DINPUT    EQU   DWORK+391
DRESULT   EQU   DWORK+393
DFRACT    EQU   DWORK+395
DSIGS     EQU   DWORK+396
DREM      EQU   DWORK+397
DOPT      EQU   DWORK+398
DSTEP     EQU   DWORK+399
