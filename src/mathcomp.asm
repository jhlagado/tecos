; Compile maths functions with separate
; linkage for RND. The application ABI
; stays the f32 expression-slot ABI.

; SQR to ATN on the top value, and x^y
; on the top two, through the maths
; module.

XPRMATH:
  sub $BA        ; n, SQR 0 to ATN 7
  ld (XPHSEL),a
  cp 1           ; RND is independent
  jr nz,XPRMF
  call RNDUSE    ; RND alone
  jr XPRMFS

XPRMF:
  call MFUSE

XPRMFS:
  ld a,(XPDEPTH)
  dec a          ; the argument
  call XPSLOT
  rst $28        ; LD HL,slot
  ld de,MF_ENT
  call MFCALLA   ; LD A,n: CALL MF_FN
  jp XPCBOK      ; the depth stays

XPRPOW:
  call MFUSE     ; the maths module
  call XPPAIR    ; left and right
  ld hl,(NOUTMF)
  ld de,MF_PWR
  call CALLREL   ; CALL MF_POW
  jp XPSETOK     ; free the right slot

; Select the maths module and the
; arithmetic, floor and conversions it
; uses. A, B, C and F change.

MFUSE:
  call SETGO     ; transfer for errors
  ld (MODMF),a   ; and this one
  ld a,1+8+64    ; arithmetic, floor
  jp XPSELECT    ; and conversions

; Select RND with the same numeric ABI,
; but none of the other maths routines.

RNDUSE:
  call SETGO
  ld (MODRND),a  ; the RNG module
  ld a,1+8       ; arithmetic, floor
  jp XPSELECT

; Emit LD A,XPHSEL and CALL the selected
; maths entry, at offset DE.

MFCALLA:
  ld a,$3E       ; LD A,function
  rst $08
  ld a,(XPHSEL)  ; the function number
  rst $08
  ld hl,(NOUTMF)
  ld a,(XPHSEL)
  cp 1           ; the RND entry?
  jr nz,MFCBASE
  ld hl,(NOUTRND)
  ld de,RN_ENT

MFCBASE:
  jp CALLREL     ; relocated entry

