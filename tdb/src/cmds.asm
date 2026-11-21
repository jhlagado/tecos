; The commands that show and change
; state: B, X, D, S, F, and the display
; at every stop.

; Lines listed at a stop.

LISTS     EQU   7

;@ROUTINE
; Show the registers and the lines at
; PC; after an exit, say which. First, a
; breakpoint the program stored over.
;
; Where the program stands.

showStop:
  ld hl,(owAt)   ; A breakpoint stored
                 ; over?
  ld a,h         ; Its address is 0100h
                 ; or more,
  or a           ; so its high byte is
                 ; not 0.
  jr z,.kept     ; None.
  call say       ; Say where.

; The program's byte stays.

  DB "overwritten ",0
  call hex4      ; The address.
  call crlf      ; End the line.

; An exit?

.kept:
%IF LCDPROT
  call lcdStop
%ENDIF
%IF LCDMATR
  call lcdAbi
  ret z          ; Keep the VDP alone.
%ENDIF
  ld a,(why)     ; An exit?
  or a           ; whyBp is 0.

; Say which.

  call nz,sayWhy
  call showRegs  ; The registers.
  ld a,(why)     ; After an exit
  or a           ; there is no PC
  ret nz         ; to list.
  ld hl,(rPC)    ; From PC,
  ld b,LISTS     ; a few lines.
  jp listN       ; Listed.

;@ROUTINE OUT CARRY
; Say how the program ended. Carry set,
; for a stop.
;
; How it ended.

sayWhy:
  call say       ; The common part.

; Printed.

  DB "exit by ",0
  ld a,(why)     ; Which.
  ld hl,whyText  ; The texts:

; the A'th, from 1.

.find:
  dec a          ; This one?
  jr z,.show     ; Yes.

; Past a text.

.skip:
  ld b,(hl)      ; One byte.
  inc hl         ; Next.
  inc b          ; Test it,
  djnz .skip     ; until the zero.
  jr .find       ; The next text.

; Print it.

.show:
  call puts      ; The text.
  call crlf      ; End the line.
  scf            ; A stop.
  ret            ; Return.

; By reason, from 1.

whyText:
  DB "RET",0     ; whyRet.
  DB "JP 0",0    ; whyJp0.
  DB "BDOS 0",0  ; whyFn0.

;@ROUTINE
; X [rr=value]: show the registers,
; setting a register pair first.
;
; Registers.

cmdX:
  call argNext   ; A setting?
  jr z,showRegs  ; No: show them.
  ld de,regShow  ; Find it: two letters,
                 ; offset.

; One entry.

.find:
  ld a,(de)      ; Its first letter.
  or a           ; The end?
  jp z,cmdBad    ; Unknown.
  cp (hl)        ; The first typed?
  jr nz,.no1     ; No.
  inc hl         ; The second
  inc de         ; letters.
  ld a,(de)      ; The same?
  cp (hl)        ; Test.
  jr nz,.no2     ; No.
  inc hl         ; Then
  ld a,(hl)      ; an
  cp '='         ; equals sign?
  jr nz,.no3     ; No.
  inc hl         ; The value
  ld (inPtr),hl  ; follows.
  inc de         ; The register's
  ld a,(de)      ; offset.
  push af        ; Keep it.
  call getAddr   ; The value.
  pop bc         ; B the offset.
  jp c,cmdBad    ; Not one.
  ex de,hl       ; DE the value.
  ld hl,rImg     ; The register
  ld a,b         ; in
  call addA      ; the image.
  ld (hl),e      ; Low byte.
  inc hl         ; High byte.
  ld (hl),d      ; Set.
  jr showRegs    ; Show them.

; Back to the name's start,

.no3:
  dec hl         ; and

; the entry's.

.no2:
  dec hl         ; Back.
  dec de         ; Back.

; The next entry.

.no1:
  inc de         ; Three
  inc de         ; bytes
  inc de         ; on.
  jr .find       ; Again.

;@ROUTINE
; The register line: PC=0100  AF=0044 BC=... SP=83FE  Z  DI
;
; Show the registers.

showRegs:
  ld hl,regShow  ; Name and offset
                 ; pairs.

; One register.

.one:
  ld a,(hl)      ; The first letter.
  or a           ; The end?
  jr z,.flags    ; Then the flags.
  call putc      ; Print the name:
  inc hl         ; two letters,
  ld a,(hl)      ; then
  call putc      ; =.
  inc hl         ; The offset.
  ld a,'='       ; The sign.
  call putc      ; Printed.
  ld e,(hl)      ; The offset.
  inc hl         ; The next entry.
  push hl        ; Keep the place.
  ld d,0         ; As a word.
  ld hl,rImg     ; The register.
  add hl,de      ; Its address.
  ld e,(hl)      ; Low byte.
  inc hl         ; High byte.
  ld d,(hl)      ; The value.
  ex de,hl       ; In HL.
  call hex4      ; Printed.
  call space     ; Then a space.
  pop hl         ; The place.
  jr .one        ; The next.

; Each flag set, by letter.

.flags:
  ld a,(rAF)     ; F.
  ld c,a         ; Keep it.
  ld hl,flagNms  ; S Z - H - P N C, bits
                 ; 7 to 0.
  ld b,8         ; Eight.

; One bit.

.flag:
  ld a,(hl)      ; Its letter.
  inc hl         ; The next.
  sla c          ; Set?
  jr nc,.noFlag  ; No.
  cp '-'         ; An unnamed bit?
  call nz,putc   ; Print the letter.

; The next bit.

.noFlag:
  djnz .flag     ; All eight.
  call space     ; Then
  call space     ; interrupts:
  ld a,(rIFF)    ; on?
  or a           ; Test.
  ld a,'D'       ; DI,
  jr z,.ie       ; or
  ld a,'E'       ; EI.

; Print it.

.ie:
  call putc      ; D or E,
  ld a,'I'       ; then
  call putc      ; I.
  jp crlf        ; End the line.

; The register line's order.

regShow:
  DB "PC",14,"AF",0,"BC",2,"DE",4,"HL",6,"IX",8,"IY",10,"SP",12,0

; F's bits from 7.

flagNms:
  DB "SZ-H-PNC"  ; Two unnamed.

;@ROUTINE
; B: list breakpoints. B addr: set one.
; B -addr: clear it.
;
; Breakpoints.

cmdB:
  call argNext   ; Anything?
  jr z,.list     ; No: list them.
  cp '-'         ; Clear?
  jr z,.clear    ; Yes.
  call getAddr   ; The address.
  jp c,cmdBad    ; Unreadable.
  call outside   ; Refused outside the
                 ; program.
  jp c,cmdBad    ; Say so.
  push hl        ; Keep the address.
  ld hl,0        ; Find a free slot.
  call bpFind    ; HL its address, carry
                 ; if none.
  pop de         ; The address.
  jp c,cmdBad    ; Full.
  ld (hl),e      ; Stored.
  inc hl         ; High byte.
  ld (hl),d      ; Stored.
  ret            ; Done.

; Clear one.

.clear:
  ld hl,(inPtr)  ; Past the '-'.
  inc hl         ; There.
  ld (inPtr),hl  ; Kept.
  call getAddr   ; The address.
  jp c,cmdBad    ; Unreadable.
  call bpFind    ; Its slot.
  jp c,cmdBad    ; Not set.
  xor a          ; Free it.
  ld (hl),a      ; Low byte.
  inc hl         ; High byte.
  ld (hl),a      ; Free.
  ret            ; Done.

; Each set slot, listed as its line.

.list:
  ld hl,bpTab    ; The table.
  ld b,NBP       ; All slots.

; One.

.one:
  call ldDE      ; Its address.
  ld a,d         ; Free?
  or e           ; Test.
  jr z,.next     ; Yes.
  push bc        ; Keep the count.
  push hl        ; And the place.
  ex de,hl       ; The address.
  ld b,1         ; One line,
  call listN     ; with its labels.
  pop hl         ; The place.
  pop bc         ; The count.

; The next slot.

.next:
  djnz .one      ; All.
  ret            ; Done.

;@ROUTINE IN HL OUT HL,CARRY
; Find the breakpoint slot holding HL
; (zero finds a free one). HL is the
; slot; carry if there is none.
;
; A slot.

bpFind:
  ex de,hl       ; DE the value.
  ld hl,bpTab    ; The table.
  ld b,NBP       ; All slots.

; One slot.

.one:
  ld a,(hl)      ; Low byte.
  cp e           ; Same?
  inc hl         ; High byte.
  jr nz,.next    ; No.
  ld a,(hl)      ; High byte.
  cp d           ; Same?
  jr nz,.next    ; No.
  dec hl         ; The slot.
  or a           ; Found.
  ret            ; Return.

; The next.

.next:
  inc hl         ; Past it.
  djnz .one      ; All.
  scf            ; None.
  ret            ; Return.

;@ROUTINE
; D [addr] [,n]: n bytes from addr in
; hex and ASCII, 16 a line.
;
; Dump.

cmdD:
  call getAddr   ; From where?
  jr nc,.from    ; Given.

; Else on from the last.

  ld hl,(dumpAt)

; How many?

.from:
  push hl        ; Keep the start.
  call getAddr   ; A count?
  jr nc,.count   ; Given.
  ld hl,128      ; Else 128.

; The lines.

.count:
  ex de,hl       ; DE the count.
  pop hl         ; The start.

; One line.

.line:
  ld a,d         ; Any left?
  or e           ; Test.
  jr z,.end      ; No.
  call hex4      ; The address.
  call space     ; A space.
  ld b,16        ; Up to 16 bytes.
  push hl        ; Keep the line's
                 ; start.
  push de        ; And the count.

; One byte in hex.

.hex:
  ld a,d         ; Any left?
  or e           ; Test.
  jr z,.ascii    ; No.
  ld a,(hl)      ; The byte.
  call hex2      ; Printed.
  call space     ; A space.
  inc hl         ; The next.
  dec de         ; Counted.
  djnz .hex      ; The line.

; Then the same bytes as characters.

.ascii:
  pop de         ; The count again.
  pop hl         ; The line's start.
  ld b,16        ; Up to 16.

; One character.

.char:
  ld a,d         ; Any left?
  or e           ; Test.
  jr z,.eol      ; No.
  ld a,(hl)      ; The byte.
  cp ' '         ; Printable?
  jr c,.dot      ; No.
  cp $7F         ; Still?
  jr c,.show     ; Yes.

; Not printable.

.dot:
  ld a,'.'       ; A dot.

; Print it.

.show:
  call putc      ; Printed.
  inc hl         ; The next.
  dec de         ; Counted.
  djnz .char     ; The line.

; End the line.

.eol:
  call crlf      ; Done.
  jr .line       ; The next.

; Remember where.

.end:

; For the next D.

  ld (dumpAt),hl
  ret            ; Done.

;@ROUTINE
; S addr: show each byte and take a new
; value; an empty line keeps it, a
; period ends.
;
; Substitute.

cmdS:
  call getAddr   ; Where?
  jp c,cmdBad    ; Required.

; One byte.

.byte:
  push hl        ; Keep the place.
  call hex4      ; The address.
  call space     ; A space.
  pop hl         ; The place.
  push hl        ; Kept.
  ld a,(hl)      ; The byte.
  call hex2      ; Shown.
  call space     ; A space.
  call getLine   ; The answer.
  pop de         ; The place.
  or a           ; Empty?
  jr z,.next     ; Keep it.
  cp '.'         ; End?
  ret z          ; Done.
  ld (inPtr),hl  ; Read a value.
  push de        ; Keep the place.
  call getAddr   ; The value.
  pop de         ; The place.
  jp c,cmdBad    ; Not one.
  ld a,l         ; Its low byte
  ld (de),a      ; replaces it.

; The next byte.

.next:
  ex de,hl       ; The place.
  inc hl         ; On.
  jr .byte       ; Again.

;@ROUTINE
; F name: its value. F $addr or F
; number: the symbols with that value.
;
; Find.

cmdF:
  call argNext   ; What?
  jp z,cmdBad    ; Required.
  cp '$'         ; An address?
  jr z,.value    ; Yes.
  cp '0'         ; A digit?
  jr c,.name     ; No.
  cp '9'+1       ; Still?
  jr c,.value    ; A number.

; A name: show its value.

.name:
  call getAddr   ; Look it up.
  jp c,cmdBad    ; Unknown.
  jp hexS        ; Its value.

; A value: the symbols that have it.

.value:
  call getAddr   ; Read it.
  jp c,cmdBad    ; Unreadable.
  jp namesAt     ; Every symbol with it.
