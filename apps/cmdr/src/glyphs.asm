; CGRAM, through the ports as LIVE does
; it. Save its 64 bytes in either entry
; direction: after a discarded read,
; each byte goes to the address the
; controller reports. Carry: busy or
; stalled.

cgSave:
  ld d,$40
  call cgAddr
  in a,(LCDDAT)  ; prime the register
  ld d,0         ; the discarded one
  ld b,64

.save:
  call cgWait
  ret c

.addr:
  in a,(LCDCMD)
  and 63
  cp d           ; AC may lag busy
  jr nz,.read
  dec e
  jr nz,.addr
  scf
  ret

.read:
  ld d,a
  ld hl,CgBuf
  add a,l
  ld l,a
  jr nc,.in
  inc h

.in:
  in a,(LCDDAT)
  ld (hl),a
  djnz .save
  or a
  ret

; Slots 2, 4 and 6 hold the mark,
; hollow triangle and filled triangle.

cgPut:
  rst isTerm
  ret nz         ; not on the terminal
  ld d,$50
  ld hl,Glyphs

.glyph:
  ld bc,8*256+LCDDAT

.row:
  call cgAddr
  inc d
  outi
  jr nz,.row
  ld a,d
  add a,8        ; skip the next slot
  ld d,a
  jp p,.glyph
  jr cgDone

; The saved 64 bytes back.

cgFree:
  ld hl,CgBuf
  ld d,$40
  ld bc,64*256+LCDDAT

; B bytes from HL to CGRAM from D, on
; the LCD only.

cgSlots:
  rst isTerm
  ret nz

cgWrite:
  call cgAddr
  inc d
  outi
  jr nz,cgWrite

cgDone:
  ld d,$80       ; display RAM again

; Command D once the controller is
; ready. Carry: still busy.

cgAddr:
  call cgWait
  ld a,d
  out (LCDCMD),a

cgWait:
  ld e,0

.wait:
  in a,(LCDCMD)
  rlca
  ret nc
  dec e
  jr nz,.wait
  ret

Glyphs:   DB    0,0,24,28,24,0,0,0
  DB 16,24,20,18,20,24,16,0
  DB 16,24,28,30,28,24,16,0

KeyTab:   DB    SPACE
  DW markKey
  DB TAB
  DW tabKey
  DB KLEFT
  DW leftKey
  DB KRIGHT
  DW rightKey
  DB KSUP
  DW shUpKey
  DB KSDN
  DW shDnKey
  DB ESC
  DW escKey
  DB KVIEW
  DW f3Key
  DB KEDIT
  DW f3Key
  DB KREN
  DW renKey
  DB KCOPY
  DW copyKey
  DB KMOVE
  DW copyKey
  DB KDEL
  DW delKey
  DB KVOL
  DW volKey
  DB KINFO
  DW infoKey
  DB KQUIT
  DW quitKey
  DB CR
  DW runKey
MoveTab:  DB    KUP
  DW upKey
  DB KDOWN
  DW downKey
  DB KPGUP
  DW pgUpKey
  DB KPGDN
  DW pgDnKey
  DB KHOME
  DW homeKey
  DB KEND
  DW endKey
  DB 0
  DW noKey

Sig:      DB    "TNA"
Notes:    DB    "Readin",'g'+80h
  DB "No file",'s'+80h
  DB "Read erro",'r'+80h
SameMsg:  DB    "Unchange",'d'+80h
  DB "Cancelle",'d'+80h
  DB "Not save",'d'+80h
  DB "Low memor",'y'+80h
  DB "Not tex",'t'+80h
  DB "Change",'d'+80h
  DB "No driv",'e'+80h
  DB "Not mappe",'d'+80h
