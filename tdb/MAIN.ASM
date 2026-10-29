; Entry, page zero and the command loop.
;
; The loader enters at tdbBody with HL the arena's base. The body takes over
; page zero's BDOS vector and the restart vector, loads the program and its
; debug file, and reads commands until Q. The code that runs once, from
; tdbBody to tdbOnce, is then the command line's buffer.

BDOSV       EQU     $0005               ; The program's BDOS entry.
VECTOR      EQU     $0030               ; The breakpoint vector, RST 30h.
RSTOP       EQU     $F7                 ; RST 30h.
TPA         EQU     $0100               ; Where the program loads.
DEFFCB      EQU     $005C               ; The default FCB.
DEFFCB2     EQU     $006C               ; The second default FCB.
DEFTAIL     EQU     $0080               ; The command tail.
LINELEN     EQU     64                  ; A command line's length.

tdbBody: ; Take over from the loader. HL is the arena's base.
    LD   SP,tdbStk                      ; Our own stack.
    LD   (arBase),HL                    ; The arena: the program ends below it.
    LD   (HL),$C3                       ; At its base, a jump
    INC  HL                             ; to the BDOS filter, which
    LD   DE,tdbFilt                     ; is where the program's
    CALL stDE                           ; 0006h now points.
    LD   (tailCp),HL                    ; Then our own command tail,
    EX   DE,HL                          ; the program's name and its tail,
    LD   HL,DEFTAIL                     ; kept before the program's load
    LD   BC,128                         ; overwrites it,
    LDIR                                ; copied,
    INC  DE                             ; with a byte for its end mark.
    LD   (arFree),DE                    ; The arena proper follows.
    LD   HL,(BDOSV+1)                   ; The real BDOS entry.
    LD   (realBd),HL                    ; Keep it for Q,
    LD   (filtTo),HL                    ; and the filter's way on.
    LD   HL,(arBase)                    ; Point 0006h at the arena,
    LD   (BDOSV+1),HL                   ; under which the program lives.
vPat1       EQU     $+1                 ; The loader sets the vector here.
    LD   HL,VECTOR                      ; Keep the vector's three bytes.
    LD   DE,oVector                     ; For Q.
    CALL copy3                          ; Copied.
    LD   A,$C3                          ; The vector jumps to the handler.
vPat2       EQU     $+1                 ; The loader sets the vector here.
    LD   (VECTOR),A                     ; JP
    LD   HL,tdbBrk                      ; tdbBrk.
vPat3       EQU     $+1                 ; The loader sets the vector here.
    LD   (VECTOR+1),HL                  ; Installed.
    LD   HL,$FF00                       ; PUTAT for the listing's window:
    LD   DE,tnaSig                      ; TEC-OS's table, "TNA"
    LD   B,4                            ; with ABI major 2,
.sig: ; One byte.
    LD   A,(DE)                         ; Expected.
    CP   (HL)                           ; The same?
    JR   NZ,.noWin                      ; No: the BDOS only.
    INC  HL                             ; Next.
    INC  DE                             ; Next.
    DJNZ .sig                           ; All four.
    LD   HL,($FF09)                     ; The console's columns, then
    LD   A,(HL)                         ; rows: no columns,
    OR   A                              ; the serial
    JR   Z,.noWin                       ; console.
    INC  HL                             ; The rows less two: rows 1 up,
    LD   A,(HL)                         ; the prompt's own line feed
    SUB  2                              ; scrolling the screen once.
    JR   C,.noWin                       ; Too few.
    LD   (wnRows),A                     ; Kept.
.noWin: ; The warm-boot entry.
    LD   HL,($0001)                     ; The RAM BIOS table's warm-boot
    LD   (wbAt),HL                      ; entry, as 0000h's jump gives it.
    LD   DE,oWboot                      ; Keep it, for each stop.
    CALL copy3                          ; Copied.
    JR   tdbOnce                        ; Over the signature.
tnaSig:  DB   "TNA",2                    ; TEC-OS's table, ABI major 2.
tdbOnce: ; The buffer ends here, the code that stays starts.
    CALL ldAll                          ; Load the program and its debug file.
    CALL showStop                       ; Show where it stands.

;@ROUTINE
; Read and run commands until Q.

cmdLoop: ; One command.
    LD   SP,tdbStk                      ; A fresh stack each time.
    CALL crlf                           ; A new line,
    LD   A,'>'                          ; the prompt.
    CALL putc                           ; Show it.
    CALL getLine                        ; Read a line.
    CALL skipSp                         ; The command letter.
    OR   A                              ; An empty line?
    JR   Z,cmdLoop                      ; Nothing to do.
    INC  HL                             ; Past it.
    LD   (inPtr),HL                     ; The arguments follow.
    LD   HL,cmdTab                      ; Find the letter.
.find: ; One entry: the letter and its routine.
    LD   B,(HL)                         ; The letter.
    INC  B                              ; $FF ends the table.
    JR   Z,cmdBad                       ; Unknown.
    DEC  B                              ; Restore it.
    INC  HL                             ; The routine.
    CALL ldDE                           ; Low byte.
    CP   B                              ; This letter?
    JR   NZ,.find                       ; No.
    EX   DE,HL                          ; The routine.
    LD   DE,cmdLoop                     ; It returns to the loop.
    PUSH DE                             ; As its return address.
    JP   (HL)                           ; Run it.

cmdBad: ; A command not understood.
    LD   A,'?'                          ; Say so.
    CALL putc                           ; Show it.
    JR   cmdLoop                        ; Again.

cmdTab: ; Command letters and routines.
    DB   'G'                            ; Go.
    DW   cmdGo                          ; Run.
    DB   'T'                            ; Trace.
    DW   cmdT                           ; Step into calls.
    DB   'U'                            ; Untrace.
    DW   cmdU                           ; Step over calls.
    DB   'B'                            ; Breakpoints.
    DW   cmdB                           ; Set, clear, list.
    DB   'L'                            ; List.
    DW   cmdL                           ; The rebuilt listing.
    DB   'D'                            ; Dump.
    DW   cmdD                           ; Memory with ASCII.
    DB   'S'                            ; Substitute.
    DW   cmdS                           ; Change memory.
    DB   'X'                            ; Registers.
    DW   cmdX                           ; Show or set.
    DB   'F'                            ; Find.
    DW   cmdF                           ; A symbol either way.
    DB   'R'                            ; Reload.
    DW   cmdR                           ; The program and its debug file.
    DB   'Q'                            ; Quit.
    DW   cmdQ                           ; Restore and warm boot.
    DB   $FF                            ; The end.

;@ROUTINE
; Q: put back everything TDB changed, then warm boot to the CCP.

cmdQ: ; Leave.
    LD   HL,oVector                     ; The restart vector's bytes.
vPat4       EQU     $+1                 ; The loader sets the vector here.
    LD   DE,VECTOR                      ; Back where they were.
    CALL copy3                          ; Restored.
    CALL unBoot                         ; The warm-boot entry.
    LD   HL,(realBd)                    ; The BDOS vector.
    LD   (BDOSV+1),HL                   ; Restored.
    JP   $0000                          ; Warm boot.

;@ROUTINE
; R: reload the program and its debug file, keeping breakpoints by label.

cmdR: ; Reload.
    CALL bpNames                        ; Remember each breakpoint's label.
    CALL ldAll                          ; Load again.
    CALL bpPlace                        ; Find the labels again.
    JP   showStop                       ; Show the start.
