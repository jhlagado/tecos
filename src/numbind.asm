; Compiler-private streaming ABS16
; binding for selected native modules.
; This is not a COM relocation loader.

; HL=native bytes, BC=length.
; IX=packed fixups, zero terminator.
; Bits7..6 class, bits5..0 offset gap
; from preceding word (initially zero).
; Byte40h escapes to offset u16,class.
; IY=owned little-endian delta words.
; Records sorted/disjoint, words fit
; source, classes index owned deltas.
; Spans exclude binder/live stack/state,
; nonwrap below ceiling. Nonreentrant.
; NM_BYTE consumes A, keeps BC/DE/HL/
; ix/iy/alts, writes owned stream only.
; Keep ix/iy/alts; main regs scratch.

NMSTREAM:
  push ix        ; save metadata base
  push iy        ; preserve delta base
  ld a,b
  or c           ; empty span reads no
                 ; source or metadata
  jr z,NMSDONE
  xor a          ; previous fixup offset
  ld (NMNEXT),a
  ld (NMNEXT+1),a
  ld de,0        ; next source offset
  call NMFREAD   ; decode first record

NMSLOOP:
  ld a,b
  or c           ; no reads for length0
  jr z,NMSDONE
  ld a,(NMNEXT)  ; next fixup low offset
  cp e
  jr nz,NMSBYTE

; high offset or FFFF sentinel

  ld a,(NMNEXT+1)
  cp d
  jr nz,NMSBYTE
  push bc        ; remaining byte count
  push de        ; current source offset
  ld c,(hl)      ; original address low
  inc hl
  ld b,(hl)      ; original address high
  inc hl
  push hl        ; past word source
  ld a,(NMKIND)  ; validated class index
  add a,a        ; delta word offset
  ld e,a
  ld d,0
  push iy        ; owned delta directory
  pop hl
  add hl,de
  ld e,(hl)      ; signed modular delta
  inc hl
  ld d,(hl)
  ld h,b         ; source address
  ld l,c
  add hl,de      ; target address
                 ; layout checked range
  ld a,l
  call NM_BYTE   ; low byte
  ld a,h
  call NM_BYTE   ; high byte
  pop hl         ; resume source
  pop de
  inc de         ; fixed word length2
  inc de
  pop bc         ; remaining bytes
  dec bc
  dec bc
  call NMFREAD   ; next packed fixup
  jr NMSLOOP

NMSBYTE:
  ld a,(hl)      ; immutable instruction
                 ; or constant byte
  call NM_BYTE   ; append one byte
  inc hl
  inc de
  dec bc
  jr NMSLOOP

NMSDONE:
  pop iy         ; restore caller bases
  pop ix
  ret

; Decode next owned packed record.
; Source offset/class become private
; NMNEXT/NMKIND. Zero means no fixups.
; Preserve main BC/DE/HL/iy/alts;
; ix advances, AF scratch. Stack4.

NMFREAD:
  push bc        ; keep stream counters
  push hl        ; keep source cursor
  ld a,(ix+0)    ; packed class and gap
  inc ix
  or a
  jr z,NMFEND
  ld c,a         ; retain packed class
  and 63         ; positive gap1..63
  jr z,NMFABS    ; trusted40h escape
  ld b,a
  ld a,c
  rlca           ; high two class bits
  rlca
  and 3
  ld (NMKIND),a
  ld c,b         ; unsigned gap word
  ld b,0
  ld hl,(NMNEXT)
  add hl,bc      ; absolute next offset
  ld (NMNEXT),hl
  jr NMFRET

NMFABS:
  ld l,(ix+0)    ; explicit offset low
  ld h,(ix+1)    ; explicit offset high
  ld (NMNEXT),hl
  ld a,(ix+2)    ; explicit class index
  ld (NMKIND),a
  inc ix         ; three escape bytes
  inc ix
  inc ix
  jr NMFRET

NMFEND:
  ld hl,$FFFF    ; past every admitted
                 ; input word
  ld (NMNEXT),hl

NMFRET:
  pop hl
  pop bc
  ret

; Emit BC canonical zero-state bytes.
; No resident work or scratch is read.
; NM_BYTE has the same owned-stream and
; register contract as NMSTREAM.
; AF/BC scratch; other regs preserved.

NMZERO:
  ld a,b
  or c           ; zero count is empty
  ret z
  xor a          ; no resident work
  call NM_BYTE   ; append one byte
  dec bc
  jr NMZERO
NMBEND:
NMNEXT:
  DW 0
NMKIND:
  DB 0
NMVEND:
