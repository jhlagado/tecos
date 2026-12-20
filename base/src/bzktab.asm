
tkDFirst:
  push hl
  ld hl,(FirstD)
  ld a,h
  or l
  jr nz,haveData
  ld hl,(PEnd)
  ld (FirstD),hl
haveData:
  pop hl
  ld a,$83
  ret
tkDefTy:
  push hl        ; at the type
  push de        ; the writer
  call tdSpace   ; spaces go
  call tdMatch
  jr c,tdOther
  dec a
  ld c,a

; Each letter or range: DefTab's entry
; for each letter is the kind C.

tdList:
  call tdSpace
  call tdLetter  ; B = the first
  jp c,cvBad     ; none: SYNTAX
  ld e,b         ; and the last
  call tdSpace
  ld a,(hl)      ; what follows
  cp '-'         ; a range?
  jr nz,tdSet
  inc hl         ; past the -
  call tdSpace
  push bc
  call tdLetter  ; B = its last
  ld a,b
  pop bc
  jp c,cvBad     ; none: SYNTAX
  ld e,a         ; E = the last
  cp b           ; not below the first?
  jp c,cvBad     ; SYNTAX

tdSet:
  push hl        ; the source
  ld a,b
  sub 'A'        ; its letter
  ld l,a
  ld h,0
  push de        ; the writer
  ld de,DefTab
  add hl,de      ; the first's entry
  pop de

tdsLoop:
  ld (hl),c      ; its kind
  inc hl         ; the next entry
  ld a,b
  inc b          ; the next letter
  cp e           ; the last done?
  jr nz,tdsLoop
  pop hl         ; the source
  call tdSpace
  ld a,(hl)      ; what follows
  cp ','         ; another?
  jr nz,tdEnd
  inc hl         ; past the comma
  jr tdList

; Only the statement's end may follow.

tdEnd:
  cp ':'         ; the statement's end?
  jr z,tdDone
  cp 32          ; a control: the end
  jp nc,cvBad

tdDone:
  pop de         ; the writer
  pop bc         ; drop the start
  xor a          ; Z: done
  ret

tdMatch:
  push hl        ; same shape as kWord
  ld de,tdWords
  jp kwNext

; Retain the two old mixed endings.

tdWords:  DB    1,"SN",$C7
          DB    2,"IN",$D4
          DB    3,"ST",$D2
          DB    1,"SN",$D2
          DB    3,"ST",$C7,0
tdOther:
  pop de         ; the writer
  pop hl         ; at the type again
  ld a,$96       ; DEF
  or a           ; NZ
  ret

; Skip spaces and tabs at HL. Only AF
; and HL change.

tdSpace:
  ld a,(hl)      ; the byte
  cp 32          ; a space?
  jr z,tdspc
  cp 9           ; or a tab
  ret nz

tdspc:
  inc hl         ; past it
  jr tdSpace

; The letter at HL, folded, into B, with
; HL past it and carry clear, or carry
; set when there is none.

tdLetter:
  ld a,(hl)      ; the byte
  and $DF        ; folded to upper
  cp 'A'         ; below A?
  ret c          ; not a letter
  cp 'Z'+1       ; past Z?
  ccf            ; carry: not one
  ret c
  ld b,a         ; the letter
  inc hl         ; past it
  ret

; A syntax error found while loading,
; in the line being read: its message
; as BAZC and the runtime give it,
; ?SYNTAX ERROR IN and the line number.
; Never returns.

cvBad:
  ld hl,MsgSyb   ; the message's text
  ld de,MsgSyn
  ld bc,MSGSYBN
  ldir
  ld hl,(LastNo)
  call wDec      ; its digits
  ex de,hl
  ld (hl),13     ; CR LF and $
  inc hl         ; then LF
  ld (hl),10
  inc hl         ; then the end
  ld (hl),'$'
  ld de,MsgSyn   ; the message
  jp fail        ; print and end

MsgSyb    EQU   MsgSynt
MSGSYBN   EQU   MSGSYNLN
MsgSyn    EQU   LoadTop

; CALL: its name next, then registers
; until the statement ends. Only F
; changes.

tkIsCall:
  push af
  ld a,1
  ld (CallMd),a  ; registers may come
  ld (CallNm),a  ; the name first
  pop af
  ret

; The statement's end: no more CALL
; registers. Only F changes.

tkNoCall:
  push af        ; the token kept
  xor a          ; off
  ld (CallMd),a
  pop af         ; the token again
  ret

; A colon: the statement ends.

tkColon:
  call tkNoCall
  ld a,':'
  jp tkCopy      ; written

; A name's kind, from C, 0 or FN's 6:
; 7 for the name after CALL, in its own
; name space. Return it in A. Only AF
; changes.

tkCName:
  ld a,(CallNm)  ; after CALL?
  or a           ; CALL's name?
  ld a,c
  ret z
  xor a
  ld (CallNm),a  ; just the one
  ld a,7         ; its own kind
  ret

; In a CALL, a register name before =,
; A, B, C, D, E, H, L, BC, DE or HL,
; with no suffix, is written as 09h and
; its number, 0 to 9, instead of as a
; variable. HL is at what follows the
; name, E and D its letters, CvOut the
; writer. Return Z with it written and
; DE after it, or NZ. AF and BC change.

tkReg:
  ld a,(CallMd)
  or a           ; in a CALL?
  jr z,tkRNo
  ld a,(FKind)
  cp 3           ; an array, a call
  jr nc,tkRNo    ; name or FN: no
  ld a,(hl)
  cp '='         ; before =?
  jr nz,tkRNo
  push hl        ; the source
  dec hl         ; before the =

tkRBack:
  ld a,(hl)      ; a byte before it
  dec hl
  cp 32          ; spaces after it
  jr z,tkRBack
  cp 9
  jr z,tkRBack
  pop hl
  and $DF        ; a letter, not $ or %
  sub 'A'
  cp 26
  jr nc,tkRNo
  push hl
  ld b,10
  call regFind
  pop hl
  jr z,tkRHit
tkRNo:
  or 1           ; NZ: not one
  ret

tkRHit:
  ld c,a
  ld de,(CvOut)
  ld a,9         ; a register
  ld (de),a
  inc de
  ld a,c         ; its number
  ld (de),a
  inc de
  xor a          ; Z: written
  ret

CallMd    EQU   LoadTop+55
CallNm    EQU   LoadTop+56

KTAB      EQU   VStk
