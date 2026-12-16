; The prompt in A:SHELL.COM. A named
; drive must be A, a default one must
; resolve to A. An installed service
; owns the prompt in preference to a
; transient. Neither a different name
; nor an ordinary COM selects a shell.

tsSelect:
  ld a,(SHOWN+1)    ; resident hook?
  or a
  ret nz         ; it has precedence
  ld hl,CMDFCB   ; loaded FCB
  ld a,(hl)      ; explicit drive?
  or a
  jr nz,tsDrive
  ld a,(CURDSK)  ; current drive
  inc a          ; A now means 1

tsDrive:
  dec a
  ret nz         ; only A
  inc hl         ; file name
  ld de,TsFile+1
  ld b,11        ; name and type
  call tsMatch
  ret nz         ; ordinary COM
  ld hl,(LOADTOP)   ; record end
  dec h          ; compare to 0100h
  ld a,h
  or l
  jr z,tsFail    ; empty file
  ld hl,TPA      ; file signature
  ld de,TsId
  ld b,4         ; magic and version
  call tsMatch
  ret nz         ; an ordinary COM
  call tsCheck
  jr nz,tsFail   ; short or stale
  ld a,(STPOS)
  rrca           ; already selected?
  jr c,tsHeld    ; keep next piece
  xor a
  ld (CMDLEN),a  ; discard bare count

tsHeld:
  ld sp,CSTKTOP  ; discard our caller
  jp tsReady

; STPOS bit 0 selects the prompt. Keep
; it clear while reading its file so a
; BDOS warm boot cannot retry forever.

tsLoad:
  ld hl,STPOS
  bit 1,(hl)     ; interrupted input?
  ld (hl),$80    ; only startup tried
  jr z,tsOpen
  xor a
  ld (CMDLEN),a  ; count, no suffix

tsOpen:
  ld hl,TsFile   ; A:SHELL.COM
  ld de,CMDFCB
  ld bc,12       ; FCB prefix
  ldir
  xor a
  ld b,24        ; remaining bytes

tsClear:
  ld (de),a      ; clear this byte
  inc de
  djnz tsClear   ; rest of FCB
  call LOADCOM
  jr c,tsFail    ; open/read failure
  call tsCheck
  jr z,tsReady   ; matching shell

tsFail:
  ld hl,STPOS
  res 0,(hl)     ; keep it off
  xor a
  ld (CMDLEN),a  ; drop the suffix
  ld (CHPOS),a   ; and pending text
  ld hl,DEFDMA
  ld (CURDMA),hl    ; default DMA
  ld de,TsError
  jp ERRGO       ; FF00h, bare CCP

TsFile:   DB    1,"SHELL   COM"
TsError:  DB    "SHELL.COM?$"
TsId:     DB    $C9,"TS",1

; Require a full header and the
; declared end in the final record.
; Empty files leave old bytes in RAM.

tsCheck:
  ld hl,(LOADTOP)   ; exclusive end
  ld de,(TPA+4)  ; end in header
  or a
  sbc hl,de      ; record padding
  ld a,l
  and $80        ; 0 to 127 bytes
  or h
  ret nz         ; out of range
  ld hl,TPA+11   ; last header byte
  sbc hl,de
  sbc a,a        ; FFh if end higher
  inc a
  ret nz         ; header too short
  ld hl,TPA      ; COM start
  ld de,TsId
  ld b,4         ; magic and version

tsMatch:
  ld a,(de)      ; expected byte
  cp (hl)
  ret nz         ; mismatch
  inc de
  inc hl
  djnz tsMatch   ; test B bytes
  ret

; CMDLEN holds the next offset with
; bit 7 set for &. Zero means no more
; pieces. Function 47 replaces the
; whole line. An abort drops its tail.

tsReady:
  ld hl,DEFDMA
  ld (CURDMA),hl    ; after load
  ld hl,STPOS
  set 0,(hl)     ; shell active
  ld hl,CHPOS
  ld a,(hl)      ; pending operation
  ld (hl),0      ; consume once
  bit 1,a
  jr nz,tsNext   ; drop this line
  rrca           ; function 47?
  jr nc,tsMore
  xor a
  ld (STFLAG),a  ; typed origin
  call tsLead
  jr z,tsNext    ; empty chain
  jr tsEcho

tsMore:
  ld a,(CMDLEN)  ; encoded offset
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
  call tsSplit   ; isolate command
  ld hl,(CMDSTRT)
  call tsPrint   ; echo after prompt
  jr tsOffer

; Prefer a script to the keyboard.
; Echo each line whole, then later
; pieces separately like SHELL.SVC.

tsNext:
  xor a
  ld (CMDLEN),a  ; clear old tail
  ld de,CMDTXT
  call SCRLINE   ; script active?
  jr c,tsInput
  ld (STFLAG),a  ; save its origin
  ld hl,CMDTXT
  call tsPrint   ; whole script line
  ld e,CR        ; match BDOS 10
  call PUTCHAR
  jr tsFirst

tsInput:
  xor a
  ld (STFLAG),a  ; typed origin
  dec a
  ld (HFLAG),a   ; arm history
  ld hl,STPOS
  set 1,(hl)     ; CMDLEN is a count
  ld de,CMDBUF
  call TPA+6     ; input callback
  xor a
  ld (HFLAG),a   ; clear history gate
  ld hl,CMDLEN
  ld e,(hl)      ; count supplied
  ld (hl),a      ; no pending chain
  res 7,e        ; at most 127
  ld d,0
  inc hl         ; CMDTXT
  add hl,de
  ld (hl),d      ; bounded at 127
  ld hl,STPOS
  res 1,(hl)     ; input complete

tsFirst:
  call tsLead    ; skip blanks and !
  jp z,STARTED   ; empty line
  call tsSplit   ; first piece

; Offer one piece. A=0 delegates to
; the CCP, 1 completes a built-in, 2
; returns to the bare prompt.

tsOffer:
  ld a,(STUBAD+1)
  ld c,a         ; stub page
  ld a,(SVCHEAD)
  ld b,a         ; lowest resident
  ld de,(CMDSTRT)
  call TPA+9     ; command callback
  ld hl,(CMDSTRT)
  or a
  jp z,MLSKIP    ; pass to CCP
  dec a
  jp z,STARTED   ; completed
  ld hl,STPOS
  res 0,(hl)     ; EXIT
  xor a
  ld (CMDLEN),a  ; drop remainder
  ld hl,0
  ld (PRGCODE),hl   ; success
  jp STARTED

tsPrint:
  push hl        ; line or piece
  ld a,(CURDSK)
  ld e,a         ; prompt drive
  call drvVol
  ld e,'>'       ; prompt end
  call PUTCHAR
  pop hl
  jp PUTZ        ; print through NUL

tsLead:
  xor a
  ld (CMDLEN),a  ; no suffix yet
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
  ld (CMDLEN),a  ; save for next call
  ret
