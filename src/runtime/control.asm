; Checked control frames in an arena
; supplied by the caller. This component
; chooses no arena capacity or startup
; partition. RT_CTX names the approved
; 28-byte context. Private CTERROR takes
; HL=line, DE=prefix, B=byte count and
; terminates; public RAISE(A=errorId) is
; unchanged. RT_FAIL ends corrupt state.
; No BDOS or bank switching.

; Initialize arena [HL,DE), discarding
; previous control state. Caller owns
; this disjoint TPA interval, outside
; image/strings/evaluation/CPU stack.
; Base must be at least0100h. Empty is
; valid. A zero/carry clear succeeds;
; one/set refuses and preserves state.
; Main registers change; IX/IY and all
; alternate registers survive.

CTINIT:
  ld a,h

; page zero is not owned

  or a
  jr z,CTIBAD

; preserve proposed base

  push hl
  or a
  sbc hl,de      ; base versus limit
  pop hl
  jr c,CTIOK     ; ordered interval fits

; inverted interval fails

  jr nz,CTIBAD

CTIOK:

; retain owned base

  ld (CTBASE),hl

; publish allocated end

  ld (CTNEXT),hl

; retain exclusive limit

  ld (CTLIMIT),de
  ld hl,0        ; no live linked frame

; publish live head

  ld (RT_CTX+6),hl

; initialized empty arena

  xor a
  ret

CTIBAD:
  ld a,1
  scf            ; carry marks refusal
  ret

; GOSUB_PUSH ABI: HL continuation, DE
; source line. Caller has recorded line/
; statement context and owns a valid
; continuation. Reserve all7bytes before
; frame/head/next writes. Frame is tag1,
; previous u16, continuation u16, line
; u16. No value returns. OOM/corrupt
; terminates without existing-state
; mutation. Main registers change;
; IX/IY and alternate registers survive.

GSUBPUSH:
  push hl        ; continuation survives
  push de        ; error source survives

; valid allocated extent

  call CRANGE
  jp c,GSFAIL
  ld bc,7        ; complete frame width
  ld de,(CTLIMIT)
  call CSPAN     ; no wrapped allocation

; no partial frame writes

  jr c,GSFULL
  ld de,(RT_CTX+6)

; old head strictly below

  call CLINK
  jr c,GSFAIL    ; invalid old head
  ld a,1

; frame kind, not payload

  ld (hl),a
  inc hl
  ld (hl),e      ; word low byte
  inc hl

; previous frame address

  ld (hl),d
  inc hl
  pop de         ; original BASIC line
  pop bc         ; original continuation
  ld (hl),c      ; continuation low byte
  inc hl

; continuation high byte

  ld (hl),b
  inc hl
  ld (hl),e      ; word low byte
  inc hl
  ld (hl),d      ; source attribution
  inc hl         ; exclusive new end

; publish allocated end

  ld (CTNEXT),hl
  ld de,7        ; recover filled base
  or a
  sbc hl,de      ; newly filled frame

; publish live head

  ld (RT_CTX+6),hl
  ret

GSFULL:
  pop hl         ; original BASIC line
  pop bc         ; discard continuation
  ld de,CTOOM
  ld b,CTOOMLEN
  jp CTERROR     ; no language return

GSFAIL:
  pop bc         ; discard saved line
  pop bc         ; discard continuation
  jp RT_FAIL     ; no arena writes

; RETURN ABI: return HL continuation of
; nearest GOSUB. Skip live FOR frames
; above it. Read the current line from
; RT_CTX for RETURN WITHOUT GOSUB. Check
; full extents and decreasing links
; for the visited path before publishing
; a pop. Earlier frames are not fully
; authenticated here. FN frames
; are an unsupported barrier here, never
; silently discarded. Main registers
; change; IX/IY/alternates survive. The
; caller invokes this helper via CALL.

RRETURN:
  call CRANGE    ; next stays in arena
  jp c,CTBAD     ; refuse invalid frame
  ex de,hl       ; allocated upper bound
  ld hl,(RT_CTX+6)

CTWALK:
  ld a,h
  or l           ; empty/only FOR chain
  jp z,CTNOGOS   ; no active GOSUB
  push hl        ; keep candidate cursor
  ld bc,(CTBASE)
  or a

; no payload below arena

  sbc hl,bc
  pop hl
  jp c,CTBAD     ; refuse invalid frame
  ld bc,1        ; check tag before read
  call CSPAN
  jp c,CTBAD     ; refuse invalid frame
  ld a,(hl)
  cp 1           ; nearest active GOSUB
  jr z,CTFOUND
  or 1           ; FOR, tag 2 or 3, can
  cp 3           ; be discarded
  jp nz,CTBAD
  ld bc,17       ; entire FOR must fit
  call CSPAN
  jp c,CTBAD     ; refuse invalid frame
  push hl        ; keep candidate cursor
  inc hl
  ld c,(hl)      ; linked word low byte
  inc hl
  ld b,(hl)      ; linked word high byte
  pop hl
  ld e,c         ; previous link low

; candidate previous link

  ld d,b
  call CLINK
  jp c,CTBAD     ; refuse invalid frame
  ex de,hl       ; previous frame/upper
  jr CTWALK

CTFOUND:
  ld bc,7        ; entire GOSUB must fit
  call CSPAN
  jp c,CTBAD     ; refuse invalid frame
  push hl        ; keep candidate cursor
  inc hl
  ld e,(hl)      ; payload word low
  inc hl
  ld d,(hl)      ; payload word high
  pop hl
  call CLINK
  jp c,CTBAD     ; refuse invalid frame
  push hl        ; free from found frame
  push de        ; next live head
  ld bc,3
  add hl,bc      ; continuation field
  ld e,(hl)      ; payload word low
  inc hl
  ld d,(hl)      ; payload word high
  inc hl
  ld c,(hl)      ; saved line low byte
  inc hl
  ld b,(hl)      ; saved caller line

; restore caller line

  ld (RT_CTX),bc
  pop bc         ; previous live head
  ld (RT_CTX+6),bc
  pop hl

; reclaim found and FORs

  ld (CTNEXT),hl
  ex de,hl       ; native continuation
  ret

CTNOGOS:
  ld hl,(RT_CTX)
  ld de,CTRETMSG
  ld b,CTRETLEN

; chain remains unchanged

  jp CTERROR

CTBAD:

; corrupt/unsupported tag

  jp RT_FAIL

; Validate the current allocated end
; against initialized bounds. Return
; HL=CTNEXT with carry clear on fit, set
; on refusal. AF/DE change; BC survives.
; No arena memory is read or written.

CRANGE:
  ld hl,(CTNEXT)
  ld de,(CTBASE)
  push hl        ; keep candidate cursor
  or a

; next cannot precede base

  sbc hl,de
  pop hl
  ret c          ; borrow means refusal
  ld de,(CTLIMIT)
  push hl        ; keep candidate cursor
  or a

; next cannot exceed limit

  sbc hl,de
  pop hl
  jr c,CRGOOD    ; below exclusive limit
  ret z
  scf            ; carry marks refusal
  ret

CRGOOD:
  or a           ; valid allocated bound
  ret

; Validate HL+BC <= DE without wrap.
; Return carry clear on fit, set on
; refusal. HL/BC/DE survive; AF changes.
; The caller separately checks the lower
; bound before any payload dereference.

CSPAN:
  push hl        ; keep candidate cursor
  add hl,bc      ; checked exclusive end
  jr c,CSOVER    ; refuse address wrap
  or a
  sbc hl,de
  pop hl
  jr c,CSGOOD    ; end below limit

; exact fit has no borrow

  ret z
  scf            ; carry marks refusal
  ret

CSOVER:
  pop hl         ; balance proposed base
  scf            ; carry marks refusal
  ret

CSGOOD:
  or a           ; fit, carry clear
  ret

; Validate previous DE: zero or owned
; and strictly lower than candidate HL.
; Return carry clear on fit, set on bad
; link. HL/DE survive; AF/BC change.
; No previous frame payload is read.

CLINK:
  ld a,d
  or e           ; zero terminates chain
  ret z
  push hl        ; keep candidate cursor
  or a

; candidate minus previous

  sbc hl,de
  pop hl
  ret c          ; borrow means refusal
  jr z,CLBAD     ; self link is invalid
  push hl        ; keep candidate cursor
  ld h,d
  ld l,e
  ld bc,(CTBASE)
  or a
  sbc hl,bc      ; previous is in arena
  pop hl

; carry reports belowbase

  ret

CLBAD:
  scf            ; carry marks refusal
  ret
CTBASE:   DW    0
CTLIMIT:  DW    0
CTNEXT:   DW    0
CTOOM:    DB    "?OUT OF MEMORY ERROR IN "

CTOOMEND:
CTOOMLEN  EQU   CTOOMEND-CTOOM
CTRETMSG: DB    "?RETURN WITHOUT GOSUB"
  DB " ERROR IN "

CTRETEND:
CTRETLEN  EQU   CTRETEND-CTRETMSG
