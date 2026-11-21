; Entry, page zero and the command loop.
;
; The loader enters at tdbBody with HL
; the arena's base. The body takes over
; page zero's BDOS vector and the
; restart vector, loads the program and
; its debug file, and reads commands
; until Q. The code that runs once, from
; tdbBody to tdbOnce, is then the
; command line's buffer.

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
%IF TBGSVC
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
%ENDIF
  call ldAll     ; Load the program and
                 ; its debug file.
%IF TBGSVC
.stop:
%ENDIF
  call showStop  ; Show where it stands.

;@ROUTINE
; Read and run commands until Q.
;
; One command.

cmdLoop:
  ld sp,tdbStk   ; A fresh stack each
                 ; time.
%IF LCDMATR
  call lcdAbi
  jp z,lcdKey
%ENDIF
  call crlf      ; A new line,
  ld a,'>'       ; the prompt.
  call putc      ; Show it.
  call getLine   ; Read a line.
  call skipSp    ; The command letter.
  or a           ; An empty line?
  jr z,cmdLoop   ; Nothing to do.
  inc hl         ; Past it.
  ld (inPtr),hl  ; The arguments follow.
  ld hl,cmdTab   ; Find the letter.

; One entry: the letter and its routine.

.find:
  ld b,(hl)      ; The letter.
  inc b          ; $FF ends the table.
  jr z,cmdBad    ; Unknown.
  dec b          ; Restore it.
  inc hl         ; The routine.
  call ldDE      ; Low byte.
  cp b           ; This letter?
  jr nz,.find    ; No.
  ex de,hl       ; The routine.
  ld de,cmdLoop  ; It returns to the
                 ; loop.
  push de        ; As its return
                 ; address.
  jp (hl)        ; Run it.

; A command not understood.

cmdBad:
  ld a,'?'       ; Say so.
  call putc      ; Show it.
  jr cmdLoop     ; Again.

; Command letters and routines.

cmdTab:
  DB 'G'         ; Go.
  DW cmdGo       ; Run.
  DB 'T'         ; Trace.
  DW cmdT        ; Step into calls.
  DB 'U'         ; Untrace.
  DW cmdU        ; Step over calls.
  DB 'B'         ; Breakpoints.
  DW cmdB        ; Set, clear, list.
  DB 'L'         ; List.
  DW cmdL        ; The rebuilt listing.
  DB 'D'         ; Dump.
  DW cmdD        ; Memory with ASCII.
  DB 'S'         ; Substitute.
  DW cmdS        ; Change memory.
  DB 'X'         ; Registers.
  DW cmdX        ; Show or set.
  DB 'F'         ; Find.
  DW cmdF        ; A symbol either way.
  DB 'R'         ; Reload.
  DW cmdR        ; The program and its
                 ; debug file.
  DB 'Q'         ; Quit.
  DW cmdQ        ; Restore and warm
                 ; boot.
  DB $FF         ; The end.

;@ROUTINE
; Q: put back everything TDB changed,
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

;@ROUTINE
; R: reload the program and its debug
; file, keeping breakpoints by label.
;
; Reload.

cmdR:
  call bpNames   ; Remember each
                 ; breakpoint's label.
  call ldAll     ; Load again.
  call bpPlace   ; Find the labels
                 ; again.
  jp showStop    ; Show the start.
