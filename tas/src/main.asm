; Start-up: what TAS does between the
; CCP and the first source line.

  ORG $0100

; start initialises the assembler after
; entry from the CCP. It clears the
; fixed workspace and reserves stack
; space below the BDOS. The symbol heap
; starts below that reserve. start also
; builds the byte-class table and reads
; the source and output names before
; opening the first file. Control passes
; to newLine and ends in the CCP.

start:
  ld hl,BSS0     ; Clear the fixed
                 ; workspace to zero.
  ld de,BSS0+1   ; LDIR ripples the zero
                 ; up the block.

  ld bc,BSSLEN-1
  ld (hl),0
  ldir           ; Set HEAPLO after
                 ; clearing its storage.
  call tbgArgs   ; /C, before the tail
                 ; is overwritten.

; The BDOS entry is the top of
; usable memory.

  ld hl,(TPATOP)
  ld sp,hl       ; The stack sits right
                 ; under the BDOS.

; The heap starts below the
; stack's reserve.

  ld bc,0-STACKSZ
  add hl,bc

; Symbols and pending references
; start here.

  ld (HEAPLO),hl
  ld bc,64       ; Expressions may use
                 ; the stack down to
                 ; here.
  add hl,bc      ; That is 64 bytes
                 ; clear, for BDOS
                 ; calls.

; guard compares the stack with this.

  ld (STKLIM),hl
  ld hl,ClsInit  ; Each range of bytes
                 ; that can be in a
                 ; name.

.cls:
  ld e,(hl)      ; The range's first
                 ; byte.
  inc e          ; A first byte of 255
                 ; ends the list.
  jr z,.args
  dec e          ; E is that first byte
                 ; again.
  inc hl         ; B is the count byte.
  ld b,(hl)      ; B holds the range
                 ; length and C holds
                 ; its class offset.
  inc hl
  ld c,(hl)      ; C is the fold byte.
  inc hl

; DE walks the table: E is the byte's
; own value.

  ld d,HIGH(CLS)

.fill:
  ld a,e         ; A byte's class is the
                 ; byte plus the fold.
  add a,c
  ld (de),a      ; Stored at the byte's
                 ; own place in the
                 ; page.
  inc e
  djnz .fill
  jr .cls        ; The next range.

.args:
  ld hl,FCB1     ; The source's drive,
                 ; name and type.
  ld de,FRAMES   ; Frame 0 is the root's
                 ; FCB.
  ld bc,12
  ldir

; A missing source name produces the
; usage message.

  ld a,(FRAMES+1)
  cp ' '
  jp z,erUse

; A source with no type is taken
; as .ASM.

  ld hl,FRAMES+9
  ld de,TXTASM
  call defType   ; Default if no type
                 ; was given.

; A DBG source would be overwritten.

  ld hl,FRAMES+9
  call noType
  call fcb2Q     ; Is there a second
                 ; name on the line?
  ld hl,FCB1     ; Without one the
                 ; output has the
                 ; source's name.
  jr z,.outn
  ld hl,FCB2     ; With one the output
                 ; takes that name.

.outn:
  ld de,OUTFCB
  ld bc,9
  ldir           ; Drive and eight bytes
                 ; of name.

; The output's type comes next.

  ld de,OUTFCB+9
  call fcb2Q
  jr nz,.typ     ; A second name has its
                 ; own type.
  ld a,' '
  ld (de),a      ; No second name:
                 ; blank, for defType
                 ; below.
  jr .dflt

.typ:
  ld hl,FCB2+9   ; The second name's
                 ; type.
  ld bc,3
  ldir

.dflt:

; An output with no type is a .COM.

  ld hl,OUTFCB+9
  ld de,TXTCOM
  call defType   ; Blank becomes COM.

; DBG or a work type would lose
; the output.

  ld hl,OUTFCB+9
  call noType

; The type SVC alone selects a
; driver build.

  ld hl,OUTFCB+9
  ld de,TXTDRV
  call typeQ     ; B is 0 only if all
                 ; three bytes matched.
  ld a,b         ; Subtracting 1 from
                 ; zero sets carry.
                 ; SBC then produces FFh
                 ; for driver mode.
  sub 1
  sbc a,a        ; A driver: FFh.
                 ; Anything else: 0.
  ld (DRVMODE),a
  ld hl,OUTFCB+9
  ld de,TXTHEX
  call typeQ
  ld a,b
  sub 1
  sbc a,a
  ld (HEXMODE),a

; Record the root file for
; error messages.

  ld hl,FRAMES+1
  call newName   ; HL is the file's
                 ; record.
  ld (CURNAME),hl
  ld hl,IMAGE    ; The image starts
                 ; after the workspace.
  ld (PTR),hl

; The window starts there too.

  ld (IMGBASE),hl
  ld hl,IMGD100  ; The first byte is at
                 ; 0100h until an ORG.
  ld (DELTA),hl
  ld hl,FRAMES   ; Frame 0 is the root
                 ; file; read its
                 ; window.
  ld (CURF),hl
  call openSrc
  call dbgOpen   ; The debug file starts
                 ; alongside.
  call tbgOpen   ; With its spool.
  jr newLine     ; And so to the
                 ; statement loop.

; noType rejects the type at HL if it is
; DBG or starts with $, the types of the
; debug file and of the work files,
; which would take the file's place.

noType:
  ld a,(hl)
  cp '$'         ; $$O, $$D, $$H: work
                 ; files.
  jr z,.bad
  ld de,TxtDbg
  call typeQ     ; NZ: not the debug
                 ; file's type.
  ret nz

.bad:
  jp erUse       ; Refused, with the
                 ; usage line.

; defType gives a three-byte type field
; a default if it is blank. Takes HL at
; the field and DE at the default.
; Leaves a given type alone. Changes A,
; BC, DE and HL.

defType:
  ld a,(hl)      ; A given type starts
                 ; with a non-blank.
  cp ' '
  ret nz
  ex de,hl       ; HL at the default, DE
                 ; at the field.
  ld bc,3
  ldir           ; Three bytes of type
                 ; copied.
  ret

; typeQ compares the three-byte type at
; HL with the one at DE. Returns Z if
; they are the same, then with B of 0.
; Changes A, B, DE and HL.

typeQ:
  ld b,3         ; Three bytes of type
                 ; to compare.

.next:
  ld a,(de)
  cp (hl)
  ret nz         ; Return NZ on the
                 ; first mismatch.
  inc hl
  inc de
  djnz .next     ; The flags still hold
                 ; the last compare's Z.
  ret

TXTASM:   DB    "ASM"
TXTCOM:   DB    "COM"
TXTDRV:   DB    "SVC"
TXTHEX:   DB    "HEX"

ClsInit:
  DB '0',10,0    ; Name characters:
                 ; first byte, count,
                 ; fold.
  DB 'A',26,0

; Lower case folds to upper.

  DB 'a',26,0-32
  DB '_',1,0     ; Names compare without
                 ; regard to case.
  DB 255
