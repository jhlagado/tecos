; The SD tests' shared code (T4, T5):
; the ROM driver's ports and RAM, the
; system latch as MON3 left it, a
; counted block read with its CRC
; checked, the CSD and the card's size
; from it. The driver is the ROM's own,
; src/sd.asm, included by each test.

SDIO      EQU   $FD
SYSLAT    EQU   $FF
ROMLO     EQU   $C000

; MON3's latch calls and the latch's
; bits, as DIAG reads them.

MGETCAP   EQU   37
MGETPRT   EQU   39
MGETEXP   EQU   40
LATSHAD   EQU   $01
LATPROT   EQU   $02
LATEXP    EQU   $04
LATCAPS   EQU   $80

; The driver's RAM, then the shared
; counts, from 1200h; each test's own
; from 1230h, and TestCd at 123Fh. The
; blocks go in 2000h-25FFh.

SDBYTE    EQU   $1200
SDARG     EQU   $1201
SDLBA     EQU   $1205
SDERR     EQU   $1209
SDXB      EQU   $120A
LATCHV    EQU   $120B
R1Last    EQU   $120C
Polls     EQU   $120D
TokPolls  EQU   $120E
CrcCard   EQU   $1210
CrcCalc   EQU   $1212
CardBlk   EQU   $1214
Bad       EQU   $1218
CrcBad    EQU   $121A
VolBlk    EQU   $121C
TestCd    EQU   $123F
Csd       EQU   $1220
Buf0      EQU   $2000
Buf1      EQU   $2200
Buf2      EQU   $2400

; Set LATCHV to the system latch as MON3
; left it, as DIAG does: CAPS, PROTECT
; and EXPAND from MON3, and bit 0 set
; if RAM, not the ROM, shows at 0000h.
; The ROM's block routines write LATCHV
; to the latch. Clears SDXB: no bank.
; Changes all.

latGet:
  xor a          ; the normal view
  ld (SDXB),a
  ld c,MGETCAP   ; CAPS
  rst $10
  and LATCAPS
  ld (LATCHV),a
  ld c,MGETPRT   ; PROTECT
  rst $10
  and LATPROT
  call .or       ; added
  ld c,MGETEXP   ; EXPAND
  rst $10
  and LATEXP
  call .or       ; added
  ld hl,0        ; 0000h-07FFh against
  ld de,ROMLO    ; the ROM

.cmp:
  ld a,(de)      ; the same byte?
  cp (hl)
  jr nz,.ram     ; no: RAM shows
  inc hl
  inc de
  ld a,h         ; up to 0800h
  cp $08
  jr nz,.cmp
  ret            ; the ROM: bit 0 clear

.ram:
  ld a,LATSHAD   ; bit 0 set

.or:
  ld hl,LATCHV   ; A's bit added
  or (hl)
  ld (hl),a
  ret

; Command A with argument 0 (xcmd0), or
; with DEHL (xcmd), or with SDARG as it
; is (xsend), sent with the ROM's SDCMD
; and CS left low. Keeps the R1 polls
; used in Polls: SDCMD leaves D at 17
; less them, 0 if all 16 found nothing.
; Returns R1 in A and R1Last.

xcmd0:
  ld de,0        ; argument 0
  ld h,d
  ld l,e

xcmd:
  push af        ; the command
  call SETARG    ; DEHL to SDARG
  pop af

xsend:
  call SDCMD     ; the ROM's
  ld e,a         ; R1
  ld a,17        ; the polls used
  sub d
  cp 17
  jr c,.used
  ld a,16        ; all, none answered

.used:
  ld (Polls),a
  ld a,e         ; R1 back
  ld (R1Last),a
  ret

; Wait for a data token, then read C
; bytes into HL with SPIR. Up to 65,536
; polls, counted in TokPolls. Returns
; A=0/Z and HL past them, SDETOK if no
; token came, or SDEDTOK if another
; byte came instead. CS stays low.

token:
  push hl        ; the buffer
  ld hl,0        ; no polls yet

.poll:
  inc hl         ; one more
  call SPIR      ; keeps HL and C
  cp $FE         ; the start token
  jr z,.data
  cp $FF         ; still waiting
  jr nz,.other
  ld a,h         ; 65,536 is 0: given
  or l           ; up
  jr nz,.poll
  ld (TokPolls),hl
  pop hl
  ld a,SDETOK    ; no token
  or a
  ret

.other:
  ld (TokPolls),hl
  pop hl         ; another byte
  ld a,SDEDTOK
  or a
  ret

.data:
  ld (TokPolls),hl
  pop hl         ; the buffer
  xor a          ; A=C: Z if no bytes
  or c
  ret z          ; none: A=0
  jr readN       ; read, then A=0

; Read C bytes with SPIR into HL on.
; Returns A=0/Z. Changes F, B, C, E.

readN:
  call SPIR      ; keeps C and HL
  ld (hl),a      ; stored
  inc hl
  dec c          ; to C bytes
  jr nz,readN
  xor a          ; done
  ret

; Read block SDLBA into the 512 bytes
; at HL along the ROM's SDREAD path:
; LBAARG, CMD17 and the token through
; SDCMD and SPIR, the bytes through
; SDRBLK. Keeps R1Last, Polls, TokPolls,
; the card's CRC (CrcCard) and the CRC
; of the bytes (CrcCalc). Returns A=0/Z
; or the SDE code SDREAD would give.
; Changes all but IX, IY and I.

rdBlk:
  push hl        ; the buffer
  ld hl,0        ; nothing from an
  ld (TokPolls),hl  ; earlier read
  ld (CrcCard),hl
  ld (CrcCalc),hl
  ld a,$FF       ; no R1 yet
  ld (R1Last),a
  xor a
  ld (Polls),a
  call LBAARG    ; SDLBA to SDARG
  pop hl
  ld a,SDERNG    ; out of reach
  jr c,.fail
  push hl
  ld a,17        ; CMD17
  call xsend
  pop hl
  or a           ; R1 must be 0
  ld a,SDECMD
  jr nz,.end
  ld c,0         ; just the token
  call token
  jr nz,.end     ; none: A the code
  push hl        ; the buffer
  call SDRBLK    ; the ROM's 512 bytes
  call SPIR      ; the card's CRC, high
  ld d,a
  call SPIR      ; keeps D
  ld e,a
  ld (CrcCard),de
  call SPIEND    ; deselected
  pop hl         ; the bytes' own CRC
  call crc16
  ld (CrcCalc),de
  xor a          ; read
  ret

.end:
  call SPIEND    ; deselected, A kept

.fail:
  or a           ; NZ with the code
  ret

; The CRC-16 (polynomial 1021h, start
; 0) of the 512 bytes at HL, as the card
; sends after a block: DE. Changes AF,
; BC and HL.

crc16:
  ld de,0        ; the start
  ld bc,512      ; the bytes

.byte:
  ld a,(hl)      ; the next byte into
  xor d          ; the high half
  ld d,a
  inc hl
  push bc
  ld b,8         ; eight bits

.bit:
  sla e          ; shifted left
  rl d
  jr nc,.next    ; a 1 out: XOR 1021h
  ld a,d         ; 10h into the high
  xor $10
  ld d,a
  ld a,e         ; 21h into the low
  xor $21
  ld e,a

.next:
  djnz .bit      ; the next bit
  pop bc
  dec bc         ; the next byte
  ld a,b
  or c
  jr nz,.byte
  ret

; Compare CrcCard with CrcCalc. Z if
; the same; if not, NZ and one more in
; CrcBad. Changes AF, DE and HL.

crcChk:
  ld hl,(CrcCard)   ; the card's
  ld de,(CrcCalc)   ; ours
  or a
  sbc hl,de      ; the same?
  ret z
  ld hl,(CrcBad)    ; one more
  inc hl
  ld (CrcBad),hl
  ret            ; NZ from above

; One more failed check in Bad. Keeps
; all but F.

badInc:
  push hl        ; kept
  ld hl,(Bad)    ; one more
  inc hl
  ld (Bad),hl
  pop hl
  ret

; Read the CSD (CMD9) into Csd: R1, the
; token, 16 bytes and the CRC. Returns
; A=0/Z or an SDE code. Changes all.

readCsd:
  ld a,9         ; CMD9
  call xcmd0     ; CS stays low
  or a           ; refused?
  ld a,SDECMD
  jr nz,.end
  ld hl,Csd      ; its 16 bytes
  ld c,16
  call token
  jr nz,.end     ; A the code
  call SPIR      ; the CRC, unchecked
  call SPIR
  xor a          ; read

.end:
  call SPIEND    ; deselected, A kept
  or a
  ret

; The card's size in blocks from Csd,
; little-endian in CardBlk. Version 2
; (SDHC): (C_SIZE+1) x 1024. Version 1:
; (C_SIZE+1) x 2^(C_SIZE_MULT+2) x
; 2^READ_BL_LEN / 512. Changes all.

cardSize:
  ld a,(Csd)     ; the version
  and $C0
  jr z,.v1
  ld a,(Csd+9)   ; C_SIZE, 22 bits in
  ld l,a         ; bytes 7-9
  ld a,(Csd+8)
  ld h,a         ; byte 8 in H
  ld a,(Csd+7)
  and $3F        ; byte 7's low six
  ld e,a         ; in E
  ld d,0
  inc hl         ; plus 1
  ld a,h         ; carried to E?
  or l
  jr nz,.ten
  inc de

.ten:
  ld b,10        ; times 1024
  jr .shift

.v1:
  ld a,(Csd+6)   ; C_SIZE, 12 bits:
  and 3          ; bytes 6-8
  ld h,a
  ld a,(Csd+7)
  ld l,a
  add hl,hl      ; two places for
  add hl,hl      ; byte 8's top two
  ld a,(Csd+8)
  rlca           ; its top two bits
  rlca
  and 3
  or l
  ld l,a
  inc hl         ; plus 1
  ld de,0
  ld a,(Csd+9)   ; C_SIZE_MULT: byte
  and 3          ; 9's low two, then
  add a,a        ; byte 10's top bit
  ld b,a
  ld a,(Csd+10)  ; its top bit
  rlca
  and 1
  or b           ; MULT in B
  ld b,a
  ld a,(Csd+5)   ; READ_BL_LEN
  and $0F
  add a,b        ; MULT+2+LEN-9
  sub 7
  ld b,a         ; 0 gives 256: none

.shift:
  add hl,hl      ; DEHL doubled
  rl e
  rl d
  djnz .shift    ; B times
  ld (CardBlk),hl
  ld (CardBlk+2),de
  ret

; Z if the 512 bytes at HL and DE are
; the same. Changes AF, BC, DE and HL.

same512:
  ld bc,512      ; the bytes

.loop:
  ld a,(de)      ; the same?
  cp (hl)
  ret nz         ; no
  inc hl
  inc de
  dec bc         ; the next
  ld a,b
  or c
  jr nz,.loop
  ret            ; Z: all the same

; The 16-bit sum of the 512 bytes at HL:
; DE. Changes AF, BC and HL.

sum512:
  ld de,0        ; the sum
  ld bc,512

.loop:
  ld a,(hl)      ; the next byte
  inc hl
  add a,e        ; added
  ld e,a
  jr nc,.noCarry
  inc d          ; the carry

.noCarry:
  dec bc         ; the next
  ld a,b
  or c
  jr nz,.loop
  ret

; Send the 4-byte little-endian value
; at HL as eight hex digits, highest
; first (putLba: SDLBA's). Changes AF,
; B and HL.

putLba:
  ld hl,SDLBA    ; the block

putL32:
  inc hl         ; its highest byte
  inc hl
  inc hl
  ld b,4         ; four bytes

.byte:
  ld a,(hl)      ; down to the lowest
  dec hl
  call putHex8   ; keeps B and HL
  djnz .byte
  ret

; Send B bytes from HL in hex.

putBytes:
  ld a,(hl)      ; the next
  inc hl
  call putHex8   ; keeps B and HL
  djnz putBytes
  ret

; After rdBlk with its code in A, send
; " err=.. r1=.. polls=.. tpolls=..
; crc=.. card=..": the code, R1 and its
; polls, the token's polls, the CRC of
; the bytes and the card's.

rdLine:
  push af        ; the code
  call puti
  DB " err=",0
  pop af
  call putHex8   ; 00: read
  call puti      ; R1
  DB " r1=",0
  ld a,(R1Last)
  call putHex8
  call puti      ; its polls
  DB " polls=",0
  ld a,(Polls)   ; of 16
  call putDec3
  call puti      ; the token's polls
  DB " tpolls=",0
  ld hl,(TokPolls)
  call putDec
  call puti      ; our CRC
  DB " crc=",0
  ld hl,(CrcCalc)
  call putHex16
  call puti      ; the card's
  DB " card=",0
  ld hl,(CrcCard)
  jp putHex16

; Run the ROM's SDINIT and send " SDINIT
; err=.. sdbyte=..": its code, and 01 if
; the card takes byte addresses. Z if
; it started; if not, NZ and one more in
; Bad. Changes all.

initLn:
  call SDINIT    ; the ROM's own
  push af        ; its code
  call puti      ; its line
  DB " SDINIT err=",0
  pop af
  push af
  call putHex8   ; 00: started
  call puti
  DB " sdbyte=",0
  ld a,(SDBYTE)  ; 1: byte addresses
  call putHex8
  call crlf
  pop af
  or a           ; started?
  ret z
  jp badInc      ; no: NZ kept

; Read the CSD and send " CSD err=..
; data=.. blocks=..": its code, its 16
; bytes and the card's size. Z if read;
; if not, NZ, CardBlk 0 and one more in
; Bad. Changes all.

csdLn:
  call readCsd   ; A: its code
  push af
  call puti      ; its line
  DB " CSD err=",0
  pop af
  push af
  call putHex8   ; 00: read
  pop af
  or a           ; read?
  jr nz,.bad
  call puti      ; its 16 bytes
  DB " data=",0
  ld hl,Csd
  ld b,16
  call putBytes
  call cardSize  ; its size
  call puti
  DB " blocks=",0
  ld hl,CardBlk
  call putL32
  call crlf
  xor a          ; Z: read
  ret

.bad:
  ld hl,0        ; no size
  ld (CardBlk),hl
  ld (CardBlk+2),hl
  call crlf
  call badInc    ; one more failed
  or 1           ; NZ
  ret

; A Tecos header in Buf0: Z if its first
; eight bytes are TECOSVOL, with VolBlk
; the container's size from offset 16;
; if not, NZ with VolBlk 0. Changes AF,
; B, DE and HL.

volGet:
  ld hl,0        ; none yet
  ld (VolBlk),hl
  ld (VolBlk+2),hl
  ld hl,Buf0     ; the magic?
  ld de,Magic
  ld b,8

.cmp:
  ld a,(de)      ; the same?
  cp (hl)
  ret nz         ; no: not Tecos's
  inc hl
  inc de
  djnz .cmp
  ld hl,(Buf0+16)   ; the container's
  ld (VolBlk),hl    ; blocks
  ld hl,(Buf0+18)
  ld (VolBlk+2),hl
  xor a          ; Z: Tecos's
  ret

Magic:    DB    "TECOSVOL",0

; SDLBA = the 4-byte value at HL less 1.
; Changes AF, DE and HL.

lbaLast:
  ld e,(hl)      ; low half in DE,
  inc hl         ; high half in HL
  ld d,(hl)
  inc hl
  ld a,(hl)      ; the high half's low
  inc hl
  ld h,(hl)      ; and its high
  ld l,a
  ld a,d         ; less 1: a borrow
  or e           ; from HL if DE is 0
  jr nz,.low
  dec hl

.low:
  dec de         ; the low half less 1
  ld (SDLBA),de
  ld (SDLBA+2),hl
  ret

; Read block SDLBA twice, into Buf1 and
; Buf2, and send " lba=..", the first
; read's counts and sum, the second's
; code, whether the two agree and the
; line's end. Z if both read and agree;
; if not, NZ and one more in Bad.
; Changes all.

twice:
  call puti      ; the block
  DB " lba=",0
  call putLba
  ld hl,Buf1     ; the first read
  call rdBlk
  push af
  call rdLine    ; its counts
  pop af
  or a           ; read?
  jr nz,.bad
  call crcChk    ; its CRC
  call puti      ; its sum
  DB " sum=",0
  ld hl,Buf1
  call sum512
  ex de,hl
  call putHex16
  ld hl,Buf2     ; the second read
  call rdBlk
  push af
  call puti      ; its code
  DB " again=",0
  pop af
  push af
  call putHex8
  pop af
  or a           ; read?
  jr nz,.bad
  call crcChk    ; its CRC
  ld hl,Buf1     ; the same twice?
  ld de,Buf2
  call same512
  jr nz,.diff
  call puti      ; yes
  DB " same=yes",CR,LF,0
  xor a          ; Z: good
  ret

.diff:
  call puti      ; no
  DB " same=no",0

.bad:
  call crlf      ; the line's end
  call badInc    ; a failed check
  or 1           ; NZ
  ret

; The test card's pattern for block
; SDLBA (1 to 2047) into Buf2: TECOSTST,
; the block number, it inverted, then
; each byte's place (its low byte, XOR
; A5h in the second half) plus a base,
; the number's low byte plus 59 times
; its high (tools/lib/testcard.mjs).
; Buf2 starts on a page. Changes all.

patGen:
  ld hl,(SDLBA)  ; the block number
  ld a,l         ; the base: low byte
  inc h          ; plus 59 for each of
                 ; the high byte

.high:
  dec h          ; another 59?
  jr z,.base
  add a,59
  jr .high

.base:
  ld b,a         ; the base
  ld hl,Buf2     ; page-aligned
  ld c,0         ; the first half

.byte:
  ld a,l         ; the place
  xor c          ; the half
  add a,b        ; and the base
  ld (hl),a
  inc l
  jr nz,.byte
  inc h          ; the next page
  ld a,c         ; the other half
  xor $A5
  ld c,a
  cp $A5         ; just begun
  jr z,.byte
  ld hl,TestTag  ; the tag
  ld de,Buf2
  ld bc,8
  ldir
  ld hl,(SDLBA)  ; then the number
  ex de,hl       ; HL past the tag
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld a,e         ; and inverted
  cpl
  ld (hl),a
  inc hl
  ld a,d         ; both bytes
  cpl
  ld (hl),a
  ret

TestTag:  DB    "TECOSTST"

; Is this the test card? Read block 1
; into Buf1 and compare it with its
; pattern. Z if it is; TestCd is 1 if
; so, 0 if not. Changes all.

isTest:
  ld hl,1        ; block 1
  ld (SDLBA),hl
  dec l
  ld (SDLBA+2),hl
  xor a          ; not yet
  ld (TestCd),a
  ld hl,Buf1
  call rdBlk     ; read?
  ret nz         ; no: not known
  call patGen    ; its pattern
  ld hl,Buf1     ; the same?
  ld de,Buf2
  call same512
  ret nz         ; no
  ld a,1         ; the test card
  ld (TestCd),a
  dec a          ; Z
  ret
