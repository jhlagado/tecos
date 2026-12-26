; The start: project NAME, named on the
; command line, read and reconciled;
; then NAME.ASM and NAME.TBG. The
; console says which were written, or
; why none was.

main:
  ld hl,Banner
  call puts

; CCP may have accepted only a prefix.

  ld hl,$0081
  call spaces
  ld de,FCBNAME-1
  ld c,18        ; TN_PARSE
  call $BF40
  jp c,usage
  call spaces
  or a
  jp nz,usage
  ld hl,FCBNAME
  ld de,TgtName
  ld bc,8
  ldir
  ld hl,TgtName
  call putNm
  call crlf
  ld a,(TgtName)
  cp ' '
  ld hl,NoTgt
  jp z,puts

; Use the current volume, as LIVE
; does. Never expand a wildcard into
; the replacement file operations.

  ld a,(FCBNAME-1)
  or a
  jp nz,usage
  ld hl,FCBNAME
  ld bc,11
  ld a,'?'
  cpir
  jp z,usage
  ld hl,FCBTYPE
  ld de,ComType
  call sameExt
  jr z,.import
  ld de,BinType
  call sameExt
  jr z,.import
  ld de,NoType
  call sameExt
  jp nz,usage
  ld hl,ComType
  ld de,FCBTYPE
  ld bc,3
  ldir

.import:

; Reserve all work files and refuse
; an existing assembly source.

  ld hl,DestExt

.scan:
  push hl
  ld de,TmpFcb
  call imOpen
  pop hl
  jr nc,.exists
  ld de,3
  add hl,de
  ld a,(hl)
  or a
  jr nz,.scan
  call imMain
  push hl
  ld de,Made
  or a
  sbc hl,de
  pop hl
  jr nz,.clean
  call asOut
  ld hl,NoAsm
  jr c,.clean
  ld hl,Written

.clean:
  xor a
  ld (ToFile),a
  push hl
  ld hl,DestExt
  ld b,5

.next:
  push bc
  ld de,TmpFcb
  call mkFcb
  push hl
  ld c,F_DEL
  call BDOS
  pop hl
  pop bc
  djnz .next
  pop hl
  jr .say

.exists:
  ld hl,Exists
  jr .say

.say:
  call puts
  jp crlf

; NAME.ASM: the source from which TAS
; makes NAME.TBG again: ORG and the
; origin, then each line in hex with $
; before each number: a label alone on
; its line, an equate as NAME EQU value,
; the bytes indented by two spaces, a
; jump's target as its address, and data
; eight items a line. CR LF after each,
; and ^Z to the end of the record. Carry
; if it fails.

asOut:
  call wrOpen
  ret c
  ld (AsSp),sp   ; exOut fails to here.
  xor a
  ld (ExN),a
  inc a
  ld (ToFile),a
  call notesTop
  ld hl,OrgTxt
  call puts
  ld hl,(PjOrg)
  call putHex4
  call crlf
  call lsTop

.line:
  call lsLeft
  jp nc,.end
  call lnLoad
  call lnKind
  or a
  jr z,.bytes
  cp 2
  jr nz,.label
  call lsEqu
  call crlf
  jr .next

.label:
  call lsLabel
  call crlf

.bytes:
  ld a,(LnLen)   ; Kept for lnNext.
  ld (AoLen),a
  ld (AoRem),a
  ld c,a         ; Code whole; data
  ld a,(LnFlags)    ; eight items a
                    ; part.
  bit 6,a
  jr nz,.whole
  and $30
  rrca
  jr nz,.step

.whole:
  ld a,c

.step:
  ld (AoStep),a

.part:
  ld a,(AoRem)
  or a
  jr z,.parted
  ld hl,AoStep
  cp (hl)
  jr c,.short
  ld a,(hl)

.short:
  ld (LnLen),a
  ld hl,Indent
  call puts
  call lsCode
  call crlf
  ld a,(AoStep)  ; The next part: its
  ld b,a         ; bytes, and the
  ld hl,(LnAddr)    ; references'
                    ; offsets
  ld e,a         ; less the step.
  ld d,0
  add hl,de
  ld (LnAddr),hl
  ld a,(RefN)
  or a
  jr z,.left
  ld hl,RefBuf
  ld de,8

.off:
  push af
  ld a,(hl)
  sub b
  ld (hl),a
  add hl,de
  pop af
  dec a
  jr nz,.off

.left:
  ld hl,AoRem
  ld a,(hl)
  sub b
  ld (hl),a
  jr nc,.part

.parted:
  ld a,(AoLen)
  ld (LnLen),a

.next:
  call lnNext
  call noteNext
  jp .line

.end:
  call flushEol

.pad:
  ld a,$1A       ; ^Z, to the record's
  call exOut     ; end.
  ld a,(ExN)
  or a
  jr nz,.pad
  ld (ToFile),a  ; The console again.
  ld hl,AsmType
  jp wrClose

; The target's origin.

PjOrg:    DW    TARGET
TARGET    EQU   $0100

; The tail's first name.

FCBNAME   EQU   $005D

; Its type.

FCBTYPE   EQU   $0065

; The target's name.

TgtName:  DS    8,' '
PjOpen:   DB    0   ; 1 if it is open.

sameExt:
  push hl
  ld b,3

.next:
  ld a,(de)
  cp (hl)
  jr nz,.out
  inc hl
  inc de
  djnz .next

.out:
  pop hl
  ret

spaces:
  ld a,(hl)
  cp ' '
  ret nz
  inc hl
  jr spaces

usage:
  ld hl,UsageMsg
  jp puts
Written:  DB    "NAME.ASM written",0
UsageMsg: DB    "Use NAME, NAME.COM"
          DB    " or NAME.BIN",13,10,0
NoType:   DB    "   "
Banner:   DB    "LIVEX ",0
NoTgt:    DB    "No target",13,10,0
NoProj:   DB    "No project ",0
NoRun:    DB    "Faults, or no bytes",0
NoAsm:    DB    "NAME.ASM not written",0
NoTbg:    DB    "NAME.TBG not written",0
Done:     DB    "NAME.ASM and NAME.TBG"
          DB    0
OrgTxt:   DB    "  ORG ",0
Indent:   DB    "  ",0
ToFile:   DB    0   ; 1 while NAME.ASM
                    ; is written.
AsmType:  DB    "ASM"
AoLen:    DB    0   ; The line's length,
                    ; what is left, and
                    ; a part's.
AoRem:    DB    0
AoStep:   DB    0
BinDot:   DB    ".BIN ",0

; Output: the console through the BDOS,
; or NAME.ASM. Each keeps BC, DE and HL
; unless it says otherwise.

BDOS      EQU   $0005
C_OUT     EQU   2   ; Character out.

; Put the character in A: into NAME.ASM
; while ToFile is set (txmain.asm), else
; the console. Keeps all.

putc:
  push af
  push hl
  ld hl,ToFile
  bit 0,(hl)
  pop hl
  jr z,.con
  call flushEol
  call exOut
  pop af
  ret

.con:
  push bc
  push de
  push hl
  ld e,a
  ld c,C_OUT
  call BDOS
  pop hl
  pop de
  pop bc
  pop af
  ret

; Put CR and LF.

crlf:
  ld a,(ToFile)
  or a
  jr z,.now
  ld (Pending),a    ; Allow a comment.
  ret

.now:
  ld a,13
  call putc
  ld a,10
  jr putc

; Print the text at HL, ended by a zero.
; HL is left after the zero.

puts:
  ld a,(hl)
  inc hl
  or a
  ret z
  call putc
  jr puts

; Put HL as four hex digits after $, as
; TAS reads them.

putHex4:
  ld a,'$'
  call putc
  ld a,h
  call hexDg
  ld a,l
  jr hexDg

; Put A as two hex digits after $.

putHex2:
  push af
  ld a,'$'
  call putc
  pop af

hexDg:
  push af
  rrca
  rrca
  rrca
  rrca
  call .digit
  pop af

.digit:
  and 15
  cp 10          ; 0-9 to '0'-'9', and
  sbc a,$69      ; 10-15 to 'A'-'F', by
  daa            ; the decimal adjust.
  jr putc

; Print HL in decimal, no leading zeros.

putDec:
  push bc
  push de
  push hl
  ld b,0         ; Digits printed.
  ld de,10000
  call .one
  ld de,1000
  call .one
  ld de,100
  call .one
  ld de,10
  call .one
  ld a,l
  add a,'0'
  call putc
  pop hl
  pop de
  pop bc
  ret

.one:
  ld a,'0'-1

.sub:
  inc a
  or a
  sbc hl,de
  jr nc,.sub
  add hl,de
  cp '0'
  jr nz,.show
  inc b
  dec b
  ret z          ; A leading zero.

.show:
  inc b
  jp putc

; Skip spaces at HL. A the byte there,
; Z at the text's end.

skipSp:
  ld a,(hl)
  inc hl
  cp ' '
  jr z,skipSp
  dec hl
  or a
  ret
