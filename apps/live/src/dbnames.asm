; Map Code and Edit through the same
; line checkpoints. The fixed build
; also has a separate Source view.

SrcLeft   EQU   SESSION+46

; Code selects bytes by address.
; A definition with no bytes keeps
; its line number in CdTop instead.
; CdFree = FF tags this history entry.

cdMark:
  call markCode
  jr nc,.byte

; A bare label can mark the next
; instruction. An EQU has no target.

  ld hl,(CdRows)
  ld a,h
  or a
  jr z,.none

; lcdBreak checks the COM bounds.

.byte:
  call cdType
  ret nc

.none:
  jp markNone

; Carry for a data row at HL.
; Preserve the selected address.

cdType:
  push hl
  call cdKind
  pop hl
  ret

cdMixed:
  ld hl,(LsAt)
  call cdKind
  jp nc,stCode
  push bc
  call srData
  pop af
  jp stPast

; At the stopped instruction decode
; RAM even when the map says data.
; A direct jump inside a row also
; decodes at the requested byte.

cdKind:
  call mapOkA
  ret z
  call cpPc
  jr nz,.row
  ld a,(CdFree)
  or a
  ret z

.row:
  call lineFor
  jr c,.raw
  inc e
  dec e
  jr nz,.raw
  and $70
  ret z
  dec hl
  ld b,(hl)
  scf
  ret

.raw:
  or a
  ret

cdDef:
  ld hl,(SrcLine)
  call cdSet
  ld a,$FF

freeSet:
  ld (CdFree),a
  ret

; Plain arrows take one step. Ctrl
; follows uses of the chosen slot.
; Both cross byte-free definitions.

cdDefNav:
  call mapOkA
  jr z,.key
  call markCode
  jr c,.move

; The first byte past the program
; follows the last complete row.

  call cpEnd
  jr nz,.inside
  ld hl,(LinCount)
  jr .move

.inside:
  call srSeek
  jr c,.key
  ld a,e
  or a
  jr z,.move

.key:
  ld hl,(KeyNow)    ; H modifiers
  bit 1,h        ; Ctrl
  jr nz,.stop
  ld a,(CdFree)
  inc a
  ld a,l
  ret nz

.stop:
  pop de
  ret

.move:
  ld a,(KeyMods)
  and KM_CTRL
  ld b,a
  jr z,.step
  ld a,(LastId+1)
  inc a
  jr z,.stop

.step:
  dec hl
  ld a,(KeyNow)
  rrca           ; Up 3 odd, Down 4 even
  jr c,.check
  inc hl
  inc hl

.check:
  call cpLin
  jr c,.scan
  ld a,b
  or a
  jr z,.key

; Stop after one full wrap.

  ld a,(MsgN)
  or a
  jr nz,.stop
  call say
  ISTR "Wrapped"
  inc h          ; FFFF means Up
  ld hl,0
  jr nz,.scan
  ex de,hl       ; saved line count
  dec hl

.scan:
  ld (SrcLine),hl
  ld a,b
  or a
  jr nz,.use
  call srLocate
  jr c,.key
  ld a,(CdFree)
  inc a
  jr z,.pick
  ld a,(hl)
  or a
  jr z,.pick
  ld a,(KeyNow)
  sub K_UP
  ld c,a
  ld a,(CdSel)
  or c
  jr nz,.key

.pick:
  pop bc
  xor a
  ld (CdHoff),a  ; new line starts here
  call cdPick

.show:
  jp lcdStop

.abort:
  pop bc
  ld a,0         ; keep read carry
  ld (MsgN),a    ; replace Wrapped
  ret nc         ; Esc
  call readFail
  jr .show

.use:

; Check Esc every eight rows,
; even during a wrapped search.

  ld a,l
  and 7
  jr nz,.line
  push hl
  call keyPoll
  pop hl
  cp K_ESC
  jr z,.abort    ; equal clears carry

.line:
  call linAt
  jr c,.abort
  inc hl
  ld a,(hl)
  and 15
  inc hl
  call .match
  jr z,.hit
  or a
  jr z,.next
  push af

; linAt has cached the descriptor.
; Seek its first reference via BC.

  call srCached

.refs:
  ld h,b
  ld l,c
  push bc
  call refAt
  pop bc
  jr c,.bad
  inc hl
  inc hl
  bit 0,(hl)
  jr nz,.skip
  inc hl
  inc hl
  call .match
  jr z,.found

.skip:
  inc bc
  pop af
  dec a
  jr z,.next
  push af
  jr .refs

.next:
  ld hl,(SrcLine)
  ld b,1
  jp .step

.bad:
  pop bc         ; discard saved count
  jr .abort      ; keep read carry

.found:
  pop af

.hit:

; Definitions come from linAt.
; A use reads REF separately and
; leaves the same LIN row cached.

  call srCached
  jr .pick

.match:
  call ldDE
LastId    EQU   $+1
  ld hl,$FFFF
  jp cpHD

; Show a selected EQU or label above
; the following bytes. NZ for label.

cdHead:
  ld (SrcLine),hl
  call srLocate
  jr c,.bad
  push de
  call ld2DE
  push de
  xor a
  call lcdRow
  xor a
  ld (CdSelR),a
  ld (CdClip),a  ; fits in 20 cells
  ld a,'>'
  call putc
  pop hl
  call cdName
  push af
  call lcdDone
  pop af
  pop hl
  ld de,0
  jr nc,.store
  ld d,h
  ld e,l

.store:
  ld (CdRows),de
  ld a,d
  or a           ; NZ skips repeat
  ret

.bad:
  call cdAtPc
  pop de         ; restart the draw
  jp lcdCode

; Carry only for a label.

cdName:
  ld a,h
  cp $DB
  ret nc
  call nmPrint
  jr c,.none
  call nmAt
  jr c,.none
  ld de,8
  add hl,de
  ld a,(hl)
  cp 2
  jr nz,.label
  call srEqu

.none:
  or a
  ret

.label:
  ld a,':'
  call putc
  scf
  ret

; lineFor leaves its chosen block
; and number of rows still to scan,
; including the row containing HL.

srSeek:
  call lineFor
  ld hl,0
  jr c,.save
  ld hl,(LinBuf)    ; both tag bytes
  ld b,5

.shift:
  add hl,hl
  djnz .shift
  ld a,(SrcLeft)
  neg
  add a,32
  call addA

.save:
  ld (SrcLine),hl
  ret

srData:
  ld c,a
  ld a,'D'
  call putc
  bit 5,c
  ld a,'B'
  jr z,.type
  ld a,'W'

.type:
  call putc
  call space
  ld hl,(LsAt)
  bit 6,c
  jr z,.item

; Only quote printable data. A guest
; may have changed the string in RAM.

  push hl
  push bc

.check:
  ld a,(hl)
  inc hl
  cp $22
  jr z,.binary
  sub 32
  cp 95
  jr nc,.binary
  djnz .check
  pop bc
  pop hl
  ld a,$22
  call putc

.text:
  ld a,(hl)
  inc hl
  call putc
  djnz .text
  ld a,$22
  jp putc

.binary:
  pop bc
  pop hl

.item:
  bit 5,c
  jr z,.byte
  ld a,b
  cp 2
  ret c
  push hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  scf            ; A word.
  call numOut
  pop hl
  inc hl
  inc hl
  dec b
  jr .more

.byte:
  ld a,(hl)
  or a           ; A byte.
  call numOut
  inc hl

.more:
  dec b
  ret z
  ld a,','
  call putc
  jr .item

srEqu:
  call ld2DE
  ex de,hl
  push hl
  call say
  ISTR " EQU "
  pop hl
  scf
  jp numOut

; Edit keeps its presentation byte
; and two line numbers in the session.
; Pick requests focus by line.
; Neither changes the guest PC.

EditView  EQU   SESSION+453
Pick      EQU   EditView+5

; Reuse the Code seek on Edit entry.
; Source knows the exact line, even
; for a definition with no bytes.
; Keep the last edit after exit.

editPick:
  call whyA
  ret nz
  call mapOkA
  ret z
  ld a,(LcdView)
  or a
  jr nz,.other
  ld a,(CdFree)
  inc a
  jr nz,.view
  ld hl,(CdTop)
  jr .pick

.other:
  cp V_MEM
  jr c,.view

; Memory and Text point at a byte.
; A follows the word there instead.

  call memCur
  jr .seek

.view:
  ld a,VW_ADDR
  call viewGo
  jr c,.pc

.seek:
  call srSeek
  jr nc,.line

.pc:             ; outside project
  ld hl,(RegPC)
  call srSeek
  ret c          ; keep previous line

.line:
  ld hl,(SrcLine)

.pick:
  ld (EditView+1),hl
  ld (EditView+3),hl
  ld hl,EditView
  bit 7,(hl)     ; first visit
  ret z
  res 7,(hl)     ; keep Code's view
  ret

; Recover the saved line only from
; the checked map. Never present data
; as a run-to-selection breakpoint.
; F5, F6 or EOF leave Code on PC.

codePick:
  ld a,(Pick)
  cp 'T'
  ret nz
  call mapOkA
  ret z
  ld hl,(EditView+3)
  call cpLin
  ret nc
  ld (SrcLine),hl
  call srLocate
  ret c

cdPick:
  ld a,(hl)
  or a
  jp z,cdDef
  ex de,hl
  jp cdSet

; DE address and HL line descriptor
; for SrcLine. Carry on a read error.
; Sum lengths from its checkpoint.

srLocate:
  ld hl,(SrcLine)
  call linAt
  ret c

srCached:
  ld a,(SrcLine)
  and 31

; Add A kept lines to their start. DE
; address, BC reference, HL line.

pkSum:
  ld de,(LinMark)
  ld bc,(LinMark+2)
  ld hl,LinBuf+2
  or a
  ret z

.sum:
  push af
  ld a,(hl)
  add a,e
  ld e,a
  jr nc,.next
  inc d

.next:
  call pkRow
  pop af
  dec a          ; keep restored NC
  jr nz,.sum
  ret

; HL at a row's length: add the row's
; references to BC and pass the row.

pkRow:
  inc hl
  ld a,(hl)
  and 15
  add a,c
  ld c,a
  jr nc,.past
  inc b

.past:
  inc hl
  inc hl
  inc hl
  ret
