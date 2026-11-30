workInit:
  ld hl,RomSig   ; MON3.1G, 2025.16
  ld de,$0800    ; at ROMSIG
  ld bc,16
  ldir
  ld hl,Defaults    ; the defaults
  ld de,DEFS_AT  ; from 0886h
  ld bc,DEFS_LEN
  ldir
  ld a,(LATCH)
  ld (SYS_MODE),a   ; the latch's copy
  xor a
  call gWork     ; clear graphics workspace
  ld hl,$001B    ; 4800 baud, as MON-3
  ld (BAUD),hl   ; sets it with no RTC
  ld a,r
  ld (RND_SEED),a   ; seeded from R
  ret

; ROMSIG as MON-3 writes it: its name
; and its release.

RomSig: DB "MON3.1G",0
Release: DB "2025.16",0

; MON-3's defaults, 0886h-089Fh: USER_INT and USER_NMI point at a RETI
; and a RETN here, SYS_MODE takes the latch's copy after the move, and
; PROTMODE's two zeros mean no PROTECT.
Defaults:
  DW $4000
  DB $08,0,$20,0,0,0,0,0
  DW $4000,justReti,justRetn
  DB 0,0,0
  DW 0
  DB $FF,0
  DB 0,0,0
DEFS_LEN EQU $-Defaults

justReti:
  reti

justRetn:
  retn

GBUF EQU $0A00   ; 128x64, a bit a pixel
VPORT EQU $0E13  ; the buffer in use
GVAR_END EQU $0E1A  ; the variables' end

gWork:
  ld hl,GBUF
  ld de,GBUF+1
  ld bc,GVAR_END-GBUF-1
  ld (hl),a      ; the first zero
  ldir           ; and the rest
  ld hl,GBUF
  ld (VPORT),hl  ; drawing into GBUF
  ret
