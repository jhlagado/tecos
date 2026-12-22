; Editing borrows the lower execution
; stack. Draft starts past cold boot.
; At least 512 bytes remain for calls.
PkState   EQU   BzStack+320
PkLine    EQU   PkState+57
PkSrc     EQU   PkLine+256
PkCanon   EQU   PkSrc+256
; The page: top row and row lengths,
; above the expander's 768 bytes. A row
; opened or closed moves 23 lengths from
; any row, up to PkLens+46.
PkTop     EQU   PkCanon+768
PkLens    EQU   PkTop+2
; Between LastNo and NStart. Include
; type state in scanner transactions.
PkTypes   EQU   LoadTop+41
