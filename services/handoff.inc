; Run the two demo tools in turn.
; HL points to RUNSIZE protected bytes.
; Keep IX, including on refused loads.
; The caller reserves its stack below
; SUP_LIM throughout the session.

supRun:
  push ix        ; preserve caller IX
  push hl
  pop ix         ; permanent context
  ld bc,RUNSIZE
  add hl,bc      ; include both FCBs
  jr c,.fail
  ld e,(ix+SUP_LIM)
  ld d,(ix+SUP_LIM+1)
  sbc hl,de      ; ADD left carry clear
  jr c,.start
  jr nz,.fail    ; past protected end

.start:
  push ix
  pop hl         ; begin at current top
  call supBegin
  jr c,.fail
  ld (ix+VISITS),0
  ld c,FIRST     ; first tool's FCB

.next:
  ld b,0
  push ix
  pop hl
  add hl,bc      ; address this FCB
  ex de,hl
  push ix
  pop hl         ; session base
  push bc        ; keep selected slot
  call supLoad
  pop bc
  jr c,.fail     ; retained pages stay
                 ; in the context
  push bc
  ld de,ToolId   ; managed record only
  ld bc,$0100+TN_FIND
  call TEC_SVC
  jr c,.invalid  ; no managed entry
  ld a,(ix+SUP_TOP+1)
  cp b           ; record in child page
  jr nz,.invalid
  cp h           ; code in same page
  jr nz,.invalid

; The child restores this stack before
; RET. Its return address is in SUPV.

  push ix
  call .enter
  pop ix         ; retrieve session
  jr .returned

.enter:
  jp (hl)        ; relocated entry

.invalid:
  ld a,$FF       ; pop before refusal

.returned:
  push af        ; requested action
  push ix
  pop hl
  call supPop    ; verifies owner first
  pop de         ; D=action, keep carry
  pop bc         ; C=slot just removed
  jr c,.fail     ; no switch on refusal
  ld a,d
  cp 'Q'
  jr z,.quit     ; return to live COM
  cp 'N'
  jr nz,.fail    ; unknown action
  ld a,FIRST
  xor SECOND
  xor c          ; alternate FCB slots
  ld c,a
  jr .next

.quit:
  xor a          ; ordinary completion
  pop ix
  ret

.fail:
  ld a,TN_EBAD
  scf            ; failure to caller
  pop ix
  ret

ToolId:   DB    "HANDOFF "
