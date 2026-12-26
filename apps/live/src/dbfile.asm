startNew:
  call initArgs

.view:
  ld de,HsN      ; No history, and
  ld b,HSIZE+1   ; the views as new.
  call zFill     ; Code, selection, and
                 ; navigation history.
  ld hl,0
  ld (BrkIn),hl
  ld (OwAt),hl

; Launching: the program's start once
; COMVEC hands the launch over, and, for
; a named program, its FCB, the check
; that NAME.COM is there and the message
; when it is not. The CCP loads the
; program.

; The CCP loaded the program, ending at
; HL, and COMVEC handed it over: set its
; registers as the CCP would start it.
; In HL.

ldImage:

; The COM's end, by whole records.

  ld de,RegImg   ; Clear the registers,
                 ; from the
  ld b,RCLEAR
  xor a
  ld (Why),a
  call fill
  ld a,$F3       ; Interrupts off: DI
  ld (resIe),a   ; before the first
                 ; run's jump.
  ld hl,DEFTAIL  ; The DMA address,
  ld (PDma),hl   ; 0080h, as the CCP
                 ; leaves it.

; A COM starts at 0100h with the return
; word just below the guest BDOS jump. A
; MON3 program starts at its address on
; MON3's stack.

  ld de,(BDOSV+1)
  ld hl,TPA

.pc:
  ld (RegPC),hl
  ex de,hl
  dec hl         ; with the return
  ld de,tdbRet   ; into the Debugger
  ld (hl),d      ; on it,
  dec hl         ; as the CCP's
  ld (hl),e      ; return would be.
  ld (RegSP),hl  ; SP.
  ret

; Out HL, A, Z.

nameAs:
  ld de,NameFcb  ; Drive and name,

nameOf:
  push hl        ; The type's last two.
  push af        ; Its first.
  ex de,hl
  call fcbSet    ; the rest cleared.
  pop af
  pop hl
  ld (WorkFcb+9),a
  ld (WorkFcb+10),hl
  ret

; Open WorkFcb's file where it names, or
; else on A:. Carry: on neither.

fOpenOnA:
  ld a,1         ; A:
  ld (WorkFcb),a

; Open WorkFcb; carry if it is
; not there.
;
; Open.

fOpen:
  ld c,15        ; Open.
  call fCall
  inc a          ; $FF means not found:
  scf            ; carry
  ret z          ; if so.
  or a           ; Found.
  ret            ; No carry.

; Name WorkFcb from the drive and eleven
; name bytes at HL, with the rest of the
; FCB cleared by the fill below.
; In HL.

fcbSet:
  ld de,WorkFcb
  ld bc,12
  ldir
  ld b,24

; Fill B bytes at DE with A.
; In A, B, DE. Out DE.

zFill:
  xor a

fill:
  ld (de),a      ; One.
  inc de         ; Next.
  djnz fill      ; All.
  ret            ; Return.

; Word helpers and the byte reader over
; the record cache.

; Store DE at HL; HL ends past it.
; In DE, HL. Out HL. Keeps BC, DE.

stDE:
  ld (hl),e      ; Low.
  inc hl         ; High.
  ld (hl),d      ; Kept.
  inc hl         ; Past it.
  ret            ; Return.

; Global HL's value, HL in value order.
; In HL. Out DE.

; Load DE from HL; HL ends past it.
; In HL. Out DE, HL. Keeps BC.

ld2DE:
  inc hl
  inc hl

ldDE:
  ld e,(hl)      ; Low.
  inc hl         ; High.
  ld d,(hl)      ; Kept.
  inc hl         ; Past it.
  ret            ; Return.

; Compare HL with the COM's end, with
; the labels' count or with PC, which DE
; then holds, as cpHD does.
; In HL. Out carry, Z, DE. Keeps BC, HL.

; A and Z from the stop reason, the
; map flag or the project flag.

whyA:
  ld a,(Why)
  or a
  ret

mapOkA:
  ld a,(MapOk)
  or a
  ret

cpCap:
  ld de,(Capacity)
  jr cpHD

cpLin:
  ld de,(LinCount)
  jr cpHD

cpRef:
  ld de,(RefCount)
  jr cpHD

cpEnd:
  ld de,(ComEnd)
  jr cpHD

cpPc:
  ld de,(RegPC)

; Compare HL with DE: carry when below,
; zero when equal.
; In HL, DE. Out carry, Z. Keeps BC, DE,
; HL.

cpHD:
  or a           ; Clear carry.
  sbc hl,de      ; HL - DE.
  add hl,de      ; HL again, carry kept.
  ret            ; Flags set.
