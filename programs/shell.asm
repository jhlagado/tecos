; One COM entry. Empty tail reads a
; line. A tool invocation gets one
; isolated command in the CP/M tail,
; which the ROM has folded to upper
; case.

%INCLUDE "../src/abi.inc"

BDOS      EQU   $0005
CURDSK    EQU   $0004
FCBONE    EQU   $005C
DEFDMA    EQU   $0080
CR        EQU   13
LF        EQU   10
TAB       EQU   9
SPACE     EQU   32
CTRLN     EQU   14

  ORG $0100

; HL is the first byte beyond the
; loaded records. Keep the refusal
; path entirely in the first record.

  ld de,ImageEnd
  or a
  sbc hl,de      ; loaded end - image
  jr c,shortCOM ; first record intact
  ld (SAVSP),sp
  ld sp,STKTOP
  ld (STUBPG),bc
  ld hl,DEFDMA
  ld a,(hl)      ; tail length
  or a
  jr z,typed
  ld c,a
  ld b,0
  inc hl         ; tail text
  ld de,LBUF
  ld (PIECE),de
  ldir           ; DMA reused by tools
  xor a
  ld (de),a
  jr BUILTIN

shortCOM:
  ld de,shortMsg
  ld c,9         ; stay in record one
  call BDOS
  ld de,$FF00
  ld c,108
  jp BDOS

shortMsg: DB "SHELL.COM?$"

typed:
  call PROMPT
  ld de,LBUF
  ld a,127
  ld (de),a
  ld c,10
  call BDOS
  ld hl,LBUF+1
  ld e,(hl)
  ld d,0
  inc hl
  push hl
  add hl,de
  ld (hl),d      ; bounded DMA string
  pop de
  ld c,26
  call BDOS
  ld c,47        ; submit and warm boot
  call BDOS
  jp FAILED      ; only invalid input

%INCLUDE "../services/shellkey.asm"

HAND:
  jr BADW        ; unknown tool

; The prompt follows on the top row.

cls:
  ld de,ClsMsg
  call PUTS
  ld c,TN_FRESH  ; no new row next
  call TEC_SVC
  jr BDONE

ClsMsg:   DB    27,"[H",27,"[2J$"

; Refuse the current word.

BADW:
  ld hl,(PIECE)  ; offending word

badChar:
  ld a,(hl)
  cp SPACE+1     ; end or whitespace?
  jr c,badEnd
  ld e,a
  call PUTC      ; echo this byte
  inc hl
  jr badChar     ; next character

badEnd:
  ld e,'?'       ; mark refusal
  call PUTC
  call CRLF

FAILED:
  ld de,$FF00    ; failure

coded:
  ld c,108       ; publish status
  call BDOS

  ld sp,(SAVSP)  ; discard handlers
  ret

BDONE:
  ld de,0        ; success
  jr coded

ERRMSG:
  call PUTS      ; error text
  call CRLF
  jr FAILED

; /W selects the compact listing.

dirMode:
  push hl        ; keep operand
  call SKIPSP
  cp '/'         ; a switch?
  jr nz,detailed
  inc hl
  ld a,(hl)      ; switch letter
  cp 'W'         ; the tail is upper case
  jr nz,detailed    ; other: file name
  ld (hl),SPACE  ; erase W
  dec hl
  ld (hl),SPACE  ; erase slash
  pop hl
  jp wide

detailed:
  pop hl         ; restore operand
  jp CMDDIR

SHTAB:
  DB "COPY",0
  DW CMDCOPY
  DB "DEL",0
  DW CMDERA
  DB "SERVICES",0
  DW CMDSVC
  DB "DIR",0
  DW dirMode
  DB "TYPE",0
  DW CMDTYPE
  DB "ERA",0
  DW CMDERA
  DB "REN",0
  DW CMDREN
  DB "CLS",0
  DW cls
  DB 0

; The image and its variables end
; below 1000h. Reserve 512 directory
; nodes, then a 36-byte FCB and 48
; bytes of stack below the TPA floor.

DBASE     EQU   $1000
CFCB      EQU   DBASE+$2140
CFEX      EQU   CFCB+12
STKTOP    EQU   CFCB+36+48

%INCLUDE "../services/shellio.asm"
%INCLUDE "../services/shelldir.asm"
%INCLUDE "../services/shellcmd.asm"

; DIR /W uses the search DMA record
; directly. Ask TN_INFO for the width
; and TN_PAGE to pause at row breaks.

wide:
  call SKIPSP
  call CRLF      ; HL kept
  ld de,CFCB
  call PARSEFCB
  jp c,BADW
  call ENDCHK    ; reject extra text

  ld a,(CFCB+1)
  cp SPACE

  jr nz,DIRREADY

  ld hl,CFCB+1
  ld b,11        ; whole name/type
  ld a,'?'       ; wildcard fill byte

DIRWILD:
  ld (hl),a
  inc hl
  djnz DIRWILD

DIRREADY:
  call SETDMA
  xor a
  ld (DIRCOL),a
  ld c,TN_INFO
  call TEC_SVC
  ld a,l
  or a
  jr nz,DIRW80
  ld a,80        ; serial width 80

DIRW80:
  ld (DIRNCOL),a ; the width
  call DOSSEQ    ; first public match
  DB 17*2+1      ; 17: CFCB

DIRLOOP:
  inc a
  jr z,DIRDONE
  call DRENT
  push hl        ; keep entry base
  ld de,10       ; system byte offset
  add hl,de
  bit 7,(hl)     ; t2 attribute bit
  pop hl
  jr nz,DIRNEXT  ; hidden
  push hl        ; entry until DIRNAME

; C: the entry's width, as DIRNAME
; prints it: its bytes but spaces, and
; with a type a dot.

  ld bc,11*256   ; 11 bytes, none yet

DIRLEN:
  inc hl         ; the user's passed
  ld a,(hl)
  and $7F
  cp SPACE
  jr z,DIRLEN1   ; a space: none
  inc c
  ld a,b
  cp 3           ; the type's first?
  jr nz,DIRLEN1
  inc c          ; its dot

DIRLEN1:
  djnz DIRLEN
  ld a,(DIRNCOL)
  ld d,a         ; the width

; DIRCOL is the row's columns so far, 0
; before the first. The entry goes on
; the row with a space before it if it
; fits, else on a new row: the first
; visible row needs no leading newline,
; later rows use LSTNL. Carry enters
; BDONE with the saved entry pointer
; discarded on return to the ROM.

DIRHEAD:
  ld hl,DIRCOL
  ld a,(hl)      ; the row's so far
  ld (hl),c      ; a new row's
  or a
  jr z,DIRNAME   ; first row: no newline
  add a,c
  cp d           ; with a space, fits?
  jr c,DIRSEP    ; on this row
  call LSTNL   ; listing row break
  jp c,BDONE   ; abort abandons word
  jr DIRNAME

DIRSEP:
  inc a          ; and the space
  ld (hl),a
  ld e,SPACE     ; inter-entry separator
  call PUTC

; Print the saved entry: eight name
; bytes through PUTTRIM, then, unless
; the type's first byte is SPACE, a dot
; and three type bytes. Attribute bits
; and all spaces are omitted.

DIRNAME:
  pop hl         ; recover entry base
  inc hl         ; skip user byte
  ld b,8         ; positive name length
  call PUTTRIM   ; all spaces omitted
  ld a,(hl)      ; first type byte
  and $7F        ; ignore attribute bit
  cp SPACE
  jr z,DIRNEXT   ; SPACE: omit all type
  ld e,'.'
  call PUTC
  ld b,3         ; positive type length
  call PUTTRIM   ; print masked type

; Continue through BDOS 18 and enter
; DIRLOOP with A's result.

DIRNEXT:
  call DOSSEQ    ; public continuation
  DB 18*2+1      ; 18: CFCB
  jr DIRLOOP

; Finish DIR: BDONE ends the last
; row; none listed is NO FILE.

DIRDONE:
  ld a,(DIRCOL)
  or a
  jp nz,BDONE
  ld de,NOFIL
  jp ERRMSG

ImageEnd:
DIRCOL    EQU   ImageEnd
DIRNCOL   EQU   DIRCOL+1
SAVSP     EQU   DIRNCOL+1
PIECE     EQU   SAVSP+2
STUBPG    EQU   PIECE+2
LOWPG     EQU   STUBPG+1
FCBBASE   EQU   LOWPG+1
CCOUNT    EQU   FCBBASE+2
DDRV      EQU   CCOUNT+2
DNUM      EQU   DDRV+1
DTOT      EQU   DNUM+2
NUMV      EQU   DTOT+3
DIGB      EQU   NUMV+3
DPASS     EQU   DIGB+9
HMAP      EQU   DPASS+1
LBUF      EQU   HMAP+16
