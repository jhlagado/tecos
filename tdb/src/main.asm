; Entry, page zero and the key loop.
;
; The service enters at tdbBody with HL
; the arena's base. The body takes over
; page zero's BDOS vector and the
; restart vector, loads the program and
; its symbols, and reads LCD keys until
; Q.

; The program's BDOS entry.

BDOSV     EQU   $0005

; The breakpoint vector, RST 30h.

VECTOR    EQU   $0030

; RST 30h.

RSTOP     EQU   $F7

; Where the program loads.

TPA       EQU   $0100

; The default FCB.

DEFFCB    EQU   $005C

; The second default FCB.

DEFFCB2   EQU   $006C

; The command tail.

DEFTAIL   EQU   $0080

; A command line's length.

LINELEN   EQU   64

; Take over from the loader. HL is the
; arena's base.

tdbBody:
  ld sp,tdbStk   ; Our own stack.

; The arena: the program ends below it.

  ld (arBase),hl
  ld (hl),$C3    ; At its base, a jump
  inc hl         ; to the BDOS filter,
                 ; which
  ld de,tdbFilt  ; is where the
                 ; program's
  call stDE      ; 0006h now points.

; Then our own command tail,

  ld (tailCp),hl
  ex de,hl       ; the program's name
                 ; and its tail,
  ld hl,DEFTAIL  ; kept before the
                 ; program's load
  ld bc,128      ; overwrites it,
  ldir           ; copied,
  inc de         ; with a byte for its
                 ; end mark.

; The arena proper follows.

  ld (arFree),de

; The real BDOS entry.

  ld hl,(BDOSV+1)

; Keep it for Q,

  ld (realBd),hl

; and the filter's way on.

  ld (filtTo),hl

; Point 0006h at the arena,

  ld hl,(arBase)

; under which the program lives.

  ld (BDOSV+1),hl

; The loader sets the vector here.

vPat1     EQU   $+1
  ld hl,VECTOR   ; Keep the vector's
                 ; three bytes.
  ld de,oVector  ; For Q.
  call copy3     ; Copied.
  ld a,$C3       ; The vector jumps to
                 ; the handler.

; The loader sets the vector here.

vPat2     EQU   $+1
  ld (VECTOR),a  ; JP
  ld hl,tdbBrk   ; tdbBrk.

; The loader sets the vector here.

vPat3     EQU   $+1

; Installed.

  ld (VECTOR+1),hl
  ld hl,$FF00    ; PUTAT for the
                 ; listing's window:
  ld de,tnaSig   ; TEC-OS's table, "TNA"
  ld b,4         ; with ABI major 2,

; One byte.

.sig:
  ld a,(de)      ; Expected.
  cp (hl)        ; The same?
  jr nz,.noWin   ; No: the BDOS only.
  inc hl         ; Next.
  inc de         ; Next.
  djnz .sig      ; All four.
  ld hl,($FF09)  ; The console's
                 ; columns, then
  ld a,(hl)      ; rows: no columns,
  or a           ; the serial
  jr z,.noWin    ; console.
  inc hl         ; The rows less two:
                 ; rows 1 up,
  ld a,(hl)      ; the prompt's own line
                 ; feed
  sub 2          ; scrolling the screen
                 ; once.
  jr c,.noWin    ; Too few.
  ld (wnRows),a  ; Kept.

; The warm-boot entry.

.noWin:
  ld hl,($0001)  ; The RAM BIOS table's
                 ; warm-boot
  ld (wbAt),hl   ; entry, as 0000h's
                 ; jump gives it.
  ld de,oWboot   ; Keep it, for each
                 ; stop.
  call copy3     ; Copied.
  jr tdbOnce     ; Over the signature.

; TEC-OS's table, ABI major 2.

tnaSig:   DB    "TNA",2

; The buffer ends here, the code that
; stays starts.

tdbOnce:
  ld hl,(svcEnd)
  ld a,h
  or l
  jr z,.load
  call ldImage
  ld hl,(svcName)
  ld a,h
  or l
  jr z,.stop
  ld de,nameFcb
  ld bc,9
  ldir
  ld e,$FF
  ld c,32
  call bdos
  push af
  ld a,(svcUser)
  ld e,a
  ld c,32
  call bdos
  call dfLoad
  pop af
  ld e,a
  ld c,32
  call bdos
  ld de,(pDma)
  ld c,26
  call bdos
  jr .stop
.load:
  call ldAll     ; Load the program and
                 ; its debug file.
.stop:
  call showStop  ; Show where it stands.

;@ROUTINE
; Read and run commands until Q.
;
; One command.

cmdLoop:
  ld sp,tdbStk   ; A fresh stack each
                 ; time.
  jp lcdKey      ; The next LCD key.

;@ROUTINE
; Q: put back everything TBG changed,
; then warm boot to the CCP.
;
; Leave.

cmdQ:
  ld hl,oVector  ; The restart vector's
                 ; bytes.

; The loader sets the vector here.

vPat4     EQU   $+1
  ld de,VECTOR   ; Back where they were.
  call copy3     ; Restored.
  call unBoot    ; The warm-boot entry.

; The BDOS vector.

  ld hl,(realBd)

; Restored.

  ld (BDOSV+1),hl
  jp $0000       ; Warm boot.