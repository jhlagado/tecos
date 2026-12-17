; TCEDIT.OVL, Tec Commander's viewer
; and quick editor. TC loads it at its
; WsEnd, where the build assembles this
; ORG, and passes the current file's
; text. F3 views it; F4 also edits and
; asks TC to save. See tced.inc.

%INCLUDE "../../src/abi.inc"
%INCLUDE "tcovl.inc"

  ORG $0100

%INCLUDE "tced.inc"

  DB 0           ; the key table's end

End:
Size      EQU   End-Base
