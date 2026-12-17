; The private contract between TC.COM
; and TCEDIT.OVL. The overlay's first
; record starts with a 12-byte header;
; its entry follows the header.
;
; +0  "TCE" and the contract version
; +4  build identity, set by the build
; +6  load origin: TC's WsEnd
; +8  exact unpadded length, also in TC
; +10 checksum of bytes 12 to the end
;     of the last record: add each
;     byte, then rotate the word left
;
; Entry: A mode, HL text, BC length,
; DE capacity; text ends at (0006h).
; Return: A status, BC the new length,
; SP as it came. IX may change.

OVVER     EQU   1
OHID      EQU   4
OHORG     EQU   6
OHLEN     EQU   8
OHSUM     EQU   10
OHSIZE    EQU   12

; Text room required beyond the last
; record of the overlay.

TXTMIN    EQU   256

; Modes and statuses.

OMVIEW    EQU   0
OMEDIT    EQU   1
OSSAME    EQU   0
OSCANC    EQU   1
OSEDIT    EQU   2
