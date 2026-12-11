; %IF, %ELSE and %ENDIF. A condition is
; a known expression, with an optional
; single == expression. An inactive
; branch is passed a line at a time, so
; its text need not assemble, but a %
; word there must be one of PpWords.

; pctOth handles a % directive other
; than %INCLUDE, with A its number from
; wordNo and HL after its word. %define,
; %LINE and anything unknown
; are refused.

pctOth:
  call tsVerb    ; The line is kept as
                 ; it is.
  dec a
  jp z,doIf      ; wordNo numbers the
                 ; words in PpWords from
                 ; 1.
  dec a
  jp z,doElse    ; Number 2 is %ELSE.
  dec a
  jp nz,erDir    ; Any number but 3 is
                 ; no directive here.
  call closeIf
  jp oneEnd      ; Only a comment may
                 ; follow.

PpWords:
  DB "IF",0,"ELSE",0,"ENDIF",0,"INCLUDE",0,0

; wordNo finds NAMBUF among the words at
; DE. Returns A its number from 1, or 0.
; Keeps HL.

wordNo:
  push hl
  ld c,0         ; Numbered from 1.

.next:
  ld a,(de)
  or a           ; A second zero ends
                 ; the list.
  jr z,.none
  inc c          ; C numbers the words.
  ld hl,NAMBUF   ; Compare a word
                 ; against the whole
                 ; name.
  ld a,(NAMLEN)
  ld b,a         ; B counts the name. An
                 ; empty one can't
                 ; match.

.cmp:
  ld a,(de)
  or a
  jr z,.end      ; A zero in the word
                 ; means it ended early.
  cp (hl)
  jr nz,.skip    ; A mismatch skips
                 ; this table entry.
  inc de
  inc l
  djnz .cmp      ; The name may be
                 ; shorter than the
                 ; word.
  ld a,(de)      ; The name ran out: the
                 ; word must have too.
  or a
  jr z,.hit

.skip:
  ld a,(de)      ; Pass the rest of this
                 ; word.
  inc de
  or a
  jr nz,.skip    ; Stop after this
                 ; word's zero.
  jr .next

.end:
  inc de         ; The word ended first:
                 ; not this one, either.
  jr .next

.hit:
  ld a,c         ; The word's number.

.none:
  pop hl         ; HL was never changed
                 ; for the caller.
  ret

; doIf handles %IF: one known
; expression, or two joined by ==, gives
; the condition. A false one skips to
; its %ELSE or %ENDIF.

doIf:
  call exprCon
  call skipB     ; HL at what follows
                 ; the first value.
  cp '='         ; A single = is an
                 ; error, not a
                 ; comparison.
  jr nz,.have
  inc hl         ; Past the first equals
                 ; sign.
  ld a,(hl)
  cp '='
  jp nz,erExpr
  inc hl         ; Past the second.
  push de        ; The first value waits
                 ; on the stack.
  push bc
  call exprCon   ; The second must be
                 ; known too.
  ld a,c         ; The top bytes are
                 ; compared first.
  pop bc
  xor c          ; Different top bytes
                 ; leave A non-zero.
  ld c,a
  ex (sp),hl     ; The low words are
                 ; compared by
                 ; subtraction.
  or a
  sbc hl,de      ; Compare the low
                 ; words.
  ld a,h
  or l           ; Any bit set means
                 ; different.
  or c
  pop hl         ; Back at the source.
  sub 1          ; Equal gives A of 0:
                 ; carry, then FFh.
  sbc a,a
  ld d,a         ; DE is now true or
                 ; false, as a value is.
  ld e,a

.have:
  call endQ      ; Text after it is an
                 ; error in either
                 ; branch.
  ld a,d
  or e
  push af        ; A is the condition
                 ; for later.
  ld a,(IFLEVEL)
  inc a          ; One more condition
                 ; open.
  ld (IFLEVEL),a
  cp 17          ; Sixteen levels at
                 ; most.
  jp nc,erDeep

; A new bit 0: this level has had
; no %ELSE.

  ld de,(IFMASK)
  ex de,hl
  add hl,hl      ; The mask moves up by
                 ; one.
  ex de,hl
  ld (IFMASK),de
  pop af         ; True: the branch runs
                 ; as ordinary source.
  jp nz,oneEnd
  call eolNext   ; False: the rest of
                 ; this line goes too.
  ld a,1         ; A of 1: %ELSE can end
                 ; the skip.

; skip passes lines of an inactive
; branch, HL at the first. Takes A as 1
; if an %ELSE at this level ends the
; skip, or 0 if only %ENDIF does. Nested
; conditions are counted in IFSKIP and
; otherwise ignored: their conditions
; are not read. %INCLUDE is passed over
; and any other % word refused. The file
; must not end here.

skip:
  ld c,a         ; C is held on the
                 ; stack across refill.
  xor a          ; IFSKIP counts nested
                 ; conditions.
  ld (IFSKIP),a

.line:
  ld a,h         ; A line late in the
                 ; window moves it on.
  cp WNLIMH      ; The same test as
                 ; newLine's.
  push bc        ; C survives refill on
                 ; the stack.
  call nc,refill
  pop bc
  ld (LINEP),hl
  call tsVerb    ; Kept as it is.

; Lines still count, for later errors.

  ld de,(LINENO)
  inc de         ; LINENO counts this
                 ; skipped line.
  ld (LINENO),de
  call skipB
  ld (ERRP),hl   ; Errors point at this
                 ; line's first word.
  cp EOFCH       ; EOFCH here means no
                 ; %ENDIF was found.
  jp z,erCond
  cp '%'
  jr nz,.pass    ; Only a % directive
                 ; changes skip depth
                 ; or ends this branch.
  inc hl
  push bc
  call getName   ; Its word, for wordNo.
  ld de,PpWords
  call wordNo    ; The word's number, or
                 ; 0.
  pop bc
  or a           ; Number 0, not in
                 ; PpWords, is refused.
  jp z,erDir
  dec a          ; Words: 1 is IF, 2
                 ; ELSE, 3 ENDIF, 4 is
                 ; passed.
  jr z,.deeper
  dec a          ; Number 2 is %ELSE.
  jr z,.else
  dec a          ; Number 3 is %ENDIF.
  jr nz,.pass
  ld a,(IFSKIP)  ; At depth 0 %ENDIF
                 ; ends the skip.
  or a
  jr z,.endif
  dec a          ; A nested %ENDIF.
  ld (IFSKIP),a
  jr .pass

.deeper:
  ld a,(IFSKIP)
  inc a          ; A nested %IF.
  jp z,erDeep    ; 255 is the limit: the
                 ; count is one byte.
  ld (IFSKIP),a
  jr .pass

.else:
  ld a,(IFSKIP)
  or a           ; Nested %ELSE is not
                 ; ours.
  jr nz,.pass
  inc c          ; %ELSE ends it only if
                 ; none has yet.
  dec c
  jp z,erCond    ; C of 0 means this
                 ; branch already had
                 ; one.
  ld a,(IFMASK)  ; This level now has
                 ; its %ELSE.
  or 1
  ld (IFMASK),a
  jp oneEnd      ; The next line runs as
                 ; ordinary source.

.endif:
  call closeIf
  jp oneEnd      ; Only a comment may
                 ; follow.

.pass:
  push bc
  call skipLn    ; To the next line's
                 ; start.
  pop bc
  jr .line

; ifOpen requires a condition opened in
; this file, so that a file cannot close
; its includer's. Returns A, the level.
; Changes B.

ifOpen:
  ld a,(IFBASE)
  ld b,a

; Level in A, with base in B.

  ld a,(IFLEVEL)
  cp b
  ret nz         ; Above this file's
                 ; base: fine.
  jp erCond      ; None of this file's
                 ; conditions is open.

; doElse handles %ELSE reached in an
; active branch: the rest is inactive,
; up to the matching %ENDIF. A second
; %ELSE is an error.

doElse:
  call ifOpen
  ld a,(IFMASK)  ; Bit 0 records this
                 ; level's %ELSE.
  rrca           ; Bit 0 into carry.
  jp c,erCond
  call endQ      ; A comment may follow,
                 ; as after %ENDIF.
  call eolNext
  xor a          ; A of 0: %ELSE no
                 ; longer ends the skip.
  jp skip

; closeIf handles %ENDIF: one level
; fewer, and that level's mask bit goes.

closeIf:
  call ifOpen
  dec a
  ld (IFLEVEL),a

; The mask's bit for this level goes.

  ld de,(IFMASK)
  srl d
  rr e
  ld (IFMASK),de
  ret

; eofHook checks a file's end: every
; condition it opened must have closed.

eofHook:
  ld a,(IFBASE)  ; Compare the level
                 ; with this file's
                 ; base.
  ld b,a         ; Compare level and
                 ; base.
  ld a,(IFLEVEL)
  cp b
  jp nz,erCond
  call tsFEnd    ; The file's end.
  jp fileEnd
