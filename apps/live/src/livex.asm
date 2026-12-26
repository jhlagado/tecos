; LIVEX.COM: write a project's source.
; The loader at 0100h moves the body to
; the top of memory. The body starts at
; 0200h. A list of the words to adjust
; follows it, ended by 0000h.

          ORG   $0100
DISK      EQU   0
SAVE      EQU   0
LIVEX     EQU   1
EDITOR    EQU   0
  ld hl,(6)      ; BDOS jump target
  ld a,h         ; last full page
  sub PAGES
  jr c,shortRam
  cp MINBASE     ; work above 0100h
  jr c,shortRam
  ld h,a
  ld l,0
  ld (go+1),hl   ; new entry point
  sub 2          ; assembled at 0200h
  ld c,a
  ld hl,BodyEnd

; Adjust each listed high byte before
; the copy overwrites the list. Use no
; calls or stack until the body runs.

fixNext:
  ld e,(hl)      ; address in low copy
  inc hl
  ld d,(hl)
  inc hl
  ld a,d
  or a
  jr z,moveBody
  ld a,(de)
  add a,c
  ld (de),a
  jr fixNext

moveBody:
  ld hl,(go+1)
  ld bc,SIZE-1
  add hl,bc
  ex de,hl
  ld hl,BodyEnd-1
  inc bc
  lddr           ; safe if overlapping

go:
  jp 0           ; patched above

shortRam:
  ld de,shortMsg
  ld c,9
  call 5
  jp 0

shortMsg: DB    "Not enough RAM$"
          ALIGN 256

Hdr:
  ld sp,StackTop
  xor a
  ld (ToFile),a
  call main
  jp 0           ; warm boot
%INCLUDE "lxmain.asm"
%INCLUDE "lxnotes.asm"
%INCLUDE "lxproj.asm"
%INCLUDE "files.asm"
%INCLUDE "lxtbg.asm"
%INCLUDE "lximp.asm"
%INCLUDE "cache.asm"
%INCLUDE "list.asm"
%INCLUDE "lxasm.asm"
%INCLUDE "forms.asm"
%INCLUDE "work.asm"
%INCLUDE "txwork.asm"

BodyEnd:
SIZE      EQU   BodyEnd-Hdr
PAGES     EQU   high(SIZE+255)

; The pages the body's work needs below
; the entry, and page 0.

MINBASE   EQU   1+high(Hdr-WkBase+255)
