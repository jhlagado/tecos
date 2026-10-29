; TDB.COM's loader. It moves the body to the highest page that holds it and
; its variables below the BDOS, and at most to B400h, relocating it with
; TRELOC by the bitmap; clears the variables; and enters the body with HL the
; arena's base, the 4,096 bytes below the body.
;
; Options come before the program's name, and are blanked out of the
; command tail: TDB /Vnn chooses the breakpoint vector, RST nnh for nn one
; of 08 10 18 20 28 30, the default 30, by adding nn - 30h to each of the
; body's vector bytes; TDB /Ahhhh sizes the arena, hhhh bytes in hex,
; rounded up to a page, at least 0400h, the default 1000h.
;
; The build writes SIZES.ASM (BODYLEN, VARLEN, MAPLEN, ARENA, NPATCH),
; BODY.BIN, BITMAP.BIN and PATCHES.BIN, and appends TRELOC to this file.

%INCLUDE "SIZES.ASM"

    ORG  $0100                          ; A COM.

ldStart: ; From the CCP.
    LD   HL,$0081                       ; The command tail's text,
    LD   A,($0080)                      ; and
    LD   B,A                            ; its count.
.look: ; An option, or the program's name?
    LD   A,B                            ; Any left?
    OR   A                              ; Test.
    JR   Z,.place                       ; No.
    LD   A,(HL)                         ; The next character.
    CP   ' '                            ; A space?
    JR   NZ,.opt                        ; No.
    INC  HL                             ; Past it.
    DEC  B                              ; Counted.
    JR   .look                          ; On.
.opt: ; A slash starts an option.
    CP   '/'                            ; One?
    JR   NZ,.place                      ; No: the name.
    CALL .take                          ; The slash, blanked.
    JR   Z,.bad                         ; Nothing after it.
    CALL .take                          ; Its letter, blanked.
    LD   C,A                            ; Kept.
    LD   DE,0                           ; Its value.
.dig: ; One hex digit.
    LD   A,B                            ; Any left?
    OR   A                              ; Test.
    JR   Z,.got                         ; No.
    LD   A,(HL)                         ; The character.
    SUB  '0'                            ; From 0.
    JR   C,.got                         ; Not a digit.
    CP   10                             ; 0 to 9?
    JR   C,.digit                       ; Yes.
    SUB  7                              ; A to F?
    CP   10                             ; Below A?
    JR   C,.got                         ; Not a digit.
    CP   16                             ; Above F?
    JR   NC,.got                        ; Not a digit.
.digit: ; DE = DE * 16 + it.
    EX   DE,HL                          ; The value.
    ADD  HL,HL                          ; Times
    ADD  HL,HL                          ; sixteen,
    ADD  HL,HL                          ; then
    ADD  HL,HL                          ; the digit
    OR   L                              ; in the
    LD   L,A                            ; low bits.
    EX   DE,HL                          ; Kept.
    CALL .take                          ; Blanked.
    JR   .dig                           ; The next.
.got: ; Which option?
    LD   A,C                            ; The letter.
    CP   'V'                            ; The vector?
    JR   Z,.vec                         ; Yes.
    CP   'A'                            ; The arena?
    JR   NZ,.bad                        ; Neither.
    LD   A,E                            ; Round up
    OR   A                              ; to
    JR   Z,.page                        ; a
    INC  D                              ; page.
.page: ; At least four pages.
    LD   E,0                            ; Whole pages.
    LD   A,D                            ; How many?
    CP   4                              ; Four or more?
    JR   C,.bad                         ; No.
    LD   (ldArena),DE                   ; The size.
    JR   .look                          ; The next.
.vec: ; One of 08h to 30h.
    LD   A,D                            ; A byte?
    OR   A                              ; Test.
    JR   NZ,.bad                        ; No.
    LD   A,E                            ; A multiple
    AND  $C7                            ; of eight?
    JR   NZ,.bad                        ; No.
    LD   A,E                            ; 08h
    SUB  8                              ; to
    CP   $30                            ; 30h?
    JR   NC,.bad                        ; No.
    LD   A,E                            ; Its difference
    SUB  $30                            ; from 30h,
    LD   (ldDelta),A                    ; kept.
    JR   .look                          ; The next.
.take: ; The character at HL, blanked out; Z when none is left after it.
    LD   A,(HL)                         ; It.
    LD   (HL),' '                       ; Blanked.
    INC  HL                             ; Past it.
    DEC  B                              ; Counted.
    RET                                 ; Z at the end.
.bad: ; Not an option TDB has.
    LD   DE,ldBadO                      ; Say so,
    LD   C,9                            ; and
    JP   $0005                          ; return to the CCP.
.place: ; The body's place.
    LD   HL,($0006)                     ; The BDOS entry's
    LD   L,0                            ; page, the top.
    LD   DE,BODYLEN+VARLEN              ; The body and its variables
    OR   A                              ; below
    SBC  HL,DE                          ; it,
    LD   L,0                            ; on a page.
    PUSH HL                             ; The body's base.
    LD   DE,(ldArena)                   ; Room for the arena
    LD   BC,$0200                       ; and a page of program
    EX   DE,HL                          ; above 0100h?
    ADD  HL,BC                          ; The two,
    EX   DE,HL                          ; against
    OR   A                              ; the base:
    SBC  HL,DE                          ; carry if not.
    POP  HL                             ; The base.
    JR   C,.bad                         ; Too large.
    PUSH HL                             ; Kept.
    LD   A,H                            ; The page difference
    SUB  $02                            ; from 0200h.
    EX   DE,HL                          ; DE the destination.
    LD   HL,ldBody                      ; The body,
    LD   BC,BODYLEN                     ; its length,
    LD   IX,ldMap                       ; its bitmap.
    CALL TRELOC                         ; Moved and relocated.
    POP  DE                             ; The base.
    PUSH DE                             ; Kept.
    LD   HL,ldPat                       ; The vector's bytes:
    LD   B,NPATCH                       ; each
.pat: ; plus the difference.
    PUSH HL                             ; Keep the table's place.
    LD   A,(HL)                         ; The offset,
    INC  HL                             ; low
    LD   H,(HL)                         ; and high.
    LD   L,A                            ; Complete.
    ADD  HL,DE                          ; In the body.
    LD   A,(ldDelta)                    ; The difference,
    ADD  A,(HL)                         ; added.
    LD   (HL),A                         ; Kept.
    POP  HL                             ; The table.
    INC  HL                             ; The next
    INC  HL                             ; offset.
    DJNZ .pat                           ; All.
    LD   HL,APAT2                       ; The arena's size,
    ADD  HL,DE                          ; in the body,
    LD   BC,(ldArena)                   ; set:
    LD   (HL),C                         ; low
    INC  HL                             ; and
    LD   (HL),B                         ; high.
    LD   HL,APAT1                       ; The cache's place,
    ADD  HL,DE                          ; the size
    PUSH HL                             ; less
    LD   HL,-CACHESZ                    ; the
    ADD  HL,BC                          ; cache.
    EX   DE,HL                          ; Set:
    POP  HL                             ; low
    LD   (HL),E                         ; and
    INC  HL                             ; high.
    LD   (HL),D                         ; Kept.
    POP  HL                             ; The base.
    PUSH HL                             ; Kept.
    LD   DE,-ARTOP                      ; The buffers at the arena's
    ADD  HL,DE                          ; top, below the body,
    LD   BC,ARTOP                       ; all of them,
    CALL .clr                           ; cleared.
    POP  HL                             ; The base.
    PUSH HL                             ; Kept.
    LD   DE,BODYLEN                     ; The variables
    ADD  HL,DE                          ; after the body,
    LD   BC,VARLEN                      ; all of them,
    CALL .clr                           ; cleared.
    POP  HL                             ; The base: where to go.
    PUSH HL                             ; As a return address.
    LD   DE,(ldArena)                   ; The arena
    OR   A                              ; below
    SBC  HL,DE                          ; it.
    RET                                 ; Into the body.

.clr: ; Clear BC bytes from HL.
    LD   (HL),0                         ; One.
    INC  HL                             ; Next.
    DEC  BC                             ; Counted.
    LD   A,B                            ; All?
    OR   C                              ; Test.
    JR   NZ,.clr                        ; No.
    RET                                 ; Return.

ldDelta: DB  0                         ; The vector less 30h.
ldArena: DW  ARENA                     ; The arena's size.
ldBadO:  DB  "option?",13,10,"$"        ; A bad option, or too large.
ldPat: ; The vector's bytes, offsets in the body.
    INCBIN "PATCHES.BIN",NPATCH*2       ; Their offsets.
ldBody: ; The body, assembled at 0200h.
    INCBIN "BODY.BIN",BODYLEN           ; Its bytes.
ldMap: ; A bit a byte, bit 7 first.
    INCBIN "BITMAP.BIN",MAPLEN          ; The relocations.

; TRELOC, landed from its hole.
