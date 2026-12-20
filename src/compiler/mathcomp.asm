; Compile maths functions with separate
; linkage for RND. The application ABI
; stays the f32 expression-slot ABI.

; Select the maths module and the
; arithmetic, floor and conversions it
; uses. A, B, C and F change.

mfUse:
  call setGo     ; transfer for errors
  ld (MODMF),a   ; and this one
  ld a,1+8+64    ; arithmetic, floor
  jp xpSelect    ; and conversions

; Select RND with the same numeric ABI,
; but none of the other maths routines.

rndUse:
  call setGo
  ld (MODRND),a  ; the RNG module
  ld a,1+8       ; arithmetic, floor
  jp xpSelect

; Emit LD A,XPHSEL and CALL the selected
; maths entry, at offset DE.

mfCallA:
  ld a,$3E       ; LD A,function
  rst $08
  ld a,(XPHSEL)  ; the function number
  rst $08
  ld hl,(NOUTMF)
  ld a,(XPHSEL)
  cp 1           ; the RND entry?
  jr nz,mfCBase
  ld hl,(NOUTRND)
  ld de,RN_ENT

mfCBase:
  jp callRel     ; relocated entry

