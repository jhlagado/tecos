; The prompt in A:SHELL.COM. A named
; drive must be A, a default one must
; resolve to A. Check the opened FCB
; before reading the first record. A
; tail runs one utility. With no tail
; an installed service keeps the
; prompt in preference to a transient.

tsSelect:
  ld hl,CMDFCB   ; opened FCB
  ld a,(hl)      ; explicit drive?
  or a
  jr nz,tsDrive
  ld a,(CURDSK)  ; current drive
  inc a          ; A now means 1

tsDrive:
  dec a
  ret nz         ; only A
  inc hl         ; file name
  ld de,TsFile   ; lookup is COM
  ld b,8         ; padded name
  call tsMatch
  ret nz         ; ordinary COM
  ld hl,(ARGSTRT)
  call SKIPSP
  or a
  jr nz,tsNamed  ; explicit tool tail
  ld a,(SHOWN+1) ; resident hook?
  or a
  ret nz         ; it has precedence
  call DOSSEQ
  DB 16          ; close without reading
  ld hl,STPOS
  ld a,(hl)
  and $F3        ; no loads counted
  or 1           ; selected
  ld (hl),a
  jp STARTED

tsNamed:
  ld (ARGSTRT),hl
  call loadBody
  jp c,BADCMD
  jp tsEnter

TsFile:   DB    "SHELL   "
TsName:   DB    "A:SHELL.COM",0

tsMatch:
  ld a,(de)      ; expected byte
  cp (hl)
  ret nz         ; mismatch
  inc de
  inc hl
  djnz tsMatch   ; test B bytes
  ret

; TsPos holds the next offset with
; bit 7 set for &. Zero means no more
; pieces. Function 47 replaces the
; whole line. An abort drops its tail.

; The interactive COM submits a line
; by function 47. Normal return from
; this COM alone means EXIT.

tsQueue:
  xor a
  ld (HFLAG),a
  ld hl,CHPOS
  ld a,(hl)
  ld (hl),0
  ld hl,STPOS
  bit 1,(hl)
  res 1,(hl)
  jr z,tsResume
  or a
  jr z,tsLeave
  rrca
  jr c,tsSub     ; already displayed
  jr tsNext

tsResume:
  bit 1,a
  jr nz,tsNext
  rrca
  jr nc,tsMore
  xor a
  jr tsLine

tsExit:
  res 0,(hl)
  xor a
  ld (TsPos),a
  jp STARTED

tsLeave:
  res 0,(hl)
  jr tsNext

tsMore:
  ld a,(TsPos)   ; encoded offset
  or a
  jr z,tsNext    ; line finished
  ld hl,CMDTXT
  ld e,a
  res 7,e        ; lose condition
  ld d,0
  add hl,de      ; start of piece
  bit 7,a
  jr z,tsEcho    ; unconditional
  ld de,(PRGCODE)
  inc d          ; FF00h to FFFEh fail
  jr nz,tsEcho   ; normal result
  inc e
  jr z,tsEcho    ; FFFFh also passes
  call tsSplit   ; skip, keep code
  jr tsMore      ; test next piece

tsEcho:
  call tsSplit
  call mlPrompt
  ld hl,(CMDSTRT)
  push hl
  call PUTZ
  pop hl
  jp MLSKIP

tsNext:
  xor a
  ld (TsPos),a
  ld de,CMDTXT
  call SCRLINE
  jr nc,tsLine
  xor a
  ld (STFLAG),a
  ld hl,STPOS
  bit 0,(hl)
  jp z,mlInput
  res 0,(hl)     ; disarm during I/O
  jr tsLoad

tsLine:
  ld (STFLAG),a
  call tsLead
  jr z,tsNext
  jr tsEcho

; A submitted line ends a run of
; prompt loads.

tsSub:
  res 2,(hl)     ; clear the count
  res 3,(hl)

tsTyped:
  xor a
  ld (STFLAG),a
  call tsLead
  jp z,STARTED
  call tsSplit
  ld hl,(CMDSTRT)
  jp MLSKIP

; Only selected shells reserve short
; names. Qualified files bypass them.
; EXIT also drops the rest of a line.

tsTools:
  ld hl,STPOS
  bit 0,(hl)
  ret z
  ld de,tsWords
  call ISCMD
  jr nz,tsWord
  call SKIPSP
  or a
  jp nz,BADCMD
  ld hl,STPOS
  jp tsExit

tsWord:
  ld a,(de)
  inc de
  or a
  jr nz,tsWord
  ld a,(de)
  or a
  ret z
  call ISCMD
  jr nz,tsWord

; Internal loads preserve COMVEC.
; Empty tail selects interactive use.
; STPOS bits 2 and 3 count prompt
; loads since the last submitted
; line. A fourth in a row is refused.

tsLoad:
  ld hl,TsName
  call CMDPARSE
  call LOADCOM
  jr c,tsFail
  ld hl,STPOS
  bit 0,(hl)
  jr nz,tsEnter  ; a utility load
  ld a,(hl)
  cpl
  and $0C        ; three already?
  jr z,tsFail
  ld a,(hl)
  add a,7        ; count, selected,
  ld (hl),a      ; foreground
  ld a,$FF
  ld (HFLAG),a
  ld hl,TsName+11
  ld (ARGSTRT),hl

tsEnter:
  ld hl,(LOADTOP)
  dec h
  ld a,h
  or l
  jr z,tsFail    ; never enter stale RAM
  ld hl,TPA      ; refuse old TS2
  ld de,tsOld    ; RET is no utility
  ld b,4
  call tsMatch
  jr z,tsFail
  call PREPPAGE
  ld sp,CSTKTOP
  ld hl,WBOOT
  push hl
  ld a,(STUBAD+1)
  ld c,a
  ld a,(SVCHEAD)
  ld b,a
  ld hl,(LOADTOP)
  jp TPA

tsFail:
  ld a,$80
  ld (STPOS),a
  ld hl,DEFDMA
  ld (CURDMA),hl
  ld hl,TsName+2
  ld (CMDSTRT),hl
  jp BADCMD

tsOld:    DB    $C9,"TS",2

tsWords:
  DB "EXIT",0,"DIR",0,"CLS",0
  DB "COPY",0,"REN",0,"DEL",0
  DB "ERA",0,"TYPE",0,"SERVICES",0,0

tsLead:
  xor a
  ld (TsPos),a   ; no suffix yet
  ld hl,CMDTXT

tsSkip:
  ld a,(hl)      ; first nonblank
  inc hl
  cp SPACE
  jr z,tsSkip    ; skip space
  cp 9
  jr z,tsSkip    ; skip tab
  cp '!'
  jr z,tsSkip    ; skip !
  dec hl
  cp '&'
  jr nz,tsFound  ; reject leading &
  ld (CMDSTRT),hl
  ld c,1
  call MLFOLD    ; fold whole line
  ld de,CRLFMSG
  call PUTSTR
  jp BADCMD      ; print refusal

tsFound:
  or a           ; Z if empty
  ret

; End a piece at ! or at & after a
; blank. DE follows its last nonblank,
; so whitespace before a separator
; disappears. C remembers the previous
; byte to keep embedded ampersands.

tsSplit:
  ld (CMDSTRT),hl   ; piece start
  ld d,h
  ld e,l
  ld c,SPACE     ; after a blank

tsScan:
  ld a,(hl)      ; next byte
  or a
  jr z,tsEnd     ; last piece
  cp '!'
  jr z,tsSep     ; always split
  cp '&'
  jr nz,tsKeep   ; ordinary byte
  ld a,c         ; previous byte
  cp SPACE
  jr z,tsSep     ; after space
  cp 9
  jr z,tsSep     ; after tab
  ld a,'&'       ; inside a word

tsKeep:
  ld c,a         ; remember this byte
  inc hl
  cp SPACE
  jr z,tsScan    ; trim spaces
  cp 9
  jr z,tsScan    ; and tabs
  ld d,h
  ld e,l         ; end of text
  jr tsScan

; A run containing any ! is always
; unconditional. Otherwise set bit 7.

tsSep:
  ld b,0         ; ! runs regardless
  ld a,(hl)      ; DE can equal HL
  cp '!'
  jr z,tsTerm
  ld b,$80       ; & tests status

tsTerm:
  xor a
  ld (de),a      ; terminate piece
  inc hl

tsRun:
  ld a,(hl)      ; scan separators
  inc hl
  cp SPACE
  jr z,tsRun     ; skip space
  cp 9
  jr z,tsRun     ; skip tab
  cp '&'
  jr z,tsRun     ; absorb &
  cp '!'
  jr nz,tsTail   ; next word or NUL
  ld b,0         ; ! overrides &
  jr tsRun

tsTail:
  or a
  jr z,tsEnd     ; trailing separators
  ld a,l         ; past first byte
  sub LOW(CMDTXT+1)
  or b           ; offset and flag

tsEnd:
  ld (TsPos),a   ; save for next call
  ret
