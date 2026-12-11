; Operands: each is parsed once into a
; record addressed by IX. The record
; holds the operand kind, register code,
; value and value kind.

; oper parses one operand into IX's
; record, HL at it. A bracket starts
; memory, a port or an index. A register
; or condition word is recognised next,
; before any symbol, so these names
; cannot be used alone as symbols in
; an operand.

oper:
  xor a          ; Each operand starts
                 ; clear.
  ld (ix+OBARE),a
  ld (ix+OCODE),a
  ld (ix+OVK),a
  call skipB     ; HL at its first byte.
  cp '('         ; Brackets have their
                 ; own parser.
  jr z,opParen
  call word      ; Z and A the word's
                 ; value if it is one.
  jr nz,.expr    ; No register word: an
                 ; expression.
  call setWord   ; Fills in kind and
                 ; code.

; AF alone can take an apostrophe.

  ld a,(ix+OKND)
  cp K_AF
  ret nz         ; Nothing else to do
                 ; for other kinds.
  ld a,(hl)
  cp $27         ; The apostrophe of
                 ; AF'.
  ret nz         ; No apostrophe: plain
                 ; AF.
  inc hl

; The alternate pair is a kind of
; its own.

  ld (ix+OKND),K_AFP
  ret

.expr:
  call spanS     ; Its text's start.
  call expr      ; Anything else is an
                 ; expression.
  call spanE     ; And its end.
  ld a,K_NUM     ; A number, not a
                 ; bracket.
  jr setVal

; opParen parses a bracketed operand, HL
; at the bracket: a register inside it,
; or an expression. A closing bracket
; must follow.

opParen:
  inc hl
  call skipB     ; The first byte
                 ; inside.
  call word      ; HL, BC, DE, SP, C, IX
                 ; or IY in brackets.
  jr nz,.mem     ; NZ: not a word, so an
                 ; expression.
  call indir     ; Sets the record, or
                 ; rejects the word.
  call skipB     ; What follows the
                 ; operand.

.close:
  cp ')'         ; Every form ends with
                 ; this bracket.
  jp nz,erExpr   ; The bracket is
                 ; missing.
  inc hl         ; The source moves past
                 ; the bracket.
  ret

.mem:
  call spanS
  call expr      ; The value, in C:DE.
  call spanE
  ld a,K_MEM     ; A memory address or
                 ; port, checked
                 ; by fits.
  call setVal    ; The record now holds
                 ; the value.
  call skipB     ; What follows the
                 ; operand.
  jr .close      ; It must close.

; setVal stores kind A and the value
; C:DE with its kind B in IX's record,
; and for a forward value the symbol and
; its column.

setVal:
  ld (ix+OKND),a

; The value goes in the record.

  ld (ix+OVAL),e
  ld (ix+OVAL+1),d

; Its top byte.

  ld (ix+OEXT),c
  ld (ix+OVK),b  ; Store the value kind
                 ; from B.
  bit 7,b        ; Only a forward value
                 ; needs the rest.
  ret z
  ld de,(FSYM)   ; The symbol the field
                 ; waits on.
  ld (ix+OSYM),e
  ld (ix+OSYM+1),d
  ld a,(FCOL)    ; Where that symbol
                 ; stands on its line.
  ld (ix+OCOL),a
  ret

; indir sets IX's record for a register
; word in brackets. Takes A the word's
; value, HL after it. (A), (NC) and the
; like are refused: no instruction
; takes them.

indir:
  ld b,a         ; B keeps the word's
                 ; value.
  cp W_C         ; E is set before each
                 ; branch below.
  ld e,K_MC      ; LD leaves the
                 ; compare's flags
                 ; alone.
  jr z,.kind
  cp W_BC        ; (BC)?
  ld e,K_MBC
  jr z,.kind
  cp W_DE        ; (DE)?
  ld e,K_MDE
  jr z,.kind
  cp W_SP        ; (SP)?
  ld e,K_MSP
  jr z,.kind
  cp W_HL        ; (HL)?
  jr z,.hl
  cp W_IX        ; (IX?
  ld e,$DD
  jr z,.idx
  cp W_IY        ; (IY?
  ld e,$FD
  jp nz,erForm   ; Neither IX nor IY: no
                 ; such bracket.

.idx:

; DDh or FDh, for the bytes.

  ld (ix+OIXP),e

; It behaves as (HL), code 6, with
; a prefix.

  ld (ix+OKND),K_R8
  ld (ix+OCODE),6
  call skipB     ; A sign or a bracket
                 ; comes next.
  cp ')'
  jr z,.bare     ; (IX) has no
                 ; displacement.
  cp '+'         ; Is it a sign?
  jr z,.dsp      ; The expression starts
                 ; on the sign.
  cp '-'         ; Must be + or -.
  jp nz,erExpr

.dsp:
  call spanS
  call expr      ; Starts on the sign.
  call spanE
  ld a,K_R8      ; Still a byte operand.
  jr setVal      ; The record now holds
                 ; the value.

.bare:

; JP (IX) requires this bare form.

  ld (ix+OBARE),1
  xor a          ; Displacement of zero.
  ld (ix+OVAL),a
  ld (ix+OVAL+1),a

; Top byte too.

  ld (ix+OEXT),a
  ret

.hl:

; (HL) is a byte operand.

  ld (ix+OKND),K_R8

; Its code is 6.

  ld (ix+OCODE),6
  ret

.kind:

; E is the bracket's operand kind.

  ld (ix+OKND),e
  ret

; setWord sets IX's record from a word's
; value: the kind in the high half, the
; code in the low half. Bit 3 of the low
; half marks an index pair, and bit 2 of
; it says IY. Changes A, B and E.

setWord:
  ld b,a
  and $0F        ; The low half is the
                 ; code.
  ld e,a
  bit 3,e
  jr z,.simple   ; Clear: register or
                 ; condition.

; IX and IY act as HL, code 2.

  ld (ix+OCODE),2
  ld a,e
  and 4          ; Bit 2 picks IX or IY.
  ld a,$DD
  jr z,.ix
  ld a,$FD       ; IY.

.ix:

; DDh or FDh, for the bytes.

  ld (ix+OIXP),a
  jr .kind       ; Then the kind.

.simple:

; The code, as it is.

  ld (ix+OCODE),e

.kind:
  ld a,b
  rrca           ; Four rotates put the
                 ; kind in the low half.
  rrca
  rrca
  rrca
  and $0F        ; The high half,
                 ; shifted down.
  ld (ix+OKND),a
  ret

; word reads a register or condition
; word at HL. Returns Z, A its value and
; HL past it, or NZ and HL unchanged. A
; word has one to three characters, so
; names of four or more leave at the
; check on the fourth without any
; table search.

word:
  ld d,HIGH(CLS)
  ld e,(hl)      ; The first byte.
  ld a,(de)      ; Its class: 0 for no
                 ; name character.
  cp 'A'         ; Letters and
                 ; underscore sort from
                 ; 'A' up.
  ret c          ; NZ: no word starts
                 ; this way.
  ld b,a         ; B and C hold the
                 ; first two characters.
  inc hl
  ld e,(hl)      ; The second byte.
  ld a,(de)
  ld c,a
  or a           ; C is 0 for a
                 ; one-character name.
  jr z,.look     ; Z: one character.
  inc hl
  ld e,(hl)
  ld a,(de)      ; Its class: 0 for no
                 ; name character.
  or a
  jr z,.look     ; Z: two characters.
  push hl        ; Three characters:
                 ; only an index half.
  inc hl
  ld e,(hl)      ; The fourth byte.
  ld d,a

; HL addresses the fourth byte's class.
; D holds the third character.

  ld h,HIGH(CLS)
  ld l,e
  ld a,(hl)
  or a
  pop hl         ; HL back at the third.
  jr nz,.no2     ; NZ: too long for any
                 ; word.
  ld a,b         ; IXH, IXL, IYH and IYL
                 ; are refused words.
  cp 'I'         ; Must start I.
  jr nz,.no2     ; Any other name goes
                 ; on as a symbol.
  ld a,c
  and $FE        ; X and Y differ only
                 ; in bit 0.
  cp 'X'         ; 'X' and 'Y' after
                 ; dropping bit 0.
  jr nz,.no2
  ld a,d
  cp 'H'         ; The third letter may
                 ; be H.
  jr z,.half
  cp 'L'         ; Or it may be L.
  jr nz,.no2

.half:
  inc hl         ; HL past the word.
  ld a,K_BAD*16  ; K_BAD fits no class.
  cp a           ; Z tells the caller a
                 ; word was found.
  ret

.no2:
  dec hl         ; HL was left at the
                 ; third character.
  dec hl
  or 1           ; NZ tells the caller
                 ; no word is here.
  ret

.look:
  push hl        ; Compare against each
                 ; word in WordTab.
  ld hl,WordTab  ; The first entry.
  ld e,WORDCNT   ; E counts down the
                 ; entries.

.next:
  ld a,(hl)
  inc hl         ; Second character
                 ; next.
  cp b           ; Three bytes an entry:
                 ; two characters,
                 ; value.
  jr nz,.skip
  ld a,(hl)
  cp c           ; The second must match
                 ; too.
  jr z,.found

.skip:
  inc hl         ; Past the second and
                 ; its value.
  inc hl
  dec e
  jr nz,.next    ; Every entry of the
                 ; table is tried.
  pop hl         ; Not a word: HL goes
                 ; back to its start.
  dec hl         ; One byte back for one
                 ; character.
  ld a,c
  or a
  jr z,.nw
  dec hl         ; Two back for two.

.nw:
  or 1           ; NZ tells the caller
                 ; no word is here.
  ret

.found:
  inc hl
  ld a,(hl)      ; The value goes in the
                 ; record.
  pop hl         ; HL past the word.
  cp a           ; Z tells the caller a
                 ; word was found.
  ret
