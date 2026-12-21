; Editing borrows the lower execution
; stack. Draft starts past cold boot.
; At least 512 bytes remain for calls.
PkState   EQU   BzStack+320
PkLine    EQU   PkState+57
PkSrc     EQU   PkLine+256
PkCanon   EQU   PkSrc+256
; Between LastNo and NStart. Include
; type state in scanner transactions.
PkTypes   EQU   LoadTop+41
