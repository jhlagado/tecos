; SHELL.COM. The CCP calls input at
; 0106h and command at 0109h. A COM
; launch without that protocol returns
; to the caller immediately.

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

  ret            ; ordinary COM entry
  DB "TS",2      ; TS version 2
  DW ImageEnd    ; first unused byte
  jp readLine    ; line input
  jp command     ; command dispatch

; Return one line at DE with a zero
; terminator. A is FFh for startup,
; zero for another script or typing.

readLine:
  push de        ; keep the buffer
  ld c,TN_SCRPT  ; script before keys
  call TEC_SVC
  pop de
  jr c,typed     ; none pending
  push af        ; script origin
  call showLine  ; echo whole line
  ld e,CR
  call PUTC      ; as BDOS 10 ends
  pop af
  ret

typed:
  push de        ; CCP destination
  call PROMPT
  ld de,LBUF
  ld a,127       ; capacity
  ld (de),a
  ld c,10        ; history armed
  call BDOS
  ld hl,LBUF+1
  ld c,(hl)      ; text length
  ld b,0
  inc hl
  pop de         ; return line here
  ld a,c
  or a
  jr z,empty     ; no zero-size LDIR
  ldir

empty:
  xor a          ; typed origin
  ld (de),a      ; end of text
  ret

showLine:
  push de        ; text to display
  call PROMPT
  pop hl
  jp PUTZ        ; through its zero

; DE points to one zero-ended piece.
; BC gives the lowest and stub pages.
; A is 1 for a continuation to echo.
; Handlers can end deep inside a call,
; so restore the calling stack on
; every return to the CCP.

command:
  ld (SAVSP),sp  ; save CCP return
  ld sp,STKTOP   ; private stack
  ld (STUBPG),bc    ; SERVICES bounds
  ld (PIECE),de  ; BUILTIN reads it
  or a
  call nz,showLine  ; continuation

%INCLUDE "../services/shellkey.asm"

; Pass the piece to the CCP unchanged
; apart from the folded keyword.

HAND:
  xor a          ; CCP runs it
  jr back

quit:
  call SKIPSP    ; EXIT takes no name
  or a
  jr nz,BADW     ; unexpected tail
  ld a,2         ; bare prompt
  jr back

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
  inc a          ; BDOS returned zero

back:
  ld sp,(SAVSP)  ; discard handlers
  ret

BDONE:
  ld de,0        ; success
  jr coded

ERRMSG:
  call PUTS      ; error text
  call CRLF
  jr FAILED

; The CCP supplies wide DIR.

dirMode:
  push hl        ; keep operand
  call SKIPSP
  cp '/'         ; a switch?
  jr nz,detailed
  inc hl
  ld a,(hl)      ; switch letter
  and $DF        ; W or w
  cp 'W'
  jr nz,detailed    ; other: file name
  ld (hl),SPACE  ; erase W
  dec hl
  ld (hl),SPACE  ; erase slash
  jr HAND        ; ROM runs DIR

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
  DB "EXIT",0
  DW quit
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

ImageEnd:
SAVSP     EQU   ImageEnd
PIECE     EQU   SAVSP+2
STUBPG    EQU   PIECE+2
LOWPG     EQU   STUBPG+1
FCBBASE   EQU   LOWPG+1
CCOUNT    EQU   FCBBASE+2
PDNZ      EQU   CCOUNT+2
DDRV      EQU   PDNZ+1
DNUM      EQU   DDRV+1
DTOT      EQU   DNUM+2
NUMV      EQU   DTOT+3
DIGB      EQU   NUMV+3
DPASS     EQU   DIGB+9
HMAP      EQU   DPASS+1
LBUF      EQU   HMAP+16
