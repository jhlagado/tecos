; Public Tecos ABI 6.12: TNA, major and
; minor at C003h..C007h. Test TNA at
; ABITAB and major 6 at ABIMAJ before
; calling TEC_SVC. A new major may
; renumber services. A minor appends
; services. An interface may also change
; in place with the version fields
; unchanged. The ROM includes these
; declarations before emitting the
; table. The build checks its bytes and
; addresses.

; signature "TNA"

ABITAB EQU $C003

; major version, 6

ABIMAJ EQU $C006

; minor version, 12: TN_ROW with B=0
; puts the cursor at D,E. Minor 11:
; TN_ROW, and BDOS
; output keeps any key typed, with no
; ^S pause or ^P echo. Minor 10: services 10, 14,
; 16 and 28 retired, each refused with
; TN_EBAD. Minor 9: TN_FRESH. Minor 8:
; resident control.
; Minor 7: scripts in the ROM
; and service 28 for a shell. Minor 6:
; the LCD's console in the ROM, the
; VDP's in VDP.SVC and the GLCD's in
; GLCD.SVC, with TN_DRVR taking CRT and
; UC1 again, and INFO's B naming the
; display in effect

ABIMIN EQU $C007

; End of the ROM header, including
; the three-byte refusal at C008h.

ABIEND EQU $C00B

; CALL with service number in C. The
; three-byte JP is in classic RAM.
; Replace only the destination word.
; Boot and service-page release reset it.

TEC_SVC EQU $BF40

; Numbered calls take C=service and
; arguments in B/DE/HL, never A.
; Ordinary success returns A=0, Z and
; carry clear. Failure returns a status
; with carry. FIND instead returns
; generation A and a carry result.
; Unnamed result registers may be
; destroyed.
; Calls use the caller's stack and
; preserve interrupt state, IX/IY and
; alternates, except MOUNT/DESCRIBE
; may change IX and alternates. MOUNT
; uses BDOS drive calls. PAGE and PROMPT
; use BDOS console calls. Call these
; three outside other BDOS calls.
; Stack figures are upper bounds below
; the return address, including
; dispatch. Numbers >=TN_COUNT return
; TN_EBAD with B/DE/HL preserved, as do
; retired numbers below it. Refusal
; effects are service-specific:
; workspace, cache or hardware state may
; already have changed.

; INFO: B=CONDEV OR VCLAIM, DE=ROMVER,
; L=columns and H=rows, zero for serial.
; B's HWBLCD, HWBGLCD or HWBVDC names
; the display that is the console, none
; of them serial (HWB flags below).
; Read stored state without device
; access. Stack bound 6.

TN_INFO EQU 0

; Selector 1, once the digits; DIGTONE.INC links them, is retired at ABI 6.2 and returns TN_EBAD.

; Retired: TNDIGIT EQU 1

; LCD: B=row 0..3, HL points to exactly
; twenty bytes, including zeros. Invalid
; row returns TN_EBAD before output. Row
; 3 clears CDWRD. Advance HL twenty.
; Stack bound 10.

TN_LCD EQU 2

; VIDEO: B=1 claims VDP, B=0
; releases. Other B returns TN_EBAD,
; absent VDP returns TN_ENODV. Claim
; suppresses ROM console drawing on
; VDP while CRT is effective. UC1
; output continues. Release only a held
; claim: clear VCLAIM, call VDVEC's
; restore if present, then blank only
; effective CRT. Stack bound 12.

TN_VIDEO EQU 3

; Selector 4, once the speaker; DIGTONE.INC links it, is retired at ABI 6.2 and returns TN_EBAD.

; Retired: TNTONE EQU 4

; Selector 5, once the joystick; a program reads it itself, is retired at ABI 6.2 and returns TN_EBAD.

; Retired: TNJOY EQU 5

; KEYS: HL points to eight writable row
; bytes. Store complemented active-low
; matrix input and advance HL eight.
; Stack bound 4.

TN_KEYS EQU 6

; Selector 7, once the cursor position; the console takes ESC [ r ; c H, is retired at ABI 6.2 and returns TN_EBAD.

; Retired: TNPUTAT EQU 7

; Selector 8, once the clock; RTC.INC links it, is retired at ABI 6.2 and returns TN_EBAD.

; Retired: TNRTC EQU 8

; MOUNT: B=drive 0..3, E=container
; index. Require valid descriptor,
; unmounted volume and sufficient fixed
; vector slot. An existing mount on the
; same drive is also refused. Flush
; before publishing replacement, reset
; with BDOS 37 and reselect with 14 if
; default. Invalid input,
; descriptor/flush failure returns
; TN_EBAD. With returned BDOS errors, a
; failed reselection also returns it,
; after the new volume is on the drive.
; TN_DESC tells the two apart. Retry
; with BDOS 14, not another mount.
; Stack bound 24.

TN_MOUNT EQU 9

; Selector 10, once UNMOUNT, which no
; program called, is retired at ABI
; 6.10 and returns TN_EBAD.

; Retired: TN_UNMNT EQU 10

; DESCRIBE: E=container index, HL points
; to 32 writable bytes. Copy its
; descriptor with mount byte replaced by
; current drive or FFh. Invalid index or
; read failure returns TN_EBAD before
; caller-buffer copy. Scratch/cache
; effects may precede refusal. Stack
; bound 24.

TN_DESC EQU 11

; DRIVER: B=1 (CRT) or, from minor 6,
; B=3 (UC1). HL points to seven routine
; words then columns/rows, sixteen
; bytes total. Acceptance returns
; HL=LINEBUF. An occupied slot or
; disabled matrix returns TN_EBAD. A
; nonzero table during STFLAG=FFh
; startup returns TN_ENODV while
; another display service's console is
; in effect (HWBGLCD or HWBVDC) and the
; IOBYTE CON: field is not B. HL=0
; drops the table, bypassing those
; checks after B validation, and may
; invalidate CONMOD for lazy routing:
; UC1 with no table is the ROM's LCD.
; Stack bound 4.

TN_DRVR EQU 12

; FIND: DE points to eight space-padded
; name bytes, B=minimum version. Search
; newest first, at most 256 records.
; Success: table HL, generation A, carry
; clear. Failure: carry set, no ordinary
; status/Z result. Registry pointers
; refer to resident storage. Reconsider
; them after removal/generation change.
; Eight-bit generation repeats after 256
; removals. Stack bound 8.

TN_FIND EQU 13

; Selector 14, once LIST, which no
; program called, is retired at ABI
; 6.10 and returns TN_EBAD.

; Retired: TN_LIST EQU 14

; FONT: added at minor 1, refused from
; minor 2 with TN_EBAD and carry, HL
; unchanged: the ROM's font is packed
; and has no eight-byte table. GLYPH
; gives a glyph's rows.

TN_FONT EQU 15

; Selector 16, once SHELL, the resident
; shell's hook, is retired at ABI 6.10
; and returns TN_EBAD.

; Retired: TN_SHELL EQU 16

; GLYPH: B=character, HL points to
; eight writable bytes: its rows, top
; first, five pixels in bits 7..3. Bit
; 7 of B complements all eight bits;
; low seven bits below 20h give a
; space. Advance HL eight. Keeps DE.
; Never a housekeeping point. Not for
; an interrupt or NMI handler: it is a
; foreground call, its stack bound
; assumes a foreground caller. Added
; at ABI minor 2. Stack bound 4.

TN_GLYPH EQU 17

; PARSE: the CCP's name parser. HL = a
; name, as d:NAME.TYP, DE = a 36-byte
; FCB, whose drive, name, type and rest
; are cleared first; * fills a field
; with ?. Carry for a bad name or
; drive. Returns HL at the delimiter: a
; zero, a space, = or a byte the name
; can't hold. AF, B and DE change; C is
; the function. Never a housekeeping
; point: it reads and writes memory
; only. Added at ABI minor 4. Stack
; bound 10.

TN_PARSE EQU 18

; PAGE: E through the ROM's pager, as
; TYPE and DIR use it: the row and
; column kept, [more] one row short of
; a full screen; on the LCD console a
; page is its four rows and the pause
; is the panel's blinking block on its
; last cell. Carry: the listing
; stopped, ^C also dropping the rest of
; the line. Each prompt starts a page.
; Added at ABI minor 6.

TN_PAGE EQU 19

; PROMPT: drive E as d:NAME, its
; volume label from the resident table.
; Cold boot and mount update the
; table. Changes all.
; Added at ABI minor 6.

TN_PRMPT EQU 20

; ASCII: E is the decoded matrix key
; (row*8+bit), D is Shift (0 or 1).
; Return printable ASCII in A, carry
; clear, or TN_EBAD with carry set.
; Uses Caps Lock without scanning or
; touching console input. Stack bound
; 2. Added at ABI minor 7.

TN_ASCII EQU 21

; Character LCD operations, added in ABI 6.1. These keep BC and DE.
; A busy timeout returns TN_EBAD and the selected byte is not sent.
; Command: B is a controller command. Reject zero and function-set
; commands (20h..3Fh) so the controller stays connected to the bus.
TN_LCMD EQU 22
; Wait until ready, or return TN_EBAD on timeout.
TN_LWAIT EQU 23
; Write raw byte B at the current address.
TN_LBYTE EQU 24
; Write zero-terminated string HL at the current address. On return
; HL points to the terminator or the first unsent byte on timeout.
TN_LSTR EQU 25

; TN_COUNT is the exclusive service
; bound, not callable. Failures return
; status A with carry:
; TN_EBAD=invalid/refused operation,
; TN_ENODV=unavailable device/routing. A
; failure does not imply unchanged
; workspace, cache or hardware.

; One-record file I/O, selector 26 at ABI 6.2 and 6.3, is retired at
; ABI 6.4 and returns TN_EBAD: a program assembles in FILEREC.INC.

; Retired: TNFILE EQU 26

; LCD state for a debugger, ABI 6.3. HL points to 81 bytes. B=0 saves
; the four 20-byte rows and the address, then leaves incrementing writes,
; the display on, the cursor off and no shift. B=1 writes them back and
; restores the entry mode, display control and shift that TN_LCMD and the
; ROM last set, which the panel cannot report. A=0 on success, TN_EBAD for
; another B or a busy timeout. From minor 6, with the LCD the console,
; B=0 lends the panel: console output changes only the console's text
; until B=1, which sets the panel up again and writes that text in place
; of the saved rows, address and modes. Warm boot also ends the loan.
TN_LSAV EQU 27

; Selector 28, once SCRIPT, the
; resident shell's script reader, is
; retired at ABI 6.10 and returns
; TN_EBAD.

; Retired: TN_SCRPT EQU 28

; Resident control, added at ABI 6.8.
; B=RES_LOAD: DE -> readable 36-byte
; FCB, HL=exclusive protected TPA end.
; B=RES_UNLD: HL=expected current top.
; B=RES_TOP: query only. Return actual
; top HL and removal generation B on
; every ordinary return, A=0/NC or
; TN_EBAD/carry. LOAD also gives E=the
; loader outcome, D=INIT's A when valid.
; Foreground, quiescent callers with
; interrupts disabled only. Never from
; a BDOS/BIOS or console callback.
; LOAD/UNLD may change IX/IY/alternates.
; QUERY keeps them. Warm boot abandons
; the operation rather than returning.

TN_RES EQU 29
RES_LOAD EQU 0
RES_UNLD EQU 1
RES_TOP EQU 2

; The next prompt takes no new row,
; once: for a program that clears the
; screen as it leaves. Keeps BC, DE
; and HL. Returns A=0. Stack bound 6.
; Added at ABI 6.9.

TN_FRESH EQU 30

; ROW: B cells from HL to row D from
; column E of a display console, as they
; are: no controls, no wrap, cut at the
; right edge, bit 7 showing a cell
; reversed. The cursor goes after the
; last cell, hidden until the next key
; wait. Function 6 and BIOS CONOUT
; output may follow. Serial or a claimed
; VDP: TN_ENODV. A row or column off the
; screen: TN_EBAD. B=0 writes nothing
; and puts the cursor at D,E (ABI 6.12).
; Changes AF/BC/DE/HL. Added at ABI
; 6.11.

TN_ROW EQU 31

TN_COUNT EQU 32

TN_EBAD EQU 1

TN_ENODV EQU 2

; Service header format byte after 'D'.
; The loader rejects other formats
; before INIT. A new ABI major may move
; table entries.

SVCFMT EQU 4

; Execution record state bit 2: remove
; at the next warm boot. The service
; sets it before its exit, and only as
; the lowest resident. At the warm boot
; the CCP clears it and removes the
; lowest resident as UNLOAD does; a
; refusal leaves it installed. Added at
; ABI minor 5: an older ROM ignores it.

EXRMV EQU 2

; INFO B flags. Matrix is switch enable,
; not a presence probe. VDP is a cold
; probe result. Other active bits
; reflect current state. At most one of
; HWBGLCD, HWBLCD and HWBVDC is set: the
; display that is the console in
; effect, IOBYTE CON: UC1 for the GLCD
; and the LCD, CRT for the VDP; none,
; the serial terminal (TTY or BAT).
; Before minor 6, HWBGLCD was the
; ROM's GLCD console and 08h the
; retired clock flag. HWBLCW: CON LCD
; keeps UC1 on the LCD with GLCD.SVC
; loaded.

HWBMTX EQU $01   ; matrix enabled
HWBVDP EQU $02  ; cold VDP probe
HWBGLCD EQU $04  ; GLCD the console
HWBLCD EQU $08   ; LCD the console
HWBCLM EQU $10   ; VDP claim held
HWBLCW EQU $20   ; CON LCD's choice
HWBVDC EQU $40   ; VDP the console
HWBWRD EQU $80   ; LCD row 3 ROM word

; Version 2 VDP table offsets. Hold the
; claim before calling these direct
; entries. Unlike numbered dispatch,
; they accept A arguments. AF/BC/DE/HL
; may change. Zero payload counts still
; program the VRAM address.

VDPREG EQU 16   ; register B = A
VDPFIL EQU 18   ; DE bytes of A from
                 ; VRAM address HL
VDPWR EQU 20    ; BC bytes from DE to
                 ; VRAM address HL
VDPRD EQU 22    ; BC bytes from VRAM
                 ; address HL to DE

; Version 3 adds VDPWID (KS39).
; A=80/40/32 selects width without
; taking a claim. Invalid width or a
; held claim returns carry. Success
; updates memory. Only effective CRT is
; invalidated for later console
; reselection and clearing.

VDPWVER EQU 3
VDPVER EQU 4    ; VDP.SVC's record
VDPWID EQU 24   ; width entry,
                 ; A=columns

; State offsets from the VDP table
; returned by TN_FIND, VDP.SVC's VDBLK.
; Its record goes when VDP.SVC does.
; Page values are zero or VDTPG's
; high-byte offset.

VDPVRB EQU 36   ; record version byte
VDPTPD EQU 41   ; drawn page high
                 ; offset
VDPTPS EQU 42   ; shown page high
                 ; offset

; Shared hardware and debugger values.

SYSLAT EQU $FF   ; write-only system
                 ; latch
LATEXP EQU $04   ; EXPAND: EXPAND 1 at
                 ; 8000h-BFFFh

; shadow copy of the system latch

LATCHV EQU $0040

; Tecos's last matrix key: the
; highest-numbered key down, row * 8 +
; column, FFh for none. Its scan takes
; a key as new only when it differs. A
; service that scans the matrix itself
; writes that key here.

KBLAST EQU $BFEF

; The armed COM launch, a word, 0 when
; none. A resident service sets it to a
; callback in its own pages; CMDRUN
; calls it for a COM entered at 0100h,
; after page zero is prepared, with
; HL=0100h, DE=the image's end, BC=the
; closed loader FCB (drive and name) and
; A=the user the COM was loaded from. A
; return leaves the launch to the CCP;
; an owner never returns, and the COM's
; exit warm boots. The service clears it
; when it takes the launch, when the arm
; is cancelled and at REMOVE. Warm boot
; and page release clear it when its
; page is freed. Added at ABI minor 3:
; test ABIMIN 3 or above before using
; it.

COMVEC EQU $BF62
LCDCMD EQU $04   ; command write, busy
                 ; flag and address read
LCDDAT EQU $84   ; character data
VDPDAT EQU $BE
VDPCTL EQU $BF

; IE-off R1 bases for 80/40/32 columns.

VDR180 EQU $D0
VDR140 EQU $D0
VDR132 EQU $C0

; Version 4 reserves 3000h..37FFh from
; console writes at every width. These
; aliases allocate no new memory.
; Release before changing width, then
; re-read geometry and redraw: pixels
; need not survive the change. Monitor
; R2 is 0Fh at 80 columns, 0Ch at 40/32.
; Use version 4 for these guarantees;
; width-only clients can request 3.

VDNT80 EQU $3000
VDNT40 EQU $3000
VDNT32 EQU $3000
VDPMNT EQU $3000
