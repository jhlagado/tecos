; Canonical compiler variable identity.
; This scanner does not allocate cells,
; enforce reserved system identities or
; decide scalar/array namespace. The
; caller consumes the returned boundary.

; NAMEKEY, with a bad first byte
; SYNTAX.

NAMEKS:
  call NAMEKEY
  ret nc
  jp SYNERR

; Parse at most255zero-ended bytes atHL.
; Source outside literals is transient
; token text. Return DE=two ASCII name
; characters (E first,D second or zero),
; A=0f32/1integer/2string, carry clear.
; HL points at next nonspace byte after
; full name/suffix, which DEFINT and
; the like supply when it is absent.
; Only two name characters count. A3
; with carry set means a bad first byte,
; left unconsumed. DE unspecified.
; AF/DE/HL; other registers survive.
; No source/state writes or allocation.
; Temporary CPU call frames; no OS.

NAMEKEY:
  call NAMECHR   ; first nonspace byte
  cp 'A'         ; names start in A..Z
  jr c,NAMEBAD
  cp 'Z'+1
  jr nc,NAMEBAD
  ld e,a         ; first key byte
  ld d,0         ; absent second char
  inc hl
  call NAMECHR
  call ISNCHAR   ; optional second char
  jr nc,NMSUFFIX
  ld d,a         ; second key byte

NAMEEAT:
  inc hl         ; ignore later spelling
  call NAMECHR
  call ISNCHAR   ; name continues
  jr c,NAMEEAT

NMSUFFIX:
  cp '$'         ; string namespace kind
  jr z,NMSTRING
  cp '%'         ; signed integer kind
  jr z,NMINT
  push hl        ; DEFINT and the like
  push de
  ld d,0         ; E = first letter
  ld hl,DEFTAB-65
  add hl,de      ; its default kind
  ld a,(hl)
  pop de
  pop hl
  or a           ; carry clear
  ret

NMSTRING:
  inc hl         ; consume dollar suffix
  call SPACES
  ld a,2         ; descriptor cell kind
  or a           ; success, carry clear
  ret

NMINT:
  inc hl         ; consume % suffix
  call SPACES
  ld a,1         ; signed16 cell kind
  or a           ; success, carry clear
  ret

NAMEBAD:
  ld a,3         ; invalid initial byte
  scf
  ret

; Fetch source at HL after selected
; ASCII space/TAB skipping, folding only
; the returned character. Source bytes
; stay unchanged. AF/HL change; CPU
; calls only, no source/state writes.
; Tokens/nonletters are unchanged.

NAMECHR:
  call SPACES    ; same compiler profile
  jp UPPER       ; shared case fold

; Classify uppercase ASCII or digit A.
; Carry set means valid, clear invalid.
; A unchanged; other flags unspecified.
; Other registers survive. Historical
; tokens are not name characters.

ISNCHAR:
  cp '0'
  jr c,NMNOTDIG
  cp '9'+1
  ret c          ; decimal digit

NMNOTDIG:
  cp 'A'
  jr c,NMNOTCHR
  cp 'Z'+1       ; carry for A..Z only
  ret

NMNOTCHR:
  or a           ; invalid, carry clear
  ret
