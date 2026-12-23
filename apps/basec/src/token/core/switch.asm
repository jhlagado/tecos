; The two phases. The editor part and the
; interpreter part run at one address.
; While the program is small enough for
; the other part to wait in memory, the
; two change places and no card is needed.
; Otherwise a part loads from BASE.COM
; over the other.

; Each part starts with this stamp of the
; whole build, then its table of jumps.
Stamp:    DS    4

; A part's extent of the file, its first
; record there, its length in records and
; its address.
RunPart:  DB    0,RunRec,RunCnt
          DW    RunOrg
EditPart: DB    0,EditRec,EditCnt
          DW    EditOrg
; The drive BASE came from, 1 for A, and
; the name. The start fills in the drive,
; as a program can select another.
LdDrive:  DB    0
          DB    "BASE    COM"
; Only a reset lets Tecos read a card that
; has been out, even the same one. The
; program may have left attributes set.
LdMsg:    DB    27,"[0m",13,10
          DB    "Cannot load "
          DB    "BASE.COM",13,10
          DB    "Program kept. Key "
          DB    "retries, Esc "
          DB    "leaves",13,10
          DB    "A removed card "
          DB    "needs a reset"
          DB    13,10
          DB    "Esc or reset loses"
          DB    " the program$"

; Run with the interpreter that waits in
; memory.
goKept:
  ld sp,LdStack
  call swap
goRest:
  ld bc,RestLen
  ldir
; A load ends with the DMA address in
; the part. Machine code may expect the
; default one.
goPart:
  ld de,$80
  ld c,26
  call 5
  jp partGo

; Load the interpreter and run. If the
; file cannot be used, the editor is still
; there to say so, or comes back from
; where it was copied. Only if there is no
; room for the copy can a card that fails
; part way leave no part whole. Then the
; core asks for a key until it loads. Esc
; leaves BASE.
goRun:
  ld sp,LdStack
  ld a,(SaveAt+1)
  or a
  jr z,goLoad
  call edCopy
  ex de,hl
  ldir
goLoad:
  ld hl,RunPart
  call ldTry
  jr nc,goPart
  jp z,noRun
  ld a,(SaveAt+1)
  or a
  ld hl,RunPart
  jr z,goAgain
  call edCopy
  ldir
  jp noRun
goAgain:
  call ldAgain
  jr goPart
edCopy:
  ld hl,(SaveAt)
  ld de,EditOrg
  ld bc,SwapLen
  ret

; Back to the editor after a run, in user
; area 0, where every program starts.
goEdit:
  ld sp,LdStack
  ld e,0
  ld c,32
  call 5
  ld a,(Base+1)
  cp HIGH(KeepTop)
  jr nz,goCard
  call swap
  ex de,hl
  jr goRest
goCard:
  ld hl,EditPart
  call ldPart
  jr goPart

; The editor and as much of the
; interpreter change places. HL and DE
; end at the rest of the interpreter,
; which only has to be copied.
swap:
  ld hl,KeepAt
  ld de,EditOrg
  ld bc,SwapLen
swByte:
  ld a,(de)
  ldi            ; P/V clear at the last
  dec hl
  ld (hl),a
  inc hl
  jp pe,swByte
  ret

; Load the part whose entry is at HL, or
; ask for a key until it loads. Esc leaves
; for the shell instead, but not the one
; that begins an arrow or function key,
; which counts as any other key. The
; program, its names and the clipboard
; stay in memory all the while. A load may
; stop part way, so all that this uses is
; in the core, with its stack.
ldPart:
  push hl
  call ldTry
  pop hl
  ret nc
ldAgain:
  push hl
  ld de,LdMsg
  ld c,9
  call 5
  call edFresh
  cp 27
  jr nz,ldRetry
  call edMore
  inc a
  jp z,0
ldDrain:
  call edMore
  inc a
  jr nz,ldDrain
ldRetry:
  pop hl
  jr ldPart

; Return carry if the part could not be
; loaded, with Z if memory is unchanged.
; The first record goes to the buffer at
; 0080h, for its stamp to be compared. No
; program runs, so the default control
; block is free.
ldTry:
  push hl
  ld de,FileFCB
  ld hl,LdDrive
  ld bc,12
  ldir
  ex de,hl
  ld b,24
  call edZero
  pop hl
  ld a,(hl)
  ld (FileFCB+12),a
  inc hl
  ld a,(hl)
  push af
  inc hl
  ld b,(hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  push de
  push bc
  ld c,15
  call ldCall
  pop bc
  pop de
  inc a
  jr z,ldNoFile
  pop af
  ld (FileFCB+32),a
  push de
  push bc
  ld de,Record
  call ldRead
  jr nz,ldOther
  ld de,Record
  ld hl,Stamp
  ld b,4
ldMatch:
  ld a,(de)
  cp (hl)
  jr nz,ldOther
  inc hl
  inc de
  djnz ldMatch
  pop bc
  pop de
  push bc
  ld hl,Record
  ld bc,128
  ldir
  pop bc
  jr ldNext
ldLoop:
  push bc
  push de
  call ldRead
  pop de
  pop bc
  scf
  ret nz
  ld hl,128
  add hl,de
  ex de,hl
ldNext:
  djnz ldLoop
  or a
  ret
ldOther:
  pop bc
  pop de
  push af
ldNoFile:
  pop af
  xor a
  scf
  ret

; Read a record to DE. NZ if it fails.
ldRead:
  ld c,26
  call 5
  ld c,20
ldCall:
  ld de,FileFCB
  call 5
  or a
  ret
