; The display at every stop and the
; breakpoint table's lookup.

; Show the stop on the LCD. First note a
; breakpoint the program stored over on
; the message row.

showStop:
  ld c,48        ; the program's
  call bdos      ; changed blocks
  inc a
  jr nz,.flushed
  call noIndex
  call say
  ISTR "Write failed "

.flushed:
  ld hl,(OwAt)   ; A breakpoint stored
                 ; over?
  ld a,h         ; Its address is 0100h
                 ; or more,
  or a           ; so its high byte is
                 ; not 0.
  jr z,.kept     ; None.
  call say       ; Say where.

; The program's byte stays.

  ISTR "Overwritten "
  call hex4      ; The address.

; Show the stop on the LCD.

.kept:
  call keyHeld   ; A key held as it
                 ; stopped is no press.
  jp lcdStop

; Find the breakpoint slot holding HL
; (zero finds a free one). HL is the
; slot; carry if there is none.
; In HL. Out HL, carry.

bpFind:
  ex de,hl       ; DE the value.
  ld hl,BpTab    ; The table.
  ld b,NBP       ; All slots.

; One slot.

.one:
  ld a,(hl)      ; Low byte.
  cp e           ; Same?
  inc hl         ; High byte.
  jr nz,.next    ; No.
  ld a,(hl)      ; High byte.
  cp d           ; Same?
  jr nz,.next    ; No.
  dec hl         ; The slot.
  or a           ; Found.
  ret            ; Return.

; The next.

.next:
  inc hl         ; Past it.
  djnz .one      ; All.
  scf            ; None.
  ret            ; Return.

; Carry when no breakpoint is set at HL.
; Zero, which bpFind takes for a free
; slot, has none.
; In HL. Out carry. Keeps BC, DE, HL.

bpHas:
  ld a,h
  or l
  scf
  ret z
  push bc
  push de
  push hl
  call bpFind
  jp popAll

; NAME.LBP is one record. A version word
; and the loaded COM's rounded end
; precede eight little-endian breakpoint
; addresses. Zero slots are empty.

BPMAGIC   EQU   $014C

bpLoad:
  call userIn
  xor a
  call bpRec
  jr c,.done
  call bpCheck
  jr nz,.done
  ld hl,(SvcArena+2)
  call cpEnd
  jr nz,.done
  ld hl,(SvcArena+20)
  ld de,(MapId)
  call cpHD
  jr nz,.done
  ld hl,SvcArena+4
  ld b,NBP

.slot:
  call ldDE
  push hl
  push bc
  ex de,hl       ; One address.
  ld a,h
  or a
  jr z,.next
  call cpEnd
  jr nc,.next
  call bpHas
  jr nc,.next    ; Set already.
  push hl
  ld hl,0
  call bpFind    ; A free slot: eight
                 ; are read at most.
  pop de
  call stDE

.next:
  pop bc
  pop hl
  djnz .slot

.done:
  jr fileEnd

; Build only after checking the old
; record. Return A = 1 for write.

bpBuild:
  ld hl,BPMAGIC
  ld (SvcArena),hl
  ld hl,(ComEnd)
  ld (SvcArena+2),hl
  ld de,SvcArena+4
  ld hl,BpTab
  ld bc,NBP*2
  ldir
  xor a
  ld b,128-4-NBP*2
  call fill      ; Pad the rest of the
                 ; disk record.
  ld hl,(MapId)
  ld (SvcArena+20),hl
  call bpSum
  ld (SvcArena+22),hl
  ld a,1
  ret

; saveLive already checked BpDirty.

bpSave:
  call userIn
  ld a,1
  call bpRec

; End file access under the launch user:
; back to the user userIn found, the
; guest's error mode and its DMA
; address.
; Keeps AF.

fileEnd:
  push af
  call userBack
  ld a,(ErrMode)
  ld e,a
  call bpErr
  call dmaBack
  pop af
  ret

; Read (A = 0) or write (A = 1) NAME.BRK
; as one record at SvcArena, making it
; for a write. Carry: it failed. Changes
; AF, BC, DE, HL.

bpRec:
  push af        ; The mode.
  call bpFile
  call nameAs
  call arenaDma
  call fOpen
  jr c,.missing
  call bpSize
  jr c,.fail
  pop af
  push af
  or a
  jr z,.open
  call bpOwner
  jr c,.fail
  jr .open

.missing:
  pop af
  push af
  or a           ; A read needs the
                 ; file.
  jr z,.fail
  ld c,22        ; Make it.
  call fCall
  inc a
  jr z,.fail

.open:
  pop af
  push af
  or a
  call nz,bpBuild
  add a,20       ; 20 reads, 21 writes.
  ld c,a
  call fCall
  or a
  jr nz,.close
  call savClose
  inc a
  jr z,.fail
  pop af
  or a
  ret z          ; A read: done.
  jr fFlush

.close:
  call savClose

.fail:
  pop af
  scf
  ret

; Flush what was written to the card.
; Carry: it failed.

fFlush:
  ld c,48
  call fCall
  or a
  ret z
  scf
  ret
