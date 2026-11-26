; Transient entry, raw-key dispatcher,
; and CP/M exit.

; CpmWarmBoot

WARMBOOT  EQU   $0000

; CpmBdosVector

BDOSVEC   EQU   $0006

; EditorMainCodeStart

MAICODST:

; The private stack ends just below the
; BDOS address and may overwrite the
; CCP, so every exit after the stack
; switch is a warm boot. A TPA too small
; for the minimum arena returns to the
; CCP before editor workspace is used.
;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX,IY
; EditorEntry

ENTRY:
  ld hl,(BDOSVEC)
  ld de,MINTOP
  or a
  sbc hl,de
  jr c,ENTMEM
  ld sp,(BDOSVEC)
  ld hl,(BDOSVEC)
  ld de,STASIZ
  sbc hl,de
  call DOCSETLI
  call RSTIN     ; TED's RST vectors,
                 ; before any code that
                 ; uses them.
  call RUN
  jp WARMBOOT

; EditorEntryMemory

ENTMEM:
  ld de,ERRPRE
  call ENTTEX
  ld de,MEMTEX

; Send the text at DE straight to the
; console without reading or writing
; editor workspace on this failure path,
; including the shadow-screen flag.
; EditorEntryText

ENTTEX:
  ld a,(de)
  cp '$'
  ret z
  inc de
  push de
  ld e,a
  ld c,6
  call CALLBDOS
  pop de
  jr ENTTEX

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL,IX,IY
; EditorRun

RUN:
  call SELSCR
  call STARTUP
  jp c,RUNERROR
  call RENDER

; EditorMainLoop

MAINLOOP:
  call READBYTE
  cp 17
  jp z,COMQUI
  push af
  ld a,(FLAGS)
  and $FD
  ld (FLAGS),a
  ld hl,STATUS
  ld a,(hl)
  cp STAHLP      ; A help page goes at
                 ; the next key, and F1
                 ; shows the one after.
  jr c,MAINHL
  ld (hl),STAREA
  jr MAINKE

; No page shown: F1 starts at the
; first.

MAINHL:
  xor a
  ld (HELPPG),a

MAINKE:
  pop af
  ld hl,SELSHF   ; Shift is read again
  ld (hl),0      ; with each key.
  cp 3           ; ^C, ^X and ^V: copy,
  jp z,SELCPY    ; cut and paste.
  cp 24
  jp z,SELCUT
  cp 22
  jp z,SELPST
  cp 25          ; ^Y deletes the line,
  jp z,EDDLN     ; ^L goes to a line.
  cp 12
  jp z,EDGOTO
  cp 16          ; ^P: find previous.
  jp z,SEAPRK
  cp 19
  jr z,COMSAV
  cp 6
  jr z,COMSEA
  cp 14
  jr z,COMSEARE
  cp 18
  jr z,COMREP
  cp 27
  jr z,COMESC
  cp 13
  jr z,COMNEW
  cp 8
  jr z,COMBAC
  cp 127
  jr z,COMDEL
  cp 7           ; ^G deletes as DEL
                 ; does, for a keyboard
                 ; without DEL
  jr z,COMDEL
  cp 9           ; Tab: two spaces, or
  jp z,EDTAB     ; the lines indented.
  cp 32
  jp c,COMUNS
  cp 127
  jp nc,COMUNS

; EditorCommandInsert

COMINS:
  ld e,a
  call SELDEL    ; typing replaces it
  ld a,OPINSERT
  call SESEXE
  jp COMCOM

; EditorCommandNewline

COMNEW:
  call SELDEL
  ld a,OPNEW
  call SESEXE
  jp COMCOM

; EditorCommandBackspace

COMBAC:
  call SELDEL    ; a selection goes
  jp nz,COMCOM   ; instead of a byte
  ld a,OPBAC
  call SESEXE
  jp COMCOM

; EditorCommandDelete

COMDEL:
  call SELDEL
  jr nz,COMCOM
  ld a,OPDELETE
  call SESEXE
  jr COMCOM

; EditorCommandSave

COMSAV:
  call SAVE
  jr COMCOM

; EditorCommandSearch

COMSEA:
  call SELCLR
  call SEABEG
  jr COMCOM

; EditorCommandSearchRepeat

COMSEARE:
  call SELCLR
  ld a,OPFINNEX
  call SESEXE
  jr COMCOM

; EditorCommandReplace

COMREP:
  call SELCLR
  call REPBEG
  jr COMCOM

; EditorCommandEscape

COMESC:
  call REAESCBY
  jp c,SELESC    ; ESC alone
  cp 'O'         ; ESC O, as terminals
                 ; send F1 to F4.
  jr z,COMSS3
  cp '['
  jr nz,COMUNS
  call REAESCBY
  jr c,COMUNS
  cp '0'         ; A digit starts a
                 ; function key's
                 ; ESC [ n ~.
  jr c,COMUNS
  cp '9'+1
  jp c,COMFKEY

; The arrows, as ESC [ or ESC O sends
; them.

COMARR:
  ld e,OPUP
  cp 'A'
  jr z,COMOPE
  ld e,OPDOWN
  cp 'B'
  jr z,COMOPE
  ld e,OPRIGHT
  cp 'C'
  jr z,COMOPE
  ld e,OPLEFT
  cp 'D'
  jr z,COMOPE
  ld e,OPHOME    ; Home and End, as
  cp 'H'         ; ESC [ H and ESC [ F
  jr z,COMOPE
  cp 'Z'         ; ESC [ Z, Shift-Tab:
  jp z,EDOUTD    ; outdent.
  ld e,OPEND
  cp 'F'
  jr nz,COMUNS

; A key's operation in E.

COMOPE:
  call SELBEF
  ld a,e
  call SESEXE
  push af
  call SELAFT
  pop af
  jr COMCOM

; EditorCommandUnsupported

COMUNS:
  call BUFBOU

; EditorCommandComplete

COMCOM:
  jr nc,COMREN
  ld a,7
  call OUTBYT

; EditorCommandRender

COMREN:
  call PRESENT
  jp MAINLOOP

; ESC O: F1 is help and F3 open. An
; arrow in this form moves as usual.

COMSS3:
  call REAESCBY
  jr c,COMUNS
  cp 'P'
  jr z,COMHLP
  cp 'R'
  jp z,COMOPN
  jr COMARR

; F1: the next help page on the status
; row, and after the last none. Each
; page's code is nine past the one
; before.

COMHLP:
  ld hl,HELPPG
  ld a,(hl)
  or a
  jr nz,HLPNXT
  ld a,STAHLP-9  ; Before the first.

HLPNXT:
  add a,9
  cp STAHLP+90   ; Past the tenth.
  jr c,HLPSHO
  xor a

HLPSHO:
  ld (hl),a
  ld (STATUS),a
  jr COMREN

; EditorCommandQuit

COMQUI:
  ld a,(FLAGS)
  and FLADIR
  jr z,COMEXI
  ld a,(FLAGS)
  and FLACONQU
  jr nz,COMEXI
  ld a,(FLAGS)
  or FLACONQU
  ld (FLAGS),a
  ld a,STADIS
  ld (STATUS),a
  call PRESENT
  jp MAINLOOP

; EditorCommandExit

COMEXI:
  call SESWRI

; Callable exit suffix. COMEXI writes
; the session before entering here.
; Turns shadow output off, resets the
; scroll region and attributes, clears
; the display and homes the cursor.
; Takes no register inputs; needs BDOS
; console output and valid editor state.
; Returns A = '$', DE at CLEHOM's '$',
; Z set, C, S, P/V, H clear; N set.
; Preserves IX, IY; balances the stack.
; Changes BC, HL and TRMSHA (to zero).
; Does not write the session or chain.

COMEX1:
  call TRMOFF
  ld de,CLEHOM
  jp OUTTEX

; EditorRunError

RUNERROR:
  push af
  ld de,$FF00
  ld c,108
  call CALLBDOS
  ld de,ERRPRE
  call OUTTEX
  pop af
  push af
  rrca
  rrca
  rrca
  rrca
  call PRIHEXNI
  pop af
  call PRIHEXNI

; The line's end, with a bad byte's
; place before it. LOAWHR is in the
; start-up overlay, still there here.

  ld de,LOAWHR
  jp OUTTEX

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorReadByte

READBYTE:
  call TRMFLU

; EditorReadByteLoop

REABYTLO:
  ld de,$00FF
  ld c,6
  call CALLBDOS
  or a
  jr z,REABYTLO
  ret

;@ROUTINE out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorReadEscapeByte

REAESCBY:
  ld hl,256
  ld (SCRATCHA),hl

; EditorReadEscapeLoop

REAESCLO:
  ld de,$00FF
  ld c,6
  call CALLBDOS
  or a
  ret nz
  ld hl,(SCRATCHA)
  dec hl
  ld (SCRATCHA),hl
  ld a,h
  or l
  jr nz,REAESCLO
  scf
  ret

;@ROUTINE in A out A,carry,zero clobbers sign,parity,halfCarry,BC,DE,HL
; EditorPrintHexNibble

PRIHEXNI:
  and $0F
  add a,'0'
  cp '9'+1
  jp c,OUTBYT
  add a,7
  jp OUTBYT

; EditorMainCodeEnd

MAICODEN:
