; Native iterative parser fixture.
; Observer seeds only source/mode;
; target callbacks record all events.

  ORG $0100
  jp QPSTART
%include "EXPR.ASM"
%include "PCOUNT.INC"

; Each parse uses a fresh explicit
; stack and callback trace. Fatal parse
; statuses return without host fixups.

QPSTART:
  ld hl,NCASES   ; bounded vector count

; remaining vector count

  ld (QPCOUNT),hl

QPNEXT:
  ld sp,QPTOP    ; own guarded CPU stack
  ld hl,QPTRACE  ; empty event trace
  ld (QPCUR),hl
  exx            ; seed caller alts
  ld bc,$2345
  ld de,$6789    ; alternate DE sentinel
  ld hl,$ABCD    ; alternate HL sentinel
  exx
  ld hl,$A5D7    ; exact caller AF'
  push hl
  pop af         ; seed exact flags
  ex af,af'      ; retain alternate AF
  ld ix,$1357    ; index sentinels
  ld iy,$2468    ; preserved index value
  ld hl,QPSOURCE
  ld a,(QPLENGTH)
  ld b,a         ; owned source bytes

QPCALL:
  call XPPARSE   ; native component

QPRET:
  ld (QPSTATUS),a
  ld hl,(QPCOUNT)
  dec hl         ; complete one case

; retain remaining count

  ld (QPCOUNT),hl
  ld a,h
  or l           ; any vectors remain?
  jp nz,QPNEXT
  ld c,26        ; restore default DMA
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Accept one ASCII digit/name atom.
; Real numeric conversion is a separate
; qualified compiler callback. Modes
; inject bad callback cursor contracts.

XPATOM:
  ld a,(QPMODE)
  cp 2           ; no progress on
                 ; success
  jr z,QPSTILL
  cp 3           ; wrong cursor on
                 ; success
  jr z,QPBADPTR
  cp 5           ; larger remaining
                 ; count
  jr z,QPMORE
  ld a,(hl)      ; owned current primary
  cp '0'         ; first digit
  jr c,QPNOATOM
  cp '9'+1       ; after last digit
  jr c,QPGATOM
  cp 'A'         ; first name letter
  jr c,QPNOATOM
  cp 'Z'+1       ; after last name
  jr nc,QPNOATOM

QPGATOM:
  push hl        ; source cursor
                 ; survives
  push bc        ; remaining source
                 ; count
  call QPAPPEND  ; actual target event
  pop bc
  pop hl         ; restore source cursor
  inc hl
  dec b          ; consumed exactly one
  xor a          ; successful primary
  ret

QPSTILL:
  xor a          ; deliberately no
                 ; advance
  ret

QPBADPTR:
  dec b          ; deliberately wrong HL
  xor a
  ret

QPMORE:
  inc b          ; invalid larger count
  xor a
  ret

QPNOATOM:
  ld a,2         ; unsupported primary
  ret

; Record a reduction before reporting
; injected division-lowering failure.
; No source or parser state mutation.

XPREDUCE:
  call QPAPPEND  ; A remains operator
  cp $AD         ; divide operation
  jr nz,QPOK
  ld a,(QPMODE)
  cp 4           ; fail after native
                 ; event
  jr nz,QPOK
  ld a,4         ; callback fatal status
  ret

QPOK:
  xor a          ; normal reduction
  ret

; Append event A to owned trace. AF
; survives; other main regs scratch.
; Fixture source bounds limit512bytes.

QPAPPEND:
  push af        ; callback
                 ; operator/atom
  ld hl,(QPCUR)
  ld (hl),a      ; observed target event
  inc hl
  ld (QPCUR),hl
  pop af         ; original callback A
  ret
QPCOUNT:
  DW 0
QPLENGTH:
  DB 0
QPMODE:
  DB 0
QPSTATUS:
  DB 0
QPCUR:
  DW 0
QPSOURCE:
  DS 256
QPSGUARD:
  DS 16
QPTRACE:
  DS 512
QPTGUARD:
  DS 16
QPPAD:
  DS 16
QPSTACK:
  DS 768
QPTOP:
  DB "EXPC"
  DW QPNEXT,QPCALL,QPRET,QPCOUNT
  DW QPLENGTH,QPMODE,QPSTATUS,QPCUR
  DW QPSOURCE,QPTRACE,QPSTACK,QPTOP
  DW XPPARSE,XPCEND,XPEND,XPATOM
  DW XPREDUCE,QPAPPEND,XPCOUNT
  DW XPOPS,XPDEPTH,XPMAX,XPINPUT
  DW XPLEFT
