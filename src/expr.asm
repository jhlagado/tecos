; Bounded iterative precedence parser.
; Numeric lowering callbacks are bound
; by its native caller. No AST or CPU
; operand stack is constructed here.

; HL=owned token bytes, B=length0..255.
; Stop before a list/statement boundary
; or unmatched closing parenthesis.
; Return A0 success,1 syntax,3 capacity;
; callback errors >=2 pass through.
; HL/B return exact unconsumed tail,
; C is peak logical value depth.
; Main regs/flags scratch. Callbacks
; preserve index/alternate registers;
; parser leaves those registers alone.
; Nonreentrant; work spans source/code/
; live stack disjointly below ceiling.
; XPATOM consumes at least one byte on
; A0, returns matching HL/B tail. Other
; statuses stop before any reduction.
; XPREDUCE takes A=operator, returns A0
; or fatal status. Operands already
; emitted in source order. Operators:
; AA/AB/AC/AD/AE add/sub/mul/div/power,
; AF/B0 AND/OR, A8 NOT, D0 negate,
; E1..E7 relational bitmask >1/=2/<4.
; Typed checkpoints require additional
; lowering hooks before general string
; expressions can use this parser.

; Parse one expression with an explicit
; operator stack. See callback contract
; above. No source or operand writes;
; only owned parser state is mutated.

XPPARSE:

; retain source cursor

  ld (XPINPUT),hl
  ld a,b         ; bounded source span
  ld (XPLEFT),a  ; remaining owned bytes
  xor a          ; reset per-expression

; live value count

  ld (XPDEPTH),a
  ld (XPMAX),a   ; peak value count
  ld h,a         ; zero count high byte
  ld l,a         ; zero count low byte

; pending operator count

  ld (XPCOUNT),hl
  inc a          ; expect first primary
  ld (XPWANT),a  ; next grammar position

XPLOOP:
  call XPCHAR    ; skip owned whitespace
  ld c,a         ; retain boundary byte
  ld a,(XPWANT)  ; current grammar
                 ; position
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
  cp $B4         ; SGN/INT/ABS primary
  jr c,XPNOFUN
  cp $B7         ; later functions wait
  jr c,XPFUNC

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

; propagate callback fault

  jp nz,XPRESULT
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
  ld c,a         ; retain count or token
  ld a,(XPMAX)   ; peak value count
  cp c           ; compare peak with
                 ; depth
  jr nc,XPGOT
  ld a,c         ; recover current token
  ld (XPMAX),a   ; peak value count

XPGOT:
  xor a          ; now expect operator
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
  jp XPPREFIX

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
  cp $B1         ; relation tokens
  jr c,XPNORMAL
  cp $B4
  jr nc,XPNORMAL
  xor a          ; union of distinct
  ld (XPREL),a   ; adjacent relations

XPRELOOP:
  ld a,c         ; recover current token
  sub $B1        ; >0,=1,<2
  ld b,a         ; retain count or mask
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
  jp nc,XPFINISH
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

  jp nz,XPRESULT
  jr XPREDLP

XPINSERT:
  ld a,(XPOP)    ; incoming operator
                 ; token
  call XPPUSH
  or a

; propagate callback fault

  jp nz,XPRESULT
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

  jp nz,XPRESULT
  jr XPCLOSE

XPCLOSED:
  call XPPOP     ; discard only marker
  call XPTAKE    ; consume closing token
  call XPTOP     ; function owns marker
  jp c,XPLOOP
  cp $B4         ; first unary function
  jp c,XPLOOP
  cp $B7         ; after unary functions
  jp nc,XPLOOP
  call XPDROP    ; function before power
  or a           ; propagate lower fault
  jp nz,XPRESULT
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
  ld b,a         ; retain count or mask
  ld a,(XPMAX)   ; peak value count
  ld c,a         ; retain count or token
  pop af
  ret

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
  cp $B4         ; function is unary
  jr c,XPDNOTFN
  cp $B7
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
  ld a,c         ; recover current token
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
XPOPS:
  DS 256
XPEND:
