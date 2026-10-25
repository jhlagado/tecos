CFGPRO EQU $0001
CPMBDOS EQU $0005
TRAFCB EQU $2024
FCB EQU $2000
SAVSTA EQU $2115
COMLEN EQU $0080
COMSTA EQU $0081
ERRCOM EQU $0001
TEXLIM EQU $214F
TEXTBASE EQU $3166
TEXCAP EQU $2151
LENGTH EQU $20C8
DOCGAPST EQU $214A
DOCGAPEN EQU $214C
DOCPENCH EQU $214E
DOCCHAFL EQU $2137
DOCRANOF EQU $213F
DOCRANTA EQU $2141
DOCRANCO EQU $2143
DOCSTA EQU $2129
DOCWOREN EQU $2153
DOCMATOF EQU $2145
DOCMATIN EQU $2147
DOCMATCO EQU $2149
DOCREM EQU $212B
DOCEND EQU $2138
DOCINS EQU $212F
DOCNEWLE EQU $213A
DOCWORFL EQU $213E
DOCINP EQU $212D
DOCCHAST EQU $2131
DOCCHARE EQU $2133
DOCCHAIN EQU $2135
DOCTAI EQU $213C
DOCERRRA EQU $0001
DOCERRTE EQU $0002
DOCERRCA EQU $0003
DOCERRAL EQU $0004
LOAPENCR EQU $20D4
FLAGNEW EQU $0080
DMA EQU $2048
HORHIG EQU $2124
CURSOR EQU $20CA
TOP EQU $20CC
HOR EQU $20CE
DESCOL EQU $20D0
FLAGS EQU $20D2
LAYFLA EQU $21DE
ERRTEX EQU $0003
ERRCAP EQU $0004
ERRSTO EQU $0005
SCRATCHC EQU $211A
STAFUL EQU $0002
STATUS EQU $20D3
STABOU EQU $0003
DESCOLHI EQU $2125
FLADESVA EQU $0004
COLHIG EQU $2127
SCRATCHA EQU $2116
TARCOLHI EQU $2128
LAYROWCO EQU $21DD
SCRATCHB EQU $2118
LAYTOPLI EQU $21DB
LAYORITO EQU $21D9
LAYBOU EQU $215B
LAYANC EQU $218B
LAYSCAPO EQU $21E1
LAYIND EQU $21E6
LAYSCACO EQU $21E3
LAYROWEN EQU $21DF
LAYORIHO EQU $21D6
LAYCUR EQU $21D0
LAYCURRO EQU $21D5
LAYCOL EQU $21D2
TEXROWS EQU $21F3
LAYDEL EQU $21E9
LAYFIR EQU $21E8
LAYDAM EQU $21E7
LAYSCRMV EQU $21F5
TRMICH EQU $3129
TRMSHA EQU $3118
ABIBAS EQU $FF00
ABIGEO EQU $FF09
COLUMNS EQU $21F2
DISSTAVA EQU $21ED
DISROW EQU $21F0
DISENDRO EQU $21F1
RENPOI EQU $211C
RENCOL EQU $211E
RENCOLHI EQU $2126
RENCOU EQU $2120
FLADIR EQU $0001
DISLASFL EQU $21EB
DISLASST EQU $21EC
DISLASCU EQU $21EE
CURSCRRO EQU $2122
CURSCRCO EQU $2123
STAMESCE EQU $21F4
STAHINLE EQU $0012
SCRWAN EQU $2200
TRMWMAP EQU $3131
SCRDIR EQU $3100
MAXROW EQU $0018
TRMPV EQU $3163
TRMROW EQU $3119
TRMSTAN EQU $0009
TRMHINT EQU $3130
TRMESC EQU $311C
TRMCOL EQU $311A
TRMATT EQU $311B
TRMPTR EQU $3161
TRMPAR EQU $311D
TRMPA2 EQU $311E
TRMSMAP EQU $3149
TRMFR EQU $3122
TRMKB EQU $3128
MAXCOL EQU $0050
TRMKK EQU $3127
TRMWP EQU $3123
TRMSP EQU $3164
TRMFC EQU $3125
TRMLL EQU $3126
PHYCOL EQU $3120
PHYROW EQU $311F
PHYATT EQU $3121
TRMSAV EQU $312A
STASAVCO EQU $0010
STASAV EQU $0001
STASAVCR EQU $0011
STASAVWR EQU $0012
STASAVCL EQU $0013
STASAVRE EQU $0014
STAUNNAM EQU $0005
STASAVRO EQU $0015
QUELEN EQU $20D4
QUECAP EQU $0040
OPFIND EQU $0008
STAFOU EQU $0080
STAWRA EQU $0083
STANOSEA EQU $008C
STANOTFO EQU $0087
OPREP EQU $000A
STAREP EQU $0091
QUEBUF EQU $20D5
SESOPC EQU $2153
SESBYT EQU $2154
SESOLDCU EQU $2155
SESOLDFL EQU $2157
SESOLDST EQU $2158
SESRESFL EQU $215A
SESOUT EQU $2159
BDOSVEC EQU $0006
MINTOP EQU $3666
STASIZ EQU $0100
WARMBOOT EQU $0000
OPINSERT EQU $0000
OPNEW EQU $0001
OPBAC EQU $0002
OPDELETE EQU $0003
OPFINNEX EQU $0009
OPLEFT EQU $0004
OPUP EQU $0006
OPDOWN EQU $0007
OPRIGHT EQU $0005
FLACONQU EQU $0002
STADIS EQU $0004
        ORG $0100
TRASTA:
        JP   ENTRY
CONFIG:
        DB   "ECFG"
        DB   $01
CFGCOL:
        DB   $50
CFGROW:
        DB   $18
CFGFLA:
        DB   CFGPRO
CALLBDOS:
BDOCODST:
CODSTA:
        PUSH IX
        PUSH IY
        CALL CPMBDOS
        POP  IY
        POP  IX
        RET
BUILDFCB:
        LD   BC,$000C
        LDIR
        XOR  A
        LD   B,$18
CLEFCBTA:
        LD   (DE),A
        INC  DE
        DJNZ CLEFCBTA
        RET
SETDMA:
        LD   C,$1A
        JR   CALLBDOS
TRACAL:
        LD   DE,TRAFCB
        JR   CALLBDOS
SELCAL:
        LD   DE,FCB
        JR   CALLBDOS
BDOCODEN:
PRECOM:
COMCODST:
        LD   HL,DEFNAM
        LD   DE,FCB
        CALL BUILDFCB
        LD   (SAVSTA),A
        LD   A,(COMLEN)
        LD   B,A
        LD   HL,COMSTA
        CALL COMSKISP
        JR   Z,COMREA
        LD   (SAVSTA),A
COMNAME:
        PUSH HL
        LD   C,B
        PUSH BC
        XOR  A
        LD   (FCB),A
        LD   HL,FCB+1
        LD   DE,FCB+2
        LD   BC,$000A
        LD   (HL),$20
        LDIR
        POP  BC
        POP  HL
        CALL COMPARNA
        JR   C,COMINV
        CALL COMSKISP
        JR   NZ,COMINV
COMREA:
        LD   HL,FCB+9
        LD   DE,BACEXT
        CALL COMEXTEQ
        JR   Z,COMINV
        LD   HL,FCB+9
        LD   DE,TEMEXT
        CALL COMEXTEQ
        JR   Z,COMINV
        XOR  A
        RET
COMINV:
        LD   A,ERRCOM
        SCF
        RET
COMSKISP:
        LD   A,B
        OR   A
        RET  Z
        LD   A,(HL)
        CP   $20
        RET  NZ
        INC  HL
        DEC  B
        JR   COMSKISP
COMPARNA:
        LD   IX,FCB+1
        LD   D,$08
        LD   C,$00
COMNAMBY:
        LD   A,B
        OR   A
        JR   Z,COMNAMDO
        LD   A,(HL)
        CP   $20
        JR   Z,COMNAMDO
        CP   $2E
        JR   NZ,COMNAMDA
        LD   A,D
        CP   $08
        JR   NZ,COMNAMBA
        LD   A,C
        OR   A
        JR   Z,COMNAMBA
        LD   IX,FCB+9
        LD   D,$03
        LD   C,$00
        JR   COMNAMTA
COMNAMDA:
        CP   $61
        JR   C,COMNAMCH
        CP   $7B
        JR   NC,COMNAMCH
        AND  $DF
COMNAMCH:
        CP   $21
        JR   C,COMNAMBA
        CP   $7F
        JR   NC,COMNAMBA
        CP   $2A
        JR   C,COMFILHI
        CP   $2D
        JR   C,COMNAMBA
        CP   $2F
        JR   Z,COMNAMBA
        CP   $3A
        JR   C,COMFILHI
        CP   $40
        JR   C,COMNAMBA
COMFILHI:
        CP   $5B
        JR   C,COMFILRE
        CP   $5E
        JR   C,COMNAMBA
        CP   $5F
        JR   Z,COMNAMBA
COMFILRE:
        OR   A
        INC  C
        PUSH AF
        LD   A,D
        CP   C
        JR   C,COMNAMOV
        POP  AF
        LD   (IX+0),A
        INC  IX
COMNAMTA:
        INC  HL
        DEC  B
        JR   COMNAMBY
COMNAMDO:
        LD   A,C
        OR   A
        JR   Z,COMNAMBA
        RET
COMNAMOV:
        POP  AF
COMNAMBA:
        SCF
        RET
COMEXTEQ:
        LD   B,$03
COMEXTLO:
        LD   A,(DE)
        CP   (HL)
        RET  NZ
        INC  DE
        INC  HL
        DJNZ COMEXTLO
        XOR  A
        RET
DOCSETLI:
DOCCODST:
COMCODEN:
        LD   (TEXLIM),HL
        LD   DE,TEXTBASE
        OR   A
        SBC  HL,DE
        LD   (TEXCAP),HL
        RET
DOCRES:
        LD   HL,$0000
        LD   (LENGTH),HL
        LD   (DOCGAPST),HL
        LD   HL,(TEXCAP)
        LD   (DOCGAPEN),HL
        LD   A,$02
        LD   (DOCPENCH),A
        XOR  A
        LD   (DOCCHAFL),A
        RET
DOCAPP:
        LD   DE,(LENGTH)
        LD   HL,(TEXCAP)
        OR   A
        SBC  HL,DE
        JR   Z,DOCAPPFU
        LD   HL,TEXTBASE
        ADD  HL,DE
        LD   (HL),A
        INC  DE
        LD   (LENGTH),DE
        LD   (DOCGAPST),DE
        PUSH AF
        LD   A,$02
        LD   (DOCPENCH),A
        POP  AF
        OR   A
        RET
DOCAPPFU:
        SCF
        RET
DOCREABY:
        LD   DE,(LENGTH)
        OR   A
        SBC  HL,DE
        JR   NC,DOCREAB1
        ADD  HL,DE
        CALL DOCPHYAD
        LD   A,(HL)
        OR   A
        RET
DOCREAB1:
        SCF
        RET
DOCPHYAD:
        LD   DE,(DOCGAPST)
        OR   A
        SBC  HL,DE
        JR   NC,DOCPHYSU
        ADD  HL,DE
        JR   DOCPHYBA
DOCPHYSU:
        LD   DE,(DOCGAPEN)
        ADD  HL,DE
DOCPHYBA:
        LD   DE,TEXTBASE
        ADD  HL,DE
        XOR  A
        RET
DOCREASP:
        LD   DE,(LENGTH)
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   NC,DOCREAS3
        LD   DE,(DOCGAPST)
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,DOCREAS2
        LD   DE,(LENGTH)
DOCREAS2:
        PUSH HL
        EX   DE,HL
        OR   A
        SBC  HL,DE
        LD   B,H
        LD   C,L
        POP  HL
        JP   DOCPHYAD
DOCREAS3:
        LD   BC,$0000
        SCF
        RET
DOCREAS1:
        LD   A,H
        OR   L
        JR   Z,DOCREAS3
        LD   DE,(LENGTH)
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,DOCBACVA
        JR   NZ,DOCREAS3
DOCBACVA:
        PUSH HL
        LD   DE,(DOCGAPST)
        OR   A
        SBC  HL,DE
        JR   C,DOCBACPR
        JR   Z,DOCBACPR
        LD   B,H
        LD   C,L
        POP  HL
        JR   DOCBACAD
DOCBACPR:
        POP  HL
        LD   B,H
        LD   C,L
DOCBACAD:
        DEC  HL
        JP   DOCPHYAD
DOCREARA:
        LD   (DOCRANOF),HL
        LD   (DOCRANTA),DE
        LD   (DOCRANCO),BC
        ADD  HL,BC
        JP   C,DOCRANER
        LD   DE,(LENGTH)
        OR   A
        SBC  HL,DE
        JP   C,DOCRANVA
        JP   NZ,DOCRANER
DOCRANVA:
        LD   A,B
        OR   C
        RET  Z
        LD   HL,(DOCRANTA)
        CALL DOCCHEEX
        RET  C
DOCREAR1:
        LD   HL,(DOCRANOF)
        CALL DOCREASP
        LD   DE,(DOCRANCO)
        PUSH HL
        LD   H,B
        LD   L,C
        OR   A
        SBC  HL,DE
        JR   C,DOCREAR2
        LD   B,D
        LD   C,E
DOCREAR2:
        POP  HL
        PUSH BC
        LD   DE,(DOCRANTA)
        LDIR
        LD   (DOCRANTA),DE
        POP  BC
        LD   HL,(DOCRANOF)
        ADD  HL,BC
        LD   (DOCRANOF),HL
        LD   HL,(DOCRANCO)
        OR   A
        SBC  HL,BC
        LD   (DOCRANCO),HL
        LD   A,H
        OR   L
        JR   NZ,DOCREAR1
        RET
DOCCHEEX:
        PUSH HL
        ADD  HL,BC
        JR   C,DOCEXTWR
        LD   DE,LENGTH
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,DOCEXTAR
        JR   Z,DOCEXTAR
        PUSH HL
        LD   DE,LENGTH+2
        OR   A
        SBC  HL,DE
        POP  HL
        JP   C,DOCALIER
DOCEXTAR:
        PUSH HL
        ADD  HL,BC
        JR   C,DOCEXTWR
        LD   DE,TEXTBASE
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,DOCEXTWO
        JR   Z,DOCEXTWO
        PUSH HL
        LD   DE,(TEXLIM)
        OR   A
        SBC  HL,DE
        POP  HL
        JP   C,DOCALIER
DOCEXTWO:
        PUSH HL
        ADD  HL,BC
        LD   DE,DOCSTA
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,DOCEXTRE
        JR   Z,DOCEXTRE
        LD   DE,DOCWOREN
        OR   A
        SBC  HL,DE
        JP   C,DOCALIER
DOCEXTRE:
        XOR  A
        RET
DOCEXTWR:
        POP  HL
        JP   DOCRANER
DOCMATLI:
        PUSH BC
        LD   (DOCMATOF),HL
        LD   (DOCMATIN),DE
        LD   A,C
        LD   (DOCMATCO),A
DOCMATSP:
        LD   HL,(DOCMATOF)
        CALL DOCREASP
        JR   C,DOCMATNO
        LD   DE,(DOCMATIN)
DOCMATLO:
        LD   A,(DE)
        CP   (HL)
        JR   NZ,DOCMATNO
        INC  HL
        INC  DE
        LD   A,(DOCMATCO)
        DEC  A
        LD   (DOCMATCO),A
        JR   Z,DOCMATYE
        PUSH HL
        LD   HL,(DOCMATOF)
        INC  HL
        LD   (DOCMATOF),HL
        POP  HL
        DEC  BC
        LD   A,B
        OR   C
        JR   NZ,DOCMATLO
        LD   (DOCMATIN),DE
        JR   DOCMATSP
DOCMATYE:
        XOR  A
        POP  BC
        RET
DOCMATNO:
        LD   A,$01
        OR   A
        POP  BC
        RET
DOCSPL:
        XOR  A
        LD   (DOCCHAFL),A
        LD   HL,(DOCSTA)
        LD   DE,(LENGTH)
        OR   A
        SBC  HL,DE
        JP   C,DOCSTAVA
        JP   NZ,DOCRANER
DOCSTAVA:
        LD   HL,(DOCSTA)
        LD   DE,(DOCREM)
        ADD  HL,DE
        JP   C,DOCRANER
        LD   (DOCEND),HL
        LD   DE,(LENGTH)
        OR   A
        SBC  HL,DE
        JP   C,DOCENDVA
        JP   NZ,DOCRANER
DOCENDVA:
        LD   HL,(DOCSTA)
        CALL DOCCHEEN
        RET  C
        LD   HL,(DOCEND)
        CALL DOCCHEEN
        RET  C
        LD   HL,(LENGTH)
        LD   DE,(DOCREM)
        OR   A
        SBC  HL,DE
        LD   DE,(DOCINS)
        ADD  HL,DE
        JP   C,DOCCAPER
        LD   (DOCNEWLE),HL
        LD   DE,(TEXCAP)
        OR   A
        SBC  HL,DE
        JP   C,DOCCAPVA
        JP   NZ,DOCCAPER
DOCCAPVA:
        LD   A,$01
        LD   (DOCWORFL),A
        LD   BC,(DOCINS)
        LD   A,B
        OR   C
        JR   Z,DOCINPVA
        LD   HL,(DOCINP)
        CALL DOCCHEEX
        RET  C
        LD   HL,(DOCINP)
        LD   D,$00
DOCVALIN:
        LD   A,(HL)
        LD   E,A
        LD   A,D
        OR   A
        LD   A,E
        JR   Z,DOCVALOR
        CP   $0A
        JP   NZ,DOCTEXER
        LD   D,$00
        JR   DOCVALNE
DOCVALOR:
        CP   $0D
        JR   NZ,DOCVALNO
        LD   D,$01
        JR   DOCVALNE
DOCVALNO:
        CP   $0A
        JR   Z,DOCVALNE
        CP   $09
        JR   Z,DOCVALN1
        CP   $20
        JP   C,DOCTEXER
        CP   $7F
        JP   NC,DOCTEXER
        JR   DOCVALN1
DOCVALNE:
        LD   A,$03
        LD   (DOCWORFL),A
DOCVALN1:
        INC  HL
        DEC  BC
        LD   A,B
        OR   C
        JR   NZ,DOCVALIN
        LD   A,D
        OR   A
        JP   NZ,DOCTEXER
DOCINPVA:
        LD   BC,(DOCREM)
        LD   HL,(DOCINS)
        LD   A,H
        OR   L
        OR   B
        OR   C
        RET  Z
        LD   A,B
        OR   C
        JR   Z,DOCREMSC
        LD   (DOCRANCO),BC
        LD   HL,(DOCSTA)
        LD   (DOCRANOF),HL
DOCREMSP:
        LD   HL,(DOCRANOF)
        CALL DOCREASP
        PUSH HL
        LD   HL,(DOCRANCO)
        OR   A
        SBC  HL,BC
        JR   NC,DOCREMS1
        LD   BC,(DOCRANCO)
DOCREMS1:
        LD   HL,(DOCRANOF)
        ADD  HL,BC
        LD   (DOCRANOF),HL
        LD   HL,(DOCRANCO)
        OR   A
        SBC  HL,BC
        LD   (DOCRANCO),HL
        POP  HL
DOCSCARE:
        LD   A,(HL)
        CP   $0A
        JR   NZ,DOCSCAR1
        LD   A,$03
        LD   (DOCWORFL),A
        JR   DOCREMSC
DOCSCAR1:
        INC  HL
        DEC  BC
        LD   A,B
        OR   C
        JR   NZ,DOCSCARE
        LD   HL,(DOCRANCO)
        LD   A,H
        OR   L
        JR   NZ,DOCREMSP
DOCREMSC:
        CALL DOCMOVGA
        LD   HL,(DOCGAPEN)
        LD   DE,(DOCREM)
        ADD  HL,DE
        LD   (DOCGAPEN),HL
        LD   BC,(DOCINS)
        LD   A,B
        OR   C
        JR   Z,DOCPUB
        LD   HL,(DOCGAPST)
        LD   DE,TEXTBASE
        ADD  HL,DE
        EX   DE,HL
        LD   HL,(DOCINP)
        LDIR
        LD   HL,(DOCGAPST)
        LD   DE,(DOCINS)
        ADD  HL,DE
        LD   (DOCGAPST),HL
DOCPUB:
        LD   HL,(DOCNEWLE)
        LD   (LENGTH),HL
        LD   HL,(DOCSTA)
        LD   (DOCCHAST),HL
        LD   HL,(DOCREM)
        LD   (DOCCHARE),HL
        LD   HL,(DOCINS)
        LD   (DOCCHAIN),HL
        LD   A,(DOCWORFL)
        LD   (DOCCHAFL),A
        LD   A,(DOCPENCH)
        CP   $02
        JR   NC,DOCCHACO
        INC  A
        LD   (DOCPENCH),A
DOCCHACO:
        XOR  A
        RET
DOCACKCH:
        XOR  A
        LD   (DOCPENCH),A
        RET
DOCMOVGA:
        LD   HL,(DOCGAPEN)
        LD   DE,(DOCGAPST)
        OR   A
        SBC  HL,DE
        JR   Z,DOCMOVEM
        LD   HL,(DOCSTA)
        OR   A
        SBC  HL,DE
        RET  Z
        JR   C,DOCMOVLE
        LD   (DOCTAI),HL
        LD   B,H
        LD   C,L
        LD   HL,(DOCGAPST)
        LD   DE,TEXTBASE
        ADD  HL,DE
        PUSH HL
        LD   HL,(DOCGAPEN)
        ADD  HL,DE
        POP  DE
        LDIR
        LD   HL,(DOCGAPEN)
        LD   DE,(DOCTAI)
        ADD  HL,DE
        JR   DOCMOVPU
DOCMOVLE:
        LD   HL,(DOCGAPST)
        LD   DE,(DOCSTA)
        OR   A
        SBC  HL,DE
        LD   (DOCTAI),HL
        LD   B,H
        LD   C,L
        LD   HL,(DOCGAPEN)
        LD   DE,TEXTBASE-1
        ADD  HL,DE
        PUSH HL
        LD   HL,(DOCGAPST)
        ADD  HL,DE
        POP  DE
        LDDR
        LD   HL,(DOCGAPEN)
        LD   DE,(DOCTAI)
        OR   A
        SBC  HL,DE
DOCMOVPU:
        LD   (DOCGAPEN),HL
        LD   HL,(DOCSTA)
        LD   (DOCGAPST),HL
        OR   A
        RET
DOCMOVEM:
        LD   HL,(DOCSTA)
        LD   (DOCGAPST),HL
        LD   (DOCGAPEN),HL
        OR   A
        RET
DOCCHEEN:
        LD   A,H
        OR   L
        RET  Z
        DEC  HL
        CALL DOCREABY
        CP   $0D
        JP   Z,DOCTEXER
        OR   A
        RET
DOCRANER:
        LD   A,DOCERRRA
        SCF
        RET
DOCTEXER:
        LD   A,DOCERRTE
        SCF
        RET
DOCCAPER:
        LD   A,DOCERRCA
        SCF
        RET
DOCALIER:
        LD   A,DOCERRAL
        SCF
        RET
LOADFILE:
DOCCODEN:
LOACODST:
        XOR  A
        LD   (LOAPENCR),A
        CALL DOCRES
        LD   A,(FCB+1)
        CP   $20
        LD   A,FLAGNEW
        JR   Z,LOARES
        LD   C,$0F
        CALL SELCAL
        INC  A
        JR   Z,LOANOTFO
        LD   DE,DMA
        CALL SETDMA
LOAREC:
        LD   C,$14
        CALL SELCAL
        OR   A
        JR   Z,LOASCARE
        DEC  A
        JR   Z,LOAPHYEO
        JR   LOASTO
LOASCARE:
        LD   HL,DMA
        LD   B,$80
LOADBYTE:
        LD   A,(HL)
        CP   $1A
        JR   Z,LOATEXEO
        CALL LOAVALBY
        JR   C,LOATEXER
        PUSH HL
        CALL LOAAPP
        POP  HL
        JR   C,LOACAP
        INC  HL
        DJNZ LOADBYTE
        JR   LOAREC
LOATEXEO:
        LD   A,(LOAPENCR)
        OR   A
        JR   NZ,LOATEXER
        JR   LOACLO
LOAPHYEO:
        LD   A,(LOAPENCR)
        OR   A
        JR   NZ,LOATEXER
LOACLO:
        LD   C,$10
        CALL SELCAL
        INC  A
        JR   Z,LOASTO
        XOR  A
LOARES:
        LD   HL,$0000
        LD   (HORHIG),HL
        LD   (CURSOR),HL
        LD   (TOP),HL
        LD   (HOR),HL
        LD   (DESCOL),HL
        LD   L,A
        LD   (FLAGS),HL
        LD   A,(LAYFLA)
        AND  $FB
        LD   (LAYFLA),A
        RET
LOANOTFO:
        LD   A,$81
        OR   A
        JR   LOARES
LOATEXER:
        LD   A,ERRTEX
        SCF
        RET
LOACAP:
        LD   A,ERRCAP
        SCF
        RET
LOASTO:
        LD   A,ERRSTO
        SCF
        RET
LOAVALBY:
        LD   C,A
        LD   A,(LOAPENCR)
        OR   A
        JR   Z,LOAVALOR
        LD   A,C
        CP   $0A
        JR   NZ,LOAVALBA
        XOR  A
        LD   (LOAPENCR),A
        LD   A,C
        RET
LOAVALOR:
        LD   A,C
        CP   $0D
        JR   Z,LOAVALCR
        CP   $09
        JR   Z,LOAVALGO
        CP   $0A
        JR   Z,LOAVALGO
        CP   $20
        JR   C,LOAVALBA
        CP   $7F
        JR   NC,LOAVALBA
LOAVALGO:
        OR   A
        RET
LOAVALCR:
        LD   A,$01
        LD   (LOAPENCR),A
        LD   A,C
        OR   A
        RET
LOAVALBA:
        LD   A,C
        SCF
        RET
LOAAPP:
        JP   DOCAPP
LOACODEN:
BUFCODST:
BUFINSBY:
        LD   (SCRATCHC),A
        LD   HL,$0001
        JR   BUFINS
BUFINSNE:
        LD   HL,$0A0D
        LD   (SCRATCHC),HL
        LD   HL,$0002
BUFINS:
        LD   (DOCINS),HL
        LD   HL,SCRATCHC
        LD   (DOCINP),HL
        LD   HL,$0000
        LD   (DOCREM),HL
        LD   HL,(CURSOR)
        LD   (DOCSTA),HL
        CALL DOCSPL
        JR   C,BUFDOCFA
        LD   HL,(CURSOR)
        LD   DE,(DOCINS)
        ADD  HL,DE
        LD   (CURSOR),HL
        JP   BUFCHA
BUFBAC:
        LD   HL,(CURSOR)
        LD   A,H
        OR   L
        JP   Z,BUFBOU
        DEC  HL
        PUSH HL
        CALL DOCREABY
        POP  HL
        CP   $0A
        JR   NZ,BUFBACON
        LD   A,H
        OR   L
        JR   Z,BUFBACON
        DEC  HL
        PUSH HL
        CALL DOCREABY
        POP  HL
        CP   $0D
        JR   Z,BUFBACTW
        INC  HL
BUFBACON:
        LD   A,$01
        JR   BUFBACAP
BUFBACTW:
        LD   A,$02
BUFBACAP:
        LD   (DOCSTA),HL
        CALL BUFDELAT
        RET  C
        LD   HL,(DOCSTA)
        LD   (CURSOR),HL
        OR   A
        RET
BUFDEL:
        LD   HL,(CURSOR)
        CALL DOCREABY
        JP   C,BUFBOU
        CP   $0D
        LD   A,$01
        JR   NZ,BUFDELSP
        LD   A,$02
BUFDELSP:
        LD   HL,(CURSOR)
        LD   (DOCSTA),HL
BUFDELAT:
        LD   L,A
        LD   H,$00
        LD   (DOCREM),HL
        LD   HL,$0000
        LD   (DOCINS),HL
        LD   (DOCINP),HL
        CALL DOCSPL
        JR   NC,BUFCHA
BUFDOCFA:
        CP   DOCERRCA
        JP   NZ,BUFBOU
BUFFUL:
        LD   A,STAFUL
        LD   (STATUS),A
        SCF
        RET
BUFCHA:
        LD   HL,FLAGS
        SET  0,(HL)
        XOR  A
        LD   (STATUS),A
        RET
BUFBOU:
        LD   A,STABOU
        LD   (STATUS),A
        SCF
        RET
BUFBYTAT:
        JP   DOCREABY
BUFCODEN:
MOVELEFT:
NAVCODST:
        LD   HL,(CURSOR)
        LD   A,H
        OR   L
        JR   Z,BUFBOU
        DEC  HL
        PUSH HL
        CALL BUFBYTAT
        POP  HL
        CP   $0A
        JR   NZ,MOVLEFST
        LD   A,H
        OR   L
        JR   Z,MOVLEFST
        DEC  HL
        PUSH HL
        CALL BUFBYTAT
        POP  HL
        CP   $0D
        JR   Z,MOVLEFST
        INC  HL
MOVLEFST:
        LD   (CURSOR),HL
        JR   NAVHORDO
MOVRIG:
        LD   HL,(CURSOR)
        PUSH HL
        CALL BUFBYTAT
        POP  HL
        JR   C,BUFBOU
        INC  HL
        CP   $0D
        JR   NZ,MOVRIGST
        INC  HL
MOVRIGST:
        LD   (CURSOR),HL
NAVHORDO:
        LD   A,(FLAGS)
        AND  $F9
        LD   (FLAGS),A
        XOR  A
        LD   (STATUS),A
        RET
MOVEUP:
        CALL NAVPREVE
        LD   HL,(CURSOR)
        CALL NAVLINST
        LD   A,H
        OR   L
        JR   Z,BUFBOU
        DEC  HL
        CALL NAVLINST
        LD   DE,(DESCOL)
        LD   A,(DESCOLHI)
        CALL NAVOFFFO
        LD   (CURSOR),HL
        XOR  A
        LD   (STATUS),A
        RET
MOVEDOWN:
        CALL NAVPREVE
        LD   HL,(CURSOR)
        CALL NAVLINST
        CALL NAVNEXLI
        JP   C,BUFBOU
        LD   DE,(DESCOL)
        LD   A,(DESCOLHI)
        CALL NAVOFFFO
        LD   (CURSOR),HL
        XOR  A
        LD   (STATUS),A
        RET
NAVPREVE:
        LD   A,(FLAGS)
        AND  FLADESVA
        JR   NZ,NAVVERRE
        CALL NAVCURCO
        LD   (DESCOL),HL
        LD   (DESCOLHI),A
        LD   A,(FLAGS)
        OR   FLADESVA
        LD   (FLAGS),A
NAVVERRE:
        LD   A,(FLAGS)
        AND  $FD
        LD   (FLAGS),A
        RET
NAVLINST:
        CALL LAYFINLI
        RET  NC
        LD   A,H
        OR   L
        RET  Z
NAVLINS2:
        DEC  HL
        PUSH HL
        CALL BUFBYTAT
        POP  HL
        CP   $0A
        JR   NZ,NAVLINS1
        INC  HL
        RET
NAVLINS1:
        LD   A,H
        OR   L
        JR   NZ,NAVLINS2
        RET
NAVNEXLI:
        CALL LAYNEXLI
        RET  Z
NAVNEXL1:
        PUSH HL
        CALL BUFBYTAT
        POP  HL
        RET  C
        INC  HL
        CP   $0A
        JR   NZ,NAVNEXL1
        OR   A
        RET
NAVCURCO:
        JP   LAYCURC1
NAVCURC1:
        XOR  A
        LD   (COLHIG),A
        LD   HL,(CURSOR)
        LD   (SCRATCHA),HL
        CALL NAVLINST
        LD   DE,$0000
NAVCOLLO:
        PUSH HL
        LD   BC,(SCRATCHA)
        OR   A
        SBC  HL,BC
        POP  HL
        JR   Z,NAVCOLDO
        PUSH HL
        PUSH DE
        CALL BUFBYTAT
        POP  DE
        POP  HL
        JR   C,NAVCOLDO
        CP   $09
        JR   Z,NAVCOLTA
        INC  DE
        LD   A,D
        OR   E
        JR   NZ,NAVCOLNE
        JR   NAVCOLCA
NAVCOLTA:
        EX   DE,HL
        CALL NAVNEXTA
        EX   DE,HL
        JR   NC,NAVCOLNE
NAVCOLCA:
        LD   A,(COLHIG)
        INC  A
        LD   (COLHIG),A
NAVCOLNE:
        INC  HL
        JR   NAVCOLLO
NAVCOLDO:
        EX   DE,HL
        LD   A,(COLHIG)
        OR   A
        RET
NAVNEXTA:
        LD   A,L
        OR   $07
        INC  A
        LD   L,A
        RET  NZ
        INC  H
        RET  NZ
        SCF
        RET
NAVOFFFO:
        LD   (TARCOLHI),A
        XOR  A
        LD   (COLHIG),A
        LD   (SCRATCHA),DE
        LD   BC,$0000
NAVOFFLO:
        LD   (SCRATCHC),HL
        PUSH HL
        CALL BUFBYTAT
        POP  HL
        RET  C
        CP   $0A
        RET  Z
        CP   $0D
        RET  Z
        CP   $09
        JR   Z,NAVOFFTA
        INC  BC
        LD   A,B
        OR   C
        JR   NZ,NAVOFFCO
        JR   NAVOFFCA
NAVOFFTA:
        LD   H,B
        LD   L,C
        CALL NAVNEXTA
        LD   B,H
        LD   C,L
        JR   NC,NAVOFFCO
NAVOFFCA:
        LD   A,(COLHIG)
        INC  A
        LD   (COLHIG),A
NAVOFFCO:
        LD   A,(TARCOLHI)
        LD   D,A
        LD   A,(COLHIG)
        CP   D
        JR   C,NAVOFFT1
        JR   NZ,NAVOFFRE
        LD   H,B
        LD   L,C
        LD   DE,(SCRATCHA)
        OR   A
        SBC  HL,DE
        JR   C,NAVOFFT1
        JR   Z,NAVOFFT1
NAVOFFRE:
        LD   HL,(SCRATCHC)
        RET
NAVOFFT1:
        LD   HL,(SCRATCHC)
        INC  HL
        JR   NAVOFFLO
LAYCODST:
NAVCODEN:
LAYRES:
        LD   A,(LAYFLA)
        AND  $04
        LD   (LAYFLA),A
        XOR  A
        LD   (LAYROWCO),A
        RET
LAYTOPCH:
        LD   A,(DOCPENCH)
        OR   A
        RET  Z
        CP   $02
        JR   NC,LAYTOPIN
        LD   HL,(DOCCHAST)
        LD   DE,(TOP)
        OR   A
        SBC  HL,DE
        JR   C,LAYTOPIN
        JR   Z,LAYTOPIN
        RET
LAYTOPIN:
        LD   A,(LAYFLA)
        AND  $FB
        LD   (LAYFLA),A
        RET
LAYCOUNT:
        LD   (SCRATCHA),HL
        LD   (SCRATCHB),DE
        LD   BC,$0000
LAYCTLO:
        LD   HL,(SCRATCHA)
        LD   DE,(SCRATCHB)
        OR   A
        SBC  HL,DE
        RET  Z
        LD   HL,(SCRATCHA)
        CALL DOCREABY
        JR   C,LAYCTEN
        CP   $0A
        JR   NZ,LAYCTNX
        INC  BC
LAYCTNX:
        LD   HL,(SCRATCHA)
        INC  HL
        LD   (SCRATCHA),HL
        JR   LAYCTLO
LAYCTEN:
        RET
LAYTOPUP:
        LD   A,(LAYFLA)
        AND  $04
        JR   NZ,LAYTOPVA
        LD   HL,$0000
        LD   DE,(TOP)
        CALL LAYCOUNT
        LD   (LAYTOPLI),BC
        JR   LAYTOPSE
LAYTOPVA:
        LD   HL,(TOP)
        LD   DE,(LAYORITO)
        OR   A
        SBC  HL,DE
        JR   Z,LAYTOPSE
        JR   C,LAYTOPBA
        LD   HL,(LAYORITO)
        LD   DE,(TOP)
        CALL LAYCOUNT
        LD   HL,(LAYTOPLI)
        ADD  HL,BC
        LD   (LAYTOPLI),HL
        JR   LAYTOPSE
LAYTOPBA:
        LD   HL,(TOP)
        LD   DE,(LAYORITO)
        CALL LAYCOUNT
        LD   HL,(LAYTOPLI)
        OR   A
        SBC  HL,BC
        LD   (LAYTOPLI),HL
LAYTOPSE:
        LD   A,(LAYFLA)
        OR   $04
        LD   (LAYFLA),A
        RET
LAYBOU1:
        ADD  A,A
        LD   E,A
        LD   D,$00
        LD   HL,LAYBOU
        ADD  HL,DE
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        EX   DE,HL
        RET
LAYANCAD:
        LD   E,A
        ADD  A,A
        ADD  A,E
        LD   E,A
        LD   D,$00
        LD   HL,LAYANC
        ADD  HL,DE
        RET
LAYFINLI:
        LD   A,(DOCPENCH)
        OR   A
        JR   NZ,LAYFINIM
LAYFINOL:
        PUSH BC
        LD   (LAYSCAPO),HL
        LD   A,(LAYFLA)
        AND  $01
        JR   Z,LAYFINMI
        XOR  A
        LD   (LAYIND),A
LAYFINLO:
        LD   A,(LAYIND)
        CALL LAYBOU1
        LD   DE,(LAYSCAPO)
        OR   A
        SBC  HL,DE
        JR   C,LAYFINNE
        JR   NZ,LAYFINMI
LAYFINNE:
        LD   A,(LAYIND)
        INC  A
        CALL LAYBOU1
        LD   DE,(LAYSCAPO)
        OR   A
        SBC  HL,DE
        JR   C,LAYFINAD
        JR   NZ,LAYFINHI
        LD   A,(LAYIND)
        INC  A
        LD   B,A
        LD   A,(LAYROWCO)
        CP   B
        JR   NZ,LAYFINAD
        LD   A,(LAYIND)
        CALL LAYBOU1
        LD   DE,(LAYSCAPO)
        OR   A
        SBC  HL,DE
        JR   Z,LAYFINHI
        LD   HL,(LAYSCAPO)
        DEC  HL
        CALL DOCREABY
        CP   $0A
        JR   Z,LAYFINMI
        JR   LAYFINHI
LAYFINAD:
        LD   A,(LAYIND)
        INC  A
        LD   (LAYIND),A
        LD   B,A
        LD   A,(LAYROWCO)
        CP   B
        JR   NZ,LAYFINLO
LAYFINMI:
        LD   HL,(LAYSCAPO)
        POP  BC
LAYFINIM:
        SCF
        RET
LAYFINHI:
        LD   A,(LAYIND)
        CALL LAYBOU1
        LD   A,(LAYIND)
        POP  BC
        OR   A
        RET
LAYNEXLI:
        LD   DE,(LENGTH)
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,LAYNEXLO
        JR   NZ,LAYNEXMI
        JR   LAYNEXEN
LAYNEXLO:
        CALL LAYFINLI
        JR   C,LAYNEXMI
        INC  A
        CALL LAYBOU1
        PUSH HL
        LD   DE,(LENGTH)
        OR   A
        SBC  HL,DE
        POP  HL
        JR   NZ,LAYNEXHI
        LD   A,H
        OR   L
        JR   Z,LAYNEXEN
        PUSH HL
        DEC  HL
        CALL DOCREABY
        CP   $0A
        POP  HL
        JR   NZ,LAYNEXEN
LAYNEXHI:
        XOR  A
        RET
LAYNEXEN:
        XOR  A
        SCF
        RET
LAYNEXMI:
        LD   A,$01
        OR   A
        RET
LAYADVCO:
        CP   $09
        LD   HL,(LAYSCACO)
        JR   Z,LAYADVTA
        INC  HL
        LD   (LAYSCACO),HL
        LD   A,H
        OR   L
        RET  NZ
        JR   LAYADVCA
LAYADVTA:
        CALL NAVNEXTA
        LD   (LAYSCACO),HL
        RET  NC
LAYADVCA:
        LD   A,(LAYSCACO+2)
        INC  A
        LD   (LAYSCACO+2),A
        RET
LAYCOMHO:
        LD   A,(HORHIG)
        LD   D,A
        LD   A,(LAYSCACO+2)
        CP   D
        RET  NZ
        LD   HL,(LAYSCACO)
        LD   DE,(HOR)
        OR   A
        SBC  HL,DE
        RET
LAYGETRO:
        LD   (LAYIND),A
        LD   B,A
        LD   A,(LAYROWCO)
        CP   B
        JP   Z,LAYBLAAB
        JP   C,LAYBLAAB
        LD   A,B
        CALL LAYBOU1
        LD   (SCRATCHA),HL
        LD   A,(LAYIND)
        INC  A
        CALL LAYBOU1
        LD   (LAYROWEN),HL
        LD   DE,(SCRATCHA)
        OR   A
        SBC  HL,DE
        JR   Z,LAYENDRE
        LD   HL,(LAYROWEN)
        DEC  HL
        PUSH HL
        CALL DOCREABY
        POP  HL
        CP   $0A
        JR   NZ,LAYENDRE
        LD   (LAYROWEN),HL
        LD   DE,(SCRATCHA)
        OR   A
        SBC  HL,DE
        JR   Z,LAYENDRE
        LD   HL,(LAYROWEN)
        DEC  HL
        PUSH HL
        CALL DOCREABY
        POP  HL
        CP   $0D
        JR   NZ,LAYENDRE
        LD   (LAYROWEN),HL
LAYENDRE:
        LD   A,(LAYIND)
        CALL LAYANCAD
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        INC  HL
        LD   A,(HL)
        CP   $FF
        JR   Z,LAYANCCO
        BIT  7,A
        JR   NZ,LAYANCEN
        LD   (LAYSCAPO),DE
        LD   E,A
        LD   D,$00
        LD   HL,(LAYORIHO)
        OR   A
        SBC  HL,DE
        LD   (LAYSCACO),HL
        LD   A,(LAYORIHO+2)
        SBC  A,$00
        LD   (LAYSCACO+2),A
        JR   LAYSEEDI
LAYANCEN:
        AND  $07
        LD   (LAYSCACO+2),A
        LD   (LAYSCACO),DE
        LD   HL,(LAYROWEN)
        LD   (LAYSCAPO),HL
        JR   LAYSEEDI
LAYANCCO:
        LD   HL,(SCRATCHA)
        LD   (LAYSCAPO),HL
        LD   HL,$0000
        LD   (LAYSCACO),HL
        XOR  A
        LD   (LAYSCACO+2),A
LAYSEEDI:
        CALL LAYCOMHO
        JR   C,LAYSEEFO
        JR   Z,LAYSEEFO
LAYSEEBA:
        LD   HL,(LAYSCAPO)
        DEC  HL
        LD   (LAYSCAPO),HL
        CALL DOCREABY
        CP   $09
        JR   Z,LAYBACTA
        LD   HL,(LAYSCACO)
        LD   DE,$0001
        OR   A
        SBC  HL,DE
        LD   (LAYSCACO),HL
        LD   A,(LAYSCACO+2)
        SBC  A,$00
        LD   (LAYSCACO+2),A
        JR   LAYBACCO
LAYBACTA:
        LD   HL,(LAYSCAPO)
        LD   B,$00
LAYBACT2:
        LD   DE,(SCRATCHA)
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   Z,LAYBACT1
        DEC  HL
        PUSH HL
        CALL DOCREABY
        POP  HL
        CP   $09
        JR   Z,LAYBACT1
        INC  B
        JR   LAYBACT2
LAYBACT1:
        LD   A,B
        AND  $07
        LD   B,A
        LD   A,$08
        SUB  B
        LD   E,A
        LD   D,$00
        LD   HL,(LAYSCACO)
        OR   A
        SBC  HL,DE
        LD   (LAYSCACO),HL
        LD   A,(LAYSCACO+2)
        SBC  A,$00
        LD   (LAYSCACO+2),A
LAYBACCO:
        CALL LAYCOMHO
        JR   C,LAYSEEFO
        JR   NZ,LAYSEEBA
LAYSEEFO:
        LD   HL,(LAYSCAPO)
        LD   DE,(LAYROWEN)
        OR   A
        SBC  HL,DE
        JP   Z,LAYSTOEN
        LD   HL,(LAYSCACO)
        PUSH HL
        LD   A,(LAYSCACO+2)
        PUSH AF
        LD   HL,(LAYSCAPO)
        CALL DOCREABY
        CALL LAYADVCO
        CALL LAYCOMHO
        JR   C,LAYSEETA
        JR   Z,LAYSEETA
        POP  AF
        LD   (LAYSCACO+2),A
        POP  HL
        LD   (LAYSCACO),HL
        JR   LAYSTONO
LAYSEETA:
        POP  AF
        POP  HL
        LD   HL,(LAYSCAPO)
        INC  HL
        LD   (LAYSCAPO),HL
        JR   LAYSEEFO
LAYSTONO:
        LD   HL,(HOR)
        LD   DE,(LAYSCACO)
        OR   A
        SBC  HL,DE
        LD   B,L
        LD   A,(LAYIND)
        CALL LAYANCAD
        LD   DE,(LAYSCAPO)
        LD   (HL),E
        INC  HL
        LD   (HL),D
        INC  HL
        LD   (HL),B
        OR   A
        JR   LAYROWRE
LAYSTOEN:
        LD   A,(LAYIND)
        CALL LAYANCAD
        LD   DE,(LAYSCACO)
        LD   (HL),E
        INC  HL
        LD   (HL),D
        INC  HL
        LD   A,(LAYSCACO+2)
        OR   $80
        LD   (HL),A
        SCF
LAYROWRE:
        LD   HL,(LAYSCAPO)
        LD   DE,(LAYSCACO)
        LD   A,(LAYSCACO+2)
        RET
LAYBLAAB:
        LD   HL,(LENGTH)
        LD   (LAYROWEN),HL
        LD   DE,$0000
        XOR  A
        SCF
        RET
LAYCURC1:
        LD   A,(DOCPENCH)
        OR   A
        JR   NZ,LAYCURCO
        LD   A,(LAYFLA)
        AND  $02
        JR   Z,LAYCURLO
        LD   HL,(LAYCUR)
        LD   DE,(CURSOR)
        OR   A
        SBC  HL,DE
        JR   Z,LAYCURCA
LAYCURLO:
        LD   HL,(CURSOR)
        CALL LAYFINLI
        JR   C,LAYCURCO
        LD   (LAYCURRO),A
        CALL LAYGETRO
        LD   HL,(CURSOR)
        LD   DE,(LAYSCAPO)
        OR   A
        SBC  HL,DE
        JR   C,LAYCURCO
LAYCURSC:
        LD   HL,(LAYSCAPO)
        LD   DE,(CURSOR)
        OR   A
        SBC  HL,DE
        JR   Z,LAYCURS1
        LD   HL,(LAYSCAPO)
        CALL DOCREABY
        CALL LAYADVCO
        LD   HL,(LAYSCAPO)
        INC  HL
        LD   (LAYSCAPO),HL
        JR   LAYCURSC
LAYCURS1:
        LD   HL,(LAYSCACO)
        LD   A,(LAYSCACO+2)
        JR   LAYCURST
LAYCURCO:
        CALL NAVCURC1
        PUSH AF
        LD   A,$FF
        LD   (LAYCURRO),A
        POP  AF
LAYCURST:
        LD   (LAYCOL),HL
        LD   (LAYCOL+2),A
        LD   HL,(CURSOR)
        LD   (LAYCUR),HL
        LD   HL,LAYFLA
        SET  1,(HL)
LAYCURCA:
        LD   HL,(LAYCOL)
        LD   A,(LAYCOL+2)
        OR   A
        RET
LAYWRIBO:
        ADD  A,A
        LD   L,A
        LD   H,$00
        PUSH DE
        LD   DE,LAYBOU
        ADD  HL,DE
        POP  DE
        LD   (HL),E
        INC  HL
        LD   (HL),D
        RET
LAYBUI:
        LD   A,(LAYFLA)
        AND  $04
        LD   (LAYFLA),A
        XOR  A
        LD   (LAYIND),A
        LD   DE,(TOP)
        CALL LAYWRIBO
LAYBUIRO:
        LD   A,(LAYIND)
        CALL LAYBOU1
        CALL NAVNEXLI
        PUSH AF
        EX   DE,HL
        LD   A,(LAYIND)
        INC  A
        CALL LAYWRIBO
        POP  AF
        JR   C,LAYBUIDO
        LD   A,(LAYIND)
        INC  A
        LD   HL,TEXROWS
        CP   (HL)
        JR   Z,LAYBUIFU
        LD   (LAYIND),A
        JR   LAYBUIRO
LAYBUIDO:
        LD   A,(LAYIND)
        INC  A
LAYBUIFU:
        LD   (LAYROWCO),A
        LD   HL,LAYANC
        LD   DE,LAYANC+1
        LD   BC,$0044
        LD   (HL),$FF
        LDIR
        LD   HL,(TOP)
        LD   (LAYORITO),HL
        LD   A,(LAYFLA)
        AND  $04
        OR   $01
        LD   (LAYFLA),A
        RET
LAYADJSI:
        LD   HL,(DOCCHAIN)
        LD   DE,(DOCCHARE)
        OR   A
        SBC  HL,DE
        LD   (LAYDEL),HL
        LD   A,(LAYFIR)
        INC  A
        LD   (LAYIND),A
LAYADJBO:
        LD   A,(LAYIND)
        CALL LAYBOU1
        LD   DE,(LAYDEL)
        ADD  HL,DE
        EX   DE,HL
        LD   A,(LAYIND)
        CALL LAYWRIBO
        LD   A,(LAYIND)
        LD   B,A
        LD   A,(LAYROWCO)
        CP   B
        JR   Z,LAYADJA1
        LD   A,B
        INC  A
        LD   (LAYIND),A
        JR   LAYADJBO
LAYADJA1:
        LD   A,(LAYFIR)
        LD   (LAYIND),A
LAYADJAN:
        LD   A,(LAYIND)
        CALL LAYANCAD
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        INC  HL
        LD   A,(LAYIND)
        LD   B,A
        LD   A,(LAYFIR)
        CP   B
        JR   NZ,LAYADJLA
        BIT  7,(HL)
        JR   NZ,LAYINVAN
        PUSH HL
        EX   DE,HL
        LD   DE,(DOCCHAST)
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,LAYADJNE
        JR   Z,LAYADJNE
LAYINVAN:
        LD   (HL),$FF
        JR   LAYADJNE
LAYADJLA:
        BIT  7,(HL)
        JR   NZ,LAYADJNE
        PUSH HL
        EX   DE,HL
        LD   DE,(LAYDEL)
        ADD  HL,DE
        EX   DE,HL
        POP  HL
        DEC  HL
        LD   (HL),D
        DEC  HL
        LD   (HL),E
LAYADJNE:
        LD   A,(LAYIND)
        INC  A
        LD   (LAYIND),A
        LD   B,A
        LD   A,(LAYROWCO)
        CP   B
        JR   NZ,LAYADJAN
        LD   HL,LAYFLA
        RES  1,(HL)
        RET
LAYSCRL:
        LD   A,(LAYFLA)
        AND  $01
        JP   Z,LAYSCNO
        LD   A,(LAYDAM)
        LD   HL,DOCPENCH
        OR   (HL)
        JP   NZ,LAYSCNO
        LD   HL,(TOP)
        LD   DE,(LAYORITO)
        OR   A
        SBC  HL,DE
        JP   NZ,LAYSCNO
        LD   HL,(CURSOR)
        CALL NAVLINST
        LD   (SCRATCHA),HL
        LD   A,(LAYROWCO)
        LD   HL,TEXROWS
        CP   (HL)
        JR   NZ,LAYSCUP
        CALL LAYBOU1
        LD   DE,(SCRATCHA)
        OR   A
        SBC  HL,DE
        JR   NZ,LAYSCUP
        LD   A,(TEXROWS)
        ADD  A,A
        LD   C,A
        LD   B,$00
        LD   HL,LAYBOU+2
        LD   DE,LAYBOU
        LDIR
        CALL LAYSCAN
        LD   HL,LAYANC+3
        LD   DE,LAYANC
        LDIR
        EX   DE,HL
        CALL LAYSCINV
        LD   A,(TEXROWS)
        DEC  A
        PUSH AF
        CALL LAYBOU1
        LD   DE,LAYFLA
        EX   DE,HL
        RES  0,(HL)
        EX   DE,HL
        CALL NAVNEXLI
        LD   DE,LAYFLA
        EX   DE,HL
        SET  0,(HL)
        EX   DE,HL
        EX   DE,HL
        LD   A,(TEXROWS)
        CALL LAYWRIBO
        LD   HL,(LAYBOU)
        POP  BC
        LD   A,$04
        JR   LAYSCDO
LAYSCUP:
        LD   HL,(SCRATCHA)
        CALL NAVNEXLI
        JR   C,LAYSCNO
        LD   DE,(TOP)
        OR   A
        SBC  HL,DE
        JR   NZ,LAYSCNO
        LD   A,(LAYROWCO)
        INC  A
        LD   HL,TEXROWS
        CP   (HL)
        JR   C,LAYSCUN
        LD   A,(HL)
LAYSCUN:
        LD   (LAYROWCO),A
        ADD  A,A
        LD   C,A
        LD   B,$00
        LD   HL,LAYBOU-1
        ADD  HL,BC
        LD   D,H
        LD   E,L
        INC  DE
        INC  DE
        LDDR
        CALL LAYSCAN
        LD   HL,LAYANC-1
        ADD  HL,BC
        LD   D,H
        LD   E,L
        INC  DE
        INC  DE
        INC  DE
        LDDR
        LD   HL,LAYANC
        CALL LAYSCINV
        LD   HL,(SCRATCHA)
        LD   (LAYBOU),HL
        LD   B,$00
        LD   A,$05
LAYSCDO:
        LD   (TOP),HL
        LD   (LAYSCRMV),A
        LD   A,B
        LD   (LAYFIR),A
        OR   A
        RET
LAYSCNO:
        SCF
        RET
LAYSCAN:
        LD   A,(TEXROWS)
        DEC  A
        LD   C,A
        ADD  A,A
        ADD  A,C
        LD   C,A
        LD   B,$00
        RET
LAYSCINV:
        LD   (HL),$FF
        INC  HL
        LD   (HL),$FF
        INC  HL
        LD   (HL),$FF
        RET
LAYPRE:
        CALL LAYTOPCH
        XOR  A
        LD   (LAYDAM),A
        LD   (LAYFIR),A
        LD   A,(LAYFLA)
        AND  $01
        JP   Z,LAYPREFU
        LD   A,(DOCPENCH)
        CP   $02
        JP   NC,LAYPREFU
        OR   A
        JR   Z,LAYPREVI
        LD   A,(DOCCHAFL)
        AND  $01
        JP   Z,LAYPREFU
        LD   HL,(DOCCHAST)
        CALL LAYFINOL
        JP   C,LAYPREFU
        LD   (LAYFIR),A
        LD   A,(DOCCHAFL)
        AND  $02
        JR   NZ,LAYPRESU
        LD   A,$01
        LD   (LAYDAM),A
        CALL LAYADJSI
        CALL DOCACKCH
LAYPREVI:
        CALL ENSVIE
        LD   A,(LAYSCRMV)
        OR   A
        JR   Z,LAYPREV1
        LD   (LAYDAM),A
        XOR  A
        LD   (LAYSCRMV),A
        LD   HL,(TOP)
        LD   (LAYORITO),HL
        JR   LAYCHEHO
LAYPREV1:
        LD   HL,(TOP)
        LD   DE,(LAYORITO)
        OR   A
        SBC  HL,DE
        JR   Z,LAYCHEHO
        LD   A,$03
        LD   (LAYDAM),A
        CALL LAYBUI
        JR   LAYNOR
LAYPRESU:
        LD   A,$02
        LD   (LAYDAM),A
        JR   LAYPRECO
LAYPREFU:
        LD   A,$03
        LD   (LAYDAM),A
LAYPRECO:
        LD   A,(LAYFLA)
        AND  $04
        LD   (LAYFLA),A
        CALL ENSVIE
        LD   HL,(TOP)
        LD   DE,(LAYORITO)
        OR   A
        SBC  HL,DE
        JR   Z,LAYCOLBU
        LD   A,$03
        LD   (LAYDAM),A
LAYCOLBU:
        CALL LAYBUI
        CALL DOCACKCH
        JR   LAYNORCH
LAYCHEHO:
        LD   A,(HORHIG)
        LD   B,A
        LD   A,(LAYORIHO+2)
        CP   B
        JR   NZ,LAYHORCH
        LD   HL,(HOR)
        LD   DE,(LAYORIHO)
        OR   A
        SBC  HL,DE
        JR   Z,LAYPRE1
LAYHORCH:
        LD   A,$03
        LD   (LAYDAM),A
        JR   LAYNOR
LAYNORCH:
        LD   A,(HORHIG)
        LD   B,A
        LD   A,(LAYORIHO+2)
        CP   B
        JR   NZ,LAYHORCH
        LD   HL,(HOR)
        LD   DE,(LAYORIHO)
        OR   A
        SBC  HL,DE
        JR   NZ,LAYHORCH
LAYNOR:
        XOR  A
        LD   (LAYIND),A
LAYNORRO:
        LD   A,(LAYIND)
        CALL LAYGETRO
        LD   A,(LAYIND)
        INC  A
        LD   (LAYIND),A
        LD   B,A
        LD   A,(LAYROWCO)
        CP   B
        JR   NZ,LAYNORRO
        LD   HL,(HOR)
        LD   (LAYORIHO),HL
        LD   A,(HORHIG)
        LD   (LAYORIHO+2),A
LAYPRE1:
        CALL DOCACKCH
        LD   A,(LAYFIR)
        LD   B,A
        LD   A,(LAYDAM)
        CP   $03
        JR   NZ,LAYPRERE
        LD   B,$00
LAYPRERE:
        OR   A
        RET
SELSCR:
SCRCODST:
LAYCODEN:
        XOR  A
        LD   (TRMICH),A
        LD   (TRMSHA),A
        LD   HL,(CFGCOL)
        LD   A,(CFGFLA)
        AND  CFGPRO
        JR   Z,SELSCRCL
        PUSH HL
        LD   HL,ABIBAS
        LD   DE,ABITAG
        CALL COMEXTEQ
        POP  HL
        JR   NZ,SELSCRCL
        LD   DE,(ABIGEO)
        LD   A,D
        OR   E
        JR   Z,SELSCRCL
        LD   A,(DE)
        OR   A
        JR   Z,SELSCRCL
        LD   (TRMICH),A
        EX   DE,HL
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        EX   DE,HL
SELSCRCL:
        LD   A,L
        LD   BC,OUTDEC
        CALL CLASIZ
        LD   (COLUMNS),A
        LD   A,H
        LD   BC,$0418
        CALL CLASIZ
        DEC  A
        LD   (TEXROWS),A
        RET
CLASIZ:
        CP   B
        JR   NC,CLASIZHI
        LD   A,B
CLASIZHI:
        CP   C
        RET  C
        LD   A,C
        RET
RENDER:
        CALL LAYRES
        XOR  A
        LD   (DISSTAVA),A
        CALL TRMON
        JP   PRESENT
PRESENT:
        CALL PRESBODY
        JP   TRMFLU
PRESBODY:
        LD   A,(DOCPENCH)
        OR   A
        JR   Z,PRESNOCH
        XOR  A
        LD   (DISSTAVA),A
PRESNOCH:
        CALL LAYPRE
        OR   A
        JP   Z,DISSTA
        CP   $04
        JR   C,PRESNOSC
        CALL TRMMOVE
        LD   A,$01
        JR   DISPAR
PRESNOSC:
        CP   $03
        JR   NZ,DISPAR
        LD   DE,CLEHOM
        CALL OUTTEX
        XOR  A
        LD   (DISSTAVA),A
        LD   B,$00
        LD   A,$03
DISPAR:
        LD   C,A
        LD   A,B
        LD   (DISROW),A
        INC  A
        LD   D,A
        LD   A,C
        CP   $01
        LD   A,(TEXROWS)
        JR   NZ,DISENDRE
        LD   A,D
DISENDRE:
        LD   (DISENDRO),A
DISROWLO:
        LD   DE,CURPRE
        CALL OUTTEX
        LD   A,(DISROW)
        INC  A
        CALL OUTDEC
        LD   A,$3B
        CALL OUTBYT
        LD   A,$31
        CALL OUTBYT
        LD   A,$48
        CALL OUTBYT
        LD   A,(DISROW)
        CALL LAYGETRO
        JR   C,DISBLARO
        LD   (RENPOI),HL
        LD   (RENCOL),DE
        LD   (RENCOLHI),A
        LD   HL,$0000
        LD   (RENCOU),HL
        CALL DISPAILI
        LD   A,(COLUMNS)
        LD   HL,RENCOU
        CP   (HL)
        JR   Z,DISNEXRO
DISBLARO:
        LD   DE,ERALIN
        CALL OUTTEX
DISNEXRO:
        LD   HL,DISROW
        INC  (HL)
        LD   A,(DISENDRO)
        CP   (HL)
        JR   NZ,DISROWLO
DISSTA:
        LD   A,(DISSTAVA)
        OR   A
        JR   Z,DISREFST
        LD   A,(FLAGS)
        AND  FLADIR
        LD   B,A
        LD   A,(DISLASFL)
        CP   B
        JR   NZ,DISREFST
        LD   A,(STATUS)
        LD   B,A
        LD   A,(DISLASST)
        CP   B
        JR   NZ,DISREFST
        LD   HL,(CURSOR)
        LD   DE,(DISLASCU)
        OR   A
        SBC  HL,DE
        JR   NZ,DISREFST
        LD   DE,CURPRE
        CALL OUTTEX
        JP   POSCUR
DISREFST:
        LD   A,(FLAGS)
        AND  FLADIR
        LD   (DISLASFL),A
        LD   A,(STATUS)
        LD   (DISLASST),A
        LD   A,$01
        LD   (DISSTAVA),A
        JP   RENSTA
DISPAILI:
        LD   A,(COLUMNS)
        LD   HL,RENCOU
        CP   (HL)
        RET  Z
        LD   HL,(RENPOI)
        LD   DE,(LAYROWEN)
        OR   A
        SBC  HL,DE
        RET  NC
        LD   HL,(RENPOI)
        CALL DOCREABY
        RET  C
        CP   $09
        JR   Z,DISTAB
        CALL RENCEL
        JR   DISADV
DISTAB:
        LD   HL,(RENCOL)
        CALL NAVNEXTA
        LD   (SCRATCHB),HL
DISTABLO:
        LD   A,$20
        CALL RENCEL
        LD   A,(COLUMNS)
        LD   HL,RENCOU
        CP   (HL)
        RET  Z
        LD   HL,(RENCOL)
        LD   DE,(SCRATCHB)
        OR   A
        SBC  HL,DE
        JR   NZ,DISTABLO
DISADV:
        LD   HL,(RENPOI)
        INC  HL
        LD   (RENPOI),HL
        JR   DISPAILI
ENSVIE:
        LD   HL,(TOP)
        LD   DE,(LAYORITO)
        OR   A
        SBC  HL,DE
        JR   NZ,ENSDIS
        LD   A,(LAYROWCO)
        LD   HL,TEXROWS
        CP   (HL)
        JR   NZ,ENSLOOK
        CALL LAYBOU1
        LD   DE,(LENGTH)
        OR   A
        SBC  HL,DE
        JR   NC,ENSLOOK
        ADD  HL,DE
        EX   DE,HL
        LD   HL,(CURSOR)
        OR   A
        SBC  HL,DE
        JR   NC,ENSDIS
ENSLOOK:
        LD   HL,(CURSOR)
        CALL LAYFINLI
        JR   C,ENSDIS
        LD   B,A
        JR   ENSROWRE
ENSDIS:
        LD   A,(TRMSHA)
        OR   A
        JR   Z,ENSDISCO
        CALL LAYSCRL
        JR   NC,ENSROWRE
ENSDISCO:
        CALL LAYRES
        LD   HL,(CURSOR)
        CALL NAVLINST
        LD   (SCRATCHA),HL
ENSVER:
        LD   DE,(TOP)
        OR   A
        SBC  HL,DE
        JR   NC,ENSCOURO
        LD   HL,(SCRATCHA)
        LD   (TOP),HL
ENSCOURO:
        LD   HL,(TOP)
        LD   B,$00
ENSROWLO:
        LD   DE,(SCRATCHA)
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   Z,ENSROWRE
        CALL NAVNEXLI
        JR   C,ENSROWRE
        INC  B
        LD   A,(TEXROWS)
        DEC  A
        CP   B
        JR   NC,ENSROWLO
        LD   HL,(TOP)
        CALL NAVNEXLI
        JR   C,ENSROWRE
        LD   (TOP),HL
        LD   HL,(SCRATCHA)
        JR   ENSVER
ENSROWRE:
        LD   A,B
        LD   (CURSCRRO),A
        CALL NAVCURCO
        LD   C,A
        LD   A,(COLUMNS)
        LD   E,A
        LD   D,$00
        LD   A,C
        OR   A
        JR   NZ,ENSHOR
        PUSH HL
        SBC  HL,DE
        POP  HL
        JR   C,ENSNOHOR
ENSHOR:
        DEC  DE
        OR   A
        SBC  HL,DE
        LD   (HOR),HL
        LD   A,C
        SBC  A,$00
        LD   (HORHIG),A
        EX   DE,HL
        JR   ENSCOLRE
ENSNOHOR:
        XOR  A
        LD   (HORHIG),A
        LD   DE,$0000
        LD   (HOR),DE
ENSCOLRE:
        LD   A,L
        LD   (CURSCRCO),A
        CALL LAYTOPUP
        RET
RENCEL:
        LD   (SCRATCHC),A
        LD   A,(HORHIG)
        LD   D,A
        LD   A,(RENCOLHI)
        CP   D
        JR   C,RENCELAD
        JR   NZ,RENCELVI
        LD   HL,(RENCOL)
        LD   DE,(HOR)
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,RENCELAD
RENCELVI:
        LD   A,(COLUMNS)
        LD   D,A
        LD   A,(RENCOU)
        CP   D
        JR   NC,RENCELAD
        LD   A,(SCRATCHC)
        CALL OUTBYT
        LD   HL,(RENCOU)
        INC  HL
        LD   (RENCOU),HL
RENCELAD:
        LD   HL,(RENCOL)
        INC  HL
        LD   (RENCOL),HL
        LD   A,H
        OR   L
        RET  NZ
        LD   A,(RENCOLHI)
        INC  A
        LD   (RENCOLHI),A
        RET
RENSTA:
        LD   HL,(CURSOR)
        LD   (DISLASCU),HL
        LD   HL,$0100
        LD   (RENCOU),HL
        CALL STAMES
        LD   A,(RENCOU)
        LD   (STAMESCE),A
        LD   HL,FCB+1
        LD   B,$08
        CALL STACOU
        LD   D,C
        LD   HL,FCB+9
        LD   B,$03
        CALL STACOU
        LD   A,C
        OR   A
        JR   Z,STAEXTRE
        INC  C
STAEXTRE:
        LD   E,$FF
        LD   A,(STAMESCE)
        OR   A
        JR   Z,STALAYPR
        LD   B,A
        LD   A,(COLUMNS)
        SUB  B
        LD   B,A
        SUB  $07
        JR   C,STANONAM
        SUB  C
        JR   C,STANONAM
        JR   Z,STANONAM
        CP   D
        JR   NC,STALAYPR
        LD   E,A
STALAYPR:
        LD   D,$01
        JR   STALAYRE
STANONAM:
        LD   E,$00
        LD   A,B
        CP   $06
        SBC  A,A
        INC  A
        LD   D,A
STALAYRE:
        LD   HL,STAPRE
        LD   A,D
        OR   A
        JR   NZ,STAPRERE
        LD   HL,STAPRE+5
STAPRERE:
        PUSH DE
        EX   DE,HL
        CALL STABEG
        POP  DE
        LD   A,E
        OR   A
        JR   Z,STANAMDO
        LD   HL,FCB+1
        LD   B,$08
        LD   C,E
        CALL STANAMPA
        LD   A,(FCB+9)
        CP   $20
        JR   Z,STANAMSP
        LD   A,$2E
        CALL STABYT
        LD   HL,FCB+9
        LD   B,$03
        LD   C,$FF
        CALL STANAMPA
STANAMSP:
        LD   A,$20
        CALL STABYT
STANAMDO:
        LD   A,(FLAGS)
        AND  FLADIR
        LD   A,$20
        JR   Z,STADIRRE
        LD   A,$2A
STADIRRE:
        CALL STABYT
        LD   A,(STAMESCE)
        OR   A
        JR   NZ,STAMESSH
        LD   A,$20
        CALL STABYT
        LD   A,$20
        CALL STABYT
        CALL STAPOSN
        JR   STAHINCH
STAMESSH:
        CALL STAMES
STAHINCH:
        LD   A,(COLUMNS)
        LD   HL,RENCOU
        SUB  (HL)
        CP   STAHINLE
        LD   DE,STAHIN
        CALL NC,STATEX
        JP   STAFIL
STACOU:
        LD   C,$00
STACOULO:
        LD   A,(HL)
        CP   $20
        JR   Z,STACOUSK
        INC  C
STACOUSK:
        INC  HL
        DJNZ STACOULO
        RET
STANAMPA:
        LD   A,(HL)
        CP   $20
        JR   Z,STANAMSK
        LD   A,C
        OR   A
        JR   Z,STANAMSK
        DEC  C
        LD   A,(HL)
        PUSH HL
        PUSH BC
        CALL STABYT
        POP  BC
        POP  HL
STANAMSK:
        INC  HL
        DJNZ STANAMPA
        RET
STAPOSN:
        LD   A,$4C
        CALL STABYT
        LD   HL,(LAYTOPLI)
        LD   A,(CURSCRRO)
        LD   E,A
        LD   D,$00
        ADD  HL,DE
        INC  HL
        XOR  A
        CALL STADEC24
        LD   A,$20
        CALL STABYT
        LD   A,$43
        CALL STABYT
        LD   HL,(LAYCOL)
        INC  HL
        LD   A,H
        OR   L
        LD   A,(LAYCOL+2)
        JR   NZ,STAPOSC
        INC  A
STAPOSC:
        JP   STADEC24
STADEC24:
        LD   (SCRATCHA),HL
        LD   (SCRATCHB),A
        XOR  A
        LD   (SCRATCHC+1),A
        LD   C,$01
        LD   DE,$86A0
        CALL STADECPL
        LD   C,$00
        LD   DE,$2710
        CALL STADECPL
        LD   C,$00
        LD   DE,$03E8
        CALL STADECPL
        LD   C,$00
        LD   DE,$0064
        CALL STADECPL
        LD   C,$00
        LD   DE,$000A
        CALL STADECPL
        LD   A,$01
        LD   (SCRATCHC+1),A
        LD   C,$00
        LD   DE,$0001
STADECPL:
        LD   B,$00
STADECLO:
        LD   A,(SCRATCHB)
        LD   HL,(SCRATCHA)
        OR   A
        SBC  HL,DE
        SBC  A,C
        JR   C,STADECDI
        INC  B
        LD   (SCRATCHA),HL
        LD   (SCRATCHB),A
        JR   STADECLO
STADECDI:
        LD   A,B
        OR   A
        JR   NZ,STADECOU
        LD   A,(SCRATCHC+1)
        OR   A
        RET  Z
STADECOU:
        LD   A,B
        ADD  A,$30
        CALL STABYT
        LD   A,$01
        LD   (SCRATCHC+1),A
        RET
STAFIL:
        LD   A,(COLUMNS)
        LD   HL,RENCOU
        CP   (HL)
        JR   Z,STAFIL1
        LD   A,$20
        CALL STABYT
        JR   STAFIL
STAFIL1:
        LD   DE,REVOFF
        CALL OUTTEX
        JP   POSCUR
STABEG:
        PUSH DE
        LD   DE,CURPRE
        CALL OUTTEX
        LD   A,(TEXROWS)
        INC  A
        CALL OUTDEC
        LD   DE,STAPOS
        CALL OUTTEX
        LD   HL,$0000
        LD   (RENCOU),HL
        POP  DE
        JP   STATEX
STAMES:
        LD   A,(STATUS)
        OR   A
        RET  Z
        ADD  A,A
        JR   C,STASEAME
        CP   $02
        LD   DE,STASAVTE
        JR   Z,STAMESTE
        CP   $04
        LD   DE,STAFULTE
        JR   Z,STAMESTE
        CP   $08
        LD   DE,STADISTE
        JR   Z,STAMESTE
        CP   $0A
        LD   DE,STAUNNTE
        JR   Z,STAMESTE
        CP   $20
        JR   C,STAMESDO
        LD   DE,STASAVFA
        CALL STASEPTE
        LD   A,(STATUS)
        OR   A
        PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL STAHEXNI
        POP  AF
        CALL STAHEXNI
STAMESDO:
        RET
STAMESTE:
        JR   STASEPTE
STASEAME:
        LD   E,A
        LD   D,$00
        LD   HL,STAFOUTE
        ADD  HL,DE
        EX   DE,HL
STASEPTE:
        PUSH DE
        LD   A,$20
        CALL STABYT
        LD   A,$20
        CALL STABYT
        POP  DE
        JR   STATEX
STATEX:
        LD   A,(DE)
        OR   A
        RET  Z
        INC  DE
        PUSH DE
        CALL STABYT
        POP  DE
        JR   STATEX
STABYT:
        LD   C,A
        LD   A,(COLUMNS)
        LD   HL,RENCOU
        CP   (HL)
        RET  Z
        INC  (HL)
        INC  HL
        LD   A,(HL)
        OR   A
        RET  NZ
        LD   A,C
        JP   OUTBYT
STAHEXNI:
        AND  $0F
        ADD  A,$30
        CP   $3A
        JR   C,STABYT
        ADD  A,$07
        JR   STABYT
POSCUR:
        LD   A,(CURSCRRO)
        INC  A
        LD   (SCRATCHA),A
        LD   A,(CURSCRCO)
        INC  A
        LD   (SCRATCHA+1),A
        LD   A,(SCRATCHA)
        CALL OUTDEC
        LD   A,$3B
        CALL OUTBYT
        LD   A,(SCRATCHA+1)
        CALL OUTDEC
        LD   A,$48
        JR   OUTBYT
OUTDEC:
        LD   B,$00
OUTDECLO:
        CP   $0A
        JR   C,OUTDECRE
        SUB  $0A
        INC  B
        JR   OUTDECLO
OUTDECRE:
        LD   (SCRATCHC),A
        LD   A,B
        OR   A
        JR   Z,OUTDECON
        ADD  A,$30
        CALL OUTBYT
OUTDECON:
        LD   A,(SCRATCHC)
        ADD  A,$30
        JR   OUTBYT
OUTBYT:
        LD   E,A
        LD   A,(TRMSHA)
        OR   A
        JP   NZ,TRMPUT
        LD   C,$06
        JP   CALLBDOS
OUTTEX:
        LD   A,(DE)
        CP   $24
        RET  Z
        INC  DE
        PUSH DE
        CALL OUTBYT
        POP  DE
        JR   OUTTEX
TRMON:
TRMCODST:
SCRCODEN:
        CALL TRMOFF
        LD   DE,CLEHOM
        CALL OUTTEX
        LD   A,(TRMICH)
        OR   A
        CALL NZ,TRMREG
        LD   HL,SCRWAN
        LD   DE,SCRWAN+1
        LD   BC,$0EFF
        LD   (HL),$20
        LDIR
        LD   HL,TRMWMAP
        XOR  A
TRMONMP:
        LD   (HL),A
        INC  HL
        INC  A
        CP   $30
        JR   NZ,TRMONMP
        LD   HL,SCRDIR
        LD   B,MAXROW
        CALL TRMZERO
        LD   (TRMPV),A
        LD   HL,TRMROW
        LD   B,TRMSTAN
        CALL TRMZERO
        LD   (TRMHINT),A
        INC  A
        LD   (TRMSHA),A
        RET
TRMREG:
        LD   A,$1B
        CALL TRMRAW
        LD   A,$5B
        CALL TRMRAW
        LD   A,$31
        CALL TRMRAW
        LD   A,$3B
        CALL TRMRAW
        LD   A,(TEXROWS)
        CALL TRMDEC
        LD   A,$72
        JP   TRMRAW
TRMZERO:
        XOR  A
TRMZERLO:
        LD   (HL),A
        INC  HL
        DJNZ TRMZERLO
        RET
TRMOFF:
        XOR  A
        LD   (TRMSHA),A
        RET
TRMPUT:
        LD   A,(TRMESC)
        OR   A
        JR   NZ,TRMSEQ
        LD   A,E
        CP   $20
        JR   NC,TRMCHR
        CP   $1B
        JR   Z,TRMESCST
        CP   $0D
        JR   Z,TRMCR
        CP   $0A
        JR   Z,TRMLF
        CP   $07
        RET  NZ
        LD   C,$06
        JP   CALLBDOS
TRMESCST:
        LD   A,$01
        LD   (TRMESC),A
        RET
TRMCR:
        XOR  A
        LD   (TRMCOL),A
        LD   (TRMPV),A
        RET
TRMLF:
        LD   HL,TRMROW
        INC  (HL)
        XOR  A
        LD   (TRMPV),A
        RET
TRMCHR:
        LD   A,(TRMCOL)
        LD   HL,COLUMNS
        CP   (HL)
        RET  NC
        LD   C,A
        INC  A
        LD   (TRMCOL),A
        LD   A,(TRMATT)
        OR   E
        LD   E,A
        LD   HL,(TRMPTR)
        LD   A,(TRMPV)
        OR   A
        JR   NZ,TRMCHRP
        LD   A,(TRMROW)
        CALL TRMWAD
        LD   A,$01
        LD   (TRMPV),A
TRMCHRP:
        LD   A,(HL)
        INC  HL
        LD   (TRMPTR),HL
        CP   E
        RET  Z
        DEC  HL
        LD   (HL),E
        LD   A,(TRMROW)
TRMMARK:
        LD   E,A
        LD   D,$00
        LD   HL,SCRDIR
        ADD  HL,DE
        LD   (HL),$01
        RET
TRMSEQ:
        CP   $01
        JR   NZ,TRMPARB
        LD   A,E
        CP   $5B
        LD   A,$00
        JR   NZ,TRMSETST
        LD   (TRMPAR),A
        LD   (TRMPA2),A
        LD   A,$02
TRMSETST:
        LD   (TRMESC),A
        RET
TRMPARB:
        LD   A,E
        SUB  $30
        CP   $0A
        JR   NC,TRMNODIG
        LD   D,A
        LD   HL,TRMPAR
        LD   A,(TRMESC)
        CP   $02
        JR   Z,TRMPARD
        INC  HL
TRMPARD:
        LD   A,(HL)
        ADD  A,A
        LD   C,A
        ADD  A,A
        ADD  A,A
        ADD  A,C
        ADD  A,D
        LD   (HL),A
        RET
TRMNODIG:
        LD   A,E
        CP   $3B
        LD   A,$03
        JR   Z,TRMSETST
        XOR  A
        LD   (TRMESC),A
        LD   A,E
        CP   $48
        JR   Z,TRMPOS
        CP   $4A
        JR   Z,TRMCLS
        CP   $4B
        JR   Z,TRMEL
        CP   $6D
        RET  NZ
        LD   A,(TRMPAR)
        CP   $07
        LD   A,$80
        JR   Z,TRMSATT
        XOR  A
TRMSATT:
        LD   (TRMATT),A
        RET
TRMPOS:
        LD   A,(TRMPAR)
        OR   A
        JR   Z,TRMPOSR
        DEC  A
TRMPOSR:
        LD   (TRMROW),A
        LD   A,(TRMPA2)
        OR   A
        JR   Z,TRMPOSC
        DEC  A
TRMPOSC:
        LD   (TRMCOL),A
        XOR  A
        LD   (TRMPV),A
        RET
TRMCLS:
        LD   HL,SCRWAN
        LD   DE,SCRWAN+1
        LD   BC,$077F
        LD   (HL),$20
        LDIR
        LD   HL,SCRDIR
        LD   B,MAXROW
TRMCLSMA:
        LD   (HL),$01
        INC  HL
        DJNZ TRMCLSMA
        RET
TRMEL:
        LD   A,(TRMCOL)
        LD   C,A
        LD   A,(COLUMNS)
        SUB  C
        RET  Z
        RET  C
        LD   B,A
        LD   A,(TRMROW)
        CALL TRMWAD
TRMELLO:
        LD   (HL),$20
        INC  HL
        DJNZ TRMELLO
        LD   A,(TRMROW)
        JP   TRMMARK
TRMRWS:
        PUSH AF
        LD   HL,TRMSMAP
        CALL TRMMAPA
        EX   DE,HL
        POP  AF
TRMWAD:
        PUSH DE
        LD   HL,TRMWMAP
        CALL TRMMAPA
        POP  DE
        RET
TRMMAPA:
        LD   E,A
        LD   D,$00
        ADD  HL,DE
        LD   L,(HL)
        LD   H,D
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   D,H
        LD   E,L
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,DE
        LD   E,C
        LD   D,$00
        ADD  HL,DE
        LD   DE,SCRWAN
        ADD  HL,DE
        RET
TRMROT:
        LD   D,A
        LD   A,(TEXROWS)
        DEC  A
        LD   C,A
        LD   B,$00
        LD   A,D
        CP   $04
        JR   NZ,TRMRODN
        LD   A,(HL)
        LD   D,H
        LD   E,L
        INC  HL
        LDIR
        LD   (DE),A
        RET
TRMRODN:
        ADD  HL,BC
        LD   A,(HL)
        LD   D,H
        LD   E,L
        DEC  HL
        LDDR
        LD   (DE),A
        RET
TRMMOVE:
        PUSH BC
        LD   HL,TRMWMAP
        CALL TRMROT
        XOR  A
        LD   (TRMPV),A
        POP  BC
        LD   A,(TRMICH)
        OR   A
        JR   Z,TRMMVALL
        LD   A,B
        OR   A
        LD   A,$05
        JR   Z,TRMMVHI
        LD   A,$04
TRMMVHI:
        LD   (TRMHINT),A
        LD   A,B
        JP   TRMMARK
TRMMVALL:
        LD   HL,SCRDIR
        LD   A,(TEXROWS)
        LD   C,A
TRMMVML:
        LD   (HL),$01
        INC  HL
        DEC  C
        JR   NZ,TRMMVML
        RET
TRMFLU:
        LD   A,(TRMSHA)
        OR   A
        RET  Z
        CALL TRMSCRL
        XOR  A
        LD   (TRMFR),A
TRMFLRO:
        LD   A,(TRMFR)
        LD   E,A
        LD   D,$00
        LD   HL,SCRDIR
        ADD  HL,DE
        LD   A,(HL)
        OR   A
        JR   Z,TRMFLNX
        LD   (HL),$00
        CALL TRMROWF
TRMFLNX:
        LD   HL,TRMFR
        INC  (HL)
        LD   A,(TEXROWS)
        CP   (HL)
        JR   NC,TRMFLRO
        LD   A,(TRMROW)
        LD   B,A
        LD   A,(TRMCOL)
        LD   C,A
        JP   TRMGO
TRMSCRL:
        LD   A,(TRMICH)
        OR   A
        RET  Z
        LD   A,(TEXROWS)
        DEC  A
        RET  Z
        LD   E,A
        LD   D,$00
        LD   HL,SCRDIR
        LD   B,(HL)
        ADD  HL,DE
        LD   A,(HL)
        OR   B
        RET  Z
        LD   A,(TRMHINT)
        OR   A
        JR   NZ,TRMSCHI
        LD   A,(HL)
        AND  B
        RET  Z
TRMSCHI:
        LD   HL,TRMHINT
        LD   A,(HL)
        LD   (HL),$00
        OR   A
        JR   NZ,TRMSCGO
        LD   DE,$0001
        CALL TRMRCMP
        LD   A,$04
        JR   Z,TRMSCGO
        LD   DE,$0100
        CALL TRMRCMP
        RET  NZ
        LD   A,$05
TRMSCGO:
        LD   (TRMKB),A
        CP   $04
        LD   A,$4D
        JR   Z,TRMSCG1
        LD   A,$4C
TRMSCG1:
        LD   B,$00
        CALL TRMLINE
        LD   A,(TRMKB)
        LD   HL,TRMSMAP
        CALL TRMROT
        LD   A,(TRMKB)
        CP   $04
        LD   A,$00
        JR   NZ,TRMSCBR
        LD   A,(TEXROWS)
        DEC  A
TRMSCBR:
        LD   C,$00
        CALL TRMRWS
        LD   B,MAXCOL
        LD   A,$20
TRMSCBLO:
        LD   (DE),A
        INC  DE
        DJNZ TRMSCBLO
        RET
TRMRCMP:
        LD   A,(TEXROWS)
        DEC  A
        LD   B,A
TRMRCLO:
        PUSH BC
        PUSH DE
        LD   A,E
        LD   C,$00
        CALL TRMRWS
        POP  HL
        PUSH HL
        LD   A,H
        CALL TRMWAD
        LD   A,(COLUMNS)
        LD   B,A
        CALL TRMSAMB
        POP  DE
        POP  BC
        RET  NZ
        INC  D
        INC  E
        DJNZ TRMRCLO
        RET
TRMLINE:
        LD   (TRMKK),A
        LD   C,$00
        CALL TRMGO
        LD   A,$1B
        CALL TRMRAW
        LD   A,$5B
        CALL TRMRAW
        LD   A,(TRMKK)
        JP   TRMRAW
TRMROWF:
        LD   A,(TRMFR)
        LD   C,$00
        CALL TRMRWS
        LD   (TRMWP),HL
        LD   (TRMSP),DE
        LD   A,(COLUMNS)
        LD   B,A
        LD   C,$00
TRMFIRLO:
        LD   A,(DE)
        CP   (HL)
        JR   NZ,TRMFIRST
        INC  HL
        INC  DE
        INC  C
        DJNZ TRMFIRLO
        RET
TRMFIRST:
        LD   A,C
        LD   (TRMFC),A
        LD   A,(COLUMNS)
        LD   B,A
        LD   E,A
        LD   D,$00
        LD   HL,(TRMSP)
        ADD  HL,DE
        PUSH HL
        LD   HL,(TRMWP)
        ADD  HL,DE
        POP  DE
TRMLASLO:
        DEC  HL
        DEC  DE
        LD   A,(DE)
        CP   (HL)
        JR   NZ,TRMLAST
        DJNZ TRMLASLO
TRMLAST:
        LD   A,B
        LD   (TRMLL),A
        CALL TRMSHIFT
        JP   Z,TRMROWF
        LD   A,(COLUMNS)
        LD   B,A
        LD   E,A
        LD   D,$00
        LD   HL,(TRMWP)
        ADD  HL,DE
TRMKEELO:
        DEC  HL
        LD   A,(HL)
        CP   $20
        JR   NZ,TRMKEEP
        DJNZ TRMKEELO
TRMKEEP:
        LD   A,(TRMLL)
        CP   B
        JR   C,TRMSPAN
        LD   A,B
TRMSPAN:
        LD   (TRMKK),A
        LD   A,B
        LD   (TRMKB),A
        LD   A,(TRMKK)
        LD   HL,TRMFC
        SUB  (HL)
        JR   Z,TRMTAIL
        JR   C,TRMTAIL
        LD   A,(TRMFR)
        LD   B,A
        LD   C,(HL)
        CALL TRMGO
        LD   A,(TRMFR)
        LD   HL,TRMFC
        LD   C,(HL)
        CALL TRMRWS
        LD   A,(TRMFC)
        LD   B,A
        LD   A,(TRMKK)
        LD   (PHYCOL),A
        SUB  B
        LD   B,A
TRMWRLO:
        LD   A,(HL)
        PUSH AF
        AND  $80
        CALL TRMATR
        POP  AF
        LD   (DE),A
        AND  $7F
        CALL TRMRAW
        INC  HL
        INC  DE
        DJNZ TRMWRLO
TRMTAIL:
        LD   A,(TRMKB)
        LD   HL,TRMLL
        CP   (HL)
        RET  NC
        LD   HL,TRMFC
        CP   (HL)
        JR   NC,TRMTAILP
        LD   A,(HL)
TRMTAILP:
        LD   C,A
        LD   A,(TRMFR)
        LD   B,A
        CALL TRMGO
        XOR  A
        CALL TRMATR
        LD   A,$1B
        CALL TRMRAW
        LD   A,$5B
        CALL TRMRAW
        LD   A,$4B
        CALL TRMRAW
        LD   A,(PHYCOL)
        LD   C,A
        LD   A,(COLUMNS)
        SUB  C
        LD   B,A
        LD   A,(TRMFR)
        CALL TRMRWS
TRMTALO:
        LD   A,$20
        LD   (DE),A
        INC  DE
        DJNZ TRMTALO
        RET
TRMSHIFT:
        LD   A,(TRMICH)
        OR   A
        JR   Z,TRMSHNO
        LD   A,(TRMLL)
        LD   HL,TRMFC
        SUB  (HL)
        CP   $05
        JR   C,TRMSHNO
        DEC  A
        LD   (TRMKK),A
        LD   A,(TRMFR)
        LD   C,(HL)
        CALL TRMRWS
        PUSH HL
        PUSH DE
        INC  HL
        CALL TRMSAME
        POP  DE
        POP  HL
        LD   A,$40
        JR   Z,TRMSHGO
        INC  DE
        CALL TRMSAME
        LD   A,$50
        JR   Z,TRMSHGO
TRMSHNO:
        OR   $01
        RET
TRMSHGO:
        LD   (TRMKB),A
        LD   A,(TRMFR)
        LD   B,A
        LD   A,(TRMFC)
        LD   C,A
        CALL TRMGO
        LD   A,$1B
        CALL TRMRAW
        LD   A,$5B
        CALL TRMRAW
        LD   A,(TRMKB)
        CALL TRMRAW
        LD   A,(TRMFC)
        LD   C,A
        LD   A,(COLUMNS)
        DEC  A
        SUB  C
        LD   B,$00
        LD   C,A
        PUSH BC
        LD   A,(COLUMNS)
        DEC  A
        LD   C,A
        LD   A,(TRMFR)
        CALL TRMRWS
        POP  BC
        LD   A,(TRMKB)
        CP   $40
        JR   NZ,TRMSHDEL
        LD   H,D
        LD   L,E
        DEC  HL
        LDDR
        INC  HL
        LD   (HL),$20
        XOR  A
        RET
TRMSHDEL:
        PUSH DE
        LD   A,(TRMFR)
        LD   HL,TRMFC
        LD   C,(HL)
        CALL TRMRWS
        POP  HL
        PUSH HL
        LD   A,(TRMFC)
        LD   C,A
        LD   A,(COLUMNS)
        DEC  A
        SUB  C
        LD   C,A
        LD   B,$00
        LD   H,D
        LD   L,E
        INC  HL
        LDIR
        POP  HL
        LD   (HL),$20
        XOR  A
        RET
TRMSAME:
        LD   A,(TRMKK)
        LD   B,A
TRMSAMLO:
TRMSAMB:
        LD   A,(DE)
        CP   (HL)
        RET  NZ
        INC  HL
        INC  DE
        DJNZ TRMSAMLO
        RET
TRMGO:
        LD   A,(PHYROW)
        CP   B
        JR   NZ,TRMGOSE
        LD   A,(PHYCOL)
        CP   C
        RET  Z
TRMGOSE:
        LD   A,B
        LD   (PHYROW),A
        LD   A,C
        LD   (PHYCOL),A
        LD   A,$1B
        CALL TRMRAW
        LD   A,$5B
        CALL TRMRAW
        LD   A,(PHYROW)
        INC  A
        CALL TRMDEC
        LD   A,$3B
        CALL TRMRAW
        LD   A,(PHYCOL)
        INC  A
        CALL TRMDEC
        LD   A,$48
        JR   TRMRAW
TRMATR:
        PUSH HL
        LD   HL,PHYATT
        CP   (HL)
        POP  HL
        RET  Z
        LD   (PHYATT),A
        OR   A
        LD   A,$30
        JR   Z,TRMATRS
        LD   A,$37
TRMATRS:
        PUSH AF
        LD   A,$1B
        CALL TRMRAW
        LD   A,$5B
        CALL TRMRAW
        POP  AF
        CALL TRMRAW
        LD   A,$6D
        JR   TRMRAW
TRMDEC:
        LD   B,$2F
TRMDECTE:
        INC  B
        SUB  $0A
        JR   NC,TRMDECTE
        ADD  A,$3A
        LD   C,A
        LD   A,B
        CP   $30
        CALL NZ,TRMRAW
        LD   A,C
TRMRAW:
        LD   (TRMSAV),HL
        LD   (TRMSAV+2),DE
        LD   (TRMSAV+4),BC
        LD   E,A
        LD   C,$06
        CALL CALLBDOS
        LD   HL,(TRMSAV)
        LD   DE,(TRMSAV+2)
        LD   BC,(TRMSAV+4)
        RET
SAVE:
SAVCODST:
TRMCODEN:
        LD   A,(FCB+1)
        CP   $20
        JP   Z,SAVUNNAM
        XOR  A
        LD   (SAVSTA),A
        CALL SAVSETTE
        CALL SAVREQAB
        JR   C,SAVCON
        CALL SAVSETBA
        CALL SAVREQAB
        JR   NC,SAVPRERE
SAVCON:
        LD   A,STASAVCO
        JP   SAVEFAIL
SAVPRERE:
        CALL SAVSETTE
        LD   C,$16
        CALL TRACAL
        INC  A
        JR   Z,SAVCREFA
        LD   A,$01
        LD   (SAVSTA),A
        CALL SAVWRICO
        JR   C,SAVWRIFA
        LD   C,$10
        CALL TRACAL
        INC  A
        JR   Z,SAVCLOFA
        LD   A,(FLAGS)
        RLCA
        JR   C,SAVINSTE
        CALL SAVCOPSE
        LD   HL,TRAFCB
        CALL SAVBUIRE
        LD   HL,$4142
        LD   (TRAFCB+25),HL
        LD   A,$4B
        LD   (TRAFCB+27),A
        LD   C,$17
        CALL TRACAL
        INC  A
        JR   Z,SAVRENFA
        LD   A,$03
        LD   (SAVSTA),A
SAVINSTE:
        CALL SAVSETTE
        LD   HL,FCB
        CALL SAVBUIRE
        LD   C,$17
        CALL TRACAL
        INC  A
        JR   Z,SAVRENFA
        LD   A,(SAVSTA)
        DEC  A
        JR   Z,SAVSUC
        LD   A,$07
        LD   (SAVSTA),A
        CALL SAVSETBA
        LD   C,$13
        CALL TRACAL
        INC  A
        JR   Z,SAVRENFA
SAVSUC:
        XOR  A
        LD   (SAVSTA),A
        LD   A,(FLAGS)
        AND  $74
        LD   (FLAGS),A
        LD   A,STASAV
        LD   (STATUS),A
        OR   A
        RET
SAVCREFA:
        LD   A,STASAVCR
        JR   SAVEFAIL
SAVWRIFA:
        LD   A,STASAVWR
        JR   SAVEFAIL
SAVCLOFA:
        LD   A,STASAVCL
        JR   SAVEFAIL
SAVRENFA:
        LD   A,STASAVRE
SAVEFAIL:
        LD   (STATUS),A
        CALL SAVROL
        SCF
        RET
SAVUNNAM:
        LD   HL,DMA
        LD   (HL),$00
        LD   DE,SAVPRO
        CALL LITINP
        JR   C,SAVUNCAN
        LD   HL,DMA
        LD   B,(HL)
        INC  HL
        CALL COMSKISP
        JR   Z,SAVUNBAD
        CALL COMNAME
        JP   NC,SAVE
SAVUNBAD:
        LD   A,$20
        LD   (FCB+1),A
        LD   A,STAUNNAM
        LD   (STATUS),A
        SCF
        RET
SAVUNCAN:
        XOR  A
        LD   (STATUS),A
        RET
SAVREQAB:
        LD   C,$0F
        CALL TRACAL
        INC  A
        JR   Z,SAVABS
        SCF
        RET
SAVABS:
        XOR  A
        RET
SAVWRICO:
        LD   HL,$0000
        LD   (SCRATCHA),HL
        LD   HL,(LENGTH)
        LD   (SCRATCHB),HL
SAVRECLO:
        LD   HL,(SCRATCHB)
        LD   A,H
        OR   L
        RET  Z
        LD   DE,$0080
        OR   A
        SBC  HL,DE
        JR   C,SAVSHOCO
        LD   HL,$0080
        JR   SAVCOURE
SAVSHOCO:
        ADD  HL,DE
SAVCOURE:
        LD   (SCRATCHC),HL
        LD   HL,(SCRATCHA)
        CALL DOCREASP
        RET  C
        PUSH HL
        LD   H,B
        LD   L,C
        LD   DE,(SCRATCHC)
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,SAVSTARE
        LD   A,(SCRATCHC)
        CP   $80
        JR   NZ,SAVSTARE
        EX   DE,HL
        JR   SAVRECRE
SAVSTARE:
        LD   HL,DMA
        LD   DE,DMA+1
        LD   BC,$007F
        LD   (HL),$1A
        LDIR
        LD   HL,(SCRATCHA)
        LD   DE,DMA
        LD   BC,(SCRATCHC)
        CALL DOCREARA
        RET  C
        LD   DE,DMA
SAVRECRE:
        CALL SETDMA
        CALL SAVWRIRE
        RET  C
        LD   HL,(SCRATCHA)
        LD   DE,(SCRATCHC)
        ADD  HL,DE
        LD   (SCRATCHA),HL
        LD   HL,(SCRATCHB)
        OR   A
        SBC  HL,DE
        LD   (SCRATCHB),HL
        JR   SAVRECLO
SAVWRIRE:
        LD   C,$15
        CALL TRACAL
        OR   A
        RET  Z
        SCF
        RET
SAVROL:
        LD   A,(SAVSTA)
        OR   A
        RET  Z
        AND  $04
        JR   Z,SAVROLTE
        CALL SAVCOPSE
        LD   C,$13
        CALL TRACAL
SAVROLTE:
        CALL SAVSETTE
        LD   C,$10
        CALL TRACAL
        CALL SAVSETTE
        LD   C,$13
        CALL TRACAL
        LD   A,(SAVSTA)
        AND  $02
        JR   Z,SAVROLDO
        CALL SAVSETBA
        LD   HL,FCB
        CALL SAVBUIRE
        LD   C,$17
        CALL TRACAL
        INC  A
        JR   NZ,SAVROLDO
        LD   A,STASAVRO
        LD   (STATUS),A
SAVROLDO:
        XOR  A
        LD   (SAVSTA),A
        RET
SAVCOPSE:
        LD   HL,FCB
        LD   DE,TRAFCB
        JP   BUILDFCB
SAVSETTE:
        CALL SAVCOPSE
        LD   HL,$2424
        LD   A,$24
        JR   SAVSETEX
SAVSETBA:
        CALL SAVCOPSE
        LD   HL,$4142
        LD   A,$4B
SAVSETEX:
        LD   (TRAFCB+9),HL
        LD   (TRAFCB+11),A
        RET
SAVBUIRE:
        LD   DE,TRAFCB+16
        LD   BC,$000C
        LDIR
        RET
SEABEG:
SEACODST:
SAVCODEN:
        LD   HL,QUELEN
        LD   DE,DMA
        LD   BC,QUECAP+1
        LDIR
        LD   HL,QUELEN
        LD   DE,SEAPRO
        CALL LITINP
        JR   C,SEACAN
        LD   A,(QUELEN)
        OR   A
        JP   NZ,SEAACC
SEACAN:
        LD   HL,DMA
        LD   DE,QUELEN
        LD   BC,QUECAP+1
        LDIR
REARET:
        XOR  A
        LD   (STATUS),A
        RET
LITINP:
        XOR  A
        LD   (DISSTAVA),A
        LD   (RENPOI),HL
        LD   (RENCOL),DE
LITINPR1:
        LD   DE,(RENCOL)
        CALL RENLIT
LITINPRE:
        CALL READBYTE
        CP   $1B
        JR   Z,LITINPCA
        CP   $0D
        RET  Z
        CP   $08
        JR   Z,LITINPDE
        CP   $09
        JR   Z,LITINPAP
        CP   $20
        JR   C,LITINPRI
        CP   $7F
        JR   C,LITINPAP
        JR   Z,LITINPDE
LITINPRI:
        LD   A,$07
        CALL OUTBYT
        JR   LITINPRE
LITINPDE:
        LD   HL,(RENPOI)
        LD   A,(HL)
        OR   A
        JR   Z,LITINPRI
        DEC  (HL)
        JR   LITINPR1
LITINPAP:
        LD   C,A
        LD   HL,(RENPOI)
        LD   A,(HL)
        CP   QUECAP
        JR   NC,LITINPRI
        INC  (HL)
        INC  HL
        LD   E,A
        LD   D,$00
        ADD  HL,DE
        LD   (HL),C
        JR   LITINPR1
LITINPCA:
        SCF
        RET
SEAACC:
        LD   A,OPFIND
        JP   SESEXE
RENLIT:
        CALL STABEG
        LD   HL,(RENPOI)
        LD   B,(HL)
        INC  HL
        LD   A,(COLUMNS)
        DEC  A
        LD   C,A
        LD   A,(RENCOU)
        ADD  A,B
        SUB  C
        JR   C,RENLITVI
        LD   E,A
        LD   D,$00
        ADD  HL,DE
        LD   A,B
        SUB  E
        LD   B,A
RENLITVI:
        LD   A,B
        OR   A
        JR   Z,RENLITFI
RENLITLO:
        LD   A,(HL)
        CP   $09
        JR   NZ,RENLITBY
        LD   A,$3E
RENLITBY:
        PUSH HL
        PUSH BC
        CALL STABYT
        POP  BC
        POP  HL
        INC  HL
        DJNZ RENLITLO
RENLITFI:
        LD   A,(RENCOU)
        LD   H,A
        LD   A,(TEXROWS)
        LD   L,A
        LD   (CURSCRRO),HL
        JP   STAFIL
SEAINI:
        LD   HL,(CURSOR)
        JR   SEACHEQU
SEAREP:
        LD   HL,(CURSOR)
        INC  HL
SEACHEQU:
        LD   A,(QUELEN)
        OR   A
        JR   Z,SEANOQUE
        LD   C,A
SEASTA:
        LD   A,STAFOU
        LD   (STATUS),A
        LD   DE,(LENGTH)
        LD   (SCRATCHA),DE
        JR   SEANOR
SEAADV:
        LD   HL,(SCRATCHB)
        INC  HL
        LD   DE,(LENGTH)
SEANOR:
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,SEASTARE
        SBC  HL,HL
        LD   A,STAWRA
        LD   (STATUS),A
SEASTARE:
        LD   (SCRATCHB),HL
SEALOO:
        LD   HL,(SCRATCHA)
        LD   A,H
        OR   L
        JR   Z,SEANOTFO
        DEC  HL
        LD   (SCRATCHA),HL
        LD   HL,(SCRATCHB)
        CALL REPMATAT
        JR   NZ,SEAADV
SEAFOU:
        LD   HL,(SCRATCHB)
        LD   (CURSOR),HL
        LD   HL,FLAGS
        RES  2,(HL)
        LD   A,(STATUS)
        OR   A
        RET
SEANOQUE:
        LD   A,STANOSEA
        JR   SEAFAI
SEANOTFO:
        LD   A,STANOTFO
SEAFAI:
        LD   (STATUS),A
        SCF
        RET
REPBEG:
REPCODST:
SEACODEN:
        LD   A,(QUELEN)
        OR   A
        JR   Z,SEANOQUE
        LD   C,A
        LD   HL,(CURSOR)
        CALL REPMATAT
        JR   NZ,SEANOTFO
        LD   HL,DMA
        LD   (HL),$00
        LD   DE,REPPRO
        CALL LITINP
        JP   C,REARET
        LD   A,OPREP
        JP   SESEXE
REPAPP:
        LD   HL,(CURSOR)
        LD   (DOCSTA),HL
        LD   A,(QUELEN)
        LD   L,A
        LD   H,$00
        LD   (DOCREM),HL
        LD   A,(DMA)
        LD   L,A
        LD   (DOCINS),HL
        LD   HL,DMA+1
        LD   (DOCINP),HL
        CALL DOCSPL
        JP   C,BUFFUL
REPCHA:
        LD   HL,FLAGS
        SET  0,(HL)
        RES  2,(HL)
        INC  HL
        LD   (HL),STAREP
        XOR  A
        RET
REPMATAT:
        LD   DE,QUEBUF
        JP   DOCMATLI
SESCODST:
REPCODEN:
SESEXE:
        LD   (SESOPC),A
        LD   A,E
        LD   (SESBYT),A
        LD   HL,(CURSOR)
        LD   (SESOLDCU),HL
        LD   A,(FLAGS)
        LD   (SESOLDFL),A
        AND  $FD
        LD   (FLAGS),A
        LD   A,(STATUS)
        LD   (SESOLDST),A
        XOR  A
        LD   (DOCCHAFL),A
        LD   (SESRESFL),A
        CALL SESDIS
        PUSH AF
        LD   (SESOUT),A
        LD   A,$00
        ADC  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        LD   B,A
        LD   A,(DOCCHAFL)
        AND  $01
        OR   B
        LD   B,A
        LD   HL,(CURSOR)
        LD   DE,(SESOLDCU)
        OR   A
        SBC  HL,DE
        JR   Z,SESCURSA
        SET  1,B
SESCURSA:
        LD   A,(FLAGS)
        LD   C,A
        LD   A,(SESOLDFL)
        CP   C
        JR   NZ,SESSTACH
        LD   A,(STATUS)
        LD   C,A
        LD   A,(SESOLDST)
        CP   C
        JR   Z,SESRESRE
SESSTACH:
        SET  2,B
SESRESRE:
        LD   A,B
        LD   (SESRESFL),A
        POP  AF
        RET
SESDIS:
        LD   A,(SESOPC)
        OR   A
        JR   Z,SESINS
        DEC  A
        JP   Z,BUFINSNE
        DEC  A
        JP   Z,BUFBAC
        DEC  A
        JP   Z,BUFDEL
        DEC  A
        JP   Z,MOVELEFT
        DEC  A
        JP   Z,MOVRIG
        DEC  A
        JP   Z,MOVEUP
        DEC  A
        JP   Z,MOVEDOWN
        DEC  A
        JP   Z,SEAINI
        DEC  A
        JP   Z,SEAREP
        DEC  A
        JR   Z,SESREP
        JP   BUFBOU
SESINS:
        LD   A,(SESBYT)
        JP   BUFINSBY
SESREP:
        LD   A,(QUELEN)
        OR   A
        JP   Z,SEANOQUE
        LD   C,A
        LD   HL,(CURSOR)
        CALL REPMATAT
        JP   NZ,SEANOTFO
        JP   REPAPP
ENTRY:
MAICODST:
SESCODEN:
        LD   HL,(BDOSVEC)
        LD   DE,MINTOP
        OR   A
        SBC  HL,DE
        JR   C,ENTMEM
        LD   SP,(BDOSVEC)
        LD   HL,(BDOSVEC)
        LD   DE,STASIZ
        SBC  HL,DE
        CALL DOCSETLI
        CALL RUN
        JP   WARMBOOT
ENTMEM:
        LD   DE,ERRPRE
        CALL ENTTEX
        LD   DE,MEMTEX
ENTTEX:
        LD   A,(DE)
        CP   $24
        RET  Z
        INC  DE
        PUSH DE
        LD   E,A
        LD   C,$06
        CALL CALLBDOS
        POP  DE
        JR   ENTTEX
RUN:
        CALL SELSCR
        CALL PRECOM
        JP   C,RUNERROR
        CALL LOADFILE
        JP   C,RUNERROR
        CALL RENDER
MAINLOOP:
        CALL READBYTE
        CP   $11
        JP   Z,COMQUI
        PUSH AF
        LD   A,(FLAGS)
        AND  $FD
        LD   (FLAGS),A
        POP  AF
        CP   $13
        JR   Z,COMSAV
        CP   $06
        JR   Z,COMSEA
        CP   $0E
        JR   Z,COMSEARE
        CP   $12
        JR   Z,COMREP
        CP   $1B
        JR   Z,COMESC
        CP   $0D
        JR   Z,COMNEW
        CP   $08
        JR   Z,COMBAC
        CP   $7F
        JR   Z,COMDEL
        CP   $09
        JR   Z,COMINS
        CP   $20
        JR   C,COMUNS
        CP   $7F
        JR   NC,COMUNS
COMINS:
        LD   E,A
        LD   A,OPINSERT
        CALL SESEXE
        JR   COMCOM
COMNEW:
        LD   A,OPNEW
        CALL SESEXE
        JR   COMCOM
COMBAC:
        LD   A,OPBAC
        CALL SESEXE
        JR   COMCOM
COMDEL:
        LD   A,OPDELETE
        CALL SESEXE
        JR   COMCOM
COMSAV:
        CALL SAVE
        JR   COMCOM
COMSEA:
        CALL SEABEG
        JR   COMCOM
COMSEARE:
        LD   A,OPFINNEX
        CALL SESEXE
        JR   COMCOM
COMREP:
        CALL REPBEG
        JR   COMCOM
COMESC:
        CALL REAESCBY
        JR   C,COMUNS
        CP   $5B
        JR   NZ,COMUNS
        CALL REAESCBY
        JR   C,COMUNS
        CP   $41
        JR   Z,COMUP
        CP   $42
        JR   Z,COMDOW
        CP   $43
        JR   Z,COMRIG
        CP   $44
        JR   NZ,COMUNS
        LD   A,OPLEFT
        CALL SESEXE
        JR   COMCOM
COMUP:
        LD   A,OPUP
        CALL SESEXE
        JR   COMCOM
COMDOW:
        LD   A,OPDOWN
        CALL SESEXE
        JR   COMCOM
COMRIG:
        LD   A,OPRIGHT
        CALL SESEXE
        JR   COMCOM
COMUNS:
        CALL BUFBOU
COMCOM:
        JR   NC,COMREN
        LD   A,$07
        CALL OUTBYT
COMREN:
        CALL PRESENT
        JP   MAINLOOP
COMQUI:
        LD   A,(FLAGS)
        AND  FLADIR
        JR   Z,COMEXI
        LD   A,(FLAGS)
        AND  FLACONQU
        JR   NZ,COMEXI
        LD   A,(FLAGS)
        OR   FLACONQU
        LD   (FLAGS),A
        LD   A,STADIS
        LD   (STATUS),A
        CALL PRESENT
        JP   MAINLOOP
COMEXI:
        CALL TRMOFF
        LD   DE,CLEHOM
        JP   OUTTEX
RUNERROR:
        PUSH AF
        LD   DE,ERRPRE
        CALL OUTTEX
        POP  AF
        PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL PRIHEXNI
        POP  AF
        CALL PRIHEXNI
        LD   DE,NEWLINE
        JP   OUTTEX
READBYTE:
        CALL TRMFLU
REABYTLO:
        LD   DE,$00FF
        LD   C,$06
        CALL CALLBDOS
        OR   A
        JR   Z,REABYTLO
        RET
REAESCBY:
        LD   HL,$0100
        LD   (SCRATCHA),HL
REAESCLO:
        LD   DE,$00FF
        LD   C,$06
        CALL CALLBDOS
        OR   A
        RET  NZ
        LD   HL,(SCRATCHA)
        DEC  HL
        LD   (SCRATCHA),HL
        LD   A,H
        OR   L
        JR   NZ,REAESCLO
        SCF
        RET
PRIHEXNI:
        AND  $0F
        ADD  A,$30
        CP   $3A
        JP   C,OUTBYT
        ADD  A,$07
        JP   OUTBYT
BACEXT:
CODEEND:
MAICODEN:
IMMSTA:
        DB   "BAK"
TEMEXT:
        DB   "$$$"
ERRPRE:
        DB   $0D,$0A
        DB   "EDIT error $"
MEMTEX:
        DB   "06 TPA too small"
        DB   $0D,$0A
        DB   "$"
ABITAG:
        DB   "TNA"
NEWLINE:
        DB   $0D,$0A
        DB   "$"
CLEHOM:
        DB   $1B
        DB   "[r"
        DB   $1B
        DB   "[0m"
        DB   $1B
        DB   "[2J"
        DB   $1B
        DB   "[H$"
STAPOS:
        DB   ";1H"
        DB   $1B
        DB   "[7m$"
REVOFF:
        DB   $1B
        DB   "[0m"
        DB   $1B
        DB   "[$"
CURPRE:
        DB   $1B
        DB   "[$"
ERALIN:
        DB   $1B
        DB   "[K$"
STAPRE:
        DB   "EDIT "
        DB   $00
STAHIN:
        DB   "  ^S Save  ^Q Quit"
        DB   $00
STASAVTE:
        DB   "Saved"
        DB   $00
STAFULTE:
        DB   "Full"
        DB   $00
STADISTE:
        DB   "Discard? ^Q again"
        DB   $00
STAUNNTE:
        DB   "No name"
        DB   $00
STASAVFA:
        DB   "Save failed "
        DB   $00
STAFOUTE:
        DB   "Found"
        DB   $00
STAWRATE:
        DB   "Wrapped"
        DB   $00
STANOTF1:
        DB   "Not found"
        DB   $00
STANOSE1:
        DB   "No search"
        DB   $00
STAREPTE:
        DB   "Replaced"
DEFNAM:
        DB   $00
        DB   "           "
SEAPRO:
        DB   "Find: "
        DB   $00
REPPRO:
        DB   "Replace: "
        DB   $00
SAVPRO:
        DB   "Save as: "
        DB   $00
