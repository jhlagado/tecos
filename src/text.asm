; ROM text after tables and generated
; geometry/font data. tools/build.mjs
; generates font data from
; format/font5x7.txt. Code follows at
; ROMCODE.

; Boot/status text, zero-terminated.

; ---- boot.asm

RAMMSG: DB 13,10,"Tecos needs 64K RAM",13,10,0
BANNER: DB 13,10,"Tecos ",VERHI+'0','.',VERLO+'0'," for TEC-1G",13,10,0
ROTXT: DB " (read-only)",0
DGERR: DB "No volume mounted, error ",0
DGPROM: DB "R retry> ",0
DGCARD: DB "CARD?",0

; CCP '$'-terminated text. UnMore
; erases the pager's [more].

MoreMsg: DB "[more]$"
UnMore: DB CR,"      ",CR,'$'
ClsMsg: DB 27,"[H",27,"[2J$"

; ---- cpm/ccp.asm

CRLFMSG:
  DB CR,LF,'$'
NOFILE:
  DB "NO FILE",'$'
FILESMSG:
  DB " files, ",'$'
FILEMSG:
  DB " file, ",'$'
FREEMSG:
  DB "K free",'$'

; Seven four-byte names: a colon after
; three letters but for GLCD. GLCD=UC1,
; VDP=CRT, LCD=UC1. VDPKEY is VDP.SVC's
; eight-byte registry key.

CONNAMS:

  DB "TTY:CRT:"
  DB "BAT:UC1:"
  DB "GLCDVDP:"
  DB "LCD:"

VDPKEY: DB "VDP     "

; CCP '$'-terminated output. BADCHARS
; is 13 raw bytes without a terminator.
; VALIDCHR scans them by count.

CONHDR:
  DB "CON: ",'$'
FILEEX:
  DB "FILE EXISTS",'$'
ALLQUERY:
  DB "ALL (Y/N)?",'$'
BADCHARS:
  DB "<>,;:[]%|()/",92

; LCD row-zero banner, zero-terminated.

; ---- lcd.asm

LCDBAN: DB "Tecos ",VERHI+'0','.',VERLO+'0',"  TEC-1G",0

; BDOS zero-terminated disk-error text.

; ---- cpm/bdos.asm

ERRHEAD:
  DB CR,LF,"Bdos Err On ",0
ERRSEL: DB ": Select",0
ERRBAD: DB ": Bad Sector",0
ERRRO: DB ": R/O",0
ERRFILE:
  DB ": File R/O",0

; Zero-terminated LCD recovery text.
; VDCCLR has five blanks, no row clear.
; WRDCLR uses CDWRD to protect program
; text from ROM recovery-word cleanup.

VDPMSG: DB "VDP? ",0  ; over GLCD?

GLCMSG: DB "GLCD?",0

VDCCLR: DB "     ",0

; Warm-boot error for failed/dropped
; dirty lines, zero-terminated.
; ROMCODE marks code.

; ---- cache.asm

CWMSG: DB 13,10,"Write pending",13,10,0
HKOKMSG: DB 13,10,"Cache clear",13,10,0
HKERRMSG: DB 13,10,"Write error",13,10,0

; Disk bootstrap retry, '$'-terminated.
RSTERR: DB CR,LF,"Disk reset failed",CR,LF,"Enter retries",CR,LF,"$"

ROMCODE:
