; The workspace of F32FMT, the number
; formatter: 128 bytes at FWORK, bound
; by the caller inside the shared
; numeric work, clear of the value, code
; and the live stack. The three buffers
; are 256-bit unsigned integers,
; little-endian. Bytes 110, 111, 126
; and 127 are spare.
;
; FNUM    the numerator N, then the
;         remainder, then the seven
;         ASCII digits
; FDEN    the denominator D, from 1
; FTMP    10 D, the trial divisor,
;         then a power of ten
; FQUOT   the quotient, rounded to
;         seven digits
; FDEC    the decimal exponent, signed
; FSIGN   80h for a negative value
; FPTR    the next FTABLE entry
; FCOUNT  steps left in a loop
; FLEN    the text's length so far
; FDIGLEN the digits to show, 1 to 7
; FTEMP   the digit being counted
; FINPUT  the value's address, then
;         the digit cursor
; FTEXT   the text and its NUL

FNUM      EQU   FWORK
FDEN      EQU   FWORK+32
FTMP      EQU   FWORK+64
FQUOT     EQU   FWORK+96
FDEC      EQU   FWORK+100
FSIGN     EQU   FWORK+101
FPTR      EQU   FWORK+102
FCOUNT    EQU   FWORK+104
FLEN      EQU   FWORK+105
FDIGLEN   EQU   FWORK+106
FTEMP     EQU   FWORK+107
FINPUT    EQU   FWORK+108
FTEXT     EQU   FWORK+112
