; T4 SDREAD: SD block reads, read only.
; Starts the card with the ROM's SDINIT,
; reads the CSD for the card's size,
; reads block 0 seventeen times with the
; ROM's read path, counting polls and
; checking each block's CRC, shows block
; 0 and any Tecos header, reads blocks
; 0-63 with the ROM's SDREAD, then the
; card's middle and last blocks, the
; Tecos container's last, and one past
; the card's end, which must fail.
; Nothing is written to the card. Runs
; at 4000h under MON3
; (docs/hwtest.md).

  ORG $4000

start:
  di             ; as Tecos runs
  ld (EntrySp),sp   ; MON3's, for hwExit
  ld sp,STK_TOP  ; our own stack
  ld a,i         ; MON3's I, for hwExit
  ld (SaveI),a
  call clrSeg    ; digits dark
  ld de,LogOn    ; nothing is sent
                 ; before GO

again:
  ld hl,Title    ; row 1
  call askGo     ; GO or AD
  jp nz,hwExit   ; AD: leave
  ld hl,Reading  ; while it runs
  ld a,LROW2
  call lcdRow
  ld hl,0        ; nothing failed yet
  ld (Bad),hl
  ld (CrcBad),hl
  call header    ; BEGIN and INFO
  call puti      ; the ROM's SDINIT
  DB "T4",0
  call initLn
  jr nz,.end     ; failed: no more

.started:
  call puti      ; the card's size
  DB "T4",0
  call csdLn
  call block0    ; block 0, 17 times
  call volLine   ; a Tecos header?
  call cardLn    ; the test card?
  call span      ; blocks 0-63
  call bits      ; one for each bit
  call far       ; the far blocks

.end:
  ld a,SDIDLE    ; the card deselected
  out (SDIO),a
  call puti      ; the totals
  DB "END T4 bad=",0
  ld hl,(Bad)    ; failed checks
  call putDec
  call puti
  DB " crcbad=",0
  ld hl,(CrcBad)    ; CRCs that differ
  call putDec
  call crlf
  ld de,DoneMsg  ; GO runs it again
  jp again

; The latch, then BEGIN, and INFO with
; the latch and MON3's SP.

header:
  call latGet    ; LATCHV as MON3 left
  call crlf      ; a clean start
  call puti      ; the first line
  DB "BEGIN T4 SDREAD v1.0 id=",0
  call putId     ; this build's ID
  call crlf
  call puti      ; the latch as found
  DB "T4 INFO latch=",0
  ld a,(LATCHV)
  call putHex8
  call puti
  DB " sp=",0
  ld hl,(EntrySp)   ; MON3's SP
  call putHex16
  jp crlf

; Block 0: read once into Buf0 and sent
; as a line, then 16 times into Buf1,
; each compared with Buf0 and its CRC
; checked, with the most R1 polls and
; the fewest and most token polls.

block0:
  ld hl,0        ; block 0
  ld (SDLBA),hl
  ld (SDLBA+2),hl
  call puti      ; the first read
  DB "T4 B0 FIRST",0
  ld hl,Buf0
  call rdBlk     ; A: its code
  push af
  call rdLine    ; its counts
  call crlf
  pop af
  or a           ; read?
  jr z,.first
  jp badInc      ; no: no more of it

.first:
  call crcChk    ; its CRC
  xor a          ; the counts cleared
  ld (Errs),a
  ld (Sames),a
  ld (CrcOks),a
  ld (R1Max),a
  ld hl,0        ; the token's polls
  ld (TokMax),hl
  dec hl         ; FFFFh: none yet
  ld (TokMin),hl
  ld a,16        ; 16 more reads
  ld (Left),a

.loop:
  ld hl,Buf1     ; read again
  call rdBlk
  jr z,.ok
  ld hl,Errs     ; failed: counted
  inc (hl)
  jr .next

.ok:
  call crcChk    ; its CRC
  jr nz,.crcBad
  ld hl,CrcOks   ; one more right
  inc (hl)

.crcBad:
  ld hl,Buf0     ; the same as the
  ld de,Buf1     ; first?
  call same512
  jr nz,.diff
  ld hl,Sames    ; one more the same
  inc (hl)

.diff:
  ld a,(Polls)   ; the most R1 polls
  ld hl,R1Max
  cp (hl)
  jr c,.r1
  ld (hl),a      ; a new most

.r1:
  ld de,(TokPolls)  ; the token's
  ld hl,(TokMin)
  or a
  sbc hl,de      ; fewer than before?
  jr c,.notMin
  ld (TokMin),de    ; a new fewest

.notMin:
  ld hl,(TokMax)    ; more?
  or a
  sbc hl,de
  jr nc,.next
  ld (TokMax),de    ; a new most

.next:
  ld hl,Left     ; the next read
  dec (hl)
  jr nz,.loop
  call puti      ; the 16 reads
  DB "T4 B0 reads=016 err=",0
  ld a,(Errs)    ; failed
  call putDec3
  call puti
  DB " same=",0
  ld a,(Sames)   ; the same as the
  call putDec3   ; first
  call puti
  DB " crcok=",0
  ld a,(CrcOks)  ; right CRCs
  call putDec3
  call puti
  DB " r1max=",0
  ld a,(R1Max)   ; of 16
  call putDec3
  call puti      ; the token's polls
  DB " tokmin=",0
  ld hl,(TokMin)
  call putDec
  call puti      ; and the most
  DB " tokmax=",0
  ld hl,(TokMax)
  call putDec
  call crlf
  ld a,(Errs)    ; failed checks: any
  or a           ; read failed
  call nz,badInc
  ld a,(Sames)   ; or differed
  cp 16
  call nz,badInc
  call puti      ; block 0's first 32
  DB "T4 B0 head=",0
  ld hl,Buf0     ; bytes and its last
  ld b,32        ; two, 55AAh on a
  call putBytes  ; partitioned card
  call puti
  DB " sig=",0
  ld hl,Buf0     ; TAS cannot take
  ld de,$1FE     ; Buf0+1FEh before
  add hl,de      ; Buf0 is defined
  ld b,2
  call putBytes
  jp crlf

; A Tecos header in block 0: its magic,
; version and container size.

volLine:
  call puti      ; the line
  DB "T4 VOL ",0
  call volGet    ; Tecos's?
  jr nz,.none
  ld hl,Magic    ; it is Tecos's
  call puts
  call puti      ; the version
  DB " major=",0
  ld a,(Buf0+8)
  call putDec3
  call puti      ; and the minor
  DB " minor=",0
  ld a,(Buf0+9)
  call putDec3
  call puti      ; the container's
  DB " blocks=",0
  ld hl,VolBlk   ; blocks
  call putL32
  jp crlf

.none:
  call puti      ; not a Tecos card
  DB "none",CR,LF,0
  ret

; Blocks 0-63, each read with the ROM's
; SDREAD into Buf1 and with rdBlk into
; Buf2, compared, its CRC checked, and
; the 16-bit sum of all SDREAD gave.

span:
  xor a          ; the counts cleared
  ld (Errs),a
  ld (Exacts),a
  ld (Sames),a
  ld (CrcOks),a
  ld h,a         ; the sum, and block 0
  ld l,a
  ld (SpanSum),hl
  ld (SDLBA),hl
  ld (SDLBA+2),hl

.loop:
  ld hl,Buf1     ; the ROM's read
  call SDREAD
  or a
  jr nz,.err
  ld hl,Buf1     ; added to the sum
  call sum512
  ld hl,(SpanSum)
  add hl,de
  ld (SpanSum),hl
  ld hl,Buf2     ; read again, counted
  call rdBlk
  jr nz,.err
  call crcChk    ; its CRC
  jr nz,.crcBad
  ld hl,CrcOks   ; one more right
  inc (hl)

.crcBad:
  ld hl,Buf1     ; the same both ways?
  ld de,Buf2
  call same512
  jr nz,.exact
  ld hl,Sames    ; one more the same
  inc (hl)

.exact:
  ld a,(TestCd)  ; the test card?
  or a
  jr z,.next
  ld a,(SDLBA)   ; block 0 has no
  or a           ; pattern
  jr z,.next
  call patGen    ; as it should be
  ld hl,Buf1
  ld de,Buf2
  call same512
  jr nz,.next
  ld hl,Exacts   ; one more exact
  inc (hl)
  jr .next

.err:
  ld hl,Errs     ; a read failed
  inc (hl)

.next:
  ld hl,SDLBA    ; the next block
  inc (hl)
  ld a,(hl)
  cp 64          ; to 63
  jr nz,.loop
  call puti      ; the line
  DB "T4 SPAN 0-63 err=",0
  ld a,(Errs)    ; failed
  call putDec3
  call puti
  DB " same=",0
  ld a,(Sames)   ; both reads agreed
  call putDec3
  call puti
  DB " crcok=",0
  ld a,(CrcOks)  ; right CRCs
  call putDec3
  ld a,(TestCd)  ; the test card:
  or a           ; blocks 1-63 exact
  jr z,.sum
  call puti
  DB " exact=",0
  ld a,(Exacts)
  call putDec3
  ld a,(Exacts)  ; all 63?
  cp 63
  call nz,badInc

.sum:
  call puti
  DB " sum=",0
  ld hl,(SpanSum)   ; all 32 KB
  call putHex16
  call crlf
  ld a,(Errs)    ; failed checks
  or a
  call nz,badInc
  ld a,(Sames)   ; all alike?
  cp 64
  ret z
  jp badInc      ; no

; The test card or another: "T4 CARD
; test" or "T4 CARD other".

cardLn:
  call isTest    ; TestCd
  call puti
  DB "T4 CARD ",0
  ld a,(TestCd)  ; which?
  or a
  jr z,.other
  call puti      ; the test card
  DB "test",CR,LF,0
  ret

.other:
  call puti      ; any other
  DB "other",CR,LF,0
  ret

; On the test card, blocks 1, 2, 4 and
; so on to 1024, one for each address
; bit, and 2047, all of them, each read
; and checked exactly: "T4 BITS", a
; "miss=" for any that is not right,
; and how many were.

bits:
  ld a,(TestCd)  ; the test card only
  or a
  ret z
  call puti      ; the line
  DB "T4 BITS",0
  xor a          ; none yet
  ld (Exacts),a
  ld hl,1        ; block 1

.loop:
  ld (BitLba),hl
  call bitChk    ; exact?
  ld hl,(BitLba)    ; the next bit
  add hl,hl
  ld a,h         ; to 1024: 2048 ends
  cp 8
  jr nz,.loop
  ld hl,2047     ; and all of them
  ld (BitLba),hl
  call bitChk
  call puti      ; how many
  DB " exact=",0
  ld a,(Exacts)
  call putDec3
  call puti      ; of 12
  DB "/012",CR,LF,0
  ld a,(Exacts)  ; all?
  cp 12
  ret z
  jp badInc      ; no

; Read block BitLba and compare it with
; its pattern: one more in Exacts, or
; " miss=" and the block.

bitChk:
  ld hl,(BitLba)    ; the block
  ld (SDLBA),hl
  ld hl,0
  ld (SDLBA+2),hl
  ld hl,Buf1     ; read
  call rdBlk
  jr nz,.miss
  call crcChk    ; its CRC
  call patGen    ; as it should be
  ld hl,Buf1
  ld de,Buf2
  call same512
  jr nz,.miss
  ld hl,Exacts   ; one more exact
  inc (hl)
  ret

.miss:
  call puti      ; not right
  DB " miss=",0
  ld hl,(BitLba)
  jp putHex16

; The far blocks, if the card's size is
; known: the middle, the last, the Tecos
; container's last, and one past the
; card's end.

far:
  ld hl,(CardBlk)   ; the size
  ld de,(CardBlk+2)
  ld a,h         ; unknown: none
  or l
  or d
  or e
  ret z
  srl d          ; the middle block
  rr e
  rr h
  rr l
  ld (SDLBA),hl  ; to SDLBA
  ld (SDLBA+2),de
  ld hl,MidName
  call farRd     ; read twice
  ld hl,CardBlk  ; the last block
  call lbaLast
  ld hl,LastName
  call farRd     ; read twice
  ld hl,(VolBlk)    ; a container?
  ld de,(VolBlk+2)
  ld a,h
  or l
  or d
  or e           ; none: 0
  jr z,.past
  ld hl,VolBlk   ; its last block
  call lbaLast
  ld hl,VendName
  call farRd

.past:
  ld hl,(CardBlk)   ; past the end
  ld (SDLBA),hl
  ld hl,(CardBlk+2)
  ld (SDLBA+2),hl
  call puti      ; the line
  DB "T4 PAST lba=",0
  call putLba
  ld hl,Buf1     ; a read that must
  call rdBlk     ; fail
  push af
  call puti
  DB " err=",0
  pop af
  push af        ; any code but 00
  call putHex8
  call crlf
  pop af
  or a           ; refused, as it
  ret nz         ; should be
  jp badInc

; Send "T4 " and the name at HL, then
; read block SDLBA twice.

farRd:
  call puti      ; the name
  DB "T4 ",0
  call puts
  jp twice       ; and the reads

Title:    DB    "T4 SDREAD v1.0",0
LogOn:    DB    "Log on? GO=start",0
Reading:  DB    "Reading the card...",0
DoneMsg:  DB    "Done. GO=again",0
MidName:  DB    "MID",0
LastName: DB    "LAST",0
VendName: DB    "VEND",0
ImgId:    DB    0,0,0,0

; T4's own RAM, after the shared.

Left      EQU   $1230
Errs      EQU   $1231
Sames     EQU   $1232
CrcOks    EQU   $1233
R1Max     EQU   $1234
TokMin    EQU   $1235
TokMax    EQU   $1237
SpanSum   EQU   $1239
Exacts    EQU   $123B
BitLba    EQU   $123C

%INCLUDE "hwtest/common.asm"
%INCLUDE "hwtest/sdcommon.asm"
%INCLUDE "hwtest/gen/serial.asm"
%INCLUDE "src/sd.asm"
