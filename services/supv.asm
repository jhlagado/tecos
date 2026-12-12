; Cooperative resident-service session.
; One quiescent foreground caller with
; interrupts disabled owns each context.
; The context protects its starting
; residents, tracks the accepted head
; and generation, and retains program
; restart vectors across each operation.

%INCLUDE "../src/abi.inc"
%INCLUDE "supv.inc"

          ORG   $0100

Hdr:      DB    'D',SVCFMT,0,1
          DW    0,0,0,0
          DB    0,0,0
          DW    0
          DB    "SUPV    "

; Publish only on ABI 6.8 or later.

init:
  ld a,(ABIMAJ)  ; major must match
  cp 6           ; current major
  scf            ; refusal or carry
                 ; result
  ret nz         ; major mismatch
  ld a,(ABIMIN)  ; bridge is minor 8
  cp 8           ; require resident API
  ret c          ; propagate refusal
  ld hl,Record   ; publish SUPV record
  xor a          ; A=0, no carry
  ret            ; ordinary return

; LIFO already requires all children
; removed before this service can go.

remove:
  xor a          ; A=0, no carry
  ret            ; ordinary return

Record:   DW    0
%IF typeof MANAGED == "undefined"
          DB    "SUPV    ",1
%ENDIF
%IF typeof MANAGED != "undefined"
          DB    "SUPV    ",2
%ENDIF
          DW    Table
Table:    DW    supBegin,supLoad
          DW    supPop
%IF typeof MANAGED != "undefined"
          DW    supRun
%ENDIF

; A failed precondition changes no
; context field or resident ownership.

supFail:
  ld a,TN_EBAD   ; precondition refused
  scf            ; refusal or carry
                 ; result
  pop ix         ; restore caller IX
  ret            ; ordinary return

; Validate the context's own extent,
; then establish its root and current
; head. Begin owns no earlier resident.

supBegin:
  push ix        ; retain caller IX
  push hl        ; hold context pointer
  pop ix         ; context base
  ld bc,SUP_SIZE    ; whole context
                    ; extent
  add hl,bc      ; exclusive context end
  jr c,supFail   ; reject or propagate
  ld e,(ix+SUP_LIM)
  ld d,(ix+SUP_LIM+1)

; ADD's no-wrap path already clears C.

  sbc hl,de      ; compare protected end
  jr c,.fits     ; inside protected area
  jr nz,supFail  ; outside or stale
                 ; token

.fits:
  ld bc,RES_TOP*256+TN_RES
  call TEC_SVC   ; existing ROM
                 ; mechanism
  jr c,supFail   ; reject or propagate
  ld (ix+SUP_ROOT),l
  ld (ix+SUP_ROOT+1),h
  jp supStore    ; publish and return

; Load under the context's bound. Even
; a failed INIT can retain pages: store
; the actual returned top on both paths.
; Return A/carry and DE's load details.

supLoad:
  push ix        ; retain caller IX
  push hl        ; hold context pointer
  pop ix         ; restore caller IX
  call supCheck  ; check ownership token
  jr c,supFail   ; reject or propagate
  ld b,0         ; save vectors
  call supVecs   ; retain program RST
                 ; 1..6
  push ix        ; ROM may change IX
  ld l,(ix+SUP_LIM)
  ld h,(ix+SUP_LIM+1)
  ld bc,RES_LOAD*256+TN_RES
  call TEC_SVC   ; existing ROM
                 ; mechanism
  pop ix         ; recover context
  jr supDone     ; common result
                 ; handling

; Pop only this context's newest child.
; Refuse at the root or after an
; uncoordinated head/generation change.

supPop:
  push ix        ; retain caller IX
  push hl        ; hold context pointer
  pop ix         ; restore caller IX
  call supCheck  ; check ownership token
  jr c,supFail   ; reject or propagate
  ld a,(ix+SUP_ROOT)
  cp l           ; compare low byte
  jr nz,.child   ; a child is present
  ld a,(ix+SUP_ROOT+1)
  cp h           ; compare high byte
  jr z,supFail   ; root cannot be popped

.child:
  ld b,0         ; save vectors
  call supVecs   ; retain target RST
                 ; 1..6
  push ix        ; retain caller IX
  ld bc,RES_UNLD*256+TN_RES
  call TEC_SVC   ; existing ROM
                 ; mechanism
  pop ix         ; restore caller IX

; Restore program vectors even on a
; retained allocation or a refusal.
; Then publish the observed ownership.

supDone:
  push bc        ; observed generation
  ld b,1         ; restore vectors
  call supVecs   ; retain target RST
                 ; 1..6
  pop bc         ; recover generation
  jp supStore    ; publish and return

; Query preserves IX. Keep the load's
; source FCB in DE while checking both
; parts of the context's current token.

supCheck:
  push de        ; keep source FCB
  ld bc,RES_TOP*256+TN_RES
  call TEC_SVC   ; existing ROM
                 ; mechanism
  pop de         ; recover caller DE
  ret c          ; propagate refusal
  ld a,(ix+SUP_GEN)
  cp b           ; compare generation
  jr nz,.bad     ; head or generation
                 ; stale
  ld a,(ix+SUP_TOP)
  cp l           ; compare low byte
  jr nz,.bad     ; head or generation
                 ; stale
  ld a,(ix+SUP_TOP+1)
  cp h           ; compare high byte
  ret z          ; current token
                 ; accepted

.bad:
  scf            ; refusal or carry
                 ; result
  ret            ; ordinary return

; Publish after vector restoration.
; Keep A/flags and DE, release saved IX.

supStore:
  ld (ix+SUP_TOP),l
  ld (ix+SUP_TOP+1),h
  ld (ix+SUP_GEN),b
  pop ix         ; restore caller IX
  ret            ; ordinary return

; B=0 saves, B=1 restores the 48 bytes
; of program RST 1..6. RST 7 remains
; under the service loader's ownership.
; The caller has interrupts disabled.
; Keep A/flags, DE/HL and IX. Change BC.

supVecs:
  push af        ; retain A and carry
  push de        ; preserve DE
  push hl        ; preserve HL
  ld hl,SUP_VEC  ; context vector offset
  push ix        ; retain caller IX
  pop de         ; recover caller DE
  add hl,de      ; context vector buffer
  ld de,8        ; RST 1 starts at 0008h
  dec b          ; 1 restores, 0 saves
  jr z,.copy     ; restore: buffer to
                 ; RST
  ex de,hl       ; save: RST to buffer

.copy:
  ld bc,48       ; RST 1 through RST 6
  ldir           ; copy exactly six
                 ; slots
  pop hl         ; recover actual top
  pop de         ; recover caller DE
  pop af         ; restore A and carry
  ret            ; ordinary return

%IF typeof MANAGED != "undefined"
%INCLUDE "handoff.inc"
%ENDIF
