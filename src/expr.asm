; The compiler emits expression code
; during parsing. A stack of pending
; operators handles BASIC precedence.

; Parse the tokens at HL (B bytes).
; A is the status, HL/B the unread tail
; and C the peak value depth.
; Main registers and flags are scratch.
; IX/IY and alternates are preserved.
; Reentrant calls overwrite XP* state.
; ABI: docs/expression-parser-abi.md

XPPARSE:
  ld (XPINPUT),hl
  ld a,b         ; bounded source span
  ld (XPLEFT),a  ; remaining owned bytes
  xor a          ; reset per-expression
  ld (XPDEPTH),a
  ld (XPMAX),a   ; peak value count
  ld h,a         ; zero count high byte
  ld l,a         ; zero count low byte
  ld (XPCOUNT),hl
  inc a          ; primary required
  ld (XPWANT),a  ; next grammar position

XPLOOP:
  call XPCHAR    ; skip owned whitespace
  ld c,a         ; retain boundary byte
  ld a,(XPWANT)  ; primary required?
  or a           ; primary or operator
  jp z,XPOPER
  ld a,c         ; current source token
  or a           ; missing primary
  jp z,XPSYNT    ; missing/repeated
                 ; token
  cp ')'         ; missing primary
  jp z,XPSYNT
  cp ':'         ; statement boundary
  jp z,XPSYNT
  cp ';'         ; PRINT list boundary
  jp z,XPSYNT
  cp ','         ; list boundary
  jp z,XPSYNT
  cp $A3         ; TAB( outside PRINT
  jp z,XPSYNT
  cp $A6         ; SPC( outside PRINT
  jp z,XPSYNT
  call ISUNFN    ; a unary function?
  jp c,XPFUNC
  cp $C2         ; PEEK
  jp z,XPSFUNC
  cp $B8         ; FRE
  jp z,XPSFUNC
  cp $B9         ; POS
  jp z,XPSFUNC
  cp $C3         ; LEN to MID$
  jr c,XPNOFUN
  cp $CB         ; after MID$
  jp c,XPSFUNC
  cp $CE         ; INP
  jp z,XPSFUNC
  cp $D1         ; STRING$
  jp z,XPSFUNC

XPNOFUN:
  cp '('
  jr z,XPOPEN
  cp $AA         ; unary plus passes
  jr z,XPPLUS
  cp $AB         ; unary minus has its
  jr z,XPMINUS   ; own precedence
  cp $A8         ; NOT below relations
  jr z,XPPREFIX  ; prefix never reduces
                 ; yet

; current source cursor

  ld hl,(XPINPUT)
  ld a,(XPLEFT)  ; remaining owned bytes
  ld b,a         ; full remaining span
  call XPATOM    ; native primary lower
  or a           ; callback fatal status
  jr z,XPATOK
  cp 5           ; an array opens
  jp z,XPARROPN

; propagate callback fault

  jp XPRESULT

XPATOK:
  ld a,(XPLEFT)  ; remaining owned bytes
  cp b           ; success must consume
  jp z,XPCAP     ; reject invalid
                 ; callback
  jp c,XPCAP     ; reject invalid
                 ; callback
  sub b          ; exact consumed bytes
  ld e,a         ; consumed byte count
  ld d,0         ; unsigned byte
                 ; extension
  push hl        ; returned source tail

; current source cursor

  ld hl,(XPINPUT)
  add hl,de
  ex de,hl       ; expected source tail
  pop hl
  push hl        ; retain callback tail
  or a           ; clear compare borrow
  sbc hl,de
  pop hl
  jp nz,XPCAP    ; reject invalid cursor

; retain source cursor

  ld (XPINPUT),hl
  ld a,b         ; callback remaining
                 ; bytes
  ld (XPLEFT),a  ; remaining owned bytes

; live value count

  ld a,(XPDEPTH)
  inc a          ; one typed value ready
  jp z,XPCAP     ; reject invalid
                 ; callback

; live value count

  ld (XPDEPTH),a
  ld c,a         ; current value depth
  ld a,(XPMAX)   ; peak value count
  cp c           ; compare peak with
                 ; depth
  jr nc,XPGOT
  ld a,c         ; new peak depth
  ld (XPMAX),a   ; peak value count

XPGOT:
  xor a          ; operator required
  ld (XPWANT),a  ; next grammar position
  jp XPLOOP

XPFUNC:
  call XPPUSH    ; function below marker
  or a           ; capacity status
  jp nz,XPRESULT
  call XPTAKE    ; consume function byte
  call XPCHAR    ; allow owned spaces
  cp '('         ; mandatory argument
  jp nz,XPSYNT
  xor a          ; bracket barrier
  jr XPPREFIX

XPOPEN:
  xor a          ; parenthesis marker
  jr XPPREFIX

XPMINUS:
  ld a,$D0       ; distinct unary token

XPPREFIX:
  call XPPUSH    ; no reduction before
  or a           ; a pending primary

; propagate callback fault

  jp nz,XPRESULT

XPPLUS:
  call XPTAKE    ; consume prefix/open
  jp XPLOOP

XPOPER:
  ld a,c         ; current source byte
  cp ')'
  jp z,XPCLOSE
  cp ','         ; subscript or the end
  jp z,XPCOMMA
  cp $B1         ; relation tokens
  jr c,XPNORMAL
  cp $B4
  jr nc,XPNORMAL
  xor a          ; union of distinct
  ld (XPREL),a   ; adjacent relations

XPRELOOP:
  ld a,c         ; next relation token
  sub $B1        ; >0,=1,<2
  ld b,a         ; token offset0..2
  ld a,1         ; mask bit for >
  dec b
  jp m,XPRELBIT  ; selected single mask
                 ; bit
  add a,a        ; mask bit for =
  dec b
  jp m,XPRELBIT  ; selected single mask
                 ; bit
  add a,a        ; mask bit for <

XPRELBIT:
  ld b,a         ; single relation bit
  ld a,(XPREL)   ; accumulated relation
                 ; mask
  and b          ; repeated token fails
  jp nz,XPSYNT
  ld a,(XPREL)   ; accumulated relation
                 ; mask
  or b
  ld (XPREL),a   ; pending relation mask
  call XPTAKE    ; consume skipped byte
  call XPCHAR    ; historical whitespace
  ld c,a         ; retain count or token
  cp $B1

; relation group complete

  jr c,XPREND
  cp $B4
  jr c,XPRELOOP  ; next relation token

XPREND:
  ld a,(XPREL)   ; accumulated relation
                 ; mask
  or $E0         ; internal relation op
  jr XPIN

XPNORMAL:
  cp $AA         ; + through OR
  jp c,XPFINISH
  cp $B1
  jr nc,XPFINISH
  ld (XPOP),a    ; pending incoming
                 ; operator
  call XPTAKE    ; consume binary token
  ld a,(XPOP)    ; incoming operator
                 ; token

XPIN:
  ld (XPOP),a    ; pending incoming
                 ; operator
  call XPPREC    ; incoming precedence

; incoming precedence

  ld (XPPRIOR),a

XPREDLP:
  call XPTOP
  jr c,XPINSERT  ; no preceding operator
  or a           ; open marker stops
  jr z,XPINSERT  ; parenthesis is a
                 ; barrier
  call XPPREC
  ld b,a         ; top precedence

; incoming precedence

  ld a,(XPPRIOR)
  cp b           ; top >= incoming
  jr c,XPREDNOW

; lower preceding priority

  jr nz,XPINSERT

XPREDNOW:
  call XPDROP    ; complete pending op
  or a           ; lowering fatal status

; propagate callback fault

  jr nz,XPRESULT
  jr XPREDLP

XPINSERT:
  ld a,(XPOP)    ; incoming operator
                 ; token
  call XPPUSH
  or a

; propagate callback fault

  jr nz,XPRESULT
  ld a,1         ; binary needs a value
  ld (XPWANT),a  ; next grammar position
  jp XPLOOP

XPCLOSE:
  call XPTOP
  jr c,XPFINISH  ; caller owns unmatched
  or a           ; found opening marker
  jr z,XPCLOSED
  call XPDROP
  or a

; propagate callback fault

  jr nz,XPRESULT
  jr XPCLOSE

XPCLOSED:
  call XPPOP     ; discard only marker
  call XPTAKE    ; consume closing token
  call XPTOP     ; function owns marker
  jp c,XPLOOP
  cp $F0         ; an array's bracket
  jp z,XPARRCL
  cp $F2         ; FN's bracket
  jp z,XPFNCLS
  cp $F1         ; a function's
  jp z,XPFNCL
  call ISUNFN    ; a unary function?
  jp nc,XPLOOP
  call XPDROP    ; function before power
  or a           ; propagate lower fault
  jr nz,XPRESULT
  jp XPLOOP

XPFINISH:
  call XPTOP
  jr c,XPDONE
  or a           ; unmatched opening
  jr z,XPSYNT    ; unmatched open or
                 ; empty
  call XPDROP
  or a
  jr nz,XPRESULT
  jr XPFINISH

XPDONE:

; live value count

  ld a,(XPDEPTH)
  dec a          ; one final value only
  jr nz,XPSYNT   ; invalid final value
                 ; depth
  xor a          ; successful expression
  jr XPRESULT

XPSYNT:
  ld a,1         ; deferred syntax site
  jr XPRESULT

XPCAP:
  ld a,3         ; bound/callback breach

XPRESULT:
  push af        ; status survives tail

; current source cursor

  ld hl,(XPINPUT)
  ld a,(XPLEFT)  ; remaining owned bytes
  ld b,a         ; return tail length
  ld a,(XPMAX)   ; peak value count
  ld c,a         ; return peak depth
  pop af
  ret

; An array opens with HL/B at its
; bracket. Push its cell, kind, a zero
; subscript count and the array marker
; F0h below the bracket barrier.

XPARROPN:
  ld (XPINPUT),hl
  ld a,b
  ld (XPLEFT),a  ; remaining owned bytes
  ld a,(XPARCEL)
  call XPPUSHC   ; cell low byte
  ld a,(XPARCEL+1)
  call XPPUSHC   ; cell high byte
  ld a,(XPAKIND)
  call XPPUSHC   ; element kind
  xor a
  call XPPUSHC   ; commas so far
  ld a,(XPAMARK)
  call XPPUSHC   ; the marker
  xor a          ; bracket barrier
  jp XPPREFIX    ; consumes the bracket

; A string function: push its token, a
; zero comma count and the marker F1h
; below the bracket barrier.

XPSFUNC:
  call XPPUSHC   ; the function
  xor a
  call XPPUSHC   ; commas so far
  ld a,$F1
  call XPPUSHC   ; function marker
  call XPTAKE    ; consume the token
  call XPCHAR    ; allow owned spaces
  cp '('         ; mandatory arguments
  jr nz,XPSYNT
  xor a          ; bracket barrier
  jp XPPREFIX

; A function's closing bracket: its
; arguments become one value.

XPFNCL:
  call XPTOP     ; HL at the marker
  dec hl
  dec hl
  ld a,(hl)      ; the function
  call XPARGCV   ; its last argument
  or a
  jr nz,XPRESULT
  call XPPOP     ; the marker
  call XPPOP     ; commas
  inc a
  ld (XPARN),a   ; argument count
  call XPPOP     ; the function
  call XPSFN     ; native lowering
  or a
  jr nz,XPRESULT
  jp XPARRDN     ; one value remains

; Push A or end the parse with its
; status.

XPPUSHC:
  call XPPUSH
  or a
  ret z
  pop hl         ; leave the caller
  jr XPRESULT

; A comma. Inside an array's brackets
; it separates subscripts; anywhere else
; it ends the expression.

XPCOMMA:
  call XPTOP
  jp c,XPFINISH  ; outside brackets
  or a           ; reached a barrier?
  jr z,XPCOMMB
  call XPDROP    ; finish pending work
  or a
  jp nz,XPRESULT
  jr XPCOMMA

XPCOMMB:
  ld de,XPOPS    ; stack bottom
  push hl
  or a
  sbc hl,de      ; barrier at bottom?
  pop hl
  jp z,XPFINISH
  dec hl
  ld a,(hl)
  cp $F1         ; a function's?
  jr z,XPCOMMF
  cp $F0         ; an array's barrier?
  jp nz,XPFINISH
  push hl        ; at the marker
  call XPSUBCV   ; convert subscript
  pop hl
  or a
  jp nz,XPRESULT

  jr XPCOMMN

XPCOMMF:
  push hl        ; at the marker
  dec hl
  dec hl
  ld a,(hl)      ; the function
  call XPARGCV   ; convert argument
  pop hl
  or a
  jp nz,XPRESULT

XPCOMMN:
  dec hl
  inc (hl)       ; one more subscript
  call XPTAKE    ; consume the comma
  ld a,1         ; a subscript follows
  ld (XPWANT),a
  jp XPLOOP

; FN's closing bracket: its one
; argument becomes its value.

XPFNCLS:
  call XPPOP     ; the marker
  call XPPOP     ; commas, always none
  call XPPOP     ; kind, unused
  call XPPOP     ; cell high byte
  ld (XPARCEL+1),a
  call XPPOP     ; cell low byte
  ld (XPARCEL),a
  call XPFNCALL  ; native lowering
  or a
  jp nz,XPRESULT
  jp XPLOOP

; An array's closing bracket. Pop its
; entry and let XPARRAY lower it; its
; subscripts become one value.

XPARRCL:
  call XPSUBCV   ; the last subscript
  or a
  jp nz,XPRESULT
  call XPPOP     ; the marker
  call XPPOP     ; commas
  inc a
  ld (XPARN),a   ; subscript count
  call XPPOP     ; element kind
  ld (XPARKND),a
  call XPPOP     ; cell high byte
  ld (XPARCEL+1),a
  call XPPOP     ; cell low byte
  ld (XPARCEL),a
  call XPARRAY   ; native lowering
  or a
  jp nz,XPRESULT

XPARRDN:
  ld a,(XPARN)
  dec a
  ld b,a         ; values consumed
  ld a,(XPDEPTH)
  sub b          ; one value remains
  ld (XPDEPTH),a
  jp XPLOOP

; Peek next owned byte, skipping ASCII
; space/TAB. Never read after length0.
; Return A token/zero; main HL changes.

XPCHAR:
  ld a,(XPLEFT)  ; remaining owned bytes
  or a
  ret z

; current source cursor

  ld hl,(XPINPUT)
  ld a,(hl)      ; within remaining span
  cp 32          ; ASCII space
  jr z,XPSPACE
  cp 9           ; literal TAB
  ret nz

XPSPACE:
  call XPTAKE    ; consume skipped byte
  jr XPCHAR

; Consume a known present source byte.
; No reads. Main AF/HL change.

XPTAKE:

; current source cursor

  ld hl,(XPINPUT)
  inc hl

; retain source cursor

  ld (XPINPUT),hl
  ld a,(XPLEFT)  ; remaining owned bytes
  dec a
  ld (XPLEFT),a  ; remaining owned bytes
  ret

; Append A to explicit256-byte stack.
; A0 success/3 full. Main regs change.

XPPUSH:
  ld c,a         ; retain operator byte

; pending operator count

  ld hl,(XPCOUNT)
  ld a,h         ; operator count high
                 ; byte
  or a           ; count256 is full
  jr nz,XPPFULL
  ld de,XPOPS    ; owned operator array
  add hl,de
  ld (hl),c      ; store pending
                 ; operator

; pending operator count

  ld hl,(XPCOUNT)
  inc hl

; pending operator count

  ld (XPCOUNT),hl
  xor a
  ret

XPPFULL:
  ld a,3         ; capacity fault status
  ret

; Peek pending operator. CF1 empty;
; otherwise A top, HL entry address.
; Main AF/DE/HL change, BC survives.

XPTOP:

; pending operator count

  ld hl,(XPCOUNT)
  ld a,h         ; operator count high
                 ; byte
  or l
  scf
  ret z
  dec hl
  ld de,XPOPS    ; owned operator array
  add hl,de
  ld a,(hl)      ; owned operator byte
  or a           ; clear empty flag
  ret

; Remove nonempty top and return A op.
; Main DE/HL change, flags scratch.

XPPOP:
  call XPTOP

; pending operator count

  ld hl,(XPCOUNT)
  dec hl

; pending operator count

  ld (XPCOUNT),hl
  ret

; Pop operator, update logical depth,
; call native lowering. Return its A
; status. Main registers change.

XPDROP:
  call XPPOP
  ld c,a         ; pending operator
  call ISUNFN    ; function is unary
  jr c,XPUNARY

XPDNOTFN:
  cp $D0         ; unary negate token
  jr z,XPUNARY
  cp $A8         ; NOT token
  jr z,XPUNARY

; live value count

  ld a,(XPDEPTH)
  cp 2           ; two operands required

; missing binary operand

  jr c,XPBADDEP
  dec a

; live value count

  ld (XPDEPTH),a
  jr XPCRED

XPUNARY:

; live value count

  ld a,(XPDEPTH)
  or a           ; one operand required

; missing unary operand

  jr z,XPBADDEP

XPCRED:
  ld a,c         ; operator for callback
  jp XPREDUCE    ; caller's native lower

XPBADDEP:
  ld a,1         ; syntax fault status
  ret

; A=known operator. Return precedence
; in A; all other registers survive.

XPPREC:
  cp $D0         ; unary negate token
  jr z,XPPNEG
  cp $E0         ; relation mask range
  jr nc,XPPREL
  cp $A8         ; NOT token
  jr z,XPPNOT
  cp $AE         ; power token
  jr z,XPPPOWER
  jr nc,XPPLOGIC
  cp $AC         ; multiply/divide range
  jr nc,XPPMUL
  ld a,121       ; addition/subtraction
  ret

XPPNEG:
  ld a,125       ; unary minus
                 ; precedence
  ret

XPPREL:
  ld a,100       ; relation precedence
  ret

XPPNOT:
  ld a,90        ; NOT precedence
  ret

XPPPOWER:
  ld a,127       ; power precedence
  ret

XPPLOGIC:
  cp 175         ; AND token
  ld a,80        ; AND
  ret z
  ld a,70        ; OR
  ret

XPPMUL:
  ld a,123       ; multiply/divide
                 ; priority
  ret
XPCEND:
XPINPUT:
  DW 0
XPLEFT:
  DB 0
XPWANT:
  DB 0
XPDEPTH:
  DB 0
XPMAX:
  DB 0
XPCOUNT:
  DW 0
XPOP:
  DB 0
XPPRIOR:
  DB 0
XPREL:
  DB 0
