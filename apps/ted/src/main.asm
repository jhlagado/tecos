; Transient entry, raw-key dispatcher,
; and CP/M exit.

; CpmWarmBoot

WARMBOOT  EQU   $0000

; CpmBdosVector

BDOSVEC   EQU   $0006

; EditorMainCodeStart

maiCodSt:

; The private stack ends just below the
; BDOS address and may overwrite the
; CCP, so every exit after the stack
; switch is a warm boot. A TPA too small
; for the minimum arena returns to the
; CCP before editor workspace is used.
; The RAM past the image is cleared
; next, before anything reads it. No
; RST is used before rstIn sets the
; slots.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX,IY
; EditorEntry

entry:
  ld hl,(BDOSVEC)
  ld de,MINTOP
  or a
  sbc hl,de
  jr c,.mem

; Every byte from the image's end to the
; text starts at 0: the workspace and
; each variable kept out of the image.

  ld hl,imgEnd
  ld de,imgEnd+1
  ld bc,CLRLEN
  ld (hl),0
  ldir
  ld sp,(BDOSVEC)
  call rstIn     ; TED's RST vectors,
                 ; before any code that
                 ; uses them.
  call run
  jp WARMBOOT

; EditorEntryMemory

.mem:
  ld de,ErrPre
  call entTex
  ld de,MemTex

; Send the text at DE straight to the
; console without reading or writing
; editor workspace on this failure path,
; including the shadow-screen flag.
; EditorEntryText

entTex:
  ld a,(de)
  cp '$'
  ret z
  inc de
  push de
  ld e,a
  ld c,6
  call callBdos
  pop de
  jr entTex

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX,IY
; EditorRun

run:
  call selScr
  call staRtup
  jp c,runError
  call stRoom
  call render

; EditorMainLoop

mainLoop:
  call readByte
  cp 17
  jp z,comQui
  ld hl,SelShf   ; Shift is read again
  ld (hl),0      ; with each key.
  cp 3           ; ^C, ^X and ^V: copy,
  jp z,selCpy    ; cut and paste.
  cp 24
  jp z,selCut
  cp 22
  jp z,selPst
  cp 25          ; ^Y deletes the line,
  jp z,edDln     ; ^L goes to a line.
  cp 12
  jp z,edGoto
  cp 19
  jr z,comSav
  cp 6
  jr z,comSea
  cp 18
  jr z,comRep
  cp 27
  jr z,comEsc
  cp 13
  jr z,comNew
  cp 8
  jr z,comBac
  cp 127
  jr z,comDel
  cp 9           ; Tab: two spaces, or
  jp z,edTab     ; the lines indented.
  cp 32
  jp c,comUns
  cp 127
  jp nc,comUns

; EditorCommandInsert

comIns:
  ld e,a
  call selDel    ; typing replaces it
  ld a,OPINSERT
  call sesExe
  jp comCom

; EditorCommandNewline

comNew:
  call selDel
  ld a,OPNEW
  call sesExe
  jp comCom

; EditorCommandBackspace

comBac:
  call selDel    ; a selection goes
  jp nz,comCom   ; instead of a byte
  ld a,OPBAC
  call sesExe
  jp comCom

; EditorCommandDelete

comDel:
  call selDel
  jr nz,comCom
  ld a,OPDELETE
  call sesExe
  jr comCom

; EditorCommandSave

comSav:
  call save
  jr comCom

; EditorCommandSearch

comSea:
  call selClr
  call seaBeg
  jr comCom

; EditorCommandSearchRepeat

comSeaRe:
  call selClr
  ld a,OPFINNEX
  call sesExe
  jr comCom

; EditorCommandReplace

comRep:
  call selClr
  call repBeg
  jr comCom

; EditorCommandEscape

comEsc:
  call reaEscBy
  jp c,selEsc    ; ESC alone
  cp 'O'         ; ESC O, as terminals
                 ; send F1 to F4.
  jr z,comSs3
  cp '['
  jr nz,comUns
  call reaEscBy
  jr c,comUns
  cp '0'         ; A digit starts a
                 ; function key's
                 ; ESC [ n ~.
  jr c,comUns
  cp '9'+1
  jp c,comFkey

; The arrows, as ESC [ or ESC O sends
; them.

comArr:
  ld e,OPUP
  cp 'A'
  jr z,comOpe
  ld e,OPDOWN
  cp 'B'
  jr z,comOpe
  ld e,OPRIGHT
  cp 'C'
  jr z,comOpe
  ld e,OPLEFT
  cp 'D'
  jr z,comOpe
  ld e,OPHOME    ; Home and End, as
  cp 'H'         ; ESC [ H and ESC [ F
  jr z,comOpe
  cp 'Z'         ; ESC [ Z, Shift-Tab:
  jp z,edOutd    ; outdent.
  ld e,OPEND
  cp 'F'
  jr nz,comUns

; A key's operation in E.

comOpe:
  call selBef
  ld a,e
  call sesExe
  push af
  call selAft
  pop af
  jr comCom

; EditorCommandUnsupported

comUns:
  call bufBou

; EditorCommandComplete

comCom:
  jr nc,comRen
  ld a,7
  call outByt

; EditorCommandRender

comRen:
  call present
  jp mainLoop

; ESC O: F1 is help and F3 open. An
; arrow in this form moves as usual.

comSs3:
  call reaEscBy
  jr c,comUns
  cp 'P'
  jp z,comHelp
  cp 'R'
  jp z,comOpn
  jr comArr

; F1 borrows the shadow screen. HelpPg
; is the first visible command row.

comHelp:
  xor a

.draw:
  ld (HelpPg),a
  call trmCls
  ld a,(HelpPg)
  ld b,a
  ld hl,HelpText
  or a
  jr z,.first

.skip:
  ld a,(hl)
  inc hl
  or a
  jr nz,.skip
  djnz .skip

.first:
  ld b,0

.row:
  ld a,(hl)
  or a
  jr z,.footer
  ld a,b
  push bc
  push hl
  call trmAt0
  ld hl,0
  ld (RenCou),hl
  pop de
  call staTex
  inc de
  ex de,hl
  pop bc
  inc b
  ld a,(TexRows)
  cp b
  jr nz,.row

.footer:
  push hl
  ld de,HelpBack
  call staBeg
  call trmFlu

.key:
  call readByte
  cp 27
  jr nz,.key
  call escDrain
  jr c,.close
  cp 'P'
  jr z,.close
  ld b,1
  cp 'A'
  jr z,.up
  cp 'B'
  jr z,.down
  cp 'D'
  jr z,.pageUp
  cp 'C'
  jr nz,.key
  ld a,(TexRows)
  ld b,a

.down:
  pop hl
  push hl
  ld a,(hl)
  or a
  jr z,.key
  ld a,(TexRows)
  ld c,a
  ld a,20        ; Number of help rows.
  sub c
  ld c,a
  ld a,(HelpPg)
  add a,b
  cp c
  jr c,.redraw
  ld a,c
  jr .redraw

.pageUp:
  ld a,(TexRows)
  ld b,a

.up:
  ld a,(HelpPg)
  sub b
  jr nc,.redraw
  xor a

.redraw:
  pop hl
  jp .draw

.close:
  pop hl
  call render
  jp mainLoop

; EditorCommandQuit

comQui:
  ld hl,Flags
  bit 0,(hl)     ; Dirty document?
  jr z,.exi
  ld a,STADIS
  ld (Status),a
  call present
  call trmFlu

.drain:
  ld de,$00FF
  ld c,6
  call callBdos
  or a
  jr nz,.drain

.ask:
  call readByte
  cp 27
  jr z,.esc
  and $DF        ; Accept either case.
  cp 'N'
  jr z,.exi
  cp 'Y'
  jr nz,.ask
  call keySav    ; Continues only
  jr .exi        ; after a good save.

.esc:
  call escDrain
  jr nc,.ask

.stay:
  ld a,STAREA
  ld (Status),a
  jp comRen

; EditorCommandExit

.exi:
  call sesWri

; Callable exit suffix. comExi writes
; the session before entering here.
; Turns shadow output off, resets the
; scroll region and attributes, clears
; the display and homes the cursor.
; Takes no register inputs; needs BDOS
; console output and valid editor state.
; Returns A = '$', DE at CleHom's '$',
; Z set, C, S, P/V, H clear; N set.
; Preserves IX, IY; balances the stack.
; Changes BC, HL and TrmSha (to zero).
; Does not write the session or chain.

comEx1:
  call trmOff
  ld de,CleHom
  jp outTex

; EditorRunError

runError:
  push af
  ld de,$FF00
  ld c,108
  call callBdos
  ld de,ErrPre
  call outTex
  pop af
  push af
  rrca
  rrca
  rrca
  rrca
  call priHexNi
  pop af
  call priHexNi

; The line's end, with a bad byte's
; place before it. LoaWhr is in the
; start-up overlay, still there here.

  ld de,LoaWhr
  jp outTex

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorReadByte

readByte:
  call trmFlu

; EditorReadByteLoop

reaBytLo:
  ld de,$00FF
  ld c,6
  call callBdos
  or a
  jr z,reaBytLo
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorReadEscapeByte

reaEscBy:
  ld hl,256
  ld (ScratchA),hl

; EditorReadEscapeLoop

.escLo:
  ld de,$00FF
  ld c,6
  call callBdos
  or a
  ret nz
  ld hl,(ScratchA)
  dec hl
  ld (ScratchA),hl
  ld a,h
  or l
  jr nz,.escLo
  scf
  ret

; Read an escape sequence to its final
; byte. A lone Escape returns carry.
; CSI 11~ returns P, like SS3 P.

escDrain:
  call reaEscBy
  ret c
  cp 27
  jr z,escDrain
  cp '['
  jr z,.csi
  cp 'O'
  jr z,.tail
  jr .done

.csi:
  call reaEscBy
  jr c,.done
  cp '1'
  jr nz,.final
  call reaEscBy
  jr c,.done
  cp '1'
  jr nz,.final
  call reaEscBy
  jr c,.done
  cp '~'
  jr nz,.final
  ld a,'P'
  ret

.tail:
  call reaEscBy
  jr c,.done

.final:
  cp $40
  jr c,.tail
  cp $7F
  jr nc,.tail

.done:
  or a
  ret

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorPrintHexNibble

priHexNi:
  call hexDig
  jp outByt

; A's low four bits as a hex digit.
;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry

hexDig:
  and $0F
  add a,'0'
  cp '9'+1
  ret c
  add a,7
  ret

; EditorMainCodeEnd

maiCodEn:
