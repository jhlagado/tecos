; The work for NAME.TBG, in the
; encoder's, which is free here.

; 48: a record. The writer has another
; place for it.

%IF LIVEX+DISK
XRec      EQU   AsBytes
%ELSE
XRec      EQU   WDefs
%ENDIF

; 16: labels.

ExWl      EQU   AsBytes+48

; 40: sections.

ExTab     EQU   ExWl+16
ExMap     EQU   ExTab+40
ExList    EQU   ExMap+2
ExNm      EQU   ExList+2
ExIx      EQU   ExNm+2
ExIp      EQU   ExIx+2
ExNum     EQU   ExIp+2

; 3, 2 zeros, then cleared from ExPos to
; ExSince.

ExPos     EQU   ExNum+2
ExCnt     EQU   ExPos+5
ExGap     EQU   ExCnt+2
ExFirst   EQU   ExGap+2
ExN       EQU   ExFirst+2
ExWait    EQU   ExN+1
ExSince   EQU   ExWait+1
ExPtr     EQU   ExSince+1
ExTp      EQU   ExPtr+2
ExK       EQU   ExTp+2
ExEnd     EQU   ExK+1
ExP       EQU   ExEnd+1
ExT       EQU   ExP+2
