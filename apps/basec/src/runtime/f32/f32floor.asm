; The INT-only closure: the floor entry
; and the body it shares. F32INT.ASM
; includes the same two files for the
; integer conversions, so a build takes
; one closure or the other, not both.

%include "FLOORENT.ASM"
%include "FLOOROPS.ASM"
FLOREND:
