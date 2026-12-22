; TEC-OS's table, ABI 6.0, for programs:
; its ROM signature and version, and
; the numbered services via a RAM jump.
; program checks for "TNA" at ABITAB and
; for major version 6 at ABIMAJ before
; it calls TEC_SVC. The TEC-OS build
; checks every address and number here
; against the ROM.
;
; The table: "TNA", the major, the
; minor. The RAM jump is at BF40h. A new
; major version may renumber services.
; A minor version only appends numbers.

; signature "TNA"

ABITAB    EQU   $C003

; major version, 6

ABIMAJ    EQU   $C006

; minor version, 0

ABIMIN    EQU   $C007

; CALL: the service numbered in C

TEC_SVC   EQU   $BF40

; the table's end: 8 bytes

ABIEND    EQU   $C00B

; Calling. C = the service's number, its
; arguments in B, DE and HL. A is never
; an argument. Each returns A = 0 with Z
; set and carry clear on success, or A =
; a status below with carry set. Failure
; effects are service-specific. FIND and
; LIST have the return conventions
; listed below. Services preserve the
; interrupt state and run on the
; caller's stack. They preserve IX, IY
; and the alternates except MOUNT,
; UNMOUNT and DESCRIBE, which may change
; IX and alternates. Only MOUNT and
; UNMOUNT call the BDOS. They reset the
; drive through function 37 on the BDOS
; stack and must be called from outside
; a BDOS call.
; Registers not named as results are
; destroyed. Each Stack figure is the
; maximum usage below the return
; address, including the dispatcher.
; Selectors at or above TNCOUNT return
; TNEBAD and preserve B, DE and HL.

; -> B = devices (HWB* below),
; DE = ROM version, L = console columns,
; H = rows (0 for serial). Stack 6

TN_INFO   EQU   0

; HL -> 6 segment bytes, leftmost first:
; one scan of the digits. Stack 4

TNDIGIT   EQU   1

; B = row 0-3, HL -> 20 characters:
; the LCD row written. Stack 10

TNLCD     EQU   2

; B = 1 claim the PICO9918,
; 0 give it back. TNENODV without one.
; Stack 10

TNVIDEO   EQU   3

; B = half period in 16 T-states,
; DE = half cycles:
; a square wave on the speaker. Stack 4

TNTONE    EQU   4

; -> B = joystick bits,
; 1 for each one pressed. Stack 4

TNJOY     EQU   5

; HL -> 8 bytes: the matrix rows,
; 1 for each key down. Stack 4

TNKEYS    EQU   6

; D = row, E = column, B = count,
; HL -> characters:
; written on the video console,
; cursor unmoved, clipped.
; TNENODV on serial or while
; the PICO9918 is claimed
; and is the console. Stack 22

TNPUTAT   EQU   7

; B = 0 read, 1 set the 7 BCD bytes
; at HL: seconds, minutes, hours, date,
; month, weekday, year.
; TNENODV without a clock. Stack 8

TNRTC     EQU   8

; B = drive 0-3, E = container index:
; the volume mounted there,
; the drive reset in the BDOS.
; TNEBAD for an index past the table,
; a drive past D:,
; a volume on another drive,
; a slot too small. Stack 24

TNMOUNT   EQU   9

; B = drive 1-3: unmounted,
; the drive reset.
; TNEBAD for A: or past D:. Stack 24

TNUNMNT   EQU   10

; E = container index, HL -> 32 bytes:
; its descriptor, the mount byte
; the drive it is on now or FFh.
; TNEBAD past the table. Stack 24

TNDESC    EQU   11

; B = 1 CRT: or 3 UC1:,
; HL = a video driver's table
; of eight words: -> HL = LINEBUF.
; TNEBAD if that mode has a table,
; or with no matrix keyboard.
; HL = 0 drops the mode's table. Stack 4

TNDRVR    EQU   12

; DE -> a record's name,
; 8 bytes padded with spaces,
; B = the least version:
; -> carry clear, HL = its entry table,
; A = the generation;
; carry set for none. Stack 8

TNFIND    EQU   13

; B = an index from 0: -> carry clear,
; HL = that record, A = the generation;
; carry set past the last. Stack 8

TNLIST    EQU   14

; how many services there are

TNCOUNT   EQU   15

; Additional display service, ABI 6.11.
; B cells at HL to row D, column E.
; B=0 positions the cursor on 6.12.

TN_ROW    EQU   31

; Status in A, with carry set.

; no such number,
; an argument out of range,
; or refused with nothing changed

TNEBAD    EQU   1

; the device is not fitted,
; or not the console

TNENODV   EQU   2

; A service's format, the header's
; second byte after 'D'. The loader
; rejects any other: each major changes
; the table's entries.

SVCFMT    EQU   4

; TN_INFO's bits in B.

; a matrix keyboard

HWBMTX    EQU   $01

; a PICO9918 answered at cold boot

HWBPICO   EQU   $02

; GLCD.SVC is in

HWBGLCD   EQU   $04

; a DS1302 clock answered at cold boot

HWBRTC    EQU   $08

; the PICO9918 is claimed

HWBCLM    EQU   $10

; a ROM word is shown on LCD row 3

HWBWRD    EQU   $80

; Version 2 of the "PICO" record's
; table: PICO.SVC's graphics entries, as
; offsets. Each assumes that the caller
; holds the claim, and destroys AF, BC,
; DE and HL.

; register B = A

PICOREG   EQU   16

; DE bytes of A from VRAM address HL

PICOFIL   EQU   18

; BC bytes from DE to VRAM address HL

PICOWR    EQU   20

; BC bytes from VRAM address HL to DE

PICORD    EQU   22
