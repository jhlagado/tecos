; SVCEXEC: a service with an execution record, for enter-on-install's tests.
; Writer definitions pick the record's version, its state bit 1 (ENTER: enter
; on install), a ready bit INIT never sets, an INIT that finds no device, and
; a REMOVE that refuses. The entry keeps its A in ENTA.
; The entry prints EXEC and the header's name, then acts on the first letter
; of its command tail: J jumps to 0000h, B calls BDOS 0, F sets return code
; FF00h, R sets state bit 2 (EXRMV: remove at the next warm boot), P pushes
; fifteen words and pops them. Each then returns.
%INCLUDE "../../src/abi.inc"

BDOS	EQU	$0005

        ORG     $0100
HDR:	DB	'D',SVCFMT,0,FLAGS
        DW      0,0,0,0         ; REMOVE, size, extra, relocation: the writer's
        DB      0,0,0
        DW      0               ; INIT: the writer's
        DB      HDRNAME
; The execution record: its entry is an offset from HDR, the JP at 41.
        DB      "EX",RECVER
RDY:    DB      ENTER*2
        DW      41
NAME:   DS      8,' '
        DB      0,1
        JP      ENTRY
INIT:
%IF V_NODEV
        LD      A,TN_ENODV      ; no device: undone, nothing published
        SCF
        RET
%ENDIF
        LD      H,B             ; BC: the name the file was read by
        LD      L,C
        LD      DE,NAME
        LD      BC,8
        LDIR
%IF !V_NRDY
        LD      HL,RDY
        SET     0,(HL)          ; ready, bit 1 kept
%ENDIF
        LD      HL,0
        XOR     A
        RET
REMOVE:
%IF V_KEEP
        SCF                     ; refuses: stays installed
        RET
%ENDIF
        LD      HL,RDY
        RES     0,(HL)
        XOR     A
        RET
ENTRY:  LD      (ENTA),A        ; FFh from the startup line, else 0
        LD      DE,MSG
        LD      C,9
        CALL    BDOS
        LD      A,($0082)       ; the tail's first letter
        CP      'J'
        JP      Z,0
        CP      'B'
        JR      NZ,E1
        LD      C,0
        JP      BDOS
E1:     CP      'F'
        JR      NZ,E2
        LD      DE,0-256
        LD      C,108
        JP      BDOS            ; its RET is the entry's
E2:     CP      'R'
        JR      NZ,E5
        LD      HL,RDY
        SET     EXRMV,(HL)      ; remove at the next warm boot
        RET
E5:     CP      'P'
        RET     NZ
        LD      B,15
E3:     PUSH    HL
        DJNZ    E3
        LD      B,15
E4:     POP     HL
        DJNZ    E4
        RET
MSG:    DB      "EXEC ",HDRNAME,"$"
ENTA:   DB      0
