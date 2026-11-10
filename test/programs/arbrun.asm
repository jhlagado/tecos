; Test program for binding the f32
; arithmetic modules with NMSTREAM and
; NMZERO from src/numbind.asm. Run by
; tools/qualify-arithmetic-binding.mjs.
; ARBYTES.INC holds the modules as TAS
; built them for fixed addresses: the
; loader at 0400h, the core at 1000h,
; its work at 6000h and the fatal hooks
; at 0070h, 0080h and 0090h. ARFIX.INC
; lists each module's fixups. A case
; binds a profile of modules at the
; target the host chose, with the hooks
; it chose, through a RAM NM_BYTE. The
; host compares the bytes with TAS
; output for that place, then runs one.

  ORG $0100
  jp QBSTART

; The resident module bytes start at
; 1800h, clear of every target.

  DS $1800-$0103
%include "ARBYTES.INC"
%include "NUMBIND.ASM"
%include "ARFIX.INC"
%include "BCOUNT.INC"

; Run NCASES cases, then warm boot. At
; QBNEXT the host sets the target, the
; profile, the operation, the operand
; pointers, the three hooks and the
; first record offset. QBPROF 0 binds
; the loader, core and binary adapter,
; 1 the loader and unary helper and 2
; all four. At QBBUILT the host checks
; the bytes, then the bound entry runs
; with HL left, DE right and A the
; operation. Every register is scratch.

QBSTART:
  ld hl,NCASES   ; cases to run
  ld (QBCOUNT),hl

QBNEXT:
  ld sp,QBTOP    ; drop a trap's frames
  call QBLAYOUT  ; where each goes
  call QBDELTAS  ; and its deltas
  ld hl,(QBTARG)
  ld (QBCUR),hl  ; output starts here
  ld hl,0        ; no records yet
  ld (QBRECS),hl
  ld a,(QBINREC)
  ld (QBBYTE),a  ; the first offset

; An empty stream must emit nothing and
; read nothing, so its source address
; is never used.

  ld hl,$FFFF
  ld bc,0        ; no bytes
  ld ix,AL_FIX
  ld iy,QBALD
  call NMSTREAM  ; must do nothing

; Every profile starts with the loader.

  ld hl,AS_LOAD
  ld bc,AL_LEN
  ld ix,AL_FIX   ; its fixups
  ld iy,QBALD    ; and deltas
  call NMSTREAM
  ld a,(QBPROF)
  cp 1           ; unary only?
  jr z,QBUNARY
  ld hl,AS_CORE  ; the core
  ld bc,AC_LEN
  ld ix,AC_FIX   ; its fixups
  ld iy,QBACD    ; and deltas
  call NMSTREAM
  ld hl,AS_BIN   ; the binary adapter
  ld bc,AB_LEN
  ld ix,AB_FIX   ; its fixups
  ld iy,QBABD    ; and deltas
  call NMSTREAM
  ld a,(QBPROF)
  cp 2           ; unary as well?
  jr nz,QBZERO

QBUNARY:
  ld hl,AS_UNA   ; the unary helper
  ld bc,AU_LEN
  ld ix,AU_FIX   ; its fixups
  ld iy,QBAUD    ; and deltas
  call NMSTREAM

; The core's work, as zeros. The unary
; profile has no core and so none.

QBZERO:
  ld bc,24       ; the core's work
  ld a,(QBPROF)
  cp 1           ; unary only?
  jr nz,QBZEROR
  ld bc,0

QBZEROR:
  call NMZERO

; Bound. Seed the values the helper
; must keep, then call it at its new
; address, with IX as the jump target.

QBBUILT:
  exx            ; values to be kept
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; and AF' too
  push hl
  pop af         ; via the stack
  ex af,af'
  ld iy,$2468    ; and IY
  ld ix,(QBENTRY)
  ld hl,QBRET    ; the return address
  push hl        ; as if called
  ld hl,(QBLPTR)
  ld de,(QBRPTR)
  ld a,(QBOP)    ; the operation

QBJUMP:
  jp (ix)        ; the bound entry

QBRET:
  xor a          ; status 0: success

QBSTORE:
  ld hl,(QBCOUNT)
  dec hl         ; one case done
  ld (QBCOUNT),hl
  ld a,h
  or l           ; any left?
  jp nz,QBNEXT
  ld c,26        ; BDOS set DMA, back
  ld de,$0080    ; to the default
  call 5
  jp 0           ; warm boot

; Lay out the profile from QBTARG: the
; loader, then the core, the binary
; adapter and the unary helper as the
; profile includes them, then the
; core's work. Set each output base
; (zero for a module left out) and
; QBWORK (zero for unary only). Set
; QBENTRY to the binary adapter, or to
; the unary helper for profile 1 or
; when QBISUNA asks. Main registers
; and flags change.

QBLAYOUT:
  ld hl,0        ; for those left out
  ld (QBACOUT),hl
  ld (QBABOUT),hl
  ld (QBAUOUT),hl
  ld (QBWORK),hl

; The loader always comes first.

  ld hl,(QBTARG)
  ld (QBALOUT),hl
  ld de,AL_LEN   ; its size
  add hl,de      ; past the loader
  ld a,(QBPROF)
  cp 1           ; unary only?
  jr nz,QBLBIN
  ld (QBAUOUT),hl
  ld (QBENTRY),hl
  ret            ; the unary entry

QBLBIN:
  ld (QBACOUT),hl
  ld de,AC_LEN   ; the core's size
  add hl,de      ; past the core
  ld (QBABOUT),hl
  ld (QBENTRY),hl
  ld de,AB_LEN   ; the adapter's
  add hl,de      ; past the adapter
  ld a,(QBPROF)
  cp 2           ; unary as well?
  jr nz,QBLWORK
  ld (QBAUOUT),hl
  ld de,AU_LEN   ; the unary size
  add hl,de      ; past the unary

QBLWORK:
  ld (QBWORK),hl
  ld a,(QBISUNA)
  or a           ; a unary call?
  ret z
  ld hl,(QBAUOUT)
  ld (QBENTRY),hl
  ret

; Fill each module's delta directory,
; by fixup class, with the bound
; address less the one TAS assumed. The
; loader's class is the IQ hook. The
; unary helper's are the loader and the
; IQ hook. The core's are itself, its
; work and the division and overflow
; hooks. The adapter's are the loader,
; the core and the IQ hook. Main
; registers and flags change.

QBDELTAS:
  ld hl,(QBIQ)   ; the chosen IQ hook
  ld de,$0070    ; TAS's IQ hook
  call QBDIFF    ; the IQ delta
  ld (QBALD),hl
  ld (QBAUD+2),hl
  ld (QBABD+4),hl
  ld hl,(QBALOUT)
  ld de,$0400    ; TAS's loader
  call QBDIFF    ; the loader delta
  ld (QBAUD),hl
  ld (QBABD),hl
  ld hl,(QBACOUT)
  ld de,$1000    ; TAS's core
  call QBDIFF    ; the core delta
  ld (QBACD),hl
  ld (QBABD+2),hl
  ld hl,(QBWORK)
  ld de,$6000    ; TAS's core work
  call QBDIFF    ; the work delta
  ld (QBACD+2),hl
  ld hl,(QBDIV)  ; the chosen hook
  ld de,$0080    ; TAS's division hook
  call QBDIFF
  ld (QBACD+4),hl
  ld hl,(QBFOV)  ; the chosen hook
  ld de,$0090    ; TAS's overflow hook
  call QBDIFF
  ld (QBACD+6),hl
  ret

; Return HL = HL - DE, the delta from
; DE's address to HL's, modulo 65536.
; AF changes.

QBDIFF:
  or a           ; no borrow in
  sbc hl,de
  ret

; The binder's output: store A at QBCUR
; and advance it. QBBYTE counts bytes
; in a 128-byte record, and QBRECS the
; records completed, as a file writer
; would. AF changes. BC, DE, HL, IX, IY
; and the alternates are kept.

NM_BYTE:
  push hl        ; the binder's cursor
  ld hl,(QBCUR)  ; the output
  ld (hl),a
  inc hl
  ld (QBCUR),hl
  pop hl         ; its cursor back
  ld a,(QBBYTE)
  inc a
  and 127        ; the record offset
  ld (QBBYTE),a
  ret nz         ; record not full
  push hl
  ld hl,(QBRECS)
  inc hl         ; one more record
  ld (QBRECS),hl
  pop hl
  ret

; The fatal hooks, two of each kind, so
; the host can tell which address each
; delta bound. Each sets its status and
; joins QBSTORE: 1 illegal quantity, 2
; division by zero, 3 overflow. None
; returns, and QBNEXT resets SP.

QB_IQ:
  ld a,1         ; illegal quantity
  jp QBSTORE

QB_IQ2:
  ld a,1
  jp QBSTORE

QB_DIV:
  ld a,2         ; division by zero
  jp QBSTORE

QB_DIV2:
  ld a,2
  jp QBSTORE

QB_FOV:
  ld a,3         ; overflow
  jp QBSTORE

QB_FOV2:
  ld a,3
  jp QBSTORE

; The writable state starts here.

QBSTATE:
QBCOUNT:
  DW 0           ; cases left
QBTARG:
  DW 0           ; the bound image
QBPROF:
  DB 0           ; 0, 1 or 2
QBOP:
  DB 0           ; the operation
QBISUNA:
  DB 0           ; 1: call unary
QBLPTR:
  DW 0           ; left and result
QBRPTR:
  DW 0           ; the right operand
QBIQ:
  DW 0           ; the chosen hooks
QBDIV:
  DW 0
QBFOV:
  DW 0
QBENTRY:
  DW 0           ; the bound entry
QBALOUT:
  DW 0           ; the bound loader,
QBACOUT:
  DW 0           ; core,
QBABOUT:
  DW 0           ; adapter
QBAUOUT:
  DW 0           ; and unary helper
QBWORK:
  DW 0           ; and the core's work
QBCUR:
  DW 0           ; the next output
QBRECS:
  DW 0           ; records written
QBBYTE:
  DB 0           ; and the offset
QBINREC:
  DB 0           ; the first offset

; Delta directories, one word for each
; fixup class.

QBALD:
  DS 2           ; the loader's
QBAUD:
  DS 4           ; the unary helper's
QBACD:
  DS 8           ; the core's
QBABD:
  DS 6           ; the adapter's
QBVALUE:
  DS 8           ; the operands

; The host fills both guards and checks
; them: QBRED for writes past QBVALUE
; and QBPAD for the stack.

QBRED:
  DS 16
QBPAD:
  DS 16
QBSTACK:
  DS 768
QBTOP:

; Magic and the addresses the host
; reads, at the end of the image.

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
