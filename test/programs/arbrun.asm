; Native arithmetic binding fixture.
; Modules are immutable native-TAS
; bytes. Output is streamed by NMSTREAM
; and then executed at its new address.

  ORG $0100
  jp QBSTART
  DS $1800-$0103
%include "ARBYTES.INC"
%include "NUMBIND.ASM"
%include "ARFIX.INC"
%include "BCOUNT.INC"

; Compute every address/delta natively,
; emit selected helpers and zero work,
; then invoke the rebound entry. Host
; supplies raw operands/layout only.

QBSTART:
  ld hl,NCASES   ; finite case count

; remaining test cases

  ld (QBCOUNT),hl

QBNEXT:
  ld sp,QBTOP    ; discard fatal frames
  call QBLAYOUT  ; selected live
                 ; addresses
  call QBDELTAS  ; explicit class
                 ; bindings

; selected output origin

  ld hl,(QBTARG)
  ld (QBCUR),hl  ; first output byte
  ld hl,0

; boundary counter

; complete record count

  ld (QBRECS),hl
  ld a,(QBINREC)
  ld (QBBYTE),a  ; initial record offset
  ld hl,$FFFF    ; empty span reads none
  ld bc,0
  ld ix,AL_FIX   ; loader fixup cursor
  ld iy,QBALD    ; loader binding class
  call NMSTREAM  ; native byte binding
  ld hl,AS_LOAD  ; shared checked loader
  ld bc,AL_LEN   ; exact loader extent
  ld ix,AL_FIX   ; loader fixup cursor
  ld iy,QBALD    ; loader binding class
  call NMSTREAM  ; native byte binding
  ld a,(QBPROF)  ; selected dependency
                 ; set
  cp 1           ; unary profile omits
  jr z,QBUNARY   ; arithmetic entirely
  ld hl,AS_CORE  ; immutable core bytes
  ld bc,AC_LEN   ; exact core extent
  ld ix,AC_FIX   ; core fixup cursor
  ld iy,QBACD    ; core binding classes
  call NMSTREAM  ; native byte binding
  ld hl,AS_BIN   ; immutable adapter
                 ; bytes
  ld bc,AB_LEN   ; exact adapter extent
  ld ix,AB_FIX   ; adapter fixup cursor
  ld iy,QBABD    ; adapter classes
  call NMSTREAM  ; native byte binding
  ld a,(QBPROF)  ; selected dependency
                 ; set
  cp 2           ; include unary too?
  jr nz,QBZERO

QBUNARY:
  ld hl,AS_UNA   ; immutable unary bytes
  ld bc,AU_LEN   ; exact unary extent
  ld ix,AU_FIX   ; unary fixup cursor
  ld iy,QBAUD    ; unary binding classes
  call NMSTREAM  ; native byte binding

QBZERO:
  ld bc,24       ; private arithmetic
                 ; work
  ld a,(QBPROF)  ; selected dependency
                 ; set
  cp 1           ; unary-only profile
  jr nz,QBZEROR
  ld bc,0        ; unary has no core
                 ; work

QBZEROR:
  call NMZERO    ; never copy dirty
                 ; state

QBBUILT:
  exx            ; seed public ABI alts
  ld bc,$2345
  ld de,$6789    ; alternate DE sentinel
  ld hl,$ABCD    ; alternate HL sentinel
  exx
  ld hl,$A5D7    ; exact alternate AF
  push hl
  pop af
  ex af,af'
  ld iy,$2468    ; preserved index value
  ld ix,(QBENTRY)
  ld hl,QBRET    ; dynamic native CALL
  push hl

; owned left/result span

  ld hl,(QBLPTR)

; owned right operand

  ld de,(QBRPTR)
  ld a,(QBOP)    ; selected operation

QBJUMP:
  jp (ix)        ; execute emitted
                 ; helper

QBRET:
  xor a          ; successful
                 ; computation

QBSTORE:

; remaining case count

  ld hl,(QBCOUNT)
  dec hl         ; one case complete

; remaining test cases

  ld (QBCOUNT),hl
  ld a,h
  or l           ; more raw cases?
  jp nz,QBNEXT
  ld c,26        ; restore default DMA
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Place only admitted dependency groups.
; All sums are bounded by fixture input
; contracts and checked by observer.
; Main registers/flags change, no IO.

QBLAYOUT:
  ld hl,0        ; unused groups absent

; selected core base

  ld (QBACOUT),hl

; selected adapter base

  ld (QBABOUT),hl

; selected unary base

  ld (QBAUOUT),hl
  ld (QBWORK),hl

; selected output origin

  ld hl,(QBTARG)

; selected loader base

  ld (QBALOUT),hl
  ld de,AL_LEN
  add hl,de      ; after shared loader
  ld a,(QBPROF)  ; selected dependency
                 ; set
  cp 1           ; unary-only profile
  jr nz,QBLBIN

; selected unary base

  ld (QBAUOUT),hl

; selected native entry

  ld (QBENTRY),hl
  ret

QBLBIN:

; selected core base

  ld (QBACOUT),hl
  ld de,AC_LEN
  add hl,de      ; binary adapter
                 ; follows

; selected adapter base

  ld (QBABOUT),hl

; selected native entry

  ld (QBENTRY),hl
  ld de,AB_LEN
  add hl,de      ; optional unary group
  ld a,(QBPROF)  ; selected dependency
                 ; set
  cp 2           ; combined profile
  jr nz,QBLWORK

; selected unary base

  ld (QBAUOUT),hl
  ld de,AU_LEN
  add hl,de

QBLWORK:

; exclusive code end

  ld (QBWORK),hl

; explicit entry family

  ld a,(QBISUNA)
  or a
  ret z          ; binary entry retained
  ld hl,(QBAUOUT)

; selected unary entry

  ld (QBENTRY),hl
  ret

; Bind canonical source address classes
; to actual output/hook/work addresses.
; Signed differences are modular u16.
; Main registers/flags change, no IO.

QBDELTAS:
  ld hl,(QBIQ)   ; selected quantity
                 ; hook
  ld de,$0070    ; canonical IQ hook
  call QBDIFF    ; modular address delta
  ld (QBALD),hl  ; loader hook delta

; unary hook delta

  ld (QBAUD+2),hl

; adapter hook delta

  ld (QBABD+4),hl

; output loader base

  ld hl,(QBALOUT)
  ld de,$0400    ; canonical loader
  call QBDIFF    ; modular address delta
  ld (QBAUD),hl  ; unary loader delta
  ld (QBABD),hl  ; adapter loader delta

; output core base

  ld hl,(QBACOUT)
  ld de,$1000    ; canonical core
  call QBDIFF    ; modular address delta
  ld (QBACD),hl  ; core self delta

; adapter core delta

  ld (QBABD+2),hl

; output scratch address

  ld hl,(QBWORK)
  ld de,$6000    ; canonical scratch
  call QBDIFF    ; modular address delta

; core workspace delta

  ld (QBACD+2),hl
  ld hl,(QBDIV)  ; selected division
                 ; hook
  ld de,$0080    ; canonical division
                 ; hook
  call QBDIFF    ; modular address delta

; core division delta

  ld (QBACD+4),hl
  ld hl,(QBFOV)  ; selected overflow
                 ; hook
  ld de,$0090    ; canonical overflow
                 ; hook
  call QBDIFF    ; modular address delta

; core overflow delta

  ld (QBACD+6),hl
  ret

; HL actual, DE canonical. Return the
; modular delta HL. AF scratch.

QBDIFF:
  or a           ; no incoming borrow
  sbc hl,de
  ret

; Consume A in owned RAM; keep main
; BC/DE/HL and index/alternate banks.
; Count128-byte boundaries only; this
; is not a BDOS writer substitute.

NM_BYTE:
  push hl        ; immutable source
                 ; cursor
  ld hl,(QBCUR)  ; owned byte
                 ; destination
  ld (hl),a      ; real emitted byte
  inc hl
  ld (QBCUR),hl  ; next owned
                 ; destination
  pop hl
  ld a,(QBBYTE)  ; current record offset
  inc a          ; advance record
                 ; position
  and 127
  ld (QBBYTE),a  ; next record offset
  ret nz         ; partial record
  push hl
  ld hl,(QBRECS)
  inc hl         ; one boundary crossed

; complete record count

  ld (QBRECS),hl
  pop hl
  ret

; Fatal hooks do not return. They only
; report which rebound hook executed;
; next case resets the fixture stack.

QB_IQ:
  ld a,1         ; quantity status
  jp QBSTORE

QB_IQ2:
  ld a,1         ; alternate quantity
                 ; hook
  jp QBSTORE

QB_DIV:
  ld a,2         ; division status
  jp QBSTORE

QB_DIV2:
  ld a,2         ; alternate division
                 ; hook
  jp QBSTORE

QB_FOV:
  ld a,3         ; overflow status
  jp QBSTORE

QB_FOV2:
  ld a,3         ; alternate overflow
                 ; hook
  jp QBSTORE
QBSTATE:
QBCOUNT:
  DW 0
QBTARG:
  DW 0
QBPROF:
  DB 0
QBOP:
  DB 0
QBISUNA:
  DB 0
QBLPTR:
  DW 0
QBRPTR:
  DW 0
QBIQ:
  DW 0
QBDIV:
  DW 0
QBFOV:
  DW 0
QBENTRY:
  DW 0
QBALOUT:
  DW 0
QBACOUT:
  DW 0
QBABOUT:
  DW 0
QBAUOUT:
  DW 0
QBWORK:
  DW 0
QBCUR:
  DW 0
QBRECS:
  DW 0
QBBYTE:
  DB 0
QBINREC:
  DB 0
QBALD:
  DS 2
QBAUD:
  DS 4
QBACD:
  DS 8
QBABD:
  DS 6
QBVALUE:
  DS 8
QBRED:
  DS 16
QBPAD:
  DS 16
QBSTACK:
  DS 768
QBTOP:
  DB "ARBR"
  DW QBNEXT,QBBUILT,QBJUMP,QBRET
  DW QBSTORE,QBSTATE,QBTARG,QBPROF
  DW QBOP,QBISUNA,QBLPTR,QBRPTR
  DW QBIQ,QBDIV
  DW QBFOV,QBENTRY,QBALOUT,QBACOUT
  DW QBABOUT,QBAUOUT,QBWORK,QBCUR
  DW QBRECS,QBBYTE,QBINREC,QBALD
  DW QBAUD,QBACD,QBABD,QBVALUE
  DW QBSTACK,QBTOP,QB_IQ,QB_IQ2
  DW QB_DIV,QB_DIV2,QB_FOV,QB_FOV2
  DW NMSTREAM,NMBEND,NMVEND,NMZERO
  DW AS_LOAD,AS_UNA,AS_CORE,AS_BIN
  DW AL_FIX,AU_FIX,AC_FIX,AB_FIX
