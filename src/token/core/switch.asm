; The two phases. The editor part and the
; interpreter part load at one address,
; and the maths functions above the stack
; of the interpreter for a program that
; uses them. All come from BASE.COM.

; Each part starts with this stamp of the
; whole build, then its table of jumps.
Stamp:    DS    4

; A part's extent of the file, its first
; record there, its length in records and
; its address.
RunPart:  DB    0,RunRec,RunCnt
          DW    RunOrg
MathPart: DB    0,MathRec,MathCnt
          DW    MathsOrg
EditPart: DB    1,0,EditCnt
          DW    EditOrg
; The drive BASE came from, 1 for A, and
; the name. The start fills in the drive,
; as a program can select another.
LdDrive:  DB    0
          DB    "BASE    COM"
; Only a reset lets Tecos read a card that
; has been out, even the same one.
LdMsg:    DB    13,10
          DB    "Cannot load "
          DB    "BASE.COM",13,10
          DB    "Program kept. Key "
          DB    "to retry",13,10
          DB    "A removed card "
          DB    "needs a reset,"
          DB    13,10
          DB    "which loses the "
          DB    "program$"

; Load the interpreter and run. If the
; file cannot be used, the editor is
; still there to say so. The stack is
; above both parts.
goRun:
  ld sp,RunFoot
  ld hl,RunPart
  push hl
  call ldTry
  pop hl
  jr nc,ldMaths
  jp z,noRun
  call ldAgain
ldMaths:
  ld hl,MathPart
  ld a,(UseMath)
  or a
  call nz,ldPart
  jp partGo

; Load the editor after a run, from user
; area 0, where every program starts.
goEdit:
  ld sp,RunFoot
  ld e,0
  ld c,32
  call 5
  ld hl,EditPart
  call ldPart
  jp partGo

; Load the part whose entry is at HL, or
; ask for a key until it loads. The
; program, its names and the clipboard
; stay in memory all the while. A load may
; stop part way, so all that this uses is
; in the core and its stack is above the
; part.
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
  call edKey
  pop hl
  jr ldPart

; Return carry if the part could not be
; loaded, with Z if memory is unchanged.
; The first record goes to the buffer at
; 0080h, for its stamp to be compared. No
; BASIC file is open, so the default file
; control block is free.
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
