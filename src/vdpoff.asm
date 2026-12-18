; The ROM's VDP warm-boot clear and the
; VDP register write VPAIR (KD-485).

; End a program's VDP interrupt-enable
; session before real boot removes its
; handler. Without CDTMS, touch no
; ports. With VDP.SVC's table, call its
; page function 3, which clears the
; tracked IE and writes its mode's R1
; with IE off. Otherwise write 80h to
; R1: 16K, display and IE off. Keeps
; BC/DE. Changes AF/HL.

VIDICLR:
  ld a,(CONDEV)
  and CDTMS
  ret z          ; no detected VDP
  ld hl,(VDVEC)
  ld a,h
  or l
  jr z,VIDIC1    ; no driver
  push de
  ld de,12       ; page-function word
  add hl,de
  pop de
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  ld a,3
  jp (hl)

VIDIC1:
  ld hl,$8180    ; R1 = 80h
; Fall through.

; Write L then H to VDPCTL without a
; maskable handler splitting the pair.
; IFFGET samples IFF2 with its NMOS
; workaround. Restore that sampled
; state. No NMI exclusion or
; payload-wide mask. Keeps BC/DE/HL and
; I. Changes AF.

VPAIR:
  call IFFGET
  push af
  di
  ld a,l
  out (VDPCTL),a
  ld a,h
  out (VDPCTL),a
  pop af
  ret po
  ei
  ret
