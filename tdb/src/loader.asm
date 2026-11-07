; TDB.COM's loader. It moves the body to
; the highest page that holds it and its
; variables below the BDOS, and at most
; to B400h, relocating it with TRELOC by
; the bitmap; clears the variables; and
; enters the body with HL the arena's
; base, the 4,096 bytes below the body.
;
; Options come before the program's
; name, and are blanked out of the
; command tail: TDB /Vnn chooses the
; breakpoint vector, RST nnh for nn one
; of 08 10 18 20 28 30, the default 30,
; by adding nn - 30h to each of the
; body's vector bytes; TDB /Ahhhh sizes
; the arena, hhhh bytes in hex, rounded
; up to a page, at least 0400h, the
; default 1000h.
;
; The build writes SIZES.ASM (BODYLEN,
; VARLEN, MAPLEN, ARENA, NPATCH),
; BODY.BIN, BITMAP.BIN and PATCHES.BIN,
; and appends TRELOC to this file.

%INCLUDE "sizes.asm"

  ORG $0100      ; A COM.

; From the CCP.

ldStart:
  ld hl,$0081    ; The command tail's
                 ; text,
  ld a,($0080)   ; and
  ld b,a         ; its count.

; An option, or the program's name?

.look:
  ld a,b         ; Any left?
  or a           ; Test.
  jr z,.place    ; No.
  ld a,(hl)      ; The next character.
  cp ' '         ; A space?
  jr nz,.opt     ; No.
  inc hl         ; Past it.
  dec b          ; Counted.
  jr .look       ; On.

; A slash starts an option.

.opt:
  cp '/'         ; One?
  jr nz,.place   ; No: the name.
  call .take     ; The slash, blanked.
  jr z,.bad      ; Nothing after it.
  call .take     ; Its letter, blanked.
  ld c,a         ; Kept.
  ld de,0        ; Its value.

; One hex digit.

.dig:
  ld a,b         ; Any left?
  or a           ; Test.
  jr z,.got      ; No.
  ld a,(hl)      ; The character.
  sub '0'        ; From 0.
  jr c,.got      ; Not a digit.
  cp 10          ; 0 to 9?
  jr c,.digit    ; Yes.
  sub 7          ; A to F?
  cp 10          ; Below A?
  jr c,.got      ; Not a digit.
  cp 16          ; Above F?
  jr nc,.got     ; Not a digit.

; DE = DE * 16 + it.

.digit:
  ex de,hl       ; The value.
  add hl,hl      ; Times
  add hl,hl      ; sixteen,
  add hl,hl      ; then
  add hl,hl      ; the digit
  or l           ; in the
  ld l,a         ; low bits.
  ex de,hl       ; Kept.
  call .take     ; Blanked.
  jr .dig        ; The next.

; Which option?

.got:
  ld a,c         ; The letter.
  cp 'V'         ; The vector?
  jr z,.vec      ; Yes.
  cp 'A'         ; The arena?
  jr nz,.bad     ; Neither.
  ld a,e         ; Round up
  or a           ; to
  jr z,.page     ; a
  inc d          ; page.

; At least four pages.

.page:
  ld e,0         ; Whole pages.
  ld a,d         ; How many?
  cp 4           ; Four or more?
  jr c,.bad      ; No.

; The size.

  ld (ldArena),de
  jr .look       ; The next.

; One of 08h to 30h.

.vec:
  ld a,d         ; A byte?
  or a           ; Test.
  jr nz,.bad     ; No.
  ld a,e         ; A multiple
  and $C7        ; of eight?
  jr nz,.bad     ; No.
  ld a,e         ; 08h
  sub 8          ; to
  cp $30         ; 30h?
  jr nc,.bad     ; No.
  ld a,e         ; Its difference
  sub $30        ; from 30h,

; kept.

  ld (ldDelta),a
  jr .look       ; The next.

; The character at HL, blanked out; Z
; when none is left after it.

.take:
  ld a,(hl)      ; It.
  ld (hl),' '    ; Blanked.
  inc hl         ; Past it.
  dec b          ; Counted.
  ret            ; Z at the end.

; Not an option TDB has.

.bad:
  ld de,ldBadO   ; Say so,
  ld c,9         ; and
  jp $0005       ; return to the CCP.

; The body's place.

.place:
  ld hl,($0006)  ; The BDOS entry's
  ld l,0         ; page, the top.

; The body and its variables

  ld de,BODYLEN+VARLEN
  or a           ; below
  sbc hl,de      ; it,
  ld l,0         ; on a page.
  push hl        ; The body's base.

; Room for the arena

  ld de,(ldArena)
  ld bc,$0200    ; and a page of program
  ex de,hl       ; above 0100h?
  add hl,bc      ; The two,
  ex de,hl       ; against
  or a           ; the base:
  sbc hl,de      ; carry if not.
  pop hl         ; The base.
  jr c,.bad      ; Too large.
  push hl        ; Kept.
  ld a,h         ; The page difference
  sub $02        ; from 0200h.
  ex de,hl       ; DE the destination.
  ld hl,ldBody   ; The body,
  ld bc,BODYLEN  ; its length,
  ld ix,ldMap    ; its bitmap.
  call TRELOC    ; Moved and relocated.
  pop de         ; The base.
  push de        ; Kept.
  ld hl,ldPat    ; The vector's bytes:
  ld b,NPATCH    ; each

; plus the difference.

.pat:
  push hl        ; Keep the table's
                 ; place.
  ld a,(hl)      ; The offset,
  inc hl         ; low
  ld h,(hl)      ; and high.
  ld l,a         ; Complete.
  add hl,de      ; In the body.

; The difference,

  ld a,(ldDelta)
  add a,(hl)     ; added.
  ld (hl),a      ; Kept.
  pop hl         ; The table.
  inc hl         ; The next
  inc hl         ; offset.
  djnz .pat      ; All.
  ld hl,APAT2    ; The arena's size,
  add hl,de      ; in the body,

; set:

  ld bc,(ldArena)
  ld (hl),c      ; low
  inc hl         ; and
  ld (hl),b      ; high.
  ld hl,APAT1    ; The cache's place,
  add hl,de      ; the size
  push hl        ; less

; the

  ld hl,-CACHESZ
  add hl,bc      ; cache.
  ex de,hl       ; Set:
  pop hl         ; low
  ld (hl),e      ; and
  inc hl         ; high.
  ld (hl),d      ; Kept.
  pop hl         ; The base.
  push hl        ; Kept.
  ld de,-ARTOP   ; The buffers at the
                 ; arena's
  add hl,de      ; top, below the body,
  ld bc,ARTOP    ; all of them,
  call .clr      ; cleared.
  pop hl         ; The base.
  push hl        ; Kept.
  ld de,BODYLEN  ; The variables
  add hl,de      ; after the body,
  ld bc,VARLEN   ; all of them,
  call .clr      ; cleared.
  pop hl         ; The base: where to
                 ; go.
  push hl        ; As a return address.

; The arena

  ld de,(ldArena)
  or a           ; below
  sbc hl,de      ; it.
  ret            ; Into the body.

; Clear BC bytes from HL.

.clr:
  ld (hl),0      ; One.
  inc hl         ; Next.
  dec bc         ; Counted.
  ld a,b         ; All?
  or c           ; Test.
  jr nz,.clr     ; No.
  ret            ; Return.

; The vector less 30h.

ldDelta:  DB    0

; The arena's size.

ldArena:  DW    ARENA

; A bad option, or too large.

ldBadO:   DB    "option?",13,10,"$"

; The vector's bytes, offsets in
; the body.

ldPat:

; Their offsets.

  INCBIN "patches.bin",NPATCH*2

; The body, assembled at 0200h.

ldBody:

; Its bytes.

  INCBIN "body.bin",BODYLEN

; A bit a byte, bit 7 first.

ldMap:

; The relocations.

  INCBIN "bitmap.bin",MAPLEN

; TRELOC, landed from its hole.
