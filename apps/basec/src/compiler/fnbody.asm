; DEF FN's names, and strings made in a
; DEF body.

; Crunch's last step for a keyword, A.
; KEY( has the bracket in its spelling,
; as TAB( has. Write the bracket again
; for the parser of a function's
; arguments. After FN comes a name, so
; its letters and digits are copied and
; FNINT is a function, not FN and INT.

fbCrunch:
  cp $A5         ; FN
  jr z,fbName
  cp $E0         ; KEY(
  jp nz,lxPut
  ld (de),a
  inc de
  ld a,'('
  jp lxPut

fbName:
  ld (de),a
  inc de
  ld a,(hl)
  inc hl
  cp ' '
  jr z,fbName
  cp 9
  jr z,fbName
  call upper
  call isNChar
  jr c,fbName
  dec hl         ; past the name
  jp lxMain

; Read FN's name at HL as nameKey does.
; Carry is set unless ( follows the name,
; so one with a suffix is refused, and
; DEFSTR and DEFINT mean nothing here.

fbFnKey:
  push hl

fbFnSkip:
  call nameChr
  inc hl
  call isNChar
  jr c,fbFnSkip
  pop hl
  cp '('
  scf
  ret nz
  jp nameKey

; DE = the payload of slot A in the
; arena, five bytes to a slot and one for
; its tag. There can be 255 slots. AF and
; HL change.

fbSlot:
  ld l,a
  ld h,0
  ld e,l
  ld d,h
  add hl,hl
  add hl,hl
  add hl,de      ; 5k
  ld de,(NOUTEVL)
  add hl,de
  inc hl         ; past the tag
  ex de,hl
  ret

; A body's slots lie past those of its
; callers, whose strings must live on
; through a collection. So a body that
; makes a string first tags every slot
; from the slot top to the arena's end
; as a word and moves the slot top
; there. It keeps the old one on the
; stack, below the parameter's value.
; Until the body ends each of its slots
; is tagged for what it holds, and all
; are words again when it returns. FbOn
; is 1 once a body has done this.

FbOn:     DB    0

; Tag for fTags in a body: 1 for a live
; string temporary and 2 for the rest of
; the places used so far. Main registers
; change.

fbTags:
  ld a,(FbOn)
  or a
  jr nz,fbTagAll
  inc a
  ld (FbOn),a
  ld a,$2A       ; LD HL,(evalTop)
  ld de,RT_CTX+8
  call emitRt
  rst $18        ; PUSH HL: LD DE,end
  DB 2,$E5,$11
  ld de,(NOUTAPP)
  rst $10

; LD BC,5, then until HL is DE: LD
; (HL),2 and ADD HL,BC.

  rst $18
  DB 3,$01,5,0
  rst $18
  DB 8,$7D,$BB,$20,4,$7C,$BA,$28,5
  rst $18
  DB 6,$36,2,$09,$18,$F3,$22
  ld de,RT_CTX+8
  call rtWord    ; LD (evalTop),HL

fbTagAll:
  ld bc,$00FF    ; place 0, A unknown

fbTag:
  ld a,(FNPEAK)
  cp b
  ret z
  ld a,(RGPOS)
  dec a
  cp b           ; a live place?
  ld a,0
  jp m,fbKind
  ld a,b
  ld hl,RGSTART
  call rgIdx
  ld a,(hl)

fbKind:
  and $C0
  cp $C0         ; a string temporary?
  ld a,1
  jr z,fbSet
  inc a          ; else a word

fbSet:
  cp c           ; A holds it?
  jr z,fbStore
  ld c,a
  rst $18        ; LD A,tag
  DB 1,$3E
  ld a,c
  rst $08

fbStore:
  push bc
  ld a,b
  call fTAddr    ; DE = its payload
  dec de         ; its tag
  ld a,$32       ; LD (tag),A
  call emitW
  pop bc
  inc b
  jr fbTag

; The end of a body, DE the result's
; slot and HL the source: tag its slots
; as words and take the caller's slot
; top back. AF and BC change.

fbLeave:
  ld a,(FbOn)
  or a
  ret z
  push hl
  push de
  xor a
  ld (FbOn),a
  ld (RGPOS),a   ; nothing is live
  call fbTagAll
  ld a,$E1       ; POP HL
  rst $08
  ld a,$22       ; LD (evalTop),HL
  ld de,RT_CTX+8
  call emitRt
  pop de
  pop hl
  ret

; Before a CALL of a function whose
; argument is at place RGPOS: tag the
; places below it if any may be a
; string's or holds an old tag. A
; number's need nothing. Main registers
; change.

fbCall:
  ld a,(FbOn)
  ld hl,PSMADE
  or (hl)        ; a string so far?
  jp nz,fTags
  ld a,(RGPOS)
  or a
  ret z
  ld b,a
  ld hl,RGSTART

fbCLoop:
  ld a,(hl)
  inc hl
  and $C0
  cp $C0
  jp z,fTags
  djnz fbCLoop
  ret
