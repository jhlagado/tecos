; Entry, page zero and the key loop.
;
; At each COM launch the body takes over
; page zero's BDOS vector and the
; restart vector, loads the program and
; its labels, and reads LCD keys until
; Q.

; The program's BDOS entry.

BDOSV     EQU   $0005

; The breakpoint vector, RST 30h.

VECTOR    EQU   $0030

; RST 30h.

RSTOP     EQU   $F7

; Where the program loads.

TPA       EQU   $0100

; The default FCB.

DEFFCB    EQU   $005C

; The second default FCB.

DEFFCB2   EQU   $006C

; The command tail.

DEFTAIL   EQU   $0080

; The CCP has loaded the image. Reserve
; a three-byte BDOS jump below the
; lowest service. Its address is the
; guest's memory ceiling and initial
; stack top. A stack gap separates the
; return word from the last loaded
; record.

tdbBody:

; All entry paths bound the exclusive
; end at SESSION-256 before loading.
; The guest jump occupies the final
; three bytes of that stack page.

  ld hl,SESSION-3
  ld (BDOSV+1),hl
  ld (hl),$C3
  inc hl
  ld de,tdbFilt
  call stDE

; The loader sets the vector here.

  ld hl,VECTOR   ; Keep the vector's
                 ; three bytes.
  ld de,OVector  ; For Q.
  call copy3     ; Copied.
  ld a,$C3       ; The vector jumps to
                 ; the handler.

; The loader sets the vector here.

  ld (VECTOR),a  ; JP
  ld hl,tdbBrk   ; tdbBrk.

; The loader sets the vector here.

  ld (VECTOR+1),hl

; The launch's image, its labels and the
; first stop.

tdbOnce:

; Reclaim the raw COM reader only
; after all launch paths converge.

  ld de,HsN
  ld b,1+HSIZE
  call zFill
  ld de,CdLine
  ld b,RunSize
  call fill
  ld a,(StopTag)
  cp 'R'
  jr nz,.fresh
  call stopLoad
  jr .project

.fresh:
  call ldImage   ; image in RAM

.project:
  call openLive
  call codePick

.show:
  call showStop  ; Show where it stands.
  ld hl,PairStat
  ld a,(hl)
  ld (hl),0
  cp 20
  jr nz,.normal

; Disk results already occupy MsgBuf.

  ld (MsgN),a
  jr liveHint

.normal:
  call say
  ISTR "DEBUG  E Edit"
  call say
  ISTR " S Save"
  ld a,(PairMod)
  or a
  jr z,liveHint
  ld a,'*'
  ld (MsgBuf+5),a

liveHint:
  call ttlShow

; Read and run commands until Q.

cmdLoop:
  ld sp,TdbStk   ; A fresh stack each
                 ; time.

; Read one key and run its command. A
; key while the hint shows first
; restores the view, then acts. Every
; command returns to the key loop,
; cmdLoop.

lcdKey:
  call keyNext
  ld l,a
  ld h,c
  ld (KeyNow),hl    ; And KeyMods.
  ld hl,(TtlLeft)
  ld a,h
  or l
  jr z,.find0
  ld hl,0
  ld (TtlLeft),hl
  call lcdStop   ; The hint goes.

.find0:
  ld hl,cmdLoop
  push hl
  ld bc,(KeyNow)    ; C the key, B its
                    ; modifiers.

; keyScan returns keys from 3 up.
; The first four all use viewNav,
; with any modifiers and no wait.

  ld a,c
  cp K_RIGHT+1
  jr nc,.other
  ld hl,viewNav
  ld e,a         ; bit 6 clear
  jr .live

.other:
  cp K_1         ; keep pan on F1
  jr z,.lookup
  cp K_F         ; keep pan on Esc
  jr z,.lookup
  xor a
  ld (CdHoff),a

.lookup:
  ld hl,KeyTab

.find:
  ld a,(hl)
  inc hl
  cp KNONE
  jr z,goView
  bit 7,a
  jr z,.key
  ld e,a         ; The modifier for the
                 ; following keys.
  jr .find

.key:
  cp c
  jr nz,.next
  ld a,e
  and 7
  cp KANY
  jr z,.found
  cp b
  jr nz,.next

.found:
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  bit 5,e
  jr z,.wait

.live:
  call whyA
  ret nz         ; The key needs a
                 ; program that has not
                 ; ended.

.wait:
  bit 6,e
  jr z,.go
  push hl
  call keyFree   ; The guest must not
                 ; inherit a held
                 ; function key.
  pop hl

.go:
  jp (hl)

.next:
  inc hl
  inc hl
  jr .find

; View letters select a view directly.

goView:
  ld a,c         ; The key.
  ld hl,VwKeys
  ld bc,NVIEW
  cpir
  ret nz
  ld a,NVIEW-1
  sub c
  call vwNo
  ret z          ; No labels: no Labels
                 ; or Source.
  jp viewSet

VwKeys:   DB    K_C,K_R,K_N,K_K,K_M,K_T

viewPc:
  ld a,(LcdView)
  cp V_MEM
  jr z,.mem
  cp V_REGS
  jr z,.reg
  or a
  ret nz
  call hsPush
  call cdAtPc
  jr .show

.reg:
  call hsPush
  xor a
  ld (RegSel),a

.show:
  jp lcdStop

.mem:
  xor a
  call regVal
  ex de,hl
  jp memPush

; Restore the LCD and vectors before
; returning or warm booting.

cmdQ:
  ld a,'Q'       ; end session
  jr liveExit

liveNext:
  call saveLive
  jp c,lcdStop
  call editPick
  call stopSave
  ld a,'N'       ; next tool

liveExit:
  push af
  call cgFree
  call quitVec
  pop af
  jp liveBack

quitVec:
  ld hl,OVector  ; The restart vector's
                 ; bytes.

; The loader sets the vector here.

  ld de,VECTOR   ; Back where they were.
  call copy3     ; Restored.
  call unBoot    ; The warm-boot entry.

; The BDOS vector.

  ld hl,(RealBd)

; Restored.

  ld (BDOSV+1),hl
  ret
