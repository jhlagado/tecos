; Copy BC bytes from HL to DE, adding A
; to each byte the bitmap marks. BC may
; be zero. IX is the bitmap; A is the
; page difference. Source and
; destination must not overlap.
;
; Reads ceil(BC/8) bitmap bytes, bit 7
; first. Writes BC bytes at DE only.

TRELOC:
  exx            ; switch to the spare
                 ; set
  ld c,a         ; C' holds the page
                 ; difference
  ld b,0         ; B' is the empty
                 ; bitmap shifter
  exx            ; back to the copy
                 ; registers

.LP:
  ld a,b         ; test the remaining
                 ; count
  or c           ; zero when nothing is
                 ; left
  ret z          ; done
  ld a,(hl)      ; fetch the source byte
  exx            ; to the bitmap
                 ; registers
  sla b          ; next mark bit into
                 ; carry
  jr nz,.G       ; shifter still holds
                 ; bits
  ld b,(ix+0)    ; load the next bitmap
                 ; byte
  inc ix         ; advance the bitmap
                 ; pointer
  db $CB,$30     ; SLL B, which TAS
                 ; takes only as bytes:
                 ; bit 7 to carry,
                 ; sentinel in

.G:
  jr nc,.N       ; unmarked byte: copy
                 ; as is
  add a,c        ; marked byte: add the
                 ; difference

.N:
  exx            ; back to the copy
                 ; registers
  ld (de),a      ; store the byte
  inc hl         ; next source byte
  inc de         ; next destination byte
  dec bc         ; one fewer to go
  jr .LP         ; loop
