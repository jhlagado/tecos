; Arrays. An element is an expression
; primary: the parser pushes the array
; when it meets name and bracket, counts
; subscripts at commas and calls XPARRAY
; at the closing bracket. An assignment
; target and each DIM item are parsed
; the same way, cut off after their
; closing bracket, and the outermost
; array then yields its element address
; or its dimensions instead of a value.

; DIM name(subscripts)[,...] with HL
; after DIM. A name without brackets is
; an ordinary scalar, as in Microsoft
; BASIC. Main registers change.

TRYDIM:
  call SPACES
  ld (ARSTART),hl
  call NAMEKEY   ; array name
  jp c,SYNERR
  ld b,a         ; its kind
  ld a,(hl)
  cp '('         ; an array?
  jr z,DIMARR
  ld a,b         ; kind for VCELL
  call VCELL     ; a plain scalar
  jr DIMNEXT

DIMARR:
  ld a,2         ; dimension mode
  call ARPARSE   ; emits the DIM call
  push hl
  call XPEMPTY   ; release the slots
  pop hl

DIMNEXT:
  call SPACES
  cp ','         ; another array
  jp nz,NEXTSTMT
  inc hl         ; past the comma
  jr TRYDIM

; Assignment to an array element with
; HL at its bracket and the name at
; ARSTART. The address is kept on the
; stack while the value is computed.
; String elements wait for BZ7. Main
; registers change.

TRYARLET:
  ld a,1         ; address mode
  call ARPARSE   ; emits PUSH address
  call SPACES
  cp $B2         ; tokenized equals
  jp nz,SYNERR
  inc hl         ; past equals
  call FXPRANY   ; value to slot 0
  push hl        ; source cursor
  ld a,(XPRTYPE)
  ld c,a         ; value type
  ld a,(TARGTYPE)
  cp 2           ; string element?
  ld a,1
  jr z,ARLTYPE
  xor a

ARLTYPE:
  cp c           ; types agree?
  jp nz,TYPERR
  ld b,3         ; descriptor bytes
  or a
  jr nz,ARLCOPY
  ld a,(TARGTYPE)
  or a           ; f32 element?
  jr nz,ARLINT
  ld b,4         ; one f32 value

ARLCOPY:

; Emit POP DE: element, LD HL,slot.

  call EMITS
  DB 2,$D1,$21
  call WORDOUT
  ld a,$01       ; LD BC,size
  call EMIT
  ld a,b         ; its bytes
  call EMIT
  xor a          ; high byte
  call EMIT

; Emit LDIR, LDIR second byte.

  call EMITS
  DB 2,$ED,$B0
  jr ARLDONE

; An integer element takes the floored
; value, checked by F32I16 in place.

ARLINT:
  call LDHLW     ; LD HL,slot

; Emit LD D,H, LD E,L.

  call EMITS
  DB 2,$54,$5D
  push de        ; slot
  ld hl,(NOUTI16)
  ld de,I6_TOI
  call CALLREL   ; relocated entry
  ld a,$D1       ; POP DE: element
  call EMIT
  pop de         ; slot
  ld a,$2A       ; LD HL,(slot)
  call EMITW

; Emit EX DE,HL, LD (HL),E, INC HL, LD
; (HL),D.

  call EMITS
  DB 4,$EB,$73,$23,$72

ARLDONE:
  call XPEMPTY   ; release the slot
  pop hl
  jp NEXTSTMT

; Parse the array at ARSTART, with HL at
; its bracket, in mode A. The source is
; cut after the matching bracket so the
; parser sees the array alone, and put
; back for every status the parser
; returns. An error that ends
; compilation inside the parser leaves
; it cut; nothing reads the line again.
; Return HL after it. Main registers
; change.

ARPARSE:
  ld (XPAMODE),a
  ld b,0         ; bracket depth

ARSCAN:
  ld a,(hl)      ; next source byte
  or a           ; line ends first
  jp z,SYNERR
  cp 34          ; a quoted string
  jr z,ARQUOTE
  inc hl
  cp '('         ; deeper
  jr nz,ARSCLOSE
  inc b
  jr ARSCAN

ARSCLOSE:
  cp ')'         ; shallower
  jr nz,ARSCAN
  djnz ARSCAN    ; until balanced
  ld (ARCUT),hl
  ld a,(hl)      ; byte after it
  ld (ARCUTB),a
  ld (hl),0      ; cut the source
  ld hl,(ARSTART)
  ld (XPSOURCE),hl
  call XPRUN     ; the array alone
  push af        ; parser status
  ld hl,(ARCUT)
  ld a,(ARCUTB)
  ld (hl),a      ; restore the source
  xor a          ; back to values
  ld (XPAMODE),a
  pop af
  call XPSTAT    ; its errors
  ld hl,(ARCUT)
  ret

ARQUOTE:
  inc hl         ; past the quote

ARQSKIP:
  ld a,(hl)      ; next quoted byte
  or a           ; unclosed at line end
  jp z,SYNERR
  inc hl
  cp 34          ; closing quote
  jr nz,ARQSKIP
  jr ARSCAN

; Parser callback at each subscript's
; end: the top value must be a number
; and is floored to a word in its slot
; before the next subscript is
; evaluated, as Microsoft BASIC does.
; Return status A as XPREDUCE does.

XPSUBCV:
  push ix        ; callback ABI
  push iy
  exx
  push bc        ; alternate bank
  push de
  push hl
  exx
  ex af,af'
  push af        ; alternate AF
  ex af,af'
  ld a,(XPDEPTH)
  dec a          ; the subscript
  push af
  call XPTYGET
  or a           ; a number?
  jp nz,TYPERR
  ld a,1         ; arrays and transfer
  ld (MODARR),a
  ld (MODCTRL),a
  ld (MODGO),a
  ld a,64+8      ; the conversions
  call XPSELECT
  pop af
  call XPSLOT    ; DE = its payload
  call LDHLW     ; LD HL,slot
  ld hl,(NOUTARR)
  ld de,AR_SBS
  call CALLREL   ; relocated entry
  xor a          ; success
  jp XPCBRET

; Parser callback at an array's closing
; bracket: XPARN subscripts are the top
; values, XPARCEL the cell and XPARKND
; the kind. Return status A as XPREDUCE
; does. The outermost array in address
; or dimension mode emits that call;
; any other loads the element.

XPARRAY:
  push ix        ; callback ABI
  push iy
  exx
  push bc        ; alternate bank
  push de
  push hl
  exx
  ex af,af'
  push af        ; alternate AF
  ex af,af'
  ld hl,(XPCOUNT)
  ld a,h
  or l           ; anything still open?
  ld a,0         ; then a value
  jr nz,XPARMODE
  ld a,(XPAMODE)

XPARMODE:
  ld (XPAEM),a

XPARNUM:
  ld a,(XPARN)
  ld b,a         ; subscripts

XPARTY:
  ld a,(XPDEPTH)
  sub b          ; one subscript
  call XPTYGET
  or a           ; a number?
  jp nz,TYPERR
  djnz XPARTY
  ld a,1         ; arrays use control
  ld (MODARR),a
  ld (MODCTRL),a
  ld (MODGO),a   ; errors use transfer
  ld a,64+8      ; conversions, floor
  call XPSELECT
  ld a,(XPARN)   ; subscripts
  ld b,a
  ld a,(XPDEPTH)
  sub b          ; first subscript
  call XPSLOT    ; DE = its payload
  ld (XPVALADR),de
  ld de,(XPARCEL)
  call LDHLW     ; LD HL,cell
  ld de,(XPVALADR)
  call LDDEW     ; LD DE,first slot
  ld a,$01       ; LD BC,count:size
  call EMIT
  ld a,(XPARKND)
  ld c,4         ; f32 elements
  or a
  jr z,XPARSZ
  ld c,2         ; integer elements
  dec a
  jr z,XPARSZ
  ld c,3         ; string descriptors

XPARSZ:
  ld a,c         ; C = element size
  call EMIT
  ld a,(XPARN)   ; B = subscripts
  call EMIT
  ld a,$CD       ; CALL the entry
  call EMIT
  ld a,(XPAEM)   ; mode picks entry
  ld de,AR_GET   ; value
  or a
  jr z,XPARCALL
  ld de,AR_ADR   ; address
  dec a
  jr z,XPARCALL
  ld de,AR_DIM   ; dimensions

XPARCALL:
  ld hl,(NOUTARR)
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT
  ld a,(XPAEM)   ; lowering mode
  or a           ; value mode?
  jr nz,XPARNOV
  ld a,(XPARKND)
  cp 2           ; string elements?
  ld a,1
  jr z,XPARPUB
  xor a          ; numeric elements

XPARPUB:
  call XPPUBT    ; publish the value
  jr XPAROK

XPARNOV:
  dec a          ; address mode?
  jr nz,XPAROK
  ld a,$E5       ; PUSH HL: address
  call EMIT

XPAROK:
  xor a          ; success
  jp XPCBRET
