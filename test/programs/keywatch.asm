; KEYWATCH.SVC: a resident in the console's key path, as a debugger is.
; INIT hooks the RAM BIOS CONST and CONIN targets without a registry
; record; each wrapper counts its calls, then chains the saved target.
; REMOVE restores both. Warm boot keeps the chain.

        ORG     $0100
HDR:	DB	'D',4,0,1	; removable, format 4 (abi.inc's SVCFMT)
        DW      0,0,0,0         ; REMOVE, size, extra, relocation: the writer's
        DB      2,0,0           ; declared BDOS/BIOS/CCP stack charge
        DW      0               ; INIT: the writer's
        DB      "KEYWATCH"

; (0001h) points to WBOOT's JP entry; CONST is one entry on, target +4,
; and CONIN the next, target +7. INIT returns HL=0, carry clear.
INIT:   LD      HL,($0001)
        LD      DE,3+1
        ADD     HL,DE
        LD      E,(HL)
        INC     HL
        LD      D,(HL)
        LD      (OLDST),DE
        LD      DE,MYST
        LD      (HL),D
        DEC     HL
        LD      (HL),E
        INC     HL
        INC     HL
        INC     HL
        LD      E,(HL)
        INC     HL
        LD      D,(HL)
        LD      (OLDIN),DE
        LD      DE,MYIN
        LD      (HL),D
        DEC     HL
        LD      (HL),E
        LD      HL,0
        OR      A
        RET

REMOVE: LD      HL,($0001)
        LD      DE,3+1
        ADD     HL,DE
        LD      DE,(OLDST)
        LD      (HL),E
        INC     HL
        LD      (HL),D
        INC     HL
        INC     HL
        LD      DE,(OLDIN)
        LD      (HL),E
        INC     HL
        LD      (HL),D
        OR      A
        RET

; Each wrapper keeps HL and flags while its count wraps at 16 bits.
MYST:   PUSH    HL
        LD      HL,(STATS)
        INC     HL
        LD      (STATS),HL
        POP     HL
        DB      $C3
OLDST:  DW      0

MYIN:   PUSH    HL
        LD      HL,(READS)
        INC     HL
        LD      (READS),HL
        POP     HL
        DB      $C3
OLDIN:  DW      0
STATS:  DW      0
READS:  DW      0
IMGEND:
