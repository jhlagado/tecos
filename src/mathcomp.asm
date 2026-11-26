; Compile maths functions with separate
; linkage for RND. The application ABI
; stays the f32 expression-slot ABI.

; SQR to ATN on the top value, and x^y
; on the top two, through the maths
; module.

xpRMath:
  sub $BA        ; n, SQR 0 to ATN 7
  ld (XPHSEL),a
  cp 1           ; RND is independent
  jr nz,xpRMf
  call rndUse    ; RND alone
  jr xpRMfS

xpRMf:
  call mfUse

xpRMfS:
  ld a,(XpDepth)
  dec a          ; the argument
  call xpSlot
  rst $28        ; LD HL,slot
  ld de,MF_ENT
  call mfCallA   ; LD A,n: CALL MF_FN
  jp xpCbOk      ; the depth stays

xpRpow:
  call mfUse     ; the maths module
  call xpPair    ; left and right
  ld hl,(NOUTMF)
  ld de,MF_PWR
  call callRel   ; CALL MF_POW
  jp xpSetOk     ; free the right slot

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

