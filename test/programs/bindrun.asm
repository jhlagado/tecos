; Native selective numeric binding.
; Source modules stay immutable. The
; callback captures a sequential stream
; in owned RAM for exact byte checks.

  ORG $0100
  jp QBSTART
  DS $0400-$0103
QB_WIDE:
%include "DECWIDE.ASM"
  DS $1000-($0400+147)
FWORK     EQU   $6000
%include "FMTSTATE.ASM"
%include "F32FMT.ASM"
%include "NUMBIND.ASM"
%include "NUMFIX.INC"
%include "BTEST.INC"
%include "BCOUNT.INC"

; Compute layout deltas, stream only
; wide+formatter, then canonical zeros.
; Invoke emitted code in place. Input
; data/placement are harness-authored;
; all output code is bound natively.

QBSTART:
  ld hl,NCASES   ; finite test count
  ld (QBCOUNT),hl

QBNEXT:
  ld sp,QBTOP    ; fatal paths discard
                 ; only fixture frames
  ld hl,(QBTARG)
  ld (QBCUR),hl  ; owned stream start
  ld de,QB_WIDE
  or a
  sbc hl,de      ; wide target-source
  ld (QBWD),hl

; shared wide delta

  ld (QBFD+2),hl
  ld hl,(QBTARG)
  ld de,147      ; omit unused numeric
                 ; groups entirely
  add hl,de
  ld (QBFMT),hl  ; target formatter
                 ; entry
  ld de,F32FMT
  or a
  sbc hl,de      ; formatter
                 ; target-source
  ld (QBFD),hl   ; self-code delta
  ld hl,(QBFMT)
  ld de,769      ; code+constant extent
  add hl,de

; target work extent

  ld (QBWORK),hl
  ld de,FWORK
  or a
  sbc hl,de      ; work target-source

; private work delta

  ld (QBFD+4),hl
  ld hl,(QBHOOK)
  ld de,TRAP_IQ
  or a
  sbc hl,de      ; explicit fatal hook

; fatal hook delta

  ld (QBFD+6),hl

; synthetic native data

  ld hl,QBSINPUT
  ld bc,512      ; offset0/long-gap
                 ; words
  ld ix,QBSFIX   ; escaped and packed
                 ; rows
  ld iy,QBFD     ; same class deltas
  call NMSTREAM

QBSYDONE:
  ld hl,(QBTARG)
  ld (QBCUR),hl  ; reset stream for
                 ; module
  ld hl,0

; discard synthetic count

  ld (QBRECS),hl

; caller record offset

  ld a,(QBINREC)
  ld (QBBYTE),a
  ld hl,$0300    ; zero-length input
  ld bc,0
  ld ix,NW_FIX   ; no wide ABS16 refs
  ld iy,QBWD     ; wide delta directory
  call NMSTREAM  ; must emit/read
                 ; nothing
  ld hl,QB_WIDE  ; immutable helper
                 ; bytes
  ld bc,147      ; helper group only
  ld ix,NW_FIX   ; no wide ABS16 refs
  ld iy,QBWD     ; wide delta directory
  call NMSTREAM
  ld hl,F32FMT   ; immutable formatter
  ld bc,769      ; formatter group only
  ld ix,NF_FIX   ; native-derived fixups
  ld iy,QBFD     ; formatter deltas
  call NMSTREAM
  ld bc,128      ; owned runtime work
  call NMZERO    ; never copy dirty RAM

QBBUILT:
  exx            ; emitted helper ABI
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; exact alternate AF
  push hl
  pop af         ; exact caller flags
  ex af,af'
  ld iy,$2468    ; preserved caller
                 ; index

; target formatter address

  ld ix,(QBFMT)
  ld hl,QBRET    ; dynamic native CALL
  push hl
  ld hl,QBVALUE  ; raw f32 input

QBJUMP:
  jp (ix)        ; run emitted Z80 code

QBRET:
  xor a          ; formatter success

QBSTORE:
  ld hl,(QBCOUNT)
  dec hl         ; one complete binding
  ld (QBCOUNT),hl
  ld a,h
  or l
  jp nz,QBNEXT
  ld c,26        ; default DMA restored
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Consume A in the owned output buffer.
; Preserve BC/DE/HL/index/alts. AF
; scratch. Count simulated128-byte
; record boundaries, without
; substituting
; this RAM callback for BDOS file I/O.

NM_BYTE:
  push hl        ; caller source cursor
  ld hl,(QBCUR)
  ld (hl),a      ; next sequential byte
  inc hl
  ld (QBCUR),hl
  pop hl
  ld a,(QBBYTE)  ; partial-record count
  inc a
  and 127
  ld (QBBYTE),a
  ret nz         ; current record
                 ; partial
  push hl
  ld hl,(QBRECS)
  inc hl         ; one boundary crossed

; boundary counter

  ld (QBRECS),hl
  pop hl
  ret

; Alternate fatal hook proves that hook
; operands bind independently from code
; and work addresses. No return path.

QB_IQ2:
  ld a,1
  jp QBSTORE

; Source formatter's fatal hook. Target
; may bind this or the alternate above.
; Observe exact fatal-entry selection.

TRAP_IQ:
  ld a,1
  jp QBSTORE

QBCOUNT:
  DW 0
QBTARG:
  DW 0
QBFMT:
  DW 0
QBWORK:
  DW 0
QBHOOK:
  DW 0
QBCUR:
  DW 0
QBRECS:
  DW 0
QBBYTE:
  DB 0
QBINREC:
  DB 0
QBWD:
  DS 8
QBFD:
  DS 8
QBVALUE:
  DS 4
QBSINPUT:
  DS 512
QBSTATE:
  DS 16
QBRED:
  DS 16
QBSTACK:
  DS 768
QBTOP:
  DB "BIND"
  DW QBNEXT,QBBUILT,QBJUMP,QBRET
  DW QBSTORE,QBCOUNT,QBTARG,QBFMT
  DW QBWORK,QBHOOK,QBCUR,QBRECS
  DW QBBYTE,QBWD,QBFD,QBVALUE
  DW QBSTACK,QBTOP,QBSTART,QB_WIDE
  DW F32FMT,FTABLE,FMTEND,FWORK
  DW TRAP_IQ,QB_IQ2,NMSTREAM,NMBEND
  DW NMVEND
  DW NW_FIX,NF_FIX,QBSYDONE,QBSINPUT
  DW QBSFIX,QBSFEND,QBSTATE,QBINREC
  DW NMZERO
