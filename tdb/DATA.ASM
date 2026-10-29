; The body's variables. They follow the code and are not part of the image
; the loader moves: they hold nothing until the body sets them, so the
; loader clears them.

ARENA       EQU     4096                ; The default arena.
; Buffers at the arena's top, directly below the body: they hold nothing
; between commands, so they take arena bytes and no resident ones.
ARTOP       EQU     12+36+36+NACT*3+17+8+8+20+1+NCMT*4+80
arHigh      EQU     tdbBody-ARTOP       ; The first of them.
CACHEAT     EQU     ARENA-NCACHE*CSLOT-ARTOP ; The cache, below them.
nameFcb     EQU     arHigh              ; The program's drive and name.
workFcb     EQU     nameFcb+12          ; NAME.COM, then the source parts.
dbgFcb      EQU     workFcb+36          ; NAME.DBG.
actList     EQU     dbgFcb+36           ; Address and saved byte each.
decRec      EQU     actList+NACT*3      ; TDECODE's record.
sucRec      EQU     decRec+17           ; TSUCC's record.
fndRec      EQU     sucRec+8            ; A symbol found.
hTab        EQU     fndRec+8            ; Hints: form, hash, addend.
cNum        EQU     hTab+20             ; Comments held, just before
cTab        EQU     cNum+1              ; them: kind, part, offset.
wnBuf       EQU     cTab+NCMT*4         ; A listing line drawn with PUTAT.

varBase: ; The first variable.

; Memory and page zero.
arBase:  DS   2                         ; The arena's base.
arFree:  DS   2                         ; Its first free byte.
realBd:  DS   2                         ; The real BDOS entry.
oVector: DS   3                         ; The restart vector as it was.
oWboot:  DS   3                         ; The warm-boot entry as it was.
wbAt:    DS   2                         ; Where it is: the word in 0001h.
wnRows:  DS   1                         ; The listing window's rows; 0, none.
wnLeft:  DS   1                         ; Its rows left while listing; 0, off.
wnRow:   DS   1                         ; The next row drawn.
wnCnt:   DS   1                         ; Characters held for it.

; Files.
tailCp:  DS   2                         ; TDB's own command tail, in the arena.

; The console.
lineBuf     EQU     tdbBody+2           ; The line read, over the code that
                                        ; ran once; the BDOS's size and
                                        ; count are the two bytes before it.
bpKeep      EQU     lineBuf             ; R's labels: its line is read by then.
inPtr:   DS   2                         ; The next argument.

; The program's registers: rImg to rIFF are cleared together.
rImg:    DS   16                        ; F A C B E D L H IX IY SP PC.
rAF         EQU     rImg                ; F, A.
rBC         EQU     rImg+2              ; C, B.
rDE         EQU     rImg+4              ; E, D.
rHL         EQU     rImg+6              ; L, H.
rIX         EQU     rImg+8              ; IX.
rIY         EQU     rImg+10             ; IY.
rSP         EQU     rImg+12             ; SP.
rPC         EQU     rImg+14             ; PC.
rAF2:    DS   2                         ; AF'.
rBC2:    DS   2                         ; BC'.
rDE2:    DS   2                         ; DE'.
rHL2:    DS   2                         ; HL'.
rI:      DS   1                         ; I.
rIFF:    DS   1                         ; IFF2: 0 or 1.
RCLEAR      EQU     rIFF-rImg+1         ; The bytes a load clears.
why:     DS   1                         ; Why it stopped.

; Running.
stopTo:  DS   2                         ; Where a stop goes.
pDma:    DS   2                         ; The program's DMA address.
comEnd:  DS   2                         ; Where the COM's last record ends.
stepSP:  DS   2                         ; The stepper's stack.
stepIn:  DS   1                         ; Stepping into calls.
stepN:   DS   2                         ; Steps left.
actN:    DS   1                         ; Breakpoints written.
owAt:    DS   2                         ; A breakpoint stored over.
bpTab:   DS   NBP*2                     ; The permanent breakpoints.
bpMode:  DS   1                         ; bpWalk keeping or placing.
dumpAt:  DS   2                         ; Where D goes on.

; The debug file.
; The header's words, as the file has them: origin, end, sum, the
; globals' first record, then the count, the first of those dfClear clears.
hdOrg:   DS   2                         ; The image's first address.
hdEnd:   DS   2                         ; Its end.
hdSum:   DS   2                         ; Its sum.
hdGRec:  DS   2                         ; The globals' first record.
dfZero: ; Cleared together by dfClear: no debug file.
hdN:     DS   2                         ; The number of globals.
gRecs:   DS   2                         ; The globals' records.
nBlk:    DS   2                         ; The stream's blocks.
scN:     DS   2                         ; The privates held.
nParts:  DS   1                         ; The parts.
gRes:    DS   1                         ; Resident.
dbgOk:   DS   1                         ; Loaded and matching.
DFZLEN      EQU     $-dfZero            ; The bytes cleared.

cache:   DS   2                         ; The record cache.
cNext:   DS   1                         ; The cache's next victim.
cGen:    DS   1                         ; Counts the slots refilled.
gIndex:  DS   2                         ; Their index.
gBase:   DS   2                         ; Where they are when resident.
downPtr: DS   2                         ; The downward list's bottom.
downEnd: DS   2                         ; And its top.
blkTab:  DS   2                         ; Their table.
curBlk:  DS   2                         ; The block being scanned.
rgTab:   DS   2                         ; The regions.
rgEnd:   DS   2                         ; Their end.
gLow:    DS   2                         ; A group's lowest label.
grRec:   DS   2                         ; Its records' place:
grOff:   DS   1                         ; record and offset.
scanOn:  DS   1                         ; The load scan is running.
partRec: DS   2                         ; Where their names are:
partOff: DS   1                         ; record and offset.
cPart:   DS   1                         ; The part open, FFh none.
pLen:    DS   2                         ; A part's recorded length.

; The stream's cursor.
sRec:    DS   2                         ; The record.
sOff:    DS   1                         ; The offset in it.
sLast:   DS   2                         ; The address in force.
sPtr:    DS   2                         ; The next byte, in the cache.
sGen:    DS   1                         ; cGen when sPtr was set.
svRec:   DS   2                         ; A place kept:
svOff:   DS   1                         ; record, offset
svLast:  DS   2                         ; and address.
pAddr:   DS   2                         ; The pending entry's address.
pFlags:  DS   1                         ; Its flags.
pEof:    DS   1                         ; The stream's end.
gAt:     DS   2                         ; The address gathered.
eTmp:    DS   5                         ; An entry's body.

; Symbols.
gWant:   DS   2                         ; A value searched for.
rnV:     DS   2                         ; A run's value.
rnI:     DS   2                         ; Its next index.
nmWant:  DS   2                         ; A value named.
nmAny:   DS   1                         ; Any name printed for it.
keyBuf:  DS   6                         ; A packed name.
scVal:   DS   2                         ; The scope whose privates are held,
scBase:  DS   2                         ; Where.
hWant:   DS   2                         ; A hint's value.
hMask:   DS   2                         ; Its mask.
hHash:   DS   2                         ; Its hash.
hAdd:    DS   2                         ; Its addend.
lbMask:  DS   1                         ; A label's flags.

; The listing.
lsAt:    DS   2                         ; The statement's address.
lsNext:  DS   2                         ; Where L goes on.
lsN:     DS   1                         ; Statements left.
lsEnd:   DS   2                         ; The image's end.
lsKind:  DS   1                         ; The region's kind.
lsReg:   DS   2                         ; The next region.
lsBlk:   DS   2                         ; The block the stream starts in.
lsScope: DS   2                         ; The scope.
lsLim:   DS   2                         ; The room to the next stop.
opRec:   DS   4                         ; A data item as an operand.
opKind:  DS   1                         ; The operand's kind.
opV:     DS   2                         ; Its value.

; Stacks.
         DS   16                        ; The handler's.
hndStk: ; Its top.
         DS   64                        ; The commands': 50 measured.
tdbStk: ; Its top.

varEnd: ; The body's end.
