; Fill both panel records from the
; container: panel 0 on ARG1's drive
; or the current one, panel 1 on
; ARG2's or the lowest other mounted
; drive, or a second view of panel
; 0's volume when none is. A failed
; read ends the list early.

vols:
  ld hl,Pan0     ; both records
  ld b,PSIZE*2
  call zero
  ld hl,Pan0+PLBL
  call spaces    ; blank labels
  ld hl,Pan1+PLBL
  call spaces
  ld a,(ARG1)
  call drvOf     ; the drive asked for
  ld (Pan0+PDRV),a
  ld a,$FF       ; no volume found
  ld (Pan0+PIDX),a
  ld (Pan1+PIDX),a
  ld (Pan1+PDRV),a
  xor a
  ld (DescIx),a  ; container index 0

.desc:
  call getDesc
  jr c,.last     ; past the last
  ld a,(Desc+14)    ; drive or FFh
  ld ix,Pan0
  cp (ix+PDRV)
  jr nz,.right
  call setPan    ; the left's
  ld a,(Desc+14)

; The right panel takes the drive
; asked for, the left's too, or else
; the lowest that is not the left's.

.right:
  ld ix,Pan1
  ld hl,ARG2
  ld c,a
  inc a
  cp (hl)
  ld a,c
  jr z,.take     ; the drive asked for
  ld a,(ix+PDRV)
  inc a
  cp (hl)
  ld a,c
  jr z,.next     ; which it has
  ld hl,Pan0+PDRV
  cp (hl)
  jr z,.next     ; the left's own
  cp (ix+PDRV)   ; below the lowest?
  jr nc,.next

.take:
  call setPan

.next:
  ld hl,DescIx
  inc (hl)       ; the next volume
  jr nz,.desc

.last:
  ld a,(Pan1+PDRV)
  inc a
  jr nz,.tables  ; a second drive
  ld hl,Pan0
  ld de,Pan1
  ld bc,PSIZE
  ldir           ; the same volume

.tables:
  ld hl,Tab0     ; each its own table
  ld (Pan0+PTAB),hl
  ld hl,Mrk0
  ld (Pan0+PMRK),hl
  ld hl,Tab1
  ld (Pan1+PTAB),hl
  ld hl,Mrk1
  ld (Pan1+PMRK),hl
  jp cols        ; where each shows

; Drive A less 1, or the current one
; when that is not 0 to 15.

drvOf:
  dec a
  cp 16
  ret c
  ld a,(CURDSK)
  and $0F
  ret

; Panel IX on drive A shows volume
; (DescIx), described in Desc.

setPan:
  ld (ix+PDRV),a    ; its drive
  ld a,(DescIx)
  ld (ix+PIDX),a    ; its identity
  push ix
  pop hl
  ld bc,PID
  add hl,bc
  ex de,hl       ; DE: the record's id
  ld hl,Desc     ; volume id
  ld bc,4
  ldir
  ld hl,Desc+16  ; label, after the id
  rst name11
  ret

; Scr all spaces, DE its start and HL
; kept. LDIR, as every draw pays for it.

clrScr:
  push hl
  ld hl,Scr
  push hl
  ld de,Scr+1
  ld bc,79
  ld (hl),SPACE
  ldir
  pop de
  pop hl
  ret

; Twenty spaces at HL, or eleven.

fill20:
  ld b,20
  jr fill

spaces:
  ld b,11

; B spaces at HL.

fill:
  ld (hl),SPACE
  inc hl
  djnz fill

noKey:
  ret            ; for a key unused

; Make panel A (0 or 1) active with its
; orientation row shown. Read its
; directory until a read succeeds,
; showing the target first. The keys
; come through goPan.

pick:
  ld (Active),a
  call act
  ld a,1
  ld (Shown),a   ; orientation shown
  ld a,(ix+PSCN)
  dec a
  ret z          ; cached
  ld (ix+PSCN),0    ; Reading
  call stale
  call draw      ; before the wait

; Read IX's directory: every entry of
; the current user but SYS ones, one
; row a name, its end record the
; highest of its extents, as DIR
; counts. The chains by name hash live
; only during the scan. A returned
; disk error, FFh with H nonzero, keeps
; no files, marks the panel failed and
; resets its drive: a failed login can
; leave it logged with no entries.

scan:
  call escKey    ; no marks, B: 0
  ld hl,Heads
  call zero      ; 128 empty chains
  push ix
  pop hl
  ld de,PCNT
  add hl,de
  ld b,6         ; no files yet and
  call zero      ; cursor and top 0
  ld hl,Fcb
  ld a,(ix+PDRV)
  inc a
  ld (hl),a      ; the panel's drive
  inc hl
  ld b,12

.any:
  ld (hl),'?'    ; any name, any EX
  inc hl
  djnz .any
  ld b,23
  call zero      ; the FCB's rest
  ld c,17        ; the first entry

.entry:
  call fcbDo
  inc a
  jr z,.end      ; FFh: end or error
  dec a          ; slot 0 to 3
  rrca
  rrca
  rrca           ; slot times 32
  add a,LOW(DEFDMA)
  ld l,a
  ld h,0         ; HL: the entry
  call addEnt
  ld c,18        ; the next entry
  jr .entry

.end:
  or h           ; H: 0 at the end
  ld a,1         ; read
  jr z,.state
  xor a
  ld (ix+PCNT),a
  ld (ix+PCNT+1),a  ; nothing kept
  ld a,2         ; failed

.state:
  ld (ix+PSCN),a
  ret

; B zeros at HL, 256 for B=0.

zero:
  ld (hl),0
  inc hl
  djnz zero
  ret

; Directory entry HL into IX's table.
; The name, masked, goes into the next
; free slot. A known name keeps its
; highest end record; a new one keeps
; the slot unless the table is full.

addEnt:
  push hl
  ld de,10       ; to T2
  add hl,de
  bit 7,(hl)     ; SYS: hidden
  pop hl
  ret nz
  push hl
  rst panLd
  ex de,hl       ; HL: the count
  call entAddr   ; the next free slot
  ld (Slot),hl
  ex de,hl       ; DE: the slot
  pop hl
  inc hl         ; past the user
  ld b,11

.key:
  ld a,(hl)
  and $7F        ; no attributes
  ld (de),a
  inc hl
  inc de
  djnz .key
  call recEnd    ; HL at EX, DE record
  ld de,(Slot)
  call findNm
  jr nc,maxRec   ; the same name
  call atCap
  ret c          ; full: dropped
  rst subDE      ; the count again
  push hl
  add hl,hl
  ld de,Links
  add hl,de
  ld (hl),0      ; it ends its chain
  inc hl
  ld (hl),0
  pop hl
  inc hl         ; the new count
  ld (ix+PCNT),l
  ld (ix+PCNT+1),h
  ex de,hl
  ld hl,(Link)
  ld (hl),e      ; file number + 1
  inc hl
  ld (hl),d
  ret

; CY: IX's table is full. HL: its count
; less CAP, DE: -CAP.

atCap:
  rst panLd
  ex de,hl
  ld de,-CAP
  add hl,de
  ret

; The file IX lists by the 11 bytes at
; DE, through the 128 chains scan left
; by the names' hashes. NC: BC its
; number, HL and DE past the two names.
; CY: none, and (Link) its chain's end.

findNm:
  push de
  ex de,hl
  ld b,11
  xor a

.hash:
  ld c,a
  add a,a
  add a,a
  add a,c        ; times 5
  add a,(hl)     ; plus the byte
  inc hl
  djnz .hash
  pop de
  and $7F
  add a,a        ; a word each
  ld c,a
  ld b,0
  ld hl,Heads
  add hl,bc      ; its chain's head

.walk:
  ld (Link),hl
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a         ; file number + 1
  or h
  scf
  ret z          ; the chain's end
  dec hl
  push hl
  push de
  call sameEnt
  pop bc         ; the name
  jr z,.hit
  ld d,b
  ld e,c
  pop hl
  add hl,hl
  ld bc,Links
  add hl,bc      ; its next link
  jr .walk

.hit:
  pop bc
  ret            ; NC from cp

; The higher of the 24-bit records at
; HL and DE into HL's.

maxRec:
  push hl
  push de
  call less24
  pop hl
  pop de
  ret c          ; DE's was lower
  ld bc,3
  ldir
  ret

; CY: the three bytes at DE are a lower
; number than those at HL.

less24:
  ld b,3
  or a

.sub:
  ld a,(de)
  sbc a,(hl)
  inc hl
  inc de
  djnz .sub
  ret

; HL at an entry's EX. Write its end
; record ((S2&63)*32+(EX&31))*128+RC
; at DE, as SHELL's DIR does.

recEnd:
  push de
  ld a,(hl)
  and $1F
  ld d,a
  ld e,0
  srl d          ; EX bits 1..4
  rr e           ; EX bit 0 at bit 7
  inc hl
  inc hl
  ld a,(hl)
  and $3F        ; S2
  rlca
  rlca
  rlca
  rlca
  ld c,a
  and $F0
  or d
  ld d,a         ; the middle byte
  ld a,c
  and 3
  ld b,a         ; the high byte
  inc hl
  ld a,(hl)      ; RC
  add a,e
  ld e,a
  jr nc,.put
  inc d
  jr nz,.put
  inc b

.put:
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld (hl),b
  ret

; HL = IX's entry for its cursor, for
; file (Src) or for file HL: the table
; plus 14 times it. Changes DE.

curEnt:
  rst panLd
  jr entAddr

srcEnt:
  ld hl,(Src)

entAddr:
  ld d,h
  ld e,l
  add hl,hl
  add hl,hl
  add hl,hl      ; NC: 512 files
  rst subDE      ; times 7
  add hl,hl      ; times 14
  ld e,(ix+PTAB)
  ld d,(ix+PTAB+1)
  add hl,de
  ret

; HL = the byte of IX's marks for file
; HL, A its bit. Changes B and DE.

markAt:
  ld a,l
  and 7
  ld b,a
  inc b
  ld a,$80

.bit:
  rlca
  djnz .bit
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl
  ld l,h
  ld h,b         ; file / 8
  ld e,(ix+PMRK)
  ld d,(ix+PMRK+1)
  add hl,de
  ret
