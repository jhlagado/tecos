; LIVEED: the Editor. It edits the
; program at 0100h a line at a time,
; with its rows and names in files. This
; is the part always in memory, then its
; four banks. A bank runs in the window
; just below this part, so each has the
; room of the window here and the build
; moves its addresses.

          ORG   $0100
DISK      EQU   0
SAVE      EQU   0
LIVEX     EQU   0
EDITOR    EQU   1

E_PATCH   EQU   12  ; Guide uses 1..11.
REFSZ     EQU   8   ; As a packed row's
REFMAX    EQU   15
VALSZ     EQU   13  ; A value.
EdGuide   EQU   12
EdMark    EQU   EdGuide+5

%INCLUDE "edmain.asm"
%INCLUDE "edproj.asm"
%INCLUDE "edfiles.asm"
%INCLUDE "edcache.asm"
%INCLUDE "edlist.asm"
%INCLUDE "edstmt.asm"
%INCLUDE "forms.asm"
%INCLUDE "edlcd.asm"
%INCLUDE "edfind.asm"
%INCLUDE "edwork.asm"
%INCLUDE "edstep.asm"

ImgEnd:
%INCLUDE "edbanks.asm"
%INCLUDE "edbank1.asm"
%INCLUDE "edbank2.asm"
%INCLUDE "edbank3.asm"
%INCLUDE "edbank4.asm"
