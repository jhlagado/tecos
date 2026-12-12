; Resident workspace in the classic
; bank. The lower region ends at
; RAMBIOS. High state follows its
; 51-byte BIOS table. DS bytes are not
; initialised by the ROM image.
; Cold boot clears WSBASE..WSEND. Warm
; CPMINIT clears CCPCLR..BDOSRME, sets
; CMDBUF's size and invalidates BUFOK.
; Other warm work can update kept state.

  ORG WSBASE

; Cache controls moved below the BIOS
; table to make room for TEC_SVC.
CIFF: DS 1       ; saved IFF in bit 2
CANY: DS 1       ; deferred write held
CPEND: DS 1      ; pending line + 1

; BIOS disk selection and mapped record.

DSKCUR: DS 1     ; selected drive
DSKTRK: DS 2
DSKSEC: DS 2
DSKDMA: DS 2
BLKOFF: DS 2     ; volume-relative block

BLKSLOT:
  DS 1           ; 128-byte slot, 0-3

; BWRITE's no-pre-read key. BUFOK=2 tags
; the last block cleared on BUFDRV. The
; immediately following physical block
; on that drive may also be cleared
; unless it starts an allocation block.
; Writes preserving bytes of another
; block invalidate the key. CPMINIT and
; UNMOUNT invalidate it too.

BUFOK: DS 1
BUFDRV: DS 1
BUFBLK: DS 2

; Four 8-byte drive entries: start LBA
; (4 LE), block length (2 LE), geometry
; (1) and flags (1).
; RSLCAP checks fixed vectors and
; addresses, not a complete ROM layout.
; RESEL matches each retained entry to
; validated card volumes and slot
; capacity before committing selection.

DRVTAB: DS MAXDRV*DRVESZ

; DRVIDX: descriptor index+1, 0 for
; none. DRVSLOT: 0 none, 1 a 64-byte
; ALV, 2 a 256-byte ALV. These capacity
; codes differ from geometry IDs 1 G8M
; and 2/3 G1M/G2M. Format 1.1 may reserve
; slots for unmounted requested drives.

DRVIDX: DS MAXDRV

DRVSLOT:
  DS MAXDRV

; Four DPHs, logged-drive bits and
; directory/check scratch. Explicit disk
; reset can change LOGINV outside
; CPMINIT's bulk clear.
; STUBAD holds the BDOS stub's address.
; PZINIT writes JP BENTRY there and
; PZTOP, which may differ, to 0006h.

DPHTAB: DS MAXDRV*DPHSZ
LOGINV: DS 2     ; logged-drive bits

DIRBUF: DS 128
CSVDUM: DS 2     ; CKS=0 placeholder
STUBAD: DS 2

; The LCD console's state. LCTEXT holds
; its 20 x 4 cells in row order, bit 7
; the reverse image; selection clears
; it. LCAT is the panel's address
; command while a call writes, FFh
; unknown. LCLENT is nonzero while
; TN_LSAV lends the panel to a
; debugger.

LCTEXT: DS LCCOLS*LCROWS
LCAT: DS 1
LCLENT: DS 1

; These 33 mount scratch bytes precede
; RAMBIOS. 14 more follow the BIOS
; table. MNBUF overlays header,
; descriptor and temporary block data by
; phase.

MNTCNT: DS 1     ; descriptor count
MNBUF: DS 32     ; shared 32-byte buffer

; Shared terminal row buffer and
; vectors. CONSWV copies seven words in
; declaration order. Scroll endpoints
; are inclusive. LINEBUF is also text
; scratch for terminal/LCD/volume work.

LINEBUF:
  DS 80          ; 80-byte row buffer
VPUTV: DS 2      ; copied driver vectors
VGETV: DS 2
VCLRV: DS 2
VRSTV: DS 2
VRDRV: DS 2      ; row B to LINEBUF
VWRRV: DS 2      ; LINEBUF to row B
VFNV: DS 2       ; A=0 flip, A=1 begin
                 ; A=2 end row move
VSTOP: DS 1      ; inclusive scroll rows
VSBOT: DS 1
VCLAIM: DS 1     ; CDCLM while claimed
CONMOD: DS 1     ; effective mode

; The character LCD's modes as the last
; commands through LCDREC set them, the
; ones the panel cannot report: TN_LSAV
; saves and restores them for a debugger.

LCDEN: DS 1      ; entry mode command
LCDCT: DS 1      ; display control
LCDSH: DS 1      ; display shift, right,
                 ; mod 40

; On SVCLOAD failure (carry set):
; SVCRC: 0 refused, 1 failed with pages
; removed, 2 failed with pages retained,
; 4 no file staged.
; For 1, SVCRA gives INIT's A or 0 after
; registry validation failure.

SVCRC: DS 1
SVCRA: DS 1

; Warm boot's BIOS stack, outside
; CCPCLR..BDOSRME. Cold boot and DIAG
; use STKTOP (KE-173).

BSTKB: DS BIOSSTN
BSTK:

BIOSRME:
CCPRAM EQU BIOSRME

; FCBs and pending command text precede
; CCPCLR. CPMINIT clears from there to
; BDOSRME but sets CMDBUF capacity to
; 127. Other pre-clear bytes support
; pending chained text and are parsed
; again as needed. Cold boot clears all.

CMDFCB:
  DS 36
CMDBUF:
  DS 1
CMDLEN:
  DS 1
CMDTXT:
  DS 128

; Outer hardware/BIOS return PC. Nested
; calls inherit the context; warm boot
; may abandon it.

APIRTPC: DS 2

; The drives' labels for the prompt,
; 11 bytes for each of A: to D:: cold
; boot fills them, and each mount and
; unmount keeps its drive's row
; (ccpdir.asm).

RLBL: DS 4*11

; The pager's place (ccpterm.asm).

PgLine: DS 1     ; the pager's rows
PgCol: DS 1      ; and column, a word

; The prompt's history (BDOS 10), kept
; by warm boot, emptied by reset:
; HistBuf holds lines newest first,
; each with its zero, in HIST_LEN bytes,
; and two zeros after them end the last.
; HistPos is the line shown: 0 the one
; being typed, 1 the newest.

HIST_LEN EQU 95
HistPos: DS 1
HistBuf: DS HIST_LEN+2

; The script, kept across programs:
; SFCB its FCB, read by record number
; into LOADBUF; SOPEN nonzero while
; open; SORG its lines' origin (FFh for
; STARTUP.CMD); SOFF the next byte's
; offset in the record; SLOAD nonzero
; when the record is there; SEOF its
; end read; SLBEG the line's start.

SFCB: DS 36
SOPEN: DS 1
SORG: DS 1
SOFF: DS 1
SLOAD: DS 1
SEOF: DS 1
SLBEG: DS 2

CCPCLR:
BOOTDRV:
  DS 1
CMDSTRT:
  DS 2
ARGSTRT:
  DS 2
FCBBASE:
  DS 2
DIRCOL:
  DS 1
DIRNCOL:
  DS 1

; 128-byte CCP scratch. LOADCOM also
; reads an extra record here at the TPA
; ceiling to distinguish exact fit from
; overflow.

LOADBUF:
  DS 128

; A5h guard between CCP scratch and the
; downward-growing stack. Guard plus
; stack occupy 67 bytes. The host
; stack test checks every guard byte on
; its built-in/error-recovery workloads.

STKGUARD:
  DS 11
STKGUEND:
CSTKBAS:
  DS CCPSTN
CSTKTOP:
CCPRME:

; BDOS state and stack. CPMINIT clears
; this span then sets CURDMA to 0080h.
; OLDSP is the active caller's SP and
; PARAM the DE parameter word.

BDOSRAM EQU CCPRME
OLDSP: DS 2

; Function 45: FFh return, FEh display
; then return, others terminate. Warm
; boot defaults ERRMODE to 0.

ERRMODE:
  DS 1

PARAM: DS 2
COLUMN: DS 1
LISTEN: DS 1

; CPMINIT saves these adjacent bytes
; across warm boot. COLDZ clears both.

PENDING:
  DS 1
PENDCHR:
  DS 1
LINPOS: DS 1     ; BDOS 10's cursor
HFLAG: DS 1      ; FFh CCP
                 ; prompt/history
CURDRV: DS 1
DEFDRV: DS 1
DEFDPB: DS 2
DEFALV: DS 2
USERNO: DS 1
WRFLAG: DS 1     ; CCP one-shot reset
WARMV: DS 2      ; drive rebuild bitmap
ROVEC: DS 2
CURDMA: DS 2
DPHPTR: DS 2
DPBPTR: DS 2
DIRPTR: DS 2
ALVPTR: DS 2
XLTPTR: DS 2
CURTRK: DS 2
CURSEC: DS 2
DIRLEFT:
  DS 2
ENTPTR: DS 2
ENTLEFT:
  DS 1
ALLEFT: DS 1
DIRCNT: DS 2
DIRUSED:
  DS 2
SRCHIDX:
  DS 2
SRCHFCB:
  DS 2
MATCHPTR:
  DS 2
COPYPTR:
  DS 2
OPENMOD:
  DS 1
RETCODE:
  DS 1
SEQREC: DS 1
IOTRK: DS 2
IOSEC: DS 2
FSIZE0: DS 1
FSIZE1: DS 1
FSIZE2: DS 1
CAND0: DS 1
CAND1: DS 1
CAND2: DS 1
TARGEX: DS 1
TARGS2: DS 1
WRTYPE: DS 1
ZEROFIL:
  DS 1
ZEROBN: DS 2
DIRTRK: DS 2
DIRSEC: DS 2
STKBASE:
  DS BDOSSTN
STKTOP:
BDOSRME:

; SD state after the 51-byte BIOS table.
; Argument and LBA use different byte
; orders. SDXB=0 keeps the saved latch
; view.

  ORG RAMBIOS+BIOSLEN

SDBYTE: DS 1     ; 0 block, 1 byte
                 ; address
SDARG: DS 4      ; command argument, BE
SDLBA: DS 4      ; card LBA, LE
SDERR: DS 1      ; last status, 0=OK
SDXB: DS 1       ; LATEXP for cache line

; CNEXT is a replacement cursor, not
; access-order LRU. CWTYPE is BIOS type
; with bit 5 for a data write held to
; coalesce. CPEND is the pending line
; plus one, 0 for none. CIFF saves the
; flags from IFFGET, PV among them. CEI
; restores maskable IFF from PV. It
; does not save I or exclude NMI. CANY
; is set while a data write may be held
; behind on the logged drive.

CNEXT: DS 1
CWTYPE: DS 1

; Public JP installed by cold and warm boot.

SvcJump: DS 3

; Matrix scan state and the pending tail
; of an escape sequence. An arrow or Fn
; key returns ESC first; KBTP then points
; at the rest in ROM, KBTN bytes of it.

KBMASK: DS 1     ; next row, one bit low
KBBASE: DS 1     ; row's first key
                 ; number
KBE: DS 1        ; last scan key, FFh
                 ; none
KBD: DS 1        ; prior key, FFh none
KBTN: DS 1       ; pending tail bytes
KBTP: DS 2       ; next tail byte, ROM

; Console table pointers. VDVEC points
; to VDP.SVC's resident CRT table, 0 if
; absent; GLVEC to GLCD.SVC's UC1
; table, 0 if absent, when UC1 is the
; ROM's LCD. CONSW indexes this word
; pair with modes 1 and 3. Both words
; must share a page. Installed tables
; must remain valid.

VDVEC: DS 2
GLVEC: DS 2


; MVCOPY selectors: 0 is the saved
; program view, 1 EXPAND 1. Any nonzero
; sets the EXPAND bit.
; Destination/source bytes are adjacent
; for a word store. MVREST is the
; byte-loop remainder on cross-bank
; paths only.

XMDST: DS 1
XMSRC: DS 1
MVREST: DS 2

; Accepted TPA top and service-loader
; state. INIT may lower 0006h before
; PZTOP changes. Warm boot restores
; 0006h from PZTOP. SVCGEN wraps.

PZTOP: DS 2      ; accepted TPA top

PRGCODE:
  DS 2           ; BDOS 108 return code

LOADTOP:
  DS 2           ; successful LOADCOM
                 ; exclusive record end
SLN: DS 2        ; last registry record
SLDL: DS 1       ; relocation page delta
SVCBSY: DS 1     ; 80h for INIT/REMOVE

REGHEAD:
  DS 2           ; first record pointer
SVCHEAD:
  DS 1           ; lowest owner page, 0
                 ; none
SVCGEN: DS 1     ; removal generation
SHOWN: DS 2      ; the shell's table, 0

; The armed COM launch: 0, or a
; resident service's callback, entered
; by CMDRUN for a COM at 0100h. abi.inc
; publishes it as COMVEC. Warm boot and
; page release clear it when its page
; is below PZTOP's.

CVSLOT: DS 2

; Startup and chaining state. Chained
; pieces inherit STFLAG. STBOOT marks
; startup tried before file I/O and
; opens A:STARTUP.CMD as the script.

STFLAG: DS 1     ; FFh startup, 0 typed

STPOS: DS 1      ; 0 untried, 80h tried
CHPOS: DS 1      ; bit 0 a function 47
                 ; line, bit 1 dropped


; Housekeeping queue, frozen-round snapshot and private worker stack.
; The high state still ends at C000h.

HKQ: DS 30
HKROUND: DS 30
HKCNT: DS 1
HKRPOS: DS 1
HKRLEN: DS 1
HKDEP: DS 1
HKBUSY: DS 1
HKERR: DS 1
HKSP: DS 2
HKGRD: DS 2
HKSTKB: DS 56
HKSTKT:
HIFREE:

; Relocated page-zero console state.
; Access requires the classic bank. INFO
; combines CONDEV with VCLAIM.

RXFULL: DS 1     ; pending RXCHAR flag
RXCHAR: DS 1     ; pending console byte
CONDEV: DS 1     ; device/status bits
VROW: DS 1       ; logical cursor row
VCOL: DS 1       ; and column
VWID: DS 1       ; columns
VHGT: DS 1       ; rows
ESCST: DS 1      ; escape parser state
ESCP1: DS 1      ; numeric parameter 1
ESCP2: DS 1      ; numeric parameter 2
KBSLOT: DS 1     ; held key: KBLAST
VATTR: DS 1      ; 80h reverse video
VCURV: DS 1      ; 1 logical inversion

; Fourteen upper mount scratch bytes
; complete MNTCNT/MNBUF (KS36c's
; packing) and end at C000h. CPMINIT
; excludes this region from its bulk
; clear.

MNTBLK: DS 4     ; container block count

; MNTPRV overlays previous exclusive end
; (4 bytes), sum low word and copy
; offset at +2 by phase.

MNTPRV: DS 4

; MOUNT compares HTSUM only for
; count>15.

MNTSUM: DS 2     ; 1.1 header table sum
                 ; for blocks 1-7
MNTDRV: DS 1     ; 1.1 requested drives.
                 ; 0 for 1.0
MNTI: DS 1       ; descriptor index
MNTCB: DS 1      ; table block 0-7, FFh
                 ; none
MNTLN: DS 1      ; cached table line

HIRME:
WSEND EQU HIRME  ; exclusive workspace
                 ; end

; Direct loader phase aliases. Directory
; columns are idle while a file loads.
; LOADTOP is the live bound until image
; placement, then dependency name 0..1.
; SLN is dead until INIT's record walk.
; CSVDUM has no checksum with CKS=0.
; Sequential reads leave FCB random
; bytes 33..35 unchanged across extents.

SlDisk    EQU DIRCOL
SlLimit   EQU LOADTOP
SlName0   EQU LOADTOP
SlName2   EQU SLN
SlName4   EQU CSVDUM
SlVer     EQU CMDFCB+33
SlName6   EQU CMDFCB+34
