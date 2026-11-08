; Numeric expression lowering. Values
; occupy five-byte tagged image slots;
; no BASIC operand lives on CPU stack.
; General typed/string expressions stay
; pending their historical checkpoints.

; A=required math flags. Inventory in
; pass1; later scans must already have
; every requested dependency. Main regs
; scratch. No runtime/source execution.

XPSELECT:
  ld b,a         ; requested
                 ; dependencies

; selected math groups

; selected numeric groups

  ld a,(MODMATH)
  ld c,a
  or b           ; merged dependency
                 ; flags
  cp c           ; compare frozen
                 ; inventory
  ret z
  ld c,a         ; enlarged dependency
                 ; set
  ld a,(PASS)    ; current compiler scan
  cp 1
  jp nz,CHANGED  ; reject late
                 ; dependencies
  ld a,c

; freeze selected math

  ld (MODMATH),a
  ret

; Test source tail HL for a binary
; operator. Skip whitespace. Return NZ
; only for AA..B3; AF/HL change.

XPHASOP:
  call SPACES
  cp $AA         ; first binary
                 ; operation
  jr c,XPNOOP
  cp $B4         ; after relation tokens
  jr nc,XPNOOP
  ld a,1         ; binary expression
                 ; tail
  or a
  ret

XPNOOP:
  xor a          ; legacy simple primary
  ret

; Compile expression at XPSOURCE.
; Return parser Astatus/HL tail and DE
; slot0 payload. Status4 is deferred
; literal overflow. Freeze peak during
; pass1.
; Main regs scratch; callbacks preserve
; index/alternate banks around real IO.

XPRUN:

; complete expression source

  ld hl,(XPSOURCE)
  push hl        ; count bounded token
                 ; tail
  ld b,0         ; empty token count

XPCOUNTL:
  ld a,(hl)      ; owned source byte
  or a
  jr z,XPSTART
  inc hl
  inc b          ; one more source byte
  jr XPCOUNTL

XPSTART:
  pop hl         ; restore source or
                 ; altHL
  push bc        ; retain parser length
  push hl        ; retain source start
  ld a,4         ; common expression
                 ; group
  call XPSELECT
  ld a,1
  ld (MODGO),a   ; deferred
                 ; syntax/errors
  call XPEMPTY   ; publish empty arena
  pop hl         ; restore source or
                 ; altHL
  pop bc         ; restore counter or
                 ; altBC
  call XPPARSE   ; iterative native
                 ; parser

; retain parser status

  ld (XPCALLST),a

; retain exact source tail

  ld (XPTAIL),hl
  ld a,b
  ld (XPREST),a  ; remaining token bytes

; frozen maximum depth

  ld a,(XPMAXALL)
  cp c           ; peak already
                 ; reserved?
  jr nc,XPRREADY
  ld a,(PASS)    ; current compiler scan
  cp 1
  jp nz,CHANGED  ; reject late
                 ; dependencies
  ld a,c

; freeze maximum depth

  ld (XPMAXALL),a

XPRREADY:

; owned evaluation base

  ld hl,(NOUTEVL)
  inc hl         ; first slot payload
  ex de,hl

; exact source tail

  ld hl,(XPTAIL)
  ld a,(XPREST)  ; remaining token bytes
  ld b,a

; parser completion status

  ld a,(XPCALLST)
  ret

; Enter by JP from PRINT dispatch.
; Successful value is displayed before
; clearing live roots. Faults preserve
; previously emitted expression effects.
; Main regs scratch; no compiler frame
; remains when jumping to SCAN/errors.

EXPRPNT:
  call XPRUN     ; compile numeric
                 ; expression
  cp 4
  jp z,OVERR     ; literal overflow wins
  cp 1
  jp z,SYNERR    ; emit deferred syntax
  cp 3
  jp z,CAPACITY  ; bounded parser
                 ; failure
  or a
  jp nz,SLICE    ; unimplemented
                 ; expression
  push hl        ; original expression
                 ; tail
  call NGENDISP
  call XPEMPTY
  pop hl         ; restore source or
                 ; altHL
  jp PRINTEND

; Enter by JP after target resolution.
; Keep target identity across expression
; callbacks. Do not mutate it on faults.
; Main regs scratch; no CPU operands.

EXPRLET:
  ld hl,(TARGCELL)

; preserve resolved target

  ld (XPTARGET),hl
  call XPRUN     ; compile numeric
                 ; expression
  cp 4
  jp z,OVERR     ; literal overflow wins
  cp 1
  jp z,SYNERR    ; emit deferred syntax
  cp 3
  jp z,CAPACITY  ; bounded parser
                 ; failure
  or a
  jp nz,SLICE    ; unimplemented
                 ; expression

; owned scalar/value source

  ld (SRCCELL),de
  call VBOUND    ; complete supported
                 ; RHS

; resolved target kind

  ld a,(TARGTYPE)
  cp 1           ; integer target
  jp z,EXPRINT
  or a
  jp nz,TYPERR   ; evaluated numeric
                 ; value
  push hl        ; save source or
                 ; alternate

; original resolved target

  ld hl,(XPTARGET)

; restore assignment target

  ld (TARGCELL),hl
  pop hl         ; restore source or
                 ; altHL
  call NCOPYVAL  ; canonical internal
                 ; slot
  push hl        ; save source or
                 ; alternate
  call XPEMPTY
  pop hl         ; restore source or
                 ; altHL
  jp NEXTSTMT

; Primary callback HL/B source. Save
; index/alternate banks because EMIT
; can call real BDOS at any byte.
; Successful tail exactly matches B.

XPATOM:
  push ix        ; public callback ABI
  push iy        ; save callback index
  exx            ; switch alternate bank
  push bc        ; save alternate BC
  push de        ; save alternate DE
  push hl        ; save source or
                 ; alternate
  exx            ; switch alternate bank
  ex af,af'      ; switch alternate AF
  push af        ; save alternate AF
  ex af,af'      ; switch alternate AF
  call NLPARSE   ; exact shared decimal
  cp 1
  jp z,XPATOMOV
  cp 2
  jr z,XPANAME

; retain exact source tail

  ld (XPTAIL),hl
  ld a,b
  ld (XPREST),a  ; remaining token bytes

; logical live value count

  ld a,(XPDEPTH)
  call XPSLOT

; result payload address

  ld (XPVALADR),de

; owned literal destination

  ld (TARGCELL),de
  call NGENVAL   ; four canonical bytes
  call XPPUBL
  jp XPATOMOK

XPANAME:
  call NAMEKEY   ; scalar numeric
                 ; primary
  jp c,XPAUNSUP
  ld (XPAKIND),a
  ld a,(hl)
  cp '('         ; array element
  jp z,XPAOPEN
  ld a,(XPAKIND)
  cp 1           ; integer scalar
  jr nz,XPANUM
  push hl        ; source cursor
  ld a,64+8      ; integer to f32
  call XPSELECT
  pop hl
  ld a,1         ; integer kind
  jr XPACELL

XPANUM:
  or a
  jp nz,XPAUNSUP

XPACELL:
  call VCELL     ; exact canonical
                 ; symbol

; owned scalar/value source

  ld (SRCCELL),de
  call XPATAIL   ; tail after the name

; logical live value count

  ld a,(XPDEPTH)
  call XPSLOT

; result payload address

  ld (XPVALADR),de
  ld a,(XPAKIND)
  or a           ; f32 or integer?
  jp nz,XPAINT
  ld a,$21       ; LD HL,source scalar
  call EMIT

; bound scalar address

  ld de,(SRCCELL)
  call WORDOUT
  ld a,$CD       ; CALL checked loader
  call EMIT

; bound checked loader

  ld de,(NOUTLOAD)
  call WORDOUT
  ld a,$22       ; LD (payload),HL
  call EMIT

; owned result payload

  ld de,(XPVALADR)
  call WORDOUT
  ld a,$EB       ; EX DE,HL, high word
  call EMIT
  ld a,$22
  call EMIT
  inc de
  inc de         ; payload high word
  call WORDOUT

XPAPUB:
  call XPPUBL

XPATOMOK:

; exact source tail

  ld hl,(XPTAIL)
  ld a,(XPREST)  ; remaining token bytes
  ld b,a
  xor a
  jp XPCBRET

; An array name: return status 5 with
; its cell in XPARCEL and the tail at
; its bracket, which the parser pushes.

XPAOPEN:
  ld a,(XPAKIND)
  call ACELL     ; the array's cell
  ld (XPARCEL),de
  call XPATAIL   ; tail at the bracket
  ld hl,(XPTAIL)
  ld a,(XPREST)
  ld b,a
  ld a,5         ; array opens
  jp XPCBRET

; Record HL as the tail after a name and
; its remaining byte count. Main
; registers change.

XPATAIL:
  ld (XPTAIL),hl
  ld de,(XPINPUT)
  or a
  sbc hl,de      ; consumed name bytes
  ld a,h
  or a
  jp nz,CAPACITY
  ld c,l         ; consumed source bytes
  ld a,(XPLEFT)  ; original remaining
                 ; count
  sub c          ; remaining primary
                 ; tail
  jp c,CAPACITY
  ld (XPREST),a  ; remaining token bytes
  ret

XPATOMOV:
  ld a,4         ; deferred literal
                 ; fault
  jp XPCBRET

XPAUNSUP:
  ld a,2         ; no invented
                 ; string/type
  jp XPCBRET

; A=parser operator, depth already
; updated. Emit only qualified basic
; arithmetic and negate. Others remain
; honest slice refusals. Preserve public
; index/alternate banks across writer.

XPREDUCE:
  ld (XPGOP),a   ; pending parser
                 ; operator
  push ix        ; save callback index
  push iy        ; save callback index
  exx            ; switch alternate bank
  push bc        ; save alternate BC
  push de        ; save alternate DE
  push hl        ; save source or
                 ; alternate
  exx            ; switch alternate bank
  ex af,af'      ; switch alternate AF
  push af        ; save alternate AF
  ex af,af'      ; switch alternate AF
  cp $B5         ; INT function token
  jp z,XPRFLOOR
  cp $B4         ; SGN function token
  jr z,XPRNEG
  cp $B6         ; ABS function token
  jr z,XPRNEG
  cp $D0         ; unary negate token
  jr z,XPRNEG
  cp $E1         ; relation masks E1..E7
  jp nc,XPRREL
  cp $A8         ; NOT
  jp z,XPRNOT
  cp 175         ; AND token AFh
  jp z,XPRLOG
  cp $B0         ; OR
  jp z,XPRLOG
  cp $AA         ; first binary
                 ; operation
  jp c,XPAUNSUP
  cp $AE         ; power remains
                 ; unqualified
  jp nc,XPAUNSUP
  ld a,1         ; binary core
                 ; dependency
  call XPSELECT

; logical live value count

  ld a,(XPDEPTH)
  call XPSLOT    ; right value survives

; rooted RHS payload

  ld (XPRIGHT),de

; logical live value count

  ld a,(XPDEPTH)
  dec a
  call XPSLOT

; result payload address

  ld (XPVALADR),de
  ld a,$21       ; LD HL,left/result
  call EMIT
  call WORDOUT
  ld a,$11       ; LD DE,right
  call EMIT

; owned RHS payload

  ld de,(XPRIGHT)
  call WORDOUT
  ld a,$3E       ; LD A,operation0..3
  call EMIT
  ld a,(XPGOP)   ; selected parser
                 ; operator
  sub $AA
  call EMIT
  ld a,$CD       ; CALL standalone
                 ; helper
  call EMIT

; bound binary helper

  ld de,(NOUTBIN)
  call WORDOUT
  call XPSETTOP  ; release only RHS root
  xor a
  jp XPCBRET

XPRNEG:
  ld a,2         ; unary dependency
  call XPSELECT

; logical live value count

  ld a,(XPDEPTH)
  dec a
  call XPSLOT
  ld a,$21       ; LD HL,live payload
  call EMIT
  call WORDOUT
  ld a,$3E       ; LD A, unary selector
  call EMIT
  ld a,(XPGOP)   ; parser operation
  cp $B4         ; SGN selects2
  ld a,2
  jr z,XPRUNID
  ld a,(XPGOP)
  cp $B6         ; ABS selects1
  ld a,1
  jr z,XPRUNID
  xor a          ; otherwise negate0

XPRUNID:
  call EMIT
  ld a,$CD
  call EMIT

; bound unary helper

  ld de,(NOUTUNA)
  call WORDOUT
  xor a          ; unchanged live depth
  jp XPCBRET

XPRFLOOR:
  ld a,8         ; floor dependency
  call XPSELECT
  ld a,(XPDEPTH)
  dec a          ; result stays rooted
  call XPSLOT
  ld a,$21       ; LD HL,owned payload
  call EMIT
  call WORDOUT
  ld a,$CD       ; CALL checked floor
  call EMIT
  ld de,(NOUTFLO)
  call WORDOUT
  xor a          ; unchanged live depth
  jp XPCBRET

; A relation compares the two top values
; and leaves -1 or 0 in the left one;
; AND and OR combine them as signed
; 16-bit integers. Both release the
; right value as binary arithmetic does.

XPRREL:
  ld a,16        ; comparison module
  call XPSELECT
  ld a,(XPGOP)
  and 7          ; relation mask
  ld hl,(NOUTCMP)
  jr XPRPAIR

XPRLOG:
  ld a,32+8      ; logic needs floor
  call XPSELECT
  ld a,(XPGOP)
  cp 175         ; AND selects 1
  ld a,1
  jr z,XPRLOGOP
  inc a          ; OR selects 2

XPRLOGOP:
  ld hl,(NOUTLOG)

XPRPAIR:
  ld (XPHELP),hl
  ld (XPHSEL),a  ; its selector
  ld a,(XPDEPTH)
  call XPSLOT    ; right value survives
  ld (XPRIGHT),de
  ld a,(XPDEPTH)
  dec a
  call XPSLOT    ; left value and result
  ld (XPVALADR),de
  ld a,$21       ; LD HL,left/result
  call EMIT
  call WORDOUT
  ld a,$11       ; LD DE,right
  call EMIT
  ld de,(XPRIGHT)
  call WORDOUT
  call XPRCALL   ; selector and helper
  call XPSETTOP  ; release only RHS root
  xor a
  jr XPCBRET

; NOT converts the top value and keeps
; the live depth.

XPRNOT:
  ld a,32+8      ; logic needs floor
  call XPSELECT
  xor a          ; NOT selects 0
  ld (XPHSEL),a
  ld hl,(NOUTLOG)
  ld (XPHELP),hl
  ld a,(XPDEPTH)
  dec a          ; top live value
  call XPSLOT    ; live payload
  ld a,$21       ; LD HL,live payload
  call EMIT
  call WORDOUT
  call XPRCALL   ; selector and helper
  xor a          ; unchanged live depth
  jr XPCBRET

; Emit LD A,XPHSEL then CALL XPHELP.
; Main registers change.

XPRCALL:
  ld a,$3E       ; LD A,selector
  call EMIT
  ld a,(XPHSEL)  ; operation selector
  call EMIT
  ld a,$CD       ; CALL helper
  call EMIT
  ld de,(XPHELP)
  jp WORDOUT

XPCBRET:
  ex af,af'      ; retain main result A
  pop af         ; restore alternate AF
  ex af,af'      ; switch alternate AF
  exx            ; switch alternate bank
  pop hl         ; restore source or
                 ; altHL
  pop de         ; restore alternate DE
  pop bc         ; restore counter or
                 ; altBC
  exx            ; switch alternate bank
  pop iy         ; restore callback
                 ; index
  pop ix         ; restore callback
                 ; index
  ret

; A=zero-based live/free slot index.
; Return DE=payload at arena+5A+1.
; Main regs/flags scratch, no IO.

XPSLOT:
  ld l,a         ; slot index low byte
  ld h,0         ; extend unsigned index
  ld e,l         ; retain unscaled index
  ld d,h         ; retain index high
                 ; byte
  add hl,hl      ; scale slot index
  add hl,hl      ; scale slot index
  add hl,de      ; finish five-byte
                 ; offset

; static runtime slot base

  ld de,(NOUTEVL)
  call MADD      ; checked layout extent
  inc hl         ; payload follows tag
  ex de,hl
  ret

; Publish a complete numeric primary.
; Four payload bytes precede tag0 and
; only then evalTop=first free slot.
; Main regs scratch; no runtime GC yet.

XPPUBL:
  ld a,175       ; XOR A, numeric tag0
  call EMIT
  ld a,$32       ; LD (tag),A
  call EMIT

; owned result payload

  ld de,(XPVALADR)
  dec de
  call WORDOUT

; Grow/shrink root frontier only after
; complete success. XPVALADR is payload
; of the resulting last live slot.
; Main regs scratch; no runtime spills.

XPSETTOP:
  ld hl,(XPVALADR)
  ld de,4
  call MADD      ; first free tagged
                 ; slot
  jr XPTOPCD

; Empty nonrecursive evaluation arena:
; evalTop equals its static base, never
; a pointer into compiler memory.
; Main regs scratch; no allocation.

XPEMPTY:

; owned evaluation base

  ld hl,(NOUTEVL)

XPTOPCD:
  ex de,hl
  ld a,$21       ; LD HL,first free slot
  call EMIT
  call WORDOUT
  ld a,$22       ; LD
                 ; (context.evalTop),HL
  call EMIT
  ld de,RT_CTX+8
  jp RTWORD

; Read an integer scalar into its slot:
; LD HL,cell, LD DE,slot, CALL I16F32.
; Then publish it as any primary.

XPAINT:
  ld a,$21       ; LD HL,integer cell
  call EMIT
  ld de,(SRCCELL)
  call WORDOUT
  ld a,$11       ; LD DE,slot payload
  call EMIT
  ld de,(XPVALADR)
  call WORDOUT
  ld de,I6_TOF   ; I16F32 entry
  call I16CALL
  jp XPAPUB

; Store the expression in an integer
; target: F32I16 floors the value and
; raises ILLEGAL QUANTITY outside
; -32768..32767. HL is the source tail.

EXPRINT:
  push hl        ; source tail
  ld a,64+8      ; f32 to integer
  call XPSELECT
  ld a,$21       ; LD HL,result slot
  call EMIT
  ld de,(SRCCELL)
  call WORDOUT
  ld a,$11       ; LD DE,integer cell
  call EMIT
  ld de,(XPTARGET)
  call WORDOUT
  ld de,I6_TOI   ; F32I16 entry
  call I16CALL
  call XPEMPTY   ; release the slot
  pop hl
  jp NEXTSTMT

; Emit CALL to the conversion module's
; entry at offset DE. Main registers
; change.

I16CALL:
  ld a,$CD       ; CALL conversion
  call EMIT
  ld hl,(NOUTI16)
  add hl,de      ; relocated entry
  ex de,hl
  jp WORDOUT
