; Run the configured demo tools.
; SUPV takes HL at RUNSIZE bytes.
; SHELL has a fixed session page.
; Keep IX, including on refused loads.
; The caller reserves its stack below
; SUP_LIM throughout the session.

supRun:
  push ix        ; preserve caller IX
%IF typeof V_LIVE == "undefined"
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
%ENDIF
%IF typeof V_LIVE != "undefined"
  ld ix,LIVEBASE
  ld hl,ROUTE    ; first padded name

.next:
  ld de,LIVEFCB+1
  ld bc,8        ; copy only the name
  ldir
  push hl
  pop bc         ; next name or end
  ld de,LIVEFCB
%ENDIF
  push ix
  pop hl         ; session base
  push bc        ; keep selected slot
  call supLoad
  pop bc
  jr c,.fail     ; retained pages stay
                 ; in the context
  push bc
  ld de,ToolId   ; managed record only
%IF typeof V_DEV != "undefined"
  ld bc,$0200+TN_FIND
%ENDIF
%IF typeof V_DEV == "undefined"
  ld bc,$0100+TN_FIND
%ENDIF
  call TEC_SVC
  jr c,.invalid  ; no managed entry
  ld a,(ix+SUP_TOP+1)
  cp b           ; record in child page
  jr nz,.invalid
  cp h           ; code in same page
  jr nz,.invalid

; The child restores this stack before
; RET to the resident coordinator.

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
  jr z,.quit     ; session complete
  cp 'N'
  jr nz,.fail    ; unknown action
%IF typeof V_LIVE == "undefined"
  ld a,FIRST
  xor SECOND
  xor c          ; alternate FCB slots
  ld c,a
%ENDIF
%IF typeof V_LIVE != "undefined"
  ld h,b
  ld l,c         ; next route slot
  ld a,(hl)
  or a
  jr nz,.next    ; another name
  ld hl,ROUTE    ; wrap to first
%ENDIF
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

%IF typeof V_DEV == "undefined"
ToolId:   DB    "HANDOFF "
%ENDIF
%IF typeof V_DEV != "undefined"
ToolId:   DB    "LIVEDEV "
%ENDIF
