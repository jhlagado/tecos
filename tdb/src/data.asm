; The body's variables. They follow the
; code and are not part of the image the
; loader moves: they hold nothing until
; the body sets them, so the loader
; clears them.

; The default arena.

ARENA     EQU   4096

; Buffers at the arena's top, directly
; below the body: they hold nothing
; between commands, so they take arena
; bytes and no resident ones.

ARTOP     EQU   12+36+36+NACT*3+17+8+8+20+1+NCMT*4+80

; The first of them.

arHigh    EQU   tdbBody-ARTOP

; The cache, below them.

CACHEAT   EQU   ARENA-NCACHE*CSLOT-ARTOP

; The program's drive and name.

nameFcb   EQU   arHigh

; NAME.COM, then the source parts.

workFcb   EQU   nameFcb+12

; NAME.DBG.

dbgFcb    EQU   workFcb+36

; Address and saved byte each.

actList   EQU   dbgFcb+36

; TDECODE's record.

decRec    EQU   actList+NACT*3

; TSUCC's record.

sucRec    EQU   decRec+17

; A symbol found.

fndRec    EQU   sucRec+8

; Hints: form, hash, addend.

hTab      EQU   fndRec+8

; Comments held, just before

cNum      EQU   hTab+20

; them: kind, part, offset.

cTab      EQU   cNum+1

; A listing line drawn with PUTAT.

wnBuf     EQU   cTab+NCMT*4

; The first variable.

varBase:
%IF LCDMATR
saveBuf:  DS 128
lcdView:  DS 1
lcdPtr:   DS 1
lcdOff:   DS 2
lcdNav:   DS 1
lcdCAt: DS 2
lcdMem:   DS 80
lcdRowAt: DS 2
lcdOut:   DS 2
lcdEnd: DS 2
%ENDIF

; Memory and page zero.

; The arena's base.

arBase:   DS    2

; Its first free byte.

arFree:   DS    2

; The real BDOS entry.

realBd:   DS    2

; The restart vector as it was.

oVector:  DS    3

; The warm-boot entry as it was.

oWboot:   DS    3

; Where it is: the word in 0001h.

wbAt:     DS    2

; The listing window's rows; 0, none.

wnRows:   DS    1

; Its rows left while listing; 0, off.

wnLeft:   DS    1

; The next row drawn.

wnRow:    DS    1

; Characters held for it.

wnCnt:    DS    1

; Files.

; TDB's own command tail, in the arena.

tailCp:   DS    2

; The console.

; The line read, over the code that ran
; once; the BDOS's size and count are
; the two bytes before it.

%IF LCDMATR
; Keep the entry code intact in the
; matrix build as it moves to a service.
lineBuf:  DS    LINELEN+3
%ELSE
lineBuf   EQU   tdbBody+2
%ENDIF

; R's labels: its line is read by then.

bpKeep    EQU   lineBuf

; The next argument.

inPtr:    DS    2

; The program's registers: rImg to rIFF
; are cleared together.

; F A C B E D L H IX IY SP PC.

rImg:     DS    16

; F, A.

rAF       EQU   rImg

; C, B.

rBC       EQU   rImg+2

; E, D.

rDE       EQU   rImg+4

; L, H.

rHL       EQU   rImg+6

; IX.

rIX       EQU   rImg+8

; IY.

rIY       EQU   rImg+10

; SP.

rSP       EQU   rImg+12

; PC.

rPC       EQU   rImg+14

; AF'.

rAF2:     DS    2

; BC'.

rBC2:     DS    2

; DE'.

rDE2:     DS    2

; HL'.

rHL2:     DS    2

; I.

rI:       DS    1

; IFF2: 0 or 1.

rIFF:     DS    1

; The bytes a load clears.

RCLEAR    EQU   rIFF-rImg+1

; Why it stopped.

why:      DS    1

; Running.

; Where a stop goes.

stopTo:   DS    2

; The program's DMA address.

pDma:     DS    2

; Where the COM's last record ends.

comEnd:   DS    2

; The stepper's stack.

stepSP:   DS    2

; Stepping into calls.

stepIn:   DS    1

; Steps left.

stepN:    DS    2

; Breakpoints written.

actN:     DS    1

; A breakpoint stored over.

owAt:     DS    2

; The permanent breakpoints.

bpTab:    DS    NBP*2

; bpWalk keeping or placing.

bpMode:   DS    1

; Where D goes on.

dumpAt:   DS    2

; The debug file. The header's words, as
; the file has them: origin, end, sum,
; the globals' first record, then the
; count, the first of those
; dfClear clears.

; The image's first address.

hdOrg:    DS    2

; Its end.

hdEnd:    DS    2

; Its sum.

hdSum:    DS    2

; The globals' first record.

hdGRec:   DS    2

; Cleared together by dfClear: no
; debug file.

dfZero:

; The number of globals.

hdN:      DS    2

; The globals' records.

gRecs:    DS    2

; The stream's blocks.

nBlk:     DS    2

; The privates held.

scN:      DS    2

; The parts.

nParts:   DS    1

; Resident.

gRes:     DS    1

; Loaded and matching.

dbgOk:    DS    1

; The bytes cleared.

DFZLEN    EQU   $-dfZero

; The record cache.

cache:    DS    2

; The cache's next victim.

cNext:    DS    1

; Counts the slots refilled.

cGen:     DS    1

; Their index.

gIndex:   DS    2

; Where they are when resident.

gBase:    DS    2

; The downward list's bottom.

downPtr:  DS    2

; And its top.

downEnd:  DS    2

; Their table.

blkTab:   DS    2

; The block being scanned.

curBlk:   DS    2

; The regions.

rgTab:    DS    2

; Their end.

rgEnd:    DS    2

; A group's lowest label.

gLow:     DS    2

; Its records' place:

grRec:    DS    2

; record and offset.

grOff:    DS    1

; The load scan is running.

scanOn:   DS    1

; Where their names are:

partRec:  DS    2

; record and offset.

partOff:  DS    1

; The part open, FFh none.

cPart:    DS    1

; A part's recorded length.

pLen:     DS    2

; The stream's cursor.

; The record.

sRec:     DS    2

; The offset in it.

sOff:     DS    1

; The address in force.

sLast:    DS    2

; The next byte, in the cache.

sPtr:     DS    2

; cGen when sPtr was set.

sGen:     DS    1

; A place kept:

svRec:    DS    2

; record, offset

svOff:    DS    1

; and address.

svLast:   DS    2

; The pending entry's address.

pAddr:    DS    2

; Its flags.

pFlags:   DS    1

; The stream's end.

pEof:     DS    1

; The address gathered.

gAt:      DS    2

; An entry's body.

eTmp:     DS    5

; Symbols.

; A value searched for.

gWant:    DS    2

; A run's value.

rnV:      DS    2

; Its next index.

rnI:      DS    2

; A value named.

nmWant:   DS    2

; Any name printed for it.

nmAny:    DS    1

; A packed name.

keyBuf:   DS    6

; The scope whose privates are held,

scVal:    DS    2

; Where.

scBase:   DS    2

; A hint's value.

hWant:    DS    2

; Its mask.

hMask:    DS    2

; Its hash.

hHash:    DS    2

; Its addend.

hAdd:     DS    2

; A label's flags.

lbMask:   DS    1

; The listing.

; The statement's address.

lsAt:     DS    2

; Where L goes on.

lsNext:   DS    2

; Statements left.

lsN:      DS    1

; The image's end.

lsEnd:    DS    2

; The region's kind.

lsKind:   DS    1

; The next region.

lsReg:    DS    2

; The block the stream starts in.

lsBlk:    DS    2

; The scope.

lsScope:  DS    2

; The room to the next stop.

lsLim:    DS    2

; A data item as an operand.

opRec:    DS    4

; The operand's kind.

opKind:   DS    1

; Its value.

opV:      DS    2

; Stacks.

  DS 16          ; The handler's.

; Its top.

hndStk:
  DS 64          ; The commands': 50
                 ; measured.

; Its top.

tdbStk:

; The body's end.

varEnd:
