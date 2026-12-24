; Approved token spellings: the V2 core
; and the Level II additions.
; Generated data, not host tokenization.
; PI is excluded from ASCII source.

; Vocabulary SHA256:
; d68c597f2ab98edeb7b7e5f1471b6265
; 41c1307cc6ff33b1ff18007dd936ad6b

KWNOLIST:
          DB    0

KWL_A:
          DB    $AF,"N",$C4
          DB    $B6,"B",$D3
          DB    $C1,"T",$CE
          DB    $C6,"S",$C3
          DB    0

KWL_C:
          DB    $9A,"ON",$D4
          DB    $9C,"L",$D2
          DB    $9D,"M",$C4
          DB    $A0,"LOS",$C5
          DB    $BE,"O",$D3
          DB    $C7,"HR",$A4
          DB    $D2,"L",$D3
          DB    $D8,"AL",$CC
          DB    $E1,"HANG",$C5
          DB    0

KWL_D:
          DB    $83,"AT",$C1
          DB    $86,"I",$CD
          DB    $96,"E",$C6
          DB    0

KWL_E:
          DB    $80,"N",$C4
          DB    $BD,"X",$D0
          DB    $CC,"LS",$C5
          DB    $D3,"R",$D2
          DB    $D4,"R",$CC
          DB    0

KWL_F:
          DB    $81,"O",$D2
          DB    $A5,$CE
          DB    $B8,"R",$C5
          DB    0

KWL_G:
          DB    $89,"OT",$CF
          DB    $8D,"OSU",$C2
          DB    $A1,"E",$D4
          DB    $CB,$CF
          DB    0

KWL_H:
          DB    $DE,"EX",$A4
          DB    0

KWL_I:
          DB    $84,"NPUT",$A3
          DB    $85,"NPU",$D4
          DB    $8B,$C6
          DB    $B5,"N",$D4
          DB    $CD,"NKEY",$A4
          DB    $CE,"N",$D0
          DB    0

KWL_K:
          DB    $E0,"EY",$A8
          DB    0

KWL_L:
          DB    $88,"E",$D4
          DB    $93,"OA",$C4
          DB    $9B,"IS",$D4
          DB    $BC,"O",$C7
          DB    $C3,"E",$CE
          DB    $C8,"EFT",$A4
          DB    0

KWL_M:
          DB    $CA,"ID",$A4
          DB    $DD,"O",$C4
          DB    0

KWL_N:
          DB    $82,"EX",$D4
          DB    $A2,"E",$D7
          DB    $A8,"O",$D4
          DB    0

KWL_O:
          DB    $91,$CE
          DB    $9F,"PE",$CE
          DB    $B0,$D2
          DB    $CF,"U",$D4
          DB    0

KWL_P:
          DB    $97,"OK",$C5
          DB    $98,"RINT",$A3
          DB    $99,"RIN",$D4
          DB    $B9,"O",$D3
          DB    $C2,"EE",$CB
          DB    0

KWL_R:
          DB    $87,"EA",$C4
          DB    $8A,"U",$CE
          DB    $8C,"ESTOR",$C5
          DB    $8E,"ETUR",$CE
          DB    $8F,"E",$CD
          DB    $BB,"N",$C4
          DB    $C9,"IGHT",$A4
          DB    $D5,"ESUM",$C5
          DB    $D6,"ANDOMIZ",$C5
          DB    $D7,"ANDO",$CD
          DB    $D9,"E",$C7
          DB    $DA,"O",$CD
          DB    0

KWL_S:
          DB    $90,"TO",$D0
          DB    $94,"AV",$C5
          DB    $9E,"Y",$D3
          DB    $A6,"PC",$A8
          DB    $A9,"TE",$D0
          DB    $B4,"G",$CE
          DB    $BA,"Q",$D2
          DB    $BF,"I",$CE
          DB    $C4,"TR",$A4
          DB    $D1,"TRING",$A4
          DB    $DF,"WA",$D0
          DB    0

KWL_T:
          DB    $A3,"AB",$A8
          DB    $A4,$CF
          DB    $A7,"HE",$CE
          DB    $C0,"A",$CE
          DB    0

KWL_U:
          DB    $B7,"S",$D2
          DB    0

KWL_V:
          DB    $95,"ERIF",$D9
          DB    $C5,"A",$CC
          DB    $DB,"ARPT",$D2
          DB    0

KWL_W:
          DB    $92,"AI",$D4
          DB    0

KWL_X:
          DB    $DC,"O",$D2
          DB    0

KWL_Y:
          DB    $E2,"IEL",$C4
          DB    0

KEYWORDS:
; The list for each first letter, A to
; Z. KWNOLIST is the empty list.

          DB    KWL_A-KWNOLIST
          DB    0
          DB    KWL_C-KWNOLIST
          DB    KWL_D-KWNOLIST
          DB    KWL_E-KWNOLIST
          DB    KWL_F-KWNOLIST
          DB    KWL_G-KWNOLIST
          DB    KWL_H-KWNOLIST
          DB    KWL_I-KWNOLIST
          DB    0
          DB    KWL_K-KWNOLIST
          DB    KWL_L-KWNOLIST
          DB    KWL_M-KWNOLIST
          DB    KWL_N-KWL_N+1
          DB    KWL_O-KWL_N+1
          DB    KWL_P-KWL_N+1
          DB    0
          DB    KWL_R-KWL_N+1
          DB    KWL_S-KWL_N+1
          DB    KWL_T-KWL_N+1
          DB    KWL_U-KWL_N+1
          DB    KWL_V-KWL_N+1
          DB    KWL_W-KWL_N+1
          DB    KWL_X-KWL_N+1
          DB    KWL_Y-KWL_N+1
          DB    0
