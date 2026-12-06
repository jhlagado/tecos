; Fixed RAM: 0000h-7FFFh. Bank window:
; 8000h-BFFFh. ROM: C000h-FFFFh.
; With no resident service the TPA runs
; from 0100h to the BDOS stub below the
; workspace and allocation vectors in
; EXPAND 0. Services lower the current
; top through PZTOP.

KEYPORT EQU $00  ; keypad encoder. Read
                 ; can start Debug80's
                 ; queued serial RX
DIGPORT EQU $01  ; TX bit 6, digits 0-5.
                 ; Speaker bit 7
STSPORT EQU $03  ; RX input bit 7
SDIO EQU $FD     ; out bits 0/1/2:
                 ; MOSI, CLK, /CS
                 ; in bit 7: MISO

; LATKEEP preserves /SHADOW, PROTECT and
; CAPS during bank changes.

LATSHAD EQU $01  ; /SHADOW high:
                 ; overlay off
LATKEEP EQU $83

; Classic latch: overlay off, base bank.

LATCLAS EQU LATSHAD

; EXPAND window base/test address.

DETEXP EQU $8000

; EXPAND 1 cache: 30 lines of 512 bytes
; at 8000h-BBFFh. CTAB has 30 four-byte
; LBA keys, FFFFFFFFh for empty. CDIRTY
; has one separate dirty byte per line.

CTAB EQU $BC00   ; four-byte LBA keys

CDIRTY EQU $BC80
NLINES EQU 30    ; cache lines

; CP/M 2.2 base-page fields. PZDU holds
; the drive in bits 0-3. CP/M's user
; bits 4-7 are zero: the CCP stays in
; user area 0.

IOBYTE EQU $0003
PZDU EQU $0004

; Page-zero JP. Target at 0006h is
; PZTOP: lowest service entry or stub.

PZBDOS EQU $0005

; Loaded-drive byte, CP/M 3's extension:
; 0 current, 1 A, 2 B and so on.

PZLDRV EQU $0050

RST7 EQU $0038
DEFDMA EQU $0080

; BIOS scratch 0040h-004Fh now holds
; only LATCHV, visible with EXPAND 1 in
; view. The former page-zero console
; bytes moved above RAMBIOS (KS36c).
; The LCD console's text, LINEBUF,
; VCLAIM and CONMOD remain below it.
; CONSW sets the one of CDGLC, CDLCD
; and CDVDC that names the display in
; effect, none for serial.

CDMTX EQU $01    ; matrix enabled
CDTMS EQU $02    ; VDP cold probe
CDGLC EQU $04    ; GLCD the console
CDLCD EQU $08    ; LCD the console
CDCLM EQU $10    ; VCLAIM when claimed
CDLCW EQU $20    ; CON LCD: UC1 the LCD
CDVDC EQU $40    ; VDP the console
CDWRD EQU $80    ; ROM word on LCD row 3

; The ROM LCD console's cells.

LCCOLS EQU 20
LCROWS EQU 4

; Effective console modes in CONMOD.
; IOBYTE's requested CON: field takes
; effect through CONSEL. Odd modes use a
; display and matrix keyboard.

CMTTY EQU 0      ; serial terminal
CMCRT EQU 1      ; VDP + matrix keys
CMBAT EQU 2      ; serial reader. List
                 ; output discarded
CMUC1 EQU 3      ; LCD or GLCD +
                 ; matrix keys

; BOOTSTK is the fixed-RAM stack top.
; WSBASE is generated so the lower
; classic-bank workspace ends at
; RAMBIOS. ALVINIT packs vectors below
; WSBASE then the BDOS stub below them.

BOOTSTK EQU $8000

; Lowest page for resident services. The starter card can
; lend six fixed-RAM pages to the resident stack.
SVCFLOOR EQU $7A00

; RAM copy of the 17-entry BIOS table.

RAMBIOS EQU $BF00
BIOSLEN EQU 17*3


; Resident stacks reserve recovery and
; integrity call depth. Keep a quarter
; free after service allowances and the
; two-byte NMI frame. No arbitrary
; handler or interrupt OS reentry is
; reserved. The CCP guard is separate.

BDOSSTN EQU 64
CCPSTN EQU 56    ; CCP command stack
BIOSSTN EQU 48

MAXDRV EQU 4     ; drives A-D
DPHSZ EQU 16
DRVESZ EQU 8     ; drive entry bytes

; RSLCAP captures DRVTAB here before
; workspace clearing. After capture the
; cold path leaves it until MEMINIT.
; RESEL rebuilds the four
; current-container indices+1, with 0
; for none, and uses eight-byte
; descriptor scratch. RSLBUF+6=0 means
; no retained selection. The 36-byte
; selection is committed only after all
; retained drives and slots match.

RSLBUF EQU $0100
RSLIDX EQU RSLBUF+MAXDRV*DRVESZ
RSLTMP EQU RSLIDX+MAXDRV
