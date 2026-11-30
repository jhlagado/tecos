; Shell-free MON3.SVC.
%INCLUDE "abi.inc"

LATCH EQU LATCHV
KEYPAD EQU $00   ; keypad encoder
DIGITS EQU $01   ; digits, speaker
SEGMENTS EQU $02    ; segments
SYS_IN EQU $03   ; key-down bit 6
LCD_CMD EQU LCDCMD
LCD_DATA EQU LCDDAT
TX_IDLE EQU $40  ; serial idle bit
MATRIX EQU $FE   ; the matrix, joystick
LED_ROW EQU $05  ; the 8x8 row select
LED_RED EQU $06  ; and its red, green
LED_GRN EQU $F8  ; and blue columns
LED_BLUE EQU $F9

; MON-3's own addresses.

DISP_BUF EQU $0880  ; the digits' buffer
DEFS_AT EQU $0886   ; defaults go here
KEY_BUFF EQU $0889
KEYPRESS EQU $088A
KEY_REPT EQU $088B  ; the key's repeat
KEY_2ND EQU $088E   ; the second key
GLCD_TRM EQU $088F  ; the GLCD terminal
USER_INT EQU $0892  ; IM 1 handler
USER_NMI EQU $0894  ; NMI handler
CAPSLOCK EQU $089C  ; Caps Lock
SYS_MODE EQU $089D  ; latch copy
PROTMODE EQU $089E
RND_SEED EQU $08B0  ; the random seed
BAUD EQU $08B1   ; the serial bit time
DUMP_END EQU $08C2  ; a dump's end
DUMP_ROW EQU $0900  ; a dump's line


GO_KEEP EQU $82  ; PROTECT and CAPS latch bits
OVL_OFF EQU $01  ; page-zero overlay off
RST_SLOT EQU $0010
TEC_OLD EQU ABITAB+5  ; ABI 5 service jump in the ROM header

  ORG $0100
Bdos:
Header: DB 'D',SVCFMT,0,1
  DW 0,0,0,0
  DB 0,0,0
  DW 0
  DB "MON3    "
  DB "M3S",1     ; standalone service marker for card migration

; INIT publishes the service without taking over any low memory.
init:
  ld a,(ABIMAJ)
  cp 5
  jr z,.old
  cp 6
  jr nz,.noAbi
  ld a,(ABIMIN)
  ld (LcdApi),a  ; ABI 6.1 and later supply direct LCD operations
  ld hl,TEC_SVC
  jr .publish

.old:
  ld a,(ABIMIN)
  cp 4           ; first ABI 5 with TNPARSE
  jr c,.noAbi
  xor a
  ld (LcdApi),a
  ld hl,TEC_OLD

.publish:
  ld (TecCall+1),hl
  ld hl,Record
  xor a
  ret

.noAbi:
  ld a,1
  scf
  ret

; Call the live Tecos entry, including its RAM hook on ABI 6.
TecCall:
  jp 0
LcdApi: DB 0

Record:
  DW 0
  DB "MON3    ",1
  DW Services

Services:
  jp activate
  jp load

; Only the default slot and our own handler are accepted. In particular,
; activation must leave a foreign handler and the low workspace intact.
activate:
  call ownsRst
  jr z,.install
  ld hl,RST_SLOT
  ld b,7
  xor a
.check:
  or (hl)
  inc hl
  djnz .check
  or a
  jr nz,.busy
  ld a,(hl)
  cp $C9
  jr nz,.busy

.install:
  call workInit
  ld hl,rst10
  ld (RST_SLOT+1),hl
  ld a,$C3
  ld (RST_SLOT),a
  xor a
  ret

.busy:
  ld a,1
  scf
  ret

ownsRst:
  ld a,(RST_SLOT)
  cp $C3
  jr nz,.done
  ld hl,(RST_SLOT+1)
  ld de,rst10
  or a
  sbc hl,de
.done:
  ret

; Drop our vector if it is still installed. Warm boot also sweeps it.
remove:
  call ownsRst
  jr nz,.done
  ld hl,RST_SLOT
  ld b,7
.clear:
  ld (hl),0
  inc hl
  djnz .clear
  ld (hl),$C9
.done:
  xor a
  ret

; The monitor reset call exits the guest through its runner's boot vector.
preInit:
  jp $0000

%INCLUDE "mon3work.asm"
%INCLUDE "mon3load.asm"
%INCLUDE "mon3hex.asm"
%INCLUDE "mon3api.asm"
%INCLUDE "mon3io.asm"
