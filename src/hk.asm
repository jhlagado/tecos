; Dirty lines keep their first-dirty order. A frozen round contains cache
; line numbers; deleting a line invalidates its old round entry before the
; line can be reused. New arrivals join the next round.

HKADD:
  push af
  push de
  ld e,a
  ld hl,HKQ
  ld a,(HKCNT)
  ld b,a
  or a
  jr z,HKAPP
HKA1:
  ld a,(hl)
  cp e
  jr z,HKAEND
  inc hl
  djnz HKA1
HKAPP:
  ld (hl),e
  ld hl,HKCNT
  inc (hl)
HKAEND:
  pop de
  pop af
  ret

HKDEL:
  push af
  push de
  ld e,a
  ld a,(HKCNT)
  or a
  jr z,HKDEND
  ld b,a
  ld hl,HKQ
HKD1:
  ld a,(hl)
  cp e
  jr z,HKFOUND
  inc hl
  djnz HKD1
  jr HKDEND
HKFOUND:
  dec b
  jr z,HKDEC
HKSHIFT:
  inc hl
  ld a,(hl)
  dec hl
  ld (hl),a
  inc hl
  djnz HKSHIFT

; A marker follows its line out of the
; queue: a pending CPEND of L+1 becomes
; 0 and a held CANY of L+2 becomes 1, so
; a reused slot carries no hold.
HKDEC:
  ld a,e
  inc a          ; L+1, pending form
  ld hl,CPEND
  cp (hl)
  jr nz,HKDA
  ld (hl),0      ; pending line gone
HKDA:
  inc a          ; L+2, held form
  ld hl,CANY
  cp (hl)
  jr nz,HKDB
  ld (hl),1      ; still held behind
HKDB:
  ld hl,HKCNT
  dec (hl)
  jr nz,HKINVAL
  xor a
  ld (CANY),a
  ld (CPEND),a
HKINVAL:
  ld a,(HKRLEN)
  or a
  jr z,HKDEND
  ld b,a
  ld hl,HKROUND
HKDI:
  ld a,(hl)
  cp e
  jr nz,HKDIN
  ld (hl),$FF
HKDIN:
  inc hl
  djnz HKDI
HKDEND:
  pop de
  pop af
  ret

; Try one eligible line. A failed line stays queued; the frozen round is
; nevertheless advanced, so it cannot starve other work or be postponed
; indefinitely by new arrivals. Caller provides maskable/bank exclusion.
; While HKERR is zero, held lines are passed over: CANY = L+2, the logged
; drive's line still filling, and CPEND = L+1, another drive's pending
; line. The round is renewed at most once, so a round of held lines writes
; nothing. During a failure episode the hold is off.

HKONE:
  ld a,(HKCNT)
  or a
  ret z
  ld c,1         ; one renewal left
HKPICK:
  call hkNext    ; keeps BC
  jr nc,HKNEW
  ld b,a         ; B = line
  ld a,(HKERR)
  or a
  ld a,b
  jp nz,CWRITE   ; episode: no hold
  inc a          ; L+1
  ld hl,CPEND
  cp (hl)
  jr z,HKPICK    ; pending, pass over
  inc a          ; L+2
  ld hl,CANY
  cp (hl)
  jr z,HKPICK    ; filling, pass over
  ld a,b
  jp CWRITE
HKNEW:
  dec c
  ret nz         ; renewed once already
  call HKRESET   ; begin another round
  jr HKPICK

; Carry gives the next line in A.
; Skip deleted entries. Only HKONE may
; renew the round. Keep BC for CFLUSH.

hkNext:
  ld hl,HKRPOS
  ld a,(hl)
  inc hl         ; HKRLEN
  cp (hl)
  ret nc
  dec hl
  inc (hl)
  ld e,a
  ld d,0
  ld hl,HKROUND
  add hl,de
  ld a,(hl)
  cp $FF
  jr z,hkNext
  ret            ; live line below FFh

; Snapshot current first-dirty order for a bounded complete pass. The
; caller excludes a directory line when its data prerequisites are pending.
HKRESET:
  xor a
  ld (HKRPOS),a
  ld a,(HKCNT)
  ld (HKRLEN),a
  or a
  ret z
  ld c,a
  ld b,0
  ld hl,HKQ
  ld de,HKROUND
  ldir
  xor a
  ret

; Mark public nesting before service. Explicit private safe points share
; the worker without pretending that the BDOS is generally reentrant.
HKENTER:
  push af
  ld a,(HKDEP)
  inc a
  ld (HKDEP),a
  dec a
  jr z,HKCHECK
HKNOACT:
  pop af
  ret

HKPOINT:
  push af

; With no failure episode open, an
; empty queue or one held line leaves
; nothing for HKONE to write, so entry
; service is skipped. HKPOINT shares
; this test. It uses no more of the
; caller's stack than the PUSH AF: HL
; waits in HKSP, which HKWORK sets
; after it and HKBENTER uses only after
; HKENTER returns.
HKCHECK:
  ld a,(HKBUSY)
  or a
  jr nz,HKNOACT
  ld a,(HKERR)
  or a
  jr nz,HKDO     ; episode: retry
  ld a,(HKCNT)
  or a
  jr z,HKNOACT   ; nothing queued
  dec a
  jr nz,HKDO     ; two or more
  ld (HKSP),hl   ; HL off the stack
  ld a,(HKQ)
  inc a          ; L+1
  ld hl,CPEND
  cp (hl)
  jr z,HKCHH     ; pending
  inc a          ; L+2
  ld hl,CANY
  cp (hl)        ; Z: filling
HKCHH:
  ld hl,(HKSP)
  jr z,HKNOACT   ; the one line held
HKDO:
  ld a,1
  jr HKWORK

HKLEAVE:
  push af
  ld a,(HKDEP)
  or a
  jr z,HKNOACT
  dec a
  ld (HKDEP),a
  jr HKNOACT

HKREPORT:
  push af
  ld a,(HKERR)
  or a
  jr z,HKNOACT
  ld a,(HKBUSY)
  or a
  jr nz,HKNOACT
  xor a          ; report without writing

HKWORK:
  ld (HKSP),sp
  ld sp,HKSTKT
  push bc
  push de
  push hl
  push ix
  push iy
  push af
  ld a,1
  ld (HKBUSY),a
  call CDI
  pop af
  or a
  call nz,HKONE
  call CEI
  call HKNOTICE
  xor a
  ld (HKBUSY),a
  pop iy
  pop ix
  pop hl
  pop de
  pop bc
  ld sp,(HKSP)
  pop af
  ret

; Report one pending warning per failure episode, then acknowledge a
; recovered retry. These messages describe cache writes, not file closure
; or browser persistence. Silent returned-error mode defers the notice.
; Console callbacks return normally and retain the logical caller's BDOS
; reentry restriction even though this worker owns the physical stack.
; No public API return registers are borrowed.
HKNOTICE:
  ld a,(ERRMODE)
  inc a
  ret z
  ld a,(HKERR)
  or a
  ret z
  ld a,(HKCNT)
  or a
  jr z,HKNOK
  ld a,(HKERR)
  dec a
  ret nz
  ld a,2
  ld (HKERR),a
  ld hl,CWMSG
  jp PUTS
HKNOK:
  ld a,(HKERR)
  dec a
  ld hl,HKERRMSG
  jr z,HKNCLR
  ld hl,HKOKMSG
HKNCLR:
  xor a
  ld (HKERR),a
  jp PUTS

; The outer hardware/BIOS handler used the original return slot. Restore
; its PC without borrowing result registers or adding a handler stack word.
HKAPIRET:
  call HKLEAVE
  push hl
  ld hl,(APIRTPC)
  ex (sp),hl
  ret

; Nested BIOS entries tail-enter their original handler under the existing
; logical operation. An outer entry replaces its caller return with HKAPIRET.
; HKSP is scratch only after entry service has returned and before handler
; dispatch; this short setup makes no callback or internal service point.
HKBENTER:
  push af
  ld a,(HKDEP)
  or a
  jr nz,HKBINEST
  ld a,(HKBUSY)
  or a
  jr nz,HKBINEST
  pop af
  call HKENTER
  ex (sp),hl
  ld (HKSP),hl
  pop hl
  ex (sp),hl
  ld (APIRTPC),hl
  ld hl,HKAPIRET
  ex (sp),hl
  push hl
  ld hl,(HKSP)
  ex (sp),hl
  ret
HKBINEST:
  pop af
  ret

; Public BIOS entries call HKBENTER
; immediately before their functional
; handlers in bios.asm and console.asm.
