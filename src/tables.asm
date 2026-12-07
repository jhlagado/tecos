; Read-only tables after ABIEND.
; Generated geometry/font and text
; follow. tools/build.mjs uses
; format/font5x7.txt for the current
; font.

ROMDATA:

; Cold boot copies all 17 JP entries to
; RAMBIOS. Warm boot leaves that copy
; and its hooks. Offsets are
; hexadecimal.

BIOSBAS:
  jp COLD        ; 00 cold boot
  jp WBOOTR      ; 03 warm boot
  jp HKBI2     ; 06
  jp HKBI3      ; 09
  jp HKBI4     ; 0C
  jp HKBI5       ; 0F
  jp HKBI6      ; 12
  jp HKBI7     ; 15
  jp HKBI8       ; 18
  jp HKBI9     ; 1B
  jp HKBI10     ; 1E
  jp HKBI11     ; 21
  jp HKBI12     ; 24
  jp HKBI13       ; 27
  jp HKBI14      ; 2A
  jp HKBI15     ; 2D
  jp HKBI16     ; 30

; Keyboard lookups. KBTAILS holds the
; tails after ESC: the arrow keys 3-6
; (up, down, left, right) alone, with
; Shift, with Ctrl and with Fn (Page Up,
; Page Down, Home and End), then Fn with
; digit keys 13h-1Ch (F10, F1-F9), then
; Shift with Tab (back-tab). A
; tail ends at its first byte from 40h
; after the first. KBSPEC has five
; key/plain/shifted triples. KBSHIFT
; indexes 18 characters from 2Ch.

KBTAILS:
  DB "[A[B[D[C"
  DB "[1;2A[1;2B[1;2D[1;2C"
  DB "[A[B[D[C"
  DB "[5~[6~[H[F"
  DB "[21~OPOQOROS"
  DB "[15~[17~[18~[19~[20~"
  DB "[Z"          ; Shift with Tab
KBSPEC: DB $0A,$0D,$0D, $0C,$1B,$1B, $0D,$20,$20, $0E,$27,$22, $3F,$5C,$7C
KBFN:   DB $3E,'}', $11,']', $0E,'`', $3F,'~'
KBSHIFT:
  DB "<_>?)!@#$%^&*( : +"

; LCD initialisation commands and
; row-address commands for caller-valid
; rows 0-3.

LCDSEQ: DB $38,$0C,$06,$01

LCDROWS:
  DB $80,$C0,$94,$D4

; Built-in command records: keyword
; bytes, NUL, then LE handler word. A
; zero at the next keyword ends the
; table. Order is search order. ISCMD
; accepts NUL or SPACE after the
; keyword.

KEYTAB: DB "CD",0
  DW RCMDCD
  DB "DIR",0
  DW CMDDIR
  DB "TYPE",0
  DW CMDTYPE
  DB "ERA",0
  DW CMDERA
  DB "REN",0
  DW CMDREN
  DB "CON",0
  DW CMDCON
  DB "UNLOAD",0
  DW CMDUNL
  DB "CLS",0
  DW cmdCls
  DB 0

; FNTAB: functions 0-40. FCBMAP selects
; FCBSEL before dispatch. Function n
; uses byte floor(n/8) and bit(n mod 8),
; low bit first.

FNTAB:
  DW FNZERO,FNCIN,FNCOUT,FNREAD,FNPUNCH,FNLIST
  DW FNDIRECT,FNGETIO,FNSETIO,FNPRINT,FNLINE,FNSTAT
  DW FNVERS,FNRESET,FNSEL,FNOPEN,FNCLSE,FNSRCHF
  DW FNSRCHN,FNDELETE,FNREADSQ,FNWRITE,FNMAKE,FNRENAME
  DW FNLOGIN,FNCURDSK,FNSETDMA,FNGETALV,FNWRPROT,FNGETRO
  DW FNATTR,FNGETDPB,FNUSER,FNRREAD,FNRWRITE,FNSIZE
  DW FNSETRR,FNRESETD,RETZERO,RETZERO,FNWRZERO
FCBMAP: DB %00000000,%10000000,%11111011,%01000000,%00001110,%00000001

; Services in abi.inc order: TN_INFO to
; TN_ASCII. TN_LIST is 14. TN_FONT, 15, is
; refused: the font is packed.

; 0 and 1

SVTAB: DW HWSINFO,HWSNO

; 2 and 3

  DW HWSLCD,HWSVID

; 4 and 5

  DW HWSNO,HWSNO

; 6 and 7

  DW HWSKEYS,HWSNO

; 8 and 9

  DW HWSNO,VSMNT

; 10 and 11

  DW VSUNM,VSDSC

; 12 and 13

  DW SVDRV,SVFND

; 14 and 15

  DW SVLST,HWSNO

; 16 and 17

  DW SVSHL,FNTGLY

; 18: SVCDSP sends TN_PARSE straight to
; the parser, as it sends TN_GLYPH; the
; entry keeps the table whole.

  DW PARSEFCB

; 19 and 20: the pager and the prompt's
; drive and volume, at ABI minor 6.

  DW pgPut,drvVol

; 21: printable matrix keys, ABI 5.7.

  DW keyAscii

; 22 to 25: character LCD operations, ABI 6.1.

  DW HWSLCM
  DW HWSLWT
  DW HWSLCH
  DW HWSLST

; 26: the prompt's history, ABI 6.7.

  DW SVHIST

; 27: the LCD's state for a debugger, ABI 6.3.

  DW HWSLSV

; Twelve-byte FCB prefixes for CMDFCB:
; explicit drive A, eight-byte name and
; three-byte type.

VDPFCB: DB 1,"VDP     SVC"
GLCFCB: DB 1,"GLCD    SVC"
STFCB: DB 1,"STARTUP CMD"

; Initial stack room for services, in
; BDOS/BIOS/CCP order. The loader
; subtracts each declaration before INIT
; and stores the remaining room. The
; CCP's 12 holds two display services'
; INIT calls to TN_DRVR, 6 each.

SVCLIM: DB 8,12,12

; CSI final bytes for VTPFIN's scan:
; each byte is followed by its handler.

VTFTAB: DB 'A'
  DW VTUP
  DB 'B'
  DW VTDOWN
  DB 'C'
  DW VTRIGHT
  DB 'D'
  DW VTLEFT
  DB 'H'
  DW VTPOS
  DB 'f'
  DW VTPOS
  DB 'J'
  DW VTED
  DB 'K'
  DW VTEL
  DB 'm'
  DW VTSGR
  DB '@'
  DW VTICH
  DB 'P'
  DW VTDCH
  DB 'L'
  DW VTIL
  DB 'M'
  DW VTDL
  DB 'r'
  DW VTREG
VTFCNT EQU ($-VTFTAB)/3
