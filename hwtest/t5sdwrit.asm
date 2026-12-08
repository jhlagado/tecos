; T5 SDWRIT: one scratch block written
; and put back. Starts the card with the
; ROM's SDINIT and reads its size, then,
; after GO on the keypad, saves the
; card's last block, reading it twice,
; writes it with 00h, FFh, 55h and AAh
; along the ROM's SDWRITE path, counting
; the card's answer and busy time, then
; with an address pattern through the
; ROM's SDWRITE itself, reading each
; back. Then writes the saved block back
; with SDWRITE and checks it. Writes
; nothing if the block cannot be read
; twice alike, or on any card but the
; test card (tools/lib/testcard.mjs).
; Runs at 4000h under MON3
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
  ld hl,Working  ; while it runs
  ld a,LROW2
  call lcdRow
  ld hl,0        ; nothing failed yet
  ld (Bad),hl
  ld (CrcBad),hl
  call header    ; BEGIN and INFO
  call puti      ; the ROM's SDINIT
  DB "T5",0
  call initLn
  jr nz,.end     ; failed: no more
  call puti      ; the card's size
  DB "T5",0
  call csdLn
  jr nz,.end     ; unknown: no more
  call scratch   ; the block, and GO
  jr nz,.end     ; refused or skipped
  call writes    ; the five patterns
  call restore   ; and the block back

.end:
  ld a,SDIDLE    ; the card deselected
  out (SDIO),a
  call puti      ; the totals
  DB "END T5 bad=",0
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
  DB "BEGIN T5 SDWRIT v1.0 id=",0
  call putId     ; this build's ID
  call crlf
  call puti      ; the latch as found
  DB "T5 INFO latch=",0
  ld a,(LATCHV)
  call putHex8
  call puti
  DB " sp=",0
  ld hl,(EntrySp)   ; MON3's SP
  call putHex16
  jp crlf

; Only on the test card: choose the
; card's last block, past the test
; card's drive, ask for GO, then read
; the block twice and keep it in Buf0.
; Z to go on; NZ if refused or skipped.

scratch:
  call isTest    ; the test card?
  call puti
  DB "T5 CARD ",0
  ld a,(TestCd)  ; which?
  or a
  jr nz,.test
  call puti      ; any other: refused
  DB "other",CR,LF
  DB "T5 REFUSED: not the test card"
  DB CR,LF,0
  call badInc    ; nothing tested
  or 1           ; NZ
  ret

.test:
  call puti      ; the test card
  DB "test",CR,LF,0
  ld hl,CardBlk  ; the last block
  call lbaLast
  call puti      ; the line
  DB "T5 SCRATCH lba=",0
  call putLba
  ld hl,(SDLBA+2)   ; past the test
  ld a,h         ; card's drive, which
  or l           ; ends at 4800h?
  jr nz,.free
  ld hl,(SDLBA)  ; the low half
  ld de,PARTEND
  or a
  sbc hl,de      ; at or past it?
  jr nc,.free
  call puti      ; inside it: refused
  DB " in the test drive",CR,LF
  DB "T5 REFUSED",CR,LF,0
  call badInc
  or 1           ; NZ
  ret

.free:
  call puti      ; free to use
  DB " free",CR,LF,0
  ld hl,Title    ; ask first
  ld de,AskMsg
  call askGo
  push af        ; the answer
  ld hl,Working  ; the LCD as it was
  ld a,LROW2
  call lcdRow
  pop af
  jr z,.save     ; GO: write
  call puti      ; AD: nothing written
  DB "T5 SKIPPED",CR,LF,0
  or 1           ; NZ
  ret

.save:
  call puti      ; the block saved
  DB "T5 SAVE",0
  call twice     ; read twice alike?
  jr nz,.unread
  ld hl,Buf1     ; kept in Buf0
  ld de,Buf0
  ld bc,512
  ldir
  xor a          ; Z: go on
  ret

.unread:
  call puti      ; not safe to write
  DB "T5 REFUSED",CR,LF,0
  or 1           ; NZ
  ret

; Write 00h, FFh, 55h and AAh with the
; counted write, then the address
; pattern with the ROM's SDWRITE, each
; read back and compared.

writes:
  ld hl,Pats     ; the four bytes
  ld (PatAt),hl

.pat:
  ld hl,(PatAt)  ; the next
  ld a,(hl)
  inc hl
  ld (PatAt),hl
  ld hl,Buf2     ; filled with it
  ld (hl),a
  ld d,h         ; and the rest
  ld e,l
  inc de
  ld bc,511      ; 511 more
  ldir
  push af
  call puti      ; its line
  DB "T5 W ",0
  pop af
  call putHex8   ; the byte
  ld hl,Buf2     ; written, counted
  call cWrite
  push af
  call wCounts   ; the card's answer
  pop af
  call verify    ; read back
  ld hl,(PatAt)  ; the last?
  ld de,PatEnd
  or a
  sbc hl,de
  jr nz,.pat
  call addrPat   ; the address pattern
  call puti      ; its line
  DB "T5 W ADDR rom",0
  ld hl,Buf2     ; the ROM's write
  call SDWRITE
  jp verify      ; read back

; Write the saved block back with the
; ROM's SDWRITE and check it; if it does
; not read back alike, once more with
; the counted write, and if still not,
; send it in hex to be put back by hand.

restore:
  ld hl,Buf0     ; the saved block
  ld (VerBuf),hl
  call puti      ; its line
  DB "T5 RESTORE rom",0
  ld hl,Buf0     ; the ROM's write
  call SDWRITE
  call vBack     ; read back alike?
  ret z
  call puti      ; once more
  DB "T5 RESTORE again",0
  ld hl,Buf0     ; counted
  call cWrite
  push af
  call wCounts
  pop af
  call vBack     ; alike now?
  ret z
  call puti      ; the block by hand
  DB "T5 RESTORE FAILED: the saved"
  DB " block follows",CR,LF,0
  ld hl,Buf0     ; 32 rows of 16
  ld de,0        ; the offset

.row:
  call puti      ; a row
  DB "T5 SAVED ",0
  ex de,hl       ; the offset
  call putHex16
  ld bc,16       ; next row's offset
  add hl,bc
  ex de,hl
  ld a,' '
  call putc
  ld b,16        ; its 16 bytes
  call putBytes
  call crlf
  ld a,d         ; to 200h
  cp 2
  jr nz,.row
  ret

; Write's code in A: send " werr=..",
; then read the block back into Buf1 and
; send " rerr=..", the CRCs and whether
; it is Buf2, the pattern; vBack checks
; it against VerBuf. Z if all is well;
; if not, NZ and one more in Bad.
; Changes all.

verify:
  ld hl,Buf2     ; against the pattern
  ld (VerBuf),hl

vBack:
  push af        ; the write's code
  call puti
  DB " werr=",0
  pop af
  push af
  call putHex8   ; 00: written
  pop af
  or a
  call nz,badInc    ; a failed write
  ld hl,Buf1     ; read back
  call rdBlk
  push af
  call puti      ; its code
  DB " rerr=",0
  pop af
  push af
  call putHex8
  pop af
  or a           ; read?
  jr nz,.bad
  call crcChk    ; its CRC
  call puti      ; ours
  DB " crc=",0
  ld hl,(CrcCalc)
  call putHex16
  call puti      ; the card's
  DB " card=",0
  ld hl,(CrcCard)
  call putHex16
  ld hl,(VerBuf)    ; as written?
  ld de,Buf1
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

; After cWrite, send " resp=.. rpolls=..
; busy=..": the data response, the
; polls before it and the busy polls,
; 0 if all 65,536 were busy. Keeps
; nothing.

wCounts:
  call puti      ; the answer, E5h or
  DB " resp=",0  ; 05h if accepted
  ld a,(WResp)
  call putHex8
  call puti      ; the polls for it
  DB " rpolls=",0
  ld a,(WRPolls)    ; of 16
  call putDec3
  call puti      ; busy polls
  DB " busy=",0
  ld hl,(WBusy)
  jp putDec

; Write the 512 bytes at HL to block
; SDLBA along the ROM's SDWRITE path:
; LBAARG, CMD24, FFh and FEh through
; SPIW, the bytes through SDWBLK, two
; CRC bytes, then the data response
; within 16 polls and busy within
; 65,536, counted in WResp, WRPolls and
; WBusy.
; Returns A=0/Z or the SDE code SDWRITE
; would give. Changes all.

cWrite:
  push hl        ; the bytes
  ld a,$FF       ; no answer yet
  ld (WResp),a
  xor a          ; no polls
  ld (WRPolls),a
  ld h,a
  ld l,a
  ld (WBusy),hl  ; and no busy
  call LBAARG    ; SDLBA to SDARG
  pop hl
  ld a,SDERNG    ; out of reach
  jr c,.fail
  push hl
  ld a,24        ; CMD24
  call xsend
  pop hl
  or a           ; R1 must be 0
  ld a,SDECMD
  jr nz,.end
  ld c,$FF       ; a gap byte
  call SPIW      ; keeps C, DE, HL
  ld c,$FE       ; the start token
  call SPIW
  call SDWBLK    ; the ROM's 512 bytes
  ld c,$FF       ; two CRC bytes
  call SPIW
  call SPIW
  ld d,0         ; response polls

.resp:
  inc d          ; one more
  call SPIR      ; keeps D
  cp $FF         ; still nothing?
  jr nz,.got
  ld a,d         ; up to 16
  cp 16
  jr nz,.resp
  ld a,$FF       ; none came

.got:
  ld (WResp),a   ; kept
  ld e,a
  ld a,d
  ld (WRPolls),a
  ld a,e         ; accepted: xxx00101
  and $1F
  cp $05
  ld a,SDEWRSP
  jr nz,.end
  ld hl,0        ; busy polls

.busy:
  inc hl         ; one more
  call SPIR      ; keeps HL
  or a           ; 0: still busy
  jr nz,.done
  ld a,h         ; 65,536 is 0: given
  or l           ; up
  jr nz,.busy
  ld (WBusy),hl
  ld a,SDEBUSY   ; still busy
  jr .end

.done:
  ld (WBusy),hl  ; kept
  xor a          ; written

.end:
  call SPIEND    ; deselected, A kept

.fail:
  or a           ; Z if written
  ret

; Fill Buf2 with each byte's place, its
; low byte, XOR A5h in the second half.
; Buf2 starts on a page: L is the place.

addrPat:
  ld hl,Buf2     ; page-aligned
  ld c,0         ; the first half

.byte:
  ld a,l         ; the place
  xor c          ; and the half
  ld (hl),a
  inc l
  jr nz,.byte
  inc h          ; the next page
  ld a,c         ; the other half
  xor $A5
  ld c,a
  cp $A5         ; just begun
  jr z,.byte
  ret

Title:    DB    "T5 SDWRIT v1.0",0
LogOn:    DB    "Log on? GO=start",0
Working:  DB    "Working...",0
AskMsg:   DB    "Write last block?",0
DoneMsg:  DB    "Done. GO=again",0
Pats:     DB    $00,$FF,$55,$AA
PatEnd:   DB    0
ImgId:    DB    0,0,0,0

; T5's own RAM, after the shared.

PatAt     EQU   $1230
VerBuf    EQU   $1232
WResp     EQU   $1234
WRPolls   EQU   $1235
WBusy     EQU   $1236

; Where the test card's drive ends.

PARTEND   EQU   $4800

%INCLUDE "hwtest/common.asm"
%INCLUDE "hwtest/sdcommon.asm"
%INCLUDE "hwtest/gen/serial.asm"
%INCLUDE "src/sd.asm"
