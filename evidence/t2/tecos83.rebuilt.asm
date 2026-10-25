BOOTSTK EQU $8000
ROMVER EQU $0001
LATCLAS EQU $0001
SYSLAT EQU $00FF
NMIVEC EQU $0066
LATCHV EQU $0040
TPATOP EQU $B400
PZDU EQU $0004
CURBANK EQU $0044
OSMODE EQU $0041
RAMBIOS EQU $B500
PZBDOS EQU $0005
BDOSSTB EQU $B406
BIOSLEN EQU $0033
RST7 EQU $0038
CCPRAM EQU $BDA5
DEFDMA EQU $0080
VERHI EQU $0000
VERLO EQU $0001
MAXDRV EQU $0004
DIGPORT EQU $0001
RXFULL EQU $0042
CONDEV EQU $0045
VATTR EQU $004E
VCURV EQU $004F
ESCST EQU $004A
KBLAST EQU $004D
STSPORT EQU $0003
CDMTX EQU $0001
CMCRT EQU $0001
CMUC1 EQU $0003
CMTTY EQU $0000
IOBYTE EQU $0003
CMBAT EQU $0002
VWID EQU $0048
VROW EQU $0046
VCOL EQU $0047
KEYPORT EQU $0000
RXPOLL EQU $004D
RXCHAR EQU $0043
RXHALF EQU $004A
RXDLY EQU $0032
TXDLY EQU $0031
TXSTOP EQU $0069
VHGT EQU $0049
ESCP1 EQU $004B
ESCP2 EQU $004C
TMSCOLS EQU $0050
VDPCTL EQU $00BF
VDPDAT EQU $00BE
TNAME EQU $1000
TPGOFF EQU $0010
GLCCMD EQU $0007
GLCDAT EQU $0087
GLCOLS EQU $0015
GLROWS EQU $0008
LCDCMD EQU $0004
LCDDAT EQU $0084
DMOUNT EQU $000E
DLABEL EQU $0010
DSCSZ EQU $0020
SDIO EQU $00FD
SDIDLE EQU $0005
SDENOCD EQU $0001
SDEINIT EQU $0002
SDEBLEN EQU $0004
SDEOCR EQU $0003
SDETOK EQU $0006
SDECMD EQU $0005
SDEWRSP EQU $0007
SDEBUSY EQU $0008
MEIO EQU $0020
MEMAGIC EQU $0021
FMTMAJ EQU $0001
MEVER EQU $0022
HDRSZ EQU $0200
MESIZE EQU $0023
MECOUNT EQU $0024
MAXVOL EQU $0008
MESUM EQU $0025
DVOLID EQU $0000
MEDESC EQU $0026
DFLAGS EQU $000D
DGEOM EQU $000C
DLEN EQU $0008
DSTART EQU $0004
ALIGNB EQU $0008
MERANGE EQU $0027
DUNMNT EQU $00FF
MEMOUNT EQU $0029
MENOA EQU $002A
MEOVLAP EQU $0028
GEOCNT EQU $0002
GEOESZ EQU $0006
DFREAD EQU $0001
BDOS EQU $0005
CURDSK EQU $0004
WBOOT EQU $0000
TPA EQU $0100
SPACE EQU $0020
CR EQU $000D
LF EQU $000A
FCBONE EQU $005C
FCBTWO EQU $006C
CMDTAIL EQU $0080
BIOWBT EQU $C1DD
BIORDR EQU $C1EF
BIOPUN EQU $C1EC
BIOLST EQU $C1E9
BIOCOT EQU $C1E6
CTRLP EQU $0010
BACKSP EQU $0008
DELETE EQU $007F
CTRLC EQU $0003
CTRLE EQU $0005
CTRLR EQU $0012
CTRLU EQU $0015
CTRLX EQU $0018
BIOCST EQU $C1E0
BIOCIN EQU $C1E3
BIODMA EQU $C1FE
BIOWRS EQU $C204
BIORDS EQU $C201
BIOTRK EQU $C1F8
BIOTRN EQU $C20A
BIOSEC EQU $C1FB
BIOHOM EQU $C1F2
BIOSEL EQU $C1F5
TAB EQU $0009
CTRLS EQU $0013
LATKEEP EQU $0083
NEMODE EQU $000B
NARGA EQU $0130
NARGB EQU $0131
NARGDE EQU $0132
NARGHL EQU $0134
NSCALL EQU $0004
NSEXIT EQU $000A
NSCOUNT EQU $000B
NEBADSV EQU $0001
NCALSP EQU $0110
NOSSTK EQU $0300
NABIVER EQU $0100
NBANKS EQU $0009
NOWNED EQU $0100
NENOBNK EQU $0004
NEOWNER EQU $0003
NEBANK EQU $0002
NEPTR EQU $0008
NCOPYD EQU $0112
NERANGE EQU $0005
NXBUF EQU $0500
NXBUFSZ EQU $0100
NFRDEP EQU $0102
NDEPTH EQU $0008
NFRAMES EQU $0103
NEDEPTH EQU $0006
NEFUNC EQU $0007
NAPBASE EQU $0600
NAPEND EQU $8000
NHDR EQU $0120
NKSTATE EQU $0100
NGUARD EQU $0300
NGUARDN EQU $0010
NAPSTK EQU $0500
        ORG $B533
DSKCUR:
        DB   $00
DSKTRK:
        DB   $00,$00
DSKSEC:
        DB   $00,$00
DSKDMA:
        DB   $00,$00
BLKOFF:
        DB   $00,$00
BLKSLOT:
        DB   $00
BUFOK:
        DB   $00
BUFDRV:
        DB   $00
BUFBLK:
        DB   $00,$00
BLKBUF:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
DRVTAB:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
DPHTAB:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
DIRBUF:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
CSVDUM:
        DB   $00,$00
ALVTAB:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
SDBYTE:
        DB   $00
SDARG:
        DB   $00,$00,$00,$00
SDLBA:
        DB   $00,$00,$00,$00
SDERR:
        DB   $00
MNTCNT:
        DB   $00
MNTEND:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
LINEBUF:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
VPUTV:
        DB   $00,$00
VGETV:
        DB   $00,$00
VCLRV:
        DB   $00,$00
VRSTV:
        DB   $00,$00
VRDRV:
        DB   $00,$00
VWRRV:
        DB   $00,$00
VSTOP:
        DB   $00
VSBOT:
        DB   $00
TPDRAW:
        DB   $00
TPSHOW:
        DB   $00
TMVCOPY:
        DB   $00
CONACT:
        DB   $00
CONMOD:
        DB   $00
GLTEXT:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00
GLY:
        DB   $00
GLW:
        DB   $00
GLROWP:
        DB   $00,$00
GLOFF:
        DB   $00
KBMASK:
        DB   $00
KBBASE:
        DB   $00
KBE:
        DB   $00
KBD:
        DB   $00
KBTN:
        DB   $00
KBT1:
        DB   $00
KBT2:
        DB   $00
BSTKB:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
BIOSRME:
BSTK:
CMDFCB:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00
RENFCB:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00
CMDBUF:
        DB   $00
CMDLEN:
        DB   $00
CMDTXT:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
BOOTDRV:
        DB   $00
CMDSTRT:
        DB   $00,$00
ARGSTRT:
        DB   $00,$00
FCBBASE:
        DB   $00,$00
DIRCOL:
        DB   $00
DIRNCOL:
        DB   $00
DIRNUM:
        DB   $00,$00
PGLINE:
        DB   $00
PGCOL:
        DB   $00
PGROWS:
        DB   $00
PGWID:
        DB   $00
DIRANY:
        DB   $00
DIRENTP:
        DB   $00,$00
SAVEPGS:
        DB   $00
SAVEADR:
        DB   $00,$00
ERAANS:
        DB   $00
ERAALL:
        DB   $00
LOADBUF:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
STKGUARD:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
CSTKBAS:
STKGUEND:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
OLDSP:
CSTKTOP:
CCPRME:
        DB   $00,$00
PARAM:
        DB   $00,$00
COLUMN:
        DB   $00
LISTEN:
        DB   $00
PENDING:
        DB   $00
PENDCHR:
        DB   $00
LINPTR:
        DB   $00,$00
LINMAX:
        DB   $00
LINCNT:
        DB   $00
CURDRV:
        DB   $00
DEFDRV:
        DB   $00
DEFDPB:
        DB   $00,$00
DEFALV:
        DB   $00,$00
USERNO:
        DB   $00
LOGINV:
        DB   $00,$00
ROVEC:
        DB   $00,$00
CURDMA:
        DB   $00,$00
DPHPTR:
        DB   $00,$00
DPBPTR:
        DB   $00,$00
DIRPTR:
        DB   $00,$00
ALVPTR:
        DB   $00,$00
XLTPTR:
        DB   $00,$00
CURTRK:
        DB   $00,$00
CURSEC:
        DB   $00,$00
DIRLEFT:
        DB   $00,$00
ENTPTR:
        DB   $00,$00
ENTLEFT:
        DB   $00
ALLEFT:
        DB   $00
DIRCNT:
        DB   $00,$00
DIRUSED:
        DB   $00,$00
SRCHIDX:
        DB   $00,$00
SRCHFCB:
        DB   $00,$00
MATCHPTR:
        DB   $00,$00
COPYPTR:
        DB   $00,$00
OPENMOD:
        DB   $00
RETCODE:
        DB   $00
SEQREC:
        DB   $00
IOTRK:
        DB   $00,$00
IOSEC:
        DB   $00,$00
FSIZE0:
        DB   $00
FSIZE1:
        DB   $00
FSIZE2:
        DB   $00
CAND0:
        DB   $00
CAND1:
        DB   $00
CAND2:
        DB   $00
TARGEX:
        DB   $00
TARGS2:
        DB   $00
WRTYPE:
        DB   $00
ZEROFIL:
        DB   $00
ZEROBN:
        DB   $00,$00
DIRTRK:
        DB   $00,$00
DIRSEC:
        DB   $00,$00
STKBASE:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
BDOSRME:
STKTOP:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00
RESET:
        LD   SP,BOOTSTK
        DI
        JP   COLD
        DB   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        DB   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        DB   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        DB   $FF
INT38:
        EI
        RETI
        DB   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        DB   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
        DB   $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF
NMIROM:
        RETN
ROMSIG:
        DB   "TEC-OS"
        DB   $00
ROMVERS:
        DW   ROMVER
COLD:
        DI
        LD   SP,BOOTSTK
        LD   A,LATCLAS
        OUT  (SYSLAT),A
        IM   1
        LD   HL,$45ED
        LD   (NMIVEC),HL
        LD   HL,$0000
        LD   DE,$0001
        LD   BC,NMIVEC-1
        LD   (HL),L
        LDIR
        LD   HL,NMIVEC+2
        LD   DE,NMIVEC+3
        LD   BC,$0097
        LD   (HL),L
        LDIR
        LD   A,LATCLAS
        LD   (LATCHV),A
        CALL RAMCHK
        LD   HL,TPATOP
        LD   DE,TPATOP+1
        LD   BC,(WSCLRN)
        LD   (HL),$00
        LDIR
        LD   SP,BSTK
        CALL CONINIT
        CALL CONPICK
COLDCON:
        CALL LCDINIT
        LD   HL,LCDBAN
        LD   B,$00
        CALL LCDROW
        LD   HL,BANNER
        CALL PUTS
COLDRT:
        CALL SDINIT
        JR   NZ,COLDERR
        CALL MOUNT
        JR   NZ,COLDERR
        CALL SHOWVOL
        CALL LCDVOLS
        XOR  A
        LD   (PZDU),A
        JP   WBOOTR
COLDERR:
        JP   DIAG
WBOOTR:
        DI
        LD   HL,$45ED
        LD   (NMIVEC),HL
        LD   A,LATCLAS
        LD   (LATCHV),A
        OUT  (SYSLAT),A
        XOR  A
        LD   (CURBANK),A
        LD   (OSMODE),A
        LD   SP,BSTK
        CALL PZINIT
        CALL CPMINIT
        LD   A,(CONMOD)
        RRCA
        CALL C,VREST
        CALL VTREGR
        LD   A,(PZDU)
        LD   C,A
        JP   CCPENT
PZINIT:
        LD   A,$C3
        LD   ($0000),A
        LD   HL,RAMBIOS+3
        LD   ($0001),HL
        LD   (PZBDOS),A
        LD   HL,BDOSSTB
        LD   (PZBDOS+1),HL
        LD   (BDOSSTB),A
        LD   HL,BENTRY
        LD   (BDOSSTB+1),HL
        LD   HL,BIOSBAS
        LD   DE,RAMBIOS
        LD   BC,BIOSLEN
        LDIR
        LD   HL,$4DED
        LD   (RST7+1),HL
        LD   A,$FB
        LD   (RST7),A
        RET
CPMINIT:
        LD   HL,CCPRAM
        LD   DE,CCPRAM+1
        LD   BC,(CPMCLRN)
        LD   (HL),$00
        LDIR
        LD   HL,DEFDMA
        LD   (CURDMA),HL
        LD   A,$7F
        LD   (CMDBUF),A
        LD   HL,STKGUARD
        LD   A,(GUARDN)
        LD   B,A
CPMIG:
        LD   (HL),$A5
        INC  HL
        DJNZ CPMIG
        XOR  A
        LD   (BUFOK),A
        RET
RAMCHK:
        LD   DE,$55AA
        CALL RAMPAT
        LD   DE,$AA55
RAMPAT:
        LD   HL,$8000
        LD   (HL),D
        LD   A,E
        LD   ($BFFF),A
        LD   A,(HL)
        CP   D
        JR   NZ,RAMBAD
        LD   A,($BFFF)
        CP   E
        RET  Z
RAMBAD:
        LD   HL,RAMMSG
        CALL PUTS
RAMSTOP:
        JR   RAMSTOP
RAMMSG:
        DB   $0D,$0A
        DB   "TEC-OS needs 48K RAM: none at 8000h-BFFFh"
        DB   $0D,$0A,$00
BANNER:
        DB   $0D,$0A
        DB   "TEC-OS "
        DB   VERHI+48,$2E,VERLO+48
        DB   " for TEC-1G"
        DB   $0D,$0A,$00
BIOSBAS:
        JP   COLD
        JP   WBOOTR
        JP   BCONSTC
        JP   BCONIN
        JP   BCONOUT
        JP   BLIST
        JP   BPUNCH
        JP   BREADER
        JP   BHOME
        JP   BSELDSK
        JP   BSETTRK
        JP   BSETSEC
        JP   BSETDMA
        JP   BREAD
        JP   BWRITE
        JP   BLISTST
        JP   BSECTRN
BHOME:
        LD   BC,$0000
BSETTRK:
        LD   (DSKTRK),BC
        RET
BSETSEC:
        LD   (DSKSEC),BC
        RET
BSETDMA:
        LD   (DSKDMA),BC
        RET
BSECTRN:
        LD   H,B
        LD   L,C
        RET
BSELDSK:
        LD   A,C
        CP   MAXDRV
        JR   NC,SELBAD
        CALL DRVENT
        LD   A,(HL)
        OR   A
        JR   Z,SELBAD
        LD   A,C
        LD   (DSKCUR),A
        LD   L,A
        LD   H,$00
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   DE,DPHTAB
        ADD  HL,DE
        RET
SELBAD:
        LD   HL,$0000
        RET
DRVENT:
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,$06
        LD   E,A
        LD   D,$00
        LD   HL,DRVTAB
        ADD  HL,DE
        RET
MAPREC:
        LD   HL,(DSKSEC)
        LD   A,H
        OR   A
        JR   NZ,MAPBAD
        LD   A,L
        CP   $40
        JR   NC,MAPBAD
        LD   HL,(DSKTRK)
        LD   A,H
        CP   $04
        JR   NC,MAPBAD
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   A,(DSKSEC)
        OR   L
        LD   L,A
        AND  $03
        LD   (BLKSLOT),A
        SRL  H
        RR   L
        SRL  H
        RR   L
        LD   (BLKOFF),HL
        LD   A,(DSKCUR)
        CALL DRVENT
        DEC  HL
        LD   D,(HL)
        DEC  HL
        LD   E,(HL)
        PUSH HL
        LD   HL,(BLKOFF)
        OR   A
        SBC  HL,DE
        POP  HL
        JR   NC,MAPBAD
        DEC  HL
        LD   DE,SDLBA+3
        LD   BC,(BLKOFF)
        LD   A,(HL)
        DEC  HL
        LD   (DE),A
        DEC  DE
        LD   A,(HL)
        DEC  HL
        LD   (DE),A
        DEC  DE
        LD   A,(HL)
        DEC  HL
        LD   (DE),A
        DEC  DE
        LD   A,(HL)
        LD   (DE),A
        LD   HL,(SDLBA)
        ADD  HL,BC
        LD   (SDLBA),HL
        LD   HL,(SDLBA+2)
        LD   BC,$0000
        ADC  HL,BC
        LD   (SDLBA+2),HL
        XOR  A
        RET
MAPBAD:
        OR   $01
        RET
GETBLK:
        LD   A,(BUFOK)
        OR   A
        JR   Z,GETRD
        LD   A,(BUFDRV)
        LD   B,A
        LD   A,(DSKCUR)
        CP   B
        JR   NZ,GETRD
        LD   HL,(BUFBLK)
        LD   DE,(BLKOFF)
        OR   A
        SBC  HL,DE
        RET  Z
GETRD:
        XOR  A
        LD   (BUFOK),A
        LD   HL,BLKBUF
        CALL SDREAD
        RET  NZ
        LD   A,(DSKCUR)
        LD   (BUFDRV),A
        LD   HL,(BLKOFF)
        LD   (BUFBLK),HL
        LD   A,$01
        LD   (BUFOK),A
        XOR  A
        RET
SLOTADR:
        LD   A,(BLKSLOT)
        RRCA
        LD   H,A
        AND  $80
        LD   L,A
        LD   A,H
        AND  $01
        LD   H,A
        LD   DE,BLKBUF
        ADD  HL,DE
        RET
BREAD:
        CALL MAPREC
        JR   NZ,DSKERR
        CALL GETBLK
        JR   NZ,DSKERR
        CALL SLOTADR
        LD   DE,(DSKDMA)
        LD   BC,$0080
        LDIR
        XOR  A
        RET
DSKERR:
        LD   A,$01
        RET
BWRITE:
        CALL MAPREC
        JR   NZ,DSKERR
        LD   A,(DSKCUR)
        CALL DRVENT
        INC  HL
        BIT  0,(HL)
        JR   NZ,DSKERR
        CALL GETBLK
        JR   NZ,DSKERR
        CALL SLOTADR
        EX   DE,HL
        LD   HL,(DSKDMA)
        LD   BC,$0080
        LDIR
        LD   HL,BLKBUF
        CALL SDWRITE
        JR   Z,BWOK
        XOR  A
        LD   (BUFOK),A
        JR   DSKERR
BWOK:
        XOR  A
        RET
CONINIT:
        LD   A,$40
        OUT  (DIGPORT),A
        XOR  A
        LD   (RXFULL),A
        LD   (CONDEV),A
        LD   (VATTR),A
        LD   (VCURV),A
        LD   (ESCST),A
        LD   (CONMOD),A
        LD   (KBBASE),A
        DEC  A
        LD   (KBLAST),A
        LD   (KBE),A
        LD   (KBD),A
        LD   A,$FE
        LD   (KBMASK),A
        IN   A,(STSPORT)
        AND  CDMTX
        LD   (CONDEV),A
        JP   VIDINIT
CONPICK:
        LD   A,(CONDEV)
        LD   C,A
        LD   B,CMCRT
        AND  $03
        CP   $03
        JR   Z,CONPK1
        LD   B,CMUC1
        LD   A,C
        AND  $05
        CP   $05
        JR   Z,CONPK1
        LD   B,CMTTY
CONPK1:
        LD   A,(IOBYTE)
        AND  $FC
        OR   B
        LD   (IOBYTE),A
        LD   A,$FF
        LD   (CONACT),A
CONSEL:
        LD   A,(IOBYTE)
        AND  $03
        LD   HL,CONACT
        CP   (HL)
        RET  Z
        LD   (HL),A
        PUSH BC
        PUSH DE
        CALL CONSW
        POP  DE
        POP  BC
        RET
CONSW:
        LD   B,A
        LD   A,(CONDEV)
        LD   C,A
        LD   A,B
        CP   CMCRT
        JR   NZ,CONSW3
        LD   A,C
        AND  $03
        CP   $03
        JR   NZ,CONSWT
        LD   HL,TMSVEC
        LD   DE,$1850
        JR   CONSWV
CONSW3:
        CP   CMUC1
        JR   NZ,CONSW2
        LD   A,C
        AND  $05
        CP   $05
        JR   NZ,CONSWT
        LD   HL,GLCVEC
        LD   DE,$0815
        JR   CONSWV
CONSW2:
        CP   CMBAT
        JR   Z,CONSWN
CONSWT:
        LD   A,CMTTY
CONSWN:
        LD   (CONMOD),A
        LD   HL,$0000
        LD   (VWID),HL
        RET
CONSWV:
        PUSH BC
        PUSH DE
        CALL VIDSET
        POP  DE
        LD   (VWID),DE
        CALL VTREGR
        POP  BC
        LD   A,B
        LD   (CONMOD),A
        XOR  A
        LD   (VROW),A
        LD   (VCOL),A
        LD   (VATTR),A
        LD   (ESCST),A
        LD   (VCURV),A
        JP   VTCLS
BCONSTC:
        CALL BCONST
        OR   A
        RET  NZ
        LD   A,(CONMOD)
        RRCA
        CALL C,CURSHOW
        XOR  A
        RET
BCONST:
        CALL CONSEL
        LD   A,(CONMOD)
        CP   CMCRT
        CALL Z,TMSFLIP
        LD   A,(RXFULL)
        OR   A
        JR   NZ,CSTYES
        LD   A,(CONMOD)
        RRCA
        JR   NC,CSTSER
CSTMX:
        CALL KBPOLL
CSTMXE:
        JR   NZ,CSTYES
        XOR  A
        RET
CSTSER:
        IN   A,(KEYPORT)
        LD   E,RXPOLL
CSTPOLL:
        IN   A,(STSPORT)
        RLCA
        JR   NC,CSTGOT
        DEC  E
        JR   NZ,CSTPOLL
        XOR  A
        RET
CSTGOT:
        CALL RXBITS
CSTRX:
        AND  $7F
        LD   E,RXPOLL
        JR   Z,CSTPOLL
        LD   (RXCHAR),A
        LD   A,$FF
        LD   (RXFULL),A
CSTYES:
        LD   A,$FF
        RET
BCONIN:
        CALL CONSEL
        LD   A,(CONMOD)
        CP   CMCRT
        CALL Z,TMSFLIP
        LD   A,(RXFULL)
        OR   A
        JR   NZ,CINTAKE
        LD   A,(CONMOD)
        RRCA
        JR   NC,CINLP
        CALL CURSHOW
CINMX:
        CALL KBSTEP
CINME:
        JR   Z,CINMX
        CALL CINTAKE
        PUSH AF
        CALL CURHIDE
        POP  AF
        RET
CINTAKE:
        LD   A,(KBTN)
        OR   A
        JR   NZ,CINTAIL
        LD   (RXFULL),A
        LD   A,(RXCHAR)
        RET
CINTAIL:
        DEC  A
        LD   (KBTN),A
        LD   A,(RXCHAR)
        PUSH AF
        LD   A,(KBT1)
        LD   (RXCHAR),A
        LD   A,(KBT2)
        LD   (KBT1),A
        POP  AF
        RET
CINLP:
        IN   A,(KEYPORT)
        IN   A,(STSPORT)
        RLCA
        JR   C,CINLP
CINWE:
        CALL RXBITS
CINRX:
        AND  $7F
        JR   Z,CINLP
        RET
RXBITS:
        LD   D,RXHALF
RXH:
        DEC  D
        JR   NZ,RXH
        LD   B,$08
RXB:
        IN   A,(STSPORT)
        RLCA
        RR   C
        LD   D,RXDLY
RXD:
        DEC  D
        JR   NZ,RXD
        DJNZ RXB
        LD   A,C
        RET
BCONOUT:
        CALL CONSEL
        LD   A,(CONMOD)
        RRCA
        JP   C,VTOUT
        RRCA
        RET  C
BCOSER:
        LD   A,C
TXBYTE:
        LD   E,A
        LD   B,$09
        OR   A
TXB:
        SBC  A,A
        AND  $40
        OUT  (DIGPORT),A
        NOP
        LD   D,TXDLY
TXD:
        DEC  D
        JR   NZ,TXD
        RR   E
        DJNZ TXB
        LD   A,$40
        OUT  (DIGPORT),A
        LD   D,TXSTOP
TXS:
        DEC  D
        JR   NZ,TXS
        RET
PUTS:
        LD   A,(HL)
        OR   A
        RET  Z
        PUSH HL
        LD   C,A
        CALL BCONOUT
        POP  HL
        INC  HL
        JR   PUTS
PUTCRLF:
        LD   A,$0D
        CALL PUTA
        LD   A,$0A
PUTA:
        LD   C,A
        JP   BCONOUT
PUTHEX:
        PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL PUTNIB
        POP  AF
PUTNIB:
        AND  $0F
        ADD  A,$90
        DAA
        ADC  A,$40
        DAA
        JR   PUTA
BLIST:
        RET
BLISTST:
        LD   A,$FF
        RET
BPUNCH:
        LD   A,C
        JP   TXBYTE
BREADER:
BRDWT:
        IN   A,(KEYPORT)
        IN   A,(STSPORT)
        RLCA
        JR   C,BRDWT
        CALL RXBITS
BRDRX:
        RET
KBPOLL:
        LD   A,(CONDEV)
        AND  CDMTX
        RET  Z
        LD   L,$08
KBPL:
        PUSH HL
        CALL KBSTEP
        POP  HL
        RET  NZ
        DEC  L
        JR   NZ,KBPL
        RET
KBSTEP:
        LD   HL,KBMASK
        LD   B,(HL)
        LD   C,$FE
        IN   A,(C)
        CPL
        JR   Z,KBSNEXT
        LD   D,A
        INC  HL
        LD   A,(HL)
KBSBIT:
        SRL  D
        JR   NC,KBSN
        LD   E,A
        LD   A,(KBE)
        LD   (KBD),A
        LD   A,E
        LD   (KBE),A
KBSN:
        INC  A
        INC  D
        DEC  D
        JR   NZ,KBSBIT
        LD   HL,KBMASK
KBSNEXT:
        RLC  (HL)
        INC  HL
        LD   A,(HL)
        ADD  A,$08
        LD   (HL),A
        CP   $40
        JR   Z,KBEVAL
        XOR  A
        RET
KBEVAL:
        XOR  A
        LD   (HL),A
        LD   HL,(KBE)
        LD   DE,$FFFF
        LD   (KBE),DE
        EX   DE,HL
        LD   A,E
        LD   HL,KBLAST
        CP   (HL)
        JR   Z,KBNONE
        LD   (HL),A
        INC  A
        JR   Z,KBNONE
        LD   A,D
        CP   $03
        JR   C,KBMOD
        INC  A
        JR   NZ,KBNONE
KBMOD:
        LD   A,E
        CP   $03
        JR   C,KBNONE
        CP   $07
        JR   Z,KBCAPS
        CP   $07
        JR   NC,KBNOARR
        SUB  $03
        LD   HL,KBARROW
        ADD  A,L
        LD   L,A
        JR   NC,KBARR1
        INC  H
KBARR1:
        LD   A,(HL)
        LD   (KBT2),A
        LD   A,$5B
        LD   (KBT1),A
        LD   A,$02
        LD   (KBTN),A
        LD   A,$1B
        JR   KBDELIV
KBNOARR:
        CALL KBASCII
        OR   A
        JR   Z,KBNONE
KBDELIV:
        LD   (RXCHAR),A
        LD   A,$FF
        LD   (RXFULL),A
        OR   A
        RET
KBNONE:
        XOR  A
        RET
KBCAPS:
        LD   A,(LATCHV)
        XOR  $80
        LD   (LATCHV),A
        OUT  (SYSLAT),A
        XOR  A
        RET
KBASCII:
        LD   A,E
        LD   HL,KBSPEC
        LD   B,$05
KBSP:
        CP   (HL)
        INC  HL
        JR   Z,KBSPHIT
        INC  HL
        INC  HL
        DJNZ KBSP
        CP   $0F
        RET  C
        CP   $21
        JR   NC,KBALPHA
        ADD  A,$1D
        LD   C,A
        LD   A,D
        OR   A
        LD   A,C
        RET  NZ
        SUB  $2C
        LD   HL,KBSHIFT
        JR   KBIDX
KBSPHIT:
        LD   C,(HL)
        INC  HL
        LD   A,D
        OR   A
        LD   A,C
        RET  NZ
        LD   A,(HL)
        RET
KBALPHA:
        CP   $24
        RET  C
        ADD  A,$3D
        LD   C,A
        LD   A,D
        CP   $01
        JR   NZ,KBNOCTL
        LD   A,C
        SUB  $60
        RET
KBNOCTL:
        OR   A
        JR   Z,KBUPPER
        LD   A,(LATCHV)
        RLCA
        LD   A,C
        RET  NC
KBUPPER:
        LD   A,C
        SUB  $20
        RET
KBIDX:
        ADD  A,L
        LD   L,A
        JR   NC,KBIDX1
        INC  H
KBIDX1:
        LD   A,(HL)
        RET
KBARROW:
        DB   "ABDC"
KBSPEC:
        DB   $0A,$0D,$0D,$0C,$1B,$1B,$0D,$20,$20,$0E,$27,$22,$3F,$5C,$7C
KBSHIFT:
        DB   "<_>?)!@#$%^&*( : +"
VTOUT:
        CALL CURHIDE
        LD   A,(ESCST)
        OR   A
        JP   NZ,VTESC
        LD   A,C
        CP   $20
        JR   C,VTCTL
        CP   $7F
        JP   NC,VTDONE
        LD   HL,VATTR
        OR   (HL)
        LD   E,A
        LD   A,(VCOL)
        LD   HL,VWID
        CP   (HL)
        JR   C,VTNOWR
        XOR  A
        LD   (VCOL),A
        PUSH DE
        CALL VTLF
        POP  DE
VTNOWR:
        LD   A,E
        LD   HL,(VROW)
        LD   B,L
        LD   C,H
        CALL VPUT
        LD   A,(VCOL)
        INC  A
VTCOL:
        LD   (VCOL),A
VTDONE:
        RET
VTCTL:
        CP   $0D
        JP   Z,VTCR
        CP   $0A
        JP   Z,VTLF0
        CP   $08
        JP   Z,VTBS
        CP   $09
        JP   Z,VTTAB
        CP   $0C
        JP   Z,VTFF
        CP   $1B
        JP   NZ,VTDONE
        LD   A,$01
        LD   (ESCST),A
        JP   VTDONE
VTCR:
        XOR  A
        LD   (VCOL),A
        JP   VTDONE
VTLF0:
        CALL VTLF
        JP   VTDONE
VTBS:
        LD   A,(VCOL)
        LD   HL,VWID
        CP   (HL)
        JR   C,VTBS1
        LD   A,(HL)
VTBS1:
        OR   A
        JP   Z,VTDONE
        DEC  A
        LD   (VCOL),A
        JP   VTDONE
VTTAB:
        LD   A,(VCOL)
        OR   $07
        INC  A
        LD   HL,VWID
        CP   (HL)
        JP   C,VTCOL
        LD   A,(HL)
        DEC  A
        JP   VTCOL
VTFF:
        CALL VTCLS
        XOR  A
        LD   (VROW),A
        LD   (VCOL),A
        JP   VTDONE
VTLF:
        LD   A,(VROW)
        LD   HL,VSBOT
        CP   (HL)
        JR   Z,VTLFS
        INC  A
        LD   HL,VHGT
        CP   (HL)
        RET  NC
        LD   (VROW),A
        RET
VTLFS:
        LD   A,(VSTOP)
        LD   C,A
        LD   B,$01
        JP   VTDLR
VTREGR:
        XOR  A
        LD   (VSTOP),A
        LD   A,(VHGT)
        DEC  A
        LD   (VSBOT),A
        RET
VTCLS:
        LD   B,$00
VTCLL:
        LD   C,$00
        PUSH BC
        CALL VCLREOL
        POP  BC
        INC  B
        LD   A,(VHGT)
        CP   B
        JR   NZ,VTCLL
        RET
VTESC:
        CP   $01
        JP   NZ,VTPAR
        LD   A,C
        CP   $5B
        LD   A,$00
        JR   NZ,VTESCX
        LD   (ESCP1),A
        DEC  A
        LD   (ESCP2),A
        LD   A,$02
VTESCX:
        LD   (ESCST),A
        JP   VTDONE
VTPAR:
        LD   A,C
        CP   $30
        JP   C,VTPNOD
        CP   $3A
        JP   NC,VTPNOD
        SUB  $30
        LD   B,A
        LD   HL,ESCP1
        LD   A,(ESCST)
        CP   $02
        JR   Z,VTPD
        INC  HL
VTPD:
        LD   A,(HL)
        ADD  A,A
        LD   E,A
        ADD  A,A
        ADD  A,A
        ADD  A,E
        ADD  A,B
        LD   (HL),A
        JP   VTDONE
VTPNOD:
        CP   $3B
        JP   NZ,VTPFIN
        XOR  A
        LD   (ESCP2),A
        LD   A,$03
        LD   (ESCST),A
        JP   VTDONE
VTPFIN:
        CP   $3F
        JP   Z,VTDONE
        CP   $40
        JP   C,VTDONE
        XOR  A
        LD   (ESCST),A
        LD   A,C
        CP   $41
        JP   Z,VTUP
        CP   $42
        JP   Z,VTDOWN
        CP   $43
        JP   Z,VTRIGHT
        CP   $44
        JP   Z,VTLEFT
        CP   $48
        JP   Z,VTPOS
        CP   $66
        JP   Z,VTPOS
        CP   $4A
        JP   Z,VTED
        CP   $4B
        JP   Z,VTEL
        CP   $6D
        JP   Z,VTSGR
        CP   $40
        JP   Z,VTICH
        CP   $50
        JP   Z,VTDCH
        CP   $4C
        JP   Z,VTIL
        CP   $4D
        JP   Z,VTDL
        CP   $72
        JP   Z,VTREG
        JP   VTDONE
VTREG:
        LD   A,(ESCP1)
        OR   A
        JR   Z,VTREG1
        DEC  A
VTREG1:
        LD   C,A
        LD   A,(ESCP2)
        INC  A
        JR   Z,VTREGB
        DEC  A
        JR   Z,VTREGB
        DEC  A
        JR   VTREGC
VTREGB:
        LD   A,(VHGT)
        DEC  A
VTREGC:
        LD   HL,VHGT
        CP   (HL)
        JP   NC,VTDONE
        CP   C
        JP   C,VTDONE
        JP   Z,VTDONE
        LD   (VSBOT),A
        LD   A,C
        LD   (VSTOP),A
        XOR  A
        LD   (VROW),A
        LD   (VCOL),A
        JP   VTDONE
VTN:
        LD   A,(ESCP1)
        OR   A
        JR   NZ,VTN1
        INC  A
VTN1:
        LD   B,A
        RET
VTUP:
        CALL VTN
        LD   A,(VROW)
        SUB  B
        JP   NC,VTSETR
        XOR  A
VTSETR:
        LD   (VROW),A
        JP   VTDONE
VTDOWN:
        CALL VTN
        LD   A,(VROW)
        ADD  A,B
        LD   HL,VHGT
        CALL VTCLIP
        JP   VTSETR
VTRIGHT:
        CALL VTN
        LD   A,(VCOL)
        ADD  A,B
        LD   HL,VWID
        CALL VTCLIP
VTSETC:
        LD   (VCOL),A
        JP   VTDONE
VTLEFT:
        CALL VTN
        LD   A,(VCOL)
        SUB  B
        JP   NC,VTSETC
        XOR  A
        JP   VTSETC
VTPOS:
        LD   A,(ESCP1)
        OR   A
        JR   Z,VTPR
        DEC  A
VTPR:
        LD   HL,VHGT
        CALL VTCLIP
        LD   (VROW),A
        LD   A,(ESCP2)
        INC  A
        JR   Z,VTPC
        DEC  A
        JR   Z,VTPC
        DEC  A
VTPC:
        LD   HL,VWID
        CALL VTCLIP
        JP   VTSETC
VTED:
        LD   A,(ESCP1)
        CP   $02
        JR   Z,VTED2
        LD   HL,(VROW)
        LD   B,L
        LD   C,H
VTEDL:
        PUSH BC
        CALL VCLREOL
        POP  BC
        LD   C,$00
        INC  B
        LD   A,(VHGT)
        CP   B
        JR   NZ,VTEDL
        JP   VTDONE
VTED2:
        CALL VTCLS
        JP   VTDONE
VTEL:
        LD   HL,(VROW)
        LD   B,L
        LD   C,H
        CALL VCLREOL
        JP   VTDONE
VTSGR:
        LD   A,(ESCP1)
        CALL VTSGR1
        LD   A,(ESCP2)
        CALL VTSGR1
        JP   VTDONE
VTSGR1:
        CP   $FF
        RET  Z
        CP   $07
        LD   B,$80
        JR   Z,VTSGRS
        OR   A
        RET  NZ
        LD   B,A
VTSGRS:
        LD   A,B
        LD   (VATTR),A
        RET
VTNC:
        LD   A,(VWID)
        LD   HL,VCOL
        SUB  (HL)
        JR   Z,VTNCZ
        JR   C,VTNCZ
        LD   C,A
        CALL VTN
        LD   A,B
        CP   C
        JR   C,VTNC1
        LD   B,C
VTNC1:
        OR   $01
        RET
VTNCZ:
        XOR  A
        RET
LBADR:
        PUSH DE
        LD   E,A
        LD   D,$00
        LD   HL,LINEBUF
        ADD  HL,DE
        POP  DE
        RET
VTRDC:
        LD   A,(VROW)
        LD   B,A
        JP   VRDROW
VTICH:
        CALL VTNC
        JP   Z,VTDONE
        PUSH BC
        CALL VTRDC
        POP  BC
        PUSH BC
        LD   A,C
        SUB  B
        JR   Z,VTICF
        PUSH AF
        LD   A,(VWID)
        DEC  A
        CALL LBADR
        EX   DE,HL
        LD   A,(VWID)
        DEC  A
        SUB  B
        CALL LBADR
        POP  AF
        LD   C,A
        LD   B,$00
        LDDR
VTICF:
        POP  BC
        LD   A,(VCOL)
VTBLNK:
        CALL LBADR
VTBLL:
        LD   (HL),$20
        INC  HL
        DJNZ VTBLL
        LD   A,(VROW)
        LD   B,A
        CALL VWRROW
        JP   VTDONE
VTDCH:
        CALL VTNC
        JP   Z,VTDONE
        PUSH BC
        CALL VTRDC
        POP  BC
        PUSH BC
        LD   A,C
        SUB  B
        JR   Z,VTDCF
        PUSH AF
        LD   A,(VCOL)
        CALL LBADR
        EX   DE,HL
        LD   A,(VCOL)
        ADD  A,B
        CALL LBADR
        POP  AF
        LD   C,A
        LD   B,$00
        LDIR
VTDCF:
        POP  BC
        LD   A,(VWID)
        SUB  B
        JR   VTBLNK
VTNR:
        LD   A,(VROW)
        LD   HL,VSTOP
        CP   (HL)
        JR   C,VTNRNO
        LD   C,A
        LD   A,(VSBOT)
        SUB  C
        JR   C,VTNRNO
        INC  A
        LD   E,A
        CALL VTN
        LD   A,B
        CP   E
        JR   C,VTNR1
        LD   B,E
VTNR1:
        XOR  A
        LD   (VCOL),A
        INC  A
        RET
VTNRNO:
        XOR  A
        RET
VTIL:
        CALL VTNR
        CALL NZ,VTILR
        JP   VTDONE
VTDL:
        CALL VTNR
        CALL NZ,VTDLR
        JP   VTDONE
VTILR:
        PUSH BC
        CALL VTMBEG
        POP  BC
        LD   A,(VSBOT)
        LD   D,A
VTILL:
        LD   A,C
        ADD  A,B
        LD   E,A
        LD   A,D
        CP   E
        JR   C,VTCLRN
        PUSH BC
        PUSH DE
        SUB  B
        LD   B,A
        CALL VRDROW
        POP  DE
        PUSH DE
        LD   B,D
        CALL VWRROW
        POP  DE
        POP  BC
        DEC  D
        JR   VTILL
VTDLR:
        PUSH BC
        CALL VTMBEG
        POP  BC
        LD   D,C
VTDLL:
        LD   A,(VSBOT)
        INC  A
        SUB  B
        LD   E,A
        LD   A,D
        CP   E
        JR   NC,VTDLC
        PUSH BC
        PUSH DE
        ADD  A,B
        LD   B,A
        CALL VRDROW
        POP  DE
        PUSH DE
        LD   B,D
        CALL VWRROW
        POP  DE
        POP  BC
        INC  D
        JR   VTDLL
VTDLC:
        LD   C,D
VTCLRN:
        PUSH BC
        LD   B,C
        LD   C,$00
        CALL VCLREOL
        POP  BC
        INC  C
        DJNZ VTCLRN
        JP   VTMEND
VTCLIP:
        CP   (HL)
        RET  C
        LD   A,(HL)
        DEC  A
        RET
CURSHOW:
        LD   A,(VCURV)
        OR   A
        RET  NZ
        INC  A
        LD   (VCURV),A
        JR   CURFLIP
CURHIDE:
        LD   A,(VCURV)
        OR   A
        RET  Z
        XOR  A
        LD   (VCURV),A
CURFLIP:
        LD   A,(VCOL)
        LD   HL,VWID
        CP   (HL)
        RET  NC
        PUSH BC
        LD   HL,(VROW)
        LD   B,L
        LD   C,H
        PUSH BC
        CALL VGET
        POP  BC
        XOR  $80
        CALL VPUT
        POP  BC
        RET
VIDINIT:
        LD   HL,GLCVEC
        CALL VIDSET
        CALL GLCINIT
        JR   NZ,VIDT
        LD   HL,CONDEV
        SET  2,(HL)
VIDT:
        LD   HL,TMSVEC
        CALL VIDSET
        CALL TMSINIT
        RET  NZ
        LD   HL,CONDEV
        SET  1,(HL)
        RET
VIDSET:
        LD   DE,VPUTV
        LD   BC,$000C
        LDIR
        RET
VPUT:
        LD   HL,(VPUTV)
        JP   (HL)
VGET:
        LD   HL,(VGETV)
        JP   (HL)
VCLREOL:
        LD   HL,(VCLRV)
        JP   (HL)
VREST:
        LD   HL,(VRSTV)
        JP   (HL)
VRDROW:
        LD   HL,(VRDRV)
        JP   (HL)
VWRROW:
        LD   HL,(VWRRV)
        JP   (HL)
TMSVEC:
        DW   TMSPUT,TMSGET,TMSCLR,TMSSET,TMSRDR,TMSWRR
GLCVEC:
        DW   GLCPUT,GLCGET,GLCCLR,GLCRST,GLRDR,GLWRR
VTMBEG:
        LD   A,(CONMOD)
        CP   CMCRT
        RET  NZ
        LD   B,C
        LD   A,(VSBOT)
        LD   C,A
        JP   TMSMBEG
VTMEND:
        XOR  A
        LD   (TMVCOPY),A
        RET
TMSINIT:
        LD   HL,$3FFF
        LD   A,$5A
        CALL TMSPOKE
        CALL TMSPEEK
        CP   $5A
        RET  NZ
        LD   A,$A5
        CALL TMSPOKE
        CALL TMSPEEK
        CP   $A5
        RET  NZ
        CALL TMSSET
        LD   A,TMSCOLS
        LD   (VWID),A
        LD   A,$18
        LD   (VHGT),A
        XOR  A
        LD   (VROW),A
        LD   (VCOL),A
        CALL VTCLS
        XOR  A
        RET
TMSSET:
        LD   HL,TMSREGS
        LD   B,$08
        LD   C,$80
TMSR:
        LD   A,(HL)
        OUT  (VDPCTL),A
        LD   A,C
        OUT  (VDPCTL),A
        INC  HL
        INC  C
        DJNZ TMSR
        XOR  A
        LD   (TMVCOPY),A
        LD   A,(TPDRAW)
        LD   (TPSHOW),A
        CALL TMSR2
        LD   HL,$0000
        CALL TMSWA
        LD   D,$00
TMSPAT:
        LD   A,D
        AND  $7F
        SUB  $20
        JR   C,TMSBLK
        LD   L,A
        LD   H,$00
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   BC,FONT
        ADD  HL,BC
        JR   TMSGLY
TMSBLK:
        LD   HL,FONT
TMSGLY:
        LD   B,$08
TMSROW:
        LD   A,(HL)
        BIT  7,D
        JR   Z,TMSOUT
        CPL
TMSOUT:
        OUT  (VDPDAT),A
        INC  HL
        DJNZ TMSROW
        INC  D
        JR   NZ,TMSPAT
        RET
TMSPOKE:
        PUSH AF
        CALL TMSWA
        POP  AF
        OUT  (VDPDAT),A
        RET
TMSPEEK:
        CALL TMSRA
        IN   A,(VDPDAT)
        RET
TMSWA:
        LD   A,L
        OUT  (VDPCTL),A
        LD   A,H
        AND  $3F
        OR   $40
        OUT  (VDPCTL),A
        RET
TMSRA:
        LD   A,L
        OUT  (VDPCTL),A
        LD   A,H
        AND  $3F
        OUT  (VDPCTL),A
        RET
TMSCELL:
        LD   A,B
        ADD  A,A
        LD   E,A
        LD   D,$00
        LD   HL,TMSROWT
        ADD  HL,DE
        LD   A,(HL)
        INC  HL
        LD   H,(HL)
        LD   L,A
        LD   A,(TPDRAW)
        ADD  A,H
        LD   H,A
        LD   E,C
        ADD  HL,DE
        RET
TMSROWT:
        DW   TNAME,$1050,$10A0,$10F0,$1140,$1190,$11E0,$1230,$1280,$12D0,$1320,$1370,$13C0,$1410,$1460,$14B0
        DW   $1500,$1550,$15A0,$15F0,$1640,$1690,$16E0,$1730
TMSRDR:
        LD   A,(TMVCOPY)
        OR   A
        JR   Z,TMSRD1
        LD   A,(TPDRAW)
        PUSH AF
        LD   A,(TPSHOW)
        LD   (TPDRAW),A
        CALL TMSRD1
        POP  AF
        LD   (TPDRAW),A
        RET
TMSRD1:
        LD   C,$00
        CALL TMSCELL
        CALL TMSRA
        LD   HL,LINEBUF
        LD   BC,$50BE
        INIR
        RET
TMSWRR:
        LD   C,$00
        CALL TMSCELL
        CALL TMSWA
        LD   HL,LINEBUF
        LD   BC,$50BE
        OTIR
        RET
TMSPUT:
        PUSH AF
        CALL TMSCELL
        CALL TMSWA
        POP  AF
        OUT  (VDPDAT),A
        RET
TMSGET:
        CALL TMSCELL
        JP   TMSPEEK
TMSCLR:
        CALL TMSCELL
        CALL TMSWA
        LD   A,TMSCOLS
        SUB  C
        LD   B,A
TMSCLL:
        LD   A,$20
        OUT  (VDPDAT),A
        DJNZ TMSCLL
        RET
TMSMBEG:
        LD   A,(TPDRAW)
        LD   HL,TPSHOW
        CP   (HL)
        JR   Z,TMSMB1
        PUSH BC
        CALL TMSFLIP
        POP  BC
TMSMB1:
        LD   A,(TPSHOW)
        XOR  TPGOFF
        LD   (TPDRAW),A
        LD   A,$01
        LD   (TMVCOPY),A
        LD   D,$00
TMSMBL:
        LD   A,D
        CP   B
        JR   C,TMSMBC
        CP   C
        JR   C,TMSMBN
        JR   Z,TMSMBN
TMSMBC:
        PUSH BC
        PUSH DE
        LD   B,D
        CALL TMSRDR
        POP  DE
        PUSH DE
        LD   B,D
        CALL TMSWRR
        POP  DE
        POP  BC
TMSMBN:
        INC  D
        LD   A,D
        CP   $18
        JR   NZ,TMSMBL
        RET
TMSFLIP:
        LD   A,(TPDRAW)
        LD   HL,TPSHOW
        CP   (HL)
        RET  Z
        LD   (HL),A
TMSR2:
        LD   A,(TPSHOW)
        RRCA
        RRCA
        LD   HL,TMSREGS+2
        ADD  A,(HL)
        OUT  (VDPCTL),A
        LD   A,$82
        OUT  (VDPCTL),A
        RET
TMSREGS:
        DB   $04,$50,$07,$00,$00,$00,$00,$F4
GLCWAIT:
        PUSH BC
        LD   B,$00
GLCWL:
        IN   A,(GLCCMD)
        RLCA
        JR   NC,GLCWOK
        DJNZ GLCWL
        POP  BC
        OR   $01
        RET
GLCWOK:
        POP  BC
        XOR  A
        RET
GLCC:
        PUSH AF
        CALL GLCWAIT
        POP  AF
        OUT  (GLCCMD),A
        RET
GLCDW:
        PUSH AF
        CALL GLCWAIT
        POP  AF
        OUT  (GLCDAT),A
        RET
GLCINIT:
        CALL GLCWAIT
        RET  NZ
        LD   HL,GLCSEQ
        LD   B,$05
GLCI:
        LD   A,(HL)
        CALL GLCC
        INC  HL
        DJNZ GLCI
        LD   HL,GLTEXT
        LD   (HL),$20
        LD   DE,GLTEXT+1
        LD   BC,$00A7
        LDIR
        LD   A,GLCOLS
        LD   (VWID),A
        LD   A,GLROWS
        LD   (VHGT),A
        XOR  A
        LD   (VROW),A
        LD   (VCOL),A
        LD   (GLY),A
        LD   (GLW),A
GLCZR:
        CALL GLCSETA
        LD   B,$10
GLCZB:
        XOR  A
        CALL GLCDW
        DJNZ GLCZB
        LD   HL,GLY
        INC  (HL)
        LD   A,(HL)
        CP   $40
        JR   NZ,GLCZR
        XOR  A
        RET
GLCSEQ:
        DB   $30,$0C,$01,$34,$36
GLRDR:
        LD   C,$00
        CALL GLCADR
        LD   DE,LINEBUF
        LD   BC,GLCOLS
        LDIR
        RET
GLWRR:
        PUSH BC
        LD   C,$00
        CALL GLCADR
        EX   DE,HL
        LD   HL,LINEBUF
        LD   BC,GLCOLS
        LDIR
        POP  BC
        JP   GLCROW
GLCRST:
        CALL GLCWAIT
        RET  NZ
        LD   HL,GLCMOD
        LD   B,$04
GLCRSL:
        LD   A,(HL)
        CALL GLCC
        INC  HL
        DJNZ GLCRSL
        RET
GLCMOD:
        DB   $30,$0C,$34,$36
GLCADR:
        PUSH DE
        LD   HL,GLTEXT
        LD   DE,GLCOLS
        LD   A,B
        OR   A
        JR   Z,GLCAC
GLCAM:
        ADD  HL,DE
        DEC  A
        JR   NZ,GLCAM
GLCAC:
        LD   E,C
        ADD  HL,DE
        POP  DE
        RET
GLCPUT:
        PUSH AF
        CALL GLCADR
        POP  AF
        LD   (HL),A
        PUSH BC
        LD   C,$00
        CALL GLCADR
        POP  BC
        LD   (GLROWP),HL
        LD   A,C
        ADD  A,A
        LD   E,A
        ADD  A,A
        ADD  A,E
        LD   E,A
        SRL  A
        SRL  A
        SRL  A
        SRL  A
        LD   D,A
        LD   A,E
        ADD  A,$05
        SRL  A
        SRL  A
        SRL  A
        SRL  A
        LD   E,A
        LD   A,B
        ADD  A,A
        ADD  A,A
        ADD  A,A
        LD   (GLY),A
        LD   C,$08
GLCPR:
        LD   A,D
GLCPW:
        LD   (GLW),A
        PUSH BC
        PUSH DE
        CALL GLCSETA
        CALL GLCCMP
        LD   A,D
        CALL GLCDW
        LD   A,E
        CALL GLCDW
        POP  DE
        POP  BC
        LD   A,(GLW)
        CP   E
        JR   Z,GLCPN
        INC  A
        JR   GLCPW
GLCPN:
        LD   HL,GLY
        INC  (HL)
        DEC  C
        JR   NZ,GLCPR
        RET
GLCGET:
        CALL GLCADR
        LD   A,(HL)
        RET
GLCCLR:
        CALL GLCADR
        LD   A,GLCOLS
        SUB  C
GLCCL:
        LD   (HL),$20
        INC  HL
        DEC  A
        JR   NZ,GLCCL
        JR   GLCROW
GLCROW:
        LD   C,$00
        CALL GLCADR
        LD   (GLROWP),HL
        LD   A,B
        ADD  A,A
        ADD  A,A
        ADD  A,A
        LD   (GLY),A
        LD   C,$08
GLCRL:
        XOR  A
        LD   (GLW),A
        PUSH BC
        CALL GLCSETA
GLCRW:
        CALL GLCCMP
        LD   A,D
        CALL GLCDW
        LD   A,E
        CALL GLCDW
        LD   HL,GLW
        INC  (HL)
        LD   A,(HL)
        CP   $08
        JR   NZ,GLCRW
        POP  BC
        LD   HL,GLY
        INC  (HL)
        DEC  C
        JR   NZ,GLCRL
        RET
GLCSETA:
        LD   A,(GLY)
        LD   B,$00
        CP   $20
        JR   C,GLCSU
        SUB  $20
        LD   B,$08
GLCSU:
        OR   $80
        CALL GLCC
        LD   A,(GLW)
        ADD  A,B
        OR   $80
        JP   GLCC
GLCCMP:
        LD   A,(GLW)
        ADD  A,A
        LD   HL,GLCSPAN
        ADD  A,L
        LD   L,A
        JR   NC,GLCCS
        INC  H
GLCCS:
        LD   B,(HL)
        INC  HL
        LD   C,(HL)
        LD   A,B
        ADD  A,A
        LD   L,A
        ADD  A,A
        ADD  A,L
        LD   L,A
        LD   A,(GLW)
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        NEG
        ADD  A,L
        LD   (GLOFF),A
        LD   DE,$0000
GLCCH:
        PUSH BC
        LD   HL,(GLROWP)
        LD   A,B
        ADD  A,L
        LD   L,A
        JR   NC,GLCCG
        INC  H
GLCCG:
        LD   A,(HL)
        CALL GLGLY
        LD   H,A
        LD   L,$00
        LD   A,(GLOFF)
        OR   A
        JR   Z,GLCCO
        JP   M,GLCCLF
GLCCR:
        SRL  H
        RR   L
        DEC  A
        JR   NZ,GLCCR
        JR   GLCCO
GLCCLF:
        NEG
GLCCLL:
        ADD  HL,HL
        DEC  A
        JR   NZ,GLCCLL
GLCCO:
        LD   A,D
        OR   H
        LD   D,A
        LD   A,E
        OR   L
        LD   E,A
        LD   A,(GLOFF)
        ADD  A,$06
        LD   (GLOFF),A
        POP  BC
        INC  B
        DEC  C
        JR   NZ,GLCCH
        RET
GLGLY:
        PUSH DE
        LD   E,A
        AND  $7F
        SUB  $20
        JR   NC,GLGL1
        XOR  A
GLGL1:
        LD   L,A
        LD   H,$00
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   A,(GLY)
        AND  $07
        ADD  A,L
        LD   L,A
        LD   BC,FONT
        ADD  HL,BC
        LD   A,(HL)
        BIT  7,E
        JR   Z,GLGL2
        CPL
        AND  $FC
GLGL2:
        POP  DE
        RET
GLCSPAN:
        DB   $00,$03,$02,$04,$05,$03,$08,$03,$0A,$04,$0D,$03,$10,$03,$12,$03
FONT:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$20,$20,$20,$20,$20,$00,$20,$00
        DB   $50,$50,$50,$00,$00,$00,$00,$00,$50,$50,$F8,$50,$F8,$50,$50,$00
        DB   $20,$78,$A0,$70,$28,$F0,$20,$00,$C0,$C8,$10,$20,$40,$98,$18,$00
        DB   $60,$90,$A0,$40,$A8,$90,$68,$00,$20,$20,$40,$00,$00,$00,$00,$00
        DB   $10,$20,$40,$40,$40,$20,$10,$00,$40,$20,$10,$10,$10,$20,$40,$00
        DB   $00,$20,$A8,$70,$A8,$20,$00,$00,$00,$20,$20,$F8,$20,$20,$00,$00
        DB   $00,$00,$00,$00,$60,$20,$40,$00,$00,$00,$00,$F8,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$60,$60,$00,$00,$08,$10,$20,$40,$80,$00,$00
        DB   $70,$88,$98,$A8,$C8,$88,$70,$00,$20,$60,$20,$20,$20,$20,$70,$00
        DB   $70,$88,$08,$10,$20,$40,$F8,$00,$F8,$10,$20,$10,$08,$88,$70,$00
        DB   $10,$30,$50,$90,$F8,$10,$10,$00,$F8,$80,$F0,$08,$08,$88,$70,$00
        DB   $30,$40,$80,$F0,$88,$88,$70,$00,$F8,$08,$10,$20,$40,$40,$40,$00
        DB   $70,$88,$88,$70,$88,$88,$70,$00,$70,$88,$88,$78,$08,$10,$60,$00
        DB   $00,$60,$60,$00,$60,$60,$00,$00,$00,$60,$60,$00,$60,$20,$40,$00
        DB   $10,$20,$40,$80,$40,$20,$10,$00,$00,$00,$F8,$00,$F8,$00,$00,$00
        DB   $40,$20,$10,$08,$10,$20,$40,$00,$70,$88,$08,$10,$20,$00,$20,$00
        DB   $70,$88,$08,$68,$A8,$A8,$70,$00,$70,$88,$88,$88,$F8,$88,$88,$00
        DB   $F0,$88,$88,$F0,$88,$88,$F0,$00,$70,$88,$80,$80,$80,$88,$70,$00
        DB   $E0,$90,$88,$88,$88,$90,$E0,$00,$F8,$80,$80,$F0,$80,$80,$F8,$00
        DB   $F8,$80,$80,$F0,$80,$80,$80,$00,$70,$88,$80,$B8,$88,$88,$78,$00
        DB   $88,$88,$88,$F8,$88,$88,$88,$00,$70,$20,$20,$20,$20,$20,$70,$00
        DB   $38,$10,$10,$10,$10,$90,$60,$00,$88,$90,$A0,$C0,$A0,$90,$88,$00
        DB   $80,$80,$80,$80,$80,$80,$F8,$00,$88,$D8,$A8,$A8,$88,$88,$88,$00
        DB   $88,$88,$C8,$A8,$98,$88,$88,$00,$70,$88,$88,$88,$88,$88,$70,$00
        DB   $F0,$88,$88,$F0,$80,$80,$80,$00,$70,$88,$88,$88,$A8,$90,$68,$00
        DB   $F0,$88,$88,$F0,$A0,$90,$88,$00,$78,$80,$80,$70,$08,$08,$F0,$00
        DB   $F8,$20,$20,$20,$20,$20,$20,$00,$88,$88,$88,$88,$88,$88,$70,$00
        DB   $88,$88,$88,$88,$88,$50,$20,$00,$88,$88,$88,$A8,$A8,$A8,$50,$00
        DB   $88,$88,$50,$20,$50,$88,$88,$00,$88,$88,$88,$50,$20,$20,$20,$00
        DB   $F8,$08,$10,$20,$40,$80,$F8,$00,$70,$40,$40,$40,$40,$40,$70,$00
        DB   $00,$80,$40,$20,$10,$08,$00,$00,$70,$10,$10,$10,$10,$10,$70,$00
        DB   $20,$50,$88,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$F8,$00
        DB   $40,$20,$10,$00,$00,$00,$00,$00,$00,$00,$70,$08,$78,$88,$78,$00
        DB   $80,$80,$B0,$C8,$88,$88,$F0,$00,$00,$00,$70,$80,$80,$88,$70,$00
        DB   $08,$08,$68,$98,$88,$88,$78,$00,$00,$00,$70,$88,$F8,$80,$70,$00
        DB   $30,$48,$40,$E0,$40,$40,$40,$00,$00,$78,$88,$88,$78,$08,$70,$00
        DB   $80,$80,$B0,$C8,$88,$88,$88,$00,$20,$00,$60,$20,$20,$20,$70,$00
        DB   $10,$00,$30,$10,$10,$90,$60,$00,$80,$80,$90,$A0,$C0,$A0,$90,$00
        DB   $60,$20,$20,$20,$20,$20,$70,$00,$00,$00,$D0,$A8,$A8,$88,$88,$00
        DB   $00,$00,$B0,$C8,$88,$88,$88,$00,$00,$00,$70,$88,$88,$88,$70,$00
        DB   $00,$00,$F0,$88,$F0,$80,$80,$00,$00,$00,$68,$98,$78,$08,$08,$00
        DB   $00,$00,$B0,$C8,$80,$80,$80,$00,$00,$00,$70,$80,$70,$08,$F0,$00
        DB   $40,$40,$E0,$40,$40,$48,$30,$00,$00,$00,$88,$88,$88,$98,$68,$00
        DB   $00,$00,$88,$88,$88,$50,$20,$00,$00,$00,$88,$88,$A8,$A8,$50,$00
        DB   $00,$00,$88,$50,$20,$50,$88,$00,$00,$00,$88,$88,$78,$08,$70,$00
        DB   $00,$00,$F8,$10,$20,$40,$F8,$00,$10,$20,$20,$40,$20,$20,$10,$00
        DB   $20,$20,$20,$20,$20,$20,$20,$00,$40,$20,$20,$10,$20,$20,$40,$00
        DB   $00,$00,$40,$A8,$10,$00,$00,$00,$F8,$F8,$F8,$F8,$F8,$F8,$F8,$F8
LCDINIT:
        LD   HL,LCDSEQ
        LD   B,$04
LCDI:
        LD   A,(HL)
        CALL LCDC
        INC  HL
        DJNZ LCDI
        RET
LCDSEQ:
        DB   $38,$0C,$06,$01
LCDWAIT:
        PUSH BC
        LD   B,$00
LCDW:
        IN   A,(LCDCMD)
        RLCA
        JR   NC,LCDWX
        DJNZ LCDW
LCDWX:
        POP  BC
        RET
LCDC:
        PUSH AF
        CALL LCDWAIT
        POP  AF
        OUT  (LCDCMD),A
        RET
LCDROW:
        LD   A,B
        PUSH HL
        LD   HL,LCDROWS
        ADD  A,L
        LD   L,A
        JR   NC,LCDR1
        INC  H
LCDR1:
        LD   A,(HL)
        POP  HL
        CALL LCDC
LCDS:
        LD   A,(HL)
        OR   A
        RET  Z
        PUSH AF
        CALL LCDWAIT
        POP  AF
        OUT  (LCDDAT),A
        INC  HL
        JR   LCDS
LCDROWS:
        DB   $80,$C0,$94,$D4
LCDVOLS:
        LD   IX,$B561
        LD   A,(MNTCNT)
        LD   B,A
LCDV:
        LD   A,(IX+DMOUNT)
        CP   $02
        JR   NC,LCDVN
        PUSH BC
        LD   HL,LINEBUF
        ADD  A,$41
        LD   (HL),A
        INC  HL
        LD   (HL),$3A
        INC  HL
        LD   (HL),$20
        INC  HL
        PUSH IX
        POP  DE
        EX   DE,HL
        LD   BC,DLABEL
        ADD  HL,BC
        LD   BC,$000B
        LDIR
        XOR  A
        LD   (DE),A
        LD   A,(IX+DMOUNT)
        INC  A
        LD   B,A
        LD   HL,LINEBUF
        CALL LCDROW
        POP  BC
LCDVN:
        LD   DE,DSCSZ
        ADD  IX,DE
        DJNZ LCDV
        RET
LCDBAN:
        DB   "TEC-OS "
        DB   VERHI+48,$2E,VERLO+48
        DB   "  TEC-1G"
        DB   $00
SPIW:
        LD   B,$08
SPIWB:
        XOR  A
        RLC  C
        RLA
        OUT  (SDIO),A
        OR   $02
        OUT  (SDIO),A
        DJNZ SPIWB
        RET
SPIR:
        LD   B,$08
SPIRB:
        LD   A,$01
        OUT  (SDIO),A
        LD   A,$03
        OUT  (SDIO),A
        IN   A,(SDIO)
        RLA
        RL   E
        DJNZ SPIRB
        LD   A,$01
        OUT  (SDIO),A
        LD   A,E
        RET
SPIEND:
        PUSH AF
        PUSH BC
        LD   B,$08
SPIEB:
        LD   A,SDIDLE+2
        OUT  (SDIO),A
        LD   A,SDIDLE
        OUT  (SDIO),A
        DJNZ SPIEB
        POP  BC
        POP  AF
        RET
SDCMD:
        LD   D,A
        LD   C,$FF
        CALL SPIW
        LD   A,D
        OR   $40
        LD   C,A
        CALL SPIW
        LD   HL,SDARG
        LD   C,(HL)
        CALL SPIW
        INC  HL
        LD   C,(HL)
        CALL SPIW
        INC  HL
        LD   C,(HL)
        CALL SPIW
        INC  HL
        LD   C,(HL)
        CALL SPIW
        LD   C,$95
        LD   A,D
        OR   A
        JR   Z,SDCRC
        LD   C,$87
        CP   $08
        JR   Z,SDCRC
        LD   C,$01
SDCRC:
        CALL SPIW
        LD   D,$10
SDR1:
        CALL SPIR
        BIT  7,A
        RET  Z
        DEC  D
        JR   NZ,SDR1
        RET
SETARG:
        LD   A,D
        LD   (SDARG),A
        LD   A,E
        LD   (SDARG+1),A
        LD   A,H
        LD   (SDARG+2),A
        LD   A,L
        LD   (SDARG+3),A
        RET
SDCMDX:
        PUSH AF
        CALL SETARG
        POP  AF
        CALL SDCMD
        JP   SPIEND
SDINIT:
        XOR  A
        LD   (SDBYTE),A
        LD   A,SDIDLE
        OUT  (SDIO),A
        LD   D,$0A
SDI0:
        PUSH DE
        LD   B,$50
SDICK:
        LD   A,SDIDLE+2
        OUT  (SDIO),A
        LD   A,SDIDLE
        OUT  (SDIO),A
        DJNZ SDICK
        LD   DE,$0000
        LD   HL,$0000
        XOR  A
        CALL SDCMDX
        POP  DE
        CP   $01
        JR   Z,SDI8
        DEC  D
        JR   NZ,SDI0
        LD   A,SDENOCD
        JP   SDFAIL
SDI8:
        LD   DE,$0000
        LD   HL,$01AA
        CALL SETARG
        LD   A,$08
        CALL SDCMD
        CP   $01
        JR   NZ,SDI8X
        LD   D,$04
SDI8R:
        PUSH DE
        CALL SPIR
        POP  DE
        DEC  D
        JR   NZ,SDI8R
SDI8X:
        CALL SPIEND
        LD   C,$00
SDI41:
        PUSH BC
        LD   DE,$0000
        LD   HL,$0000
        LD   A,$37
        CALL SDCMDX
        LD   DE,$4000
        LD   HL,$0000
        LD   A,$29
        CALL SDCMDX
        POP  BC
        OR   A
        JR   Z,SDI58
        LD   B,$00
SDI41W:
        DJNZ SDI41W
        DEC  C
        JR   NZ,SDI41
        LD   A,SDEINIT
        JP   SDFAIL
SDI58:
        LD   DE,$0000
        LD   HL,$0000
        CALL SETARG
        LD   A,$3A
        CALL SDCMD
        OR   A
        JR   NZ,SDI58F
        CALL SPIR
        PUSH AF
        CALL SPIR
        CALL SPIR
        CALL SPIR
        CALL SPIEND
        POP  AF
        BIT  6,A
        JR   NZ,SDIOK
        LD   A,$01
        LD   (SDBYTE),A
        LD   DE,$0000
        LD   HL,$0200
        LD   A,$10
        CALL SDCMDX
        OR   A
        JR   Z,SDIOK
        LD   A,SDEBLEN
        JP   SDFAIL
SDI58F:
        CALL SPIEND
        LD   A,SDEOCR
SDFAIL:
        LD   (SDERR),A
        OR   A
        RET
SDIOK:
        XOR  A
        LD   (SDERR),A
        RET
LBAARG:
        LD   HL,(SDLBA)
        LD   DE,(SDLBA+2)
        LD   A,(SDBYTE)
        OR   A
        JP   Z,SETARG
        LD   D,E
        LD   E,H
        LD   H,L
        LD   L,$00
        ADD  HL,HL
        EX   DE,HL
        ADC  HL,HL
        EX   DE,HL
        JP   SETARG
SDREAD:
        PUSH HL
        CALL LBAARG
        LD   A,$11
        CALL SDCMD
        POP  HL
        OR   A
        JP   NZ,SDRCMD
        LD   C,$00
        LD   D,$00
SDRTOK:
        PUSH DE
        CALL SPIR
        POP  DE
        CP   $FE
        JR   Z,SDRDAT
        DEC  C
        JR   NZ,SDRTOK
        DEC  D
        JR   NZ,SDRTOK
        CALL SPIEND
        LD   A,SDETOK
        JP   SDFAIL
SDRDAT:
        LD   D,$02
SDRO:
        LD   C,$00
SDRI:
        PUSH DE
        CALL SPIR
        POP  DE
        LD   (HL),A
        INC  HL
        DEC  C
        JR   NZ,SDRI
        DEC  D
        JR   NZ,SDRO
        CALL SPIR
        CALL SPIR
        CALL SPIEND
        JP   SDIOK
SDRCMD:
        CALL SPIEND
        LD   A,SDECMD
        JP   SDFAIL
SDWRITE:
        PUSH HL
        CALL LBAARG
        LD   A,$18
        CALL SDCMD
        POP  HL
        OR   A
        JP   NZ,SDRCMD
        LD   C,$FF
        CALL SPIW
        LD   C,$FE
        CALL SPIW
        LD   D,$02
SDWO:
        LD   E,$00
SDWI:
        LD   C,(HL)
        CALL SPIW
        INC  HL
        DEC  E
        JR   NZ,SDWI
        DEC  D
        JR   NZ,SDWO
        LD   C,$FF
        CALL SPIW
        CALL SPIW
        LD   D,$10
SDWRS:
        PUSH DE
        CALL SPIR
        POP  DE
        CP   $FF
        JR   NZ,SDWRG
        DEC  D
        JR   NZ,SDWRS
SDWRG:
        AND  $1F
        CP   $05
        JR   Z,SDWBSY
        CALL SPIEND
        LD   A,SDEWRSP
        JP   SDFAIL
SDWBSY:
        LD   C,$00
        LD   D,$00
SDWB:
        PUSH DE
        CALL SPIR
        POP  DE
        OR   A
        JR   NZ,SDWDON
        DEC  C
        JR   NZ,SDWB
        DEC  D
        JR   NZ,SDWB
        CALL SPIEND
        LD   A,SDEBUSY
        JP   SDFAIL
SDWDON:
        CALL SPIEND
        JP   SDIOK
MOUNT:
        CALL UNMOUNT
        LD   HL,$0000
        LD   (SDLBA),HL
        LD   (SDLBA+2),HL
        LD   HL,BLKBUF
        CALL SDREAD
        LD   A,MEIO
        JP   NZ,MNTERR
        LD   HL,BLKBUF
        LD   DE,FMTMAG
        LD   B,$08
MNMAG:
        LD   A,(DE)
        CP   (HL)
        LD   A,MEMAGIC
        JP   NZ,MNTERR
        INC  HL
        INC  DE
        DJNZ MNMAG
        LD   A,($B549)
        CP   FMTMAJ
        LD   A,MEVER
        JP   NZ,MNTERR
        LD   HL,($B54B)
        LD   DE,HDRSZ
        OR   A
        SBC  HL,DE
        LD   A,MESIZE
        JP   NZ,MNTERR
        LD   HL,($B54D)
        LD   DE,DSCSZ
        OR   A
        SBC  HL,DE
        JP   NZ,MNTERR
        LD   HL,($B54F)
        LD   A,H
        OR   A
        LD   A,MECOUNT
        JP   NZ,MNTERR
        LD   A,L
        OR   A
        LD   A,MECOUNT
        JP   Z,MNTERR
        LD   A,L
        CP   MAXVOL+1
        LD   A,MECOUNT
        JP   NC,MNTERR
        LD   A,L
        LD   (MNTCNT),A
        CALL HDRSUM
        LD   DE,($B555)
        OR   A
        SBC  HL,DE
        LD   A,MESUM
        JP   NZ,MNTERR
        LD   IX,$B561
        LD   IY,MNTEND
        LD   C,$00
MNDESC:
        LD   A,(IX+DVOLID)
        OR   (IX+DVOLID+1)
        OR   (IX+DVOLID+2)
        OR   (IX+DVOLID+3)
        LD   A,MEDESC
        JP   Z,MNTERR
        LD   A,(IX+DFLAGS)
        AND  $FE
        LD   A,MEDESC
        JP   NZ,MNTERR
        LD   A,(IX+DGEOM)
        CALL GEOFIND
        LD   A,MEDESC
        JP   NZ,MNTERR
        INC  HL
        INC  HL
        LD   A,(HL)
        CP   (IX+DLEN)
        LD   A,MEDESC
        JP   NZ,MNTERR
        INC  HL
        LD   A,(HL)
        CP   (IX+DLEN+1)
        LD   A,MEDESC
        JP   NZ,MNTERR
        LD   A,(IX+DLEN+2)
        OR   (IX+DLEN+3)
        LD   A,MEDESC
        JP   NZ,MNTERR
        LD   A,(IX+DSTART)
        AND  ALIGNB-1
        LD   A,MEDESC
        JP   NZ,MNTERR
        LD   A,(IX+DSTART)
        OR   (IX+DSTART+1)
        OR   (IX+DSTART+2)
        OR   (IX+DSTART+3)
        LD   A,MEDESC
        JP   Z,MNTERR
        LD   L,(IX+DSTART)
        LD   H,(IX+DSTART+1)
        LD   E,(IX+DLEN)
        LD   D,(IX+DLEN+1)
        ADD  HL,DE
        LD   (IY+0),L
        LD   (IY+1),H
        LD   L,(IX+DSTART+2)
        LD   H,(IX+DSTART+3)
        LD   E,(IX+DLEN+2)
        LD   D,(IX+DLEN+3)
        ADC  HL,DE
        LD   (IY+2),L
        LD   (IY+3),H
        LD   A,MERANGE
        JP   C,MNTERR
        PUSH IY
        POP  DE
        LD   HL,$B551
        CALL CMP32
        LD   A,MERANGE
        JP   C,MNTERR
        LD   A,(IX+DMOUNT)
        CP   DUNMNT
        JR   Z,MNLTOK
        CP   MAXDRV
        LD   A,MEMOUNT
        JP   NC,MNTERR
MNLTOK:
        CALL MNPRIOR
        JP   NZ,MNTERR
        LD   DE,DSCSZ
        ADD  IX,DE
        LD   DE,$0004
        ADD  IY,DE
        INC  C
        LD   A,(MNTCNT)
        CP   C
        JP   NZ,MNDESC
        LD   IX,$B561
        LD   A,(MNTCNT)
        LD   B,A
MNINST:
        LD   A,(IX+DMOUNT)
        CP   DUNMNT
        CALL NZ,MNONE
        LD   DE,DSCSZ
        ADD  IX,DE
        DJNZ MNINST
        LD   A,(DRVTAB+6)
        OR   A
        LD   A,MENOA
        JR   Z,MNTERR
        XOR  A
        LD   (BUFOK),A
        RET
MNTERR:
        PUSH AF
        CALL UNMOUNT
        POP  AF
        OR   A
        RET
MNPRIOR:
        LD   A,C
        OR   A
        RET  Z
        LD   B,C
        LD   HL,$B561
        LD   DE,MNTEND
MNPR:
        PUSH BC
        PUSH HL
        PUSH DE
        PUSH HL
        PUSH IX
        POP  DE
        CALL CMP32
        POP  HL
        LD   A,MEOVLAP
        JR   Z,MNPRX
        LD   A,(IX+DMOUNT)
        CP   DUNMNT
        JR   Z,MNPRO
        LD   DE,DMOUNT
        PUSH HL
        ADD  HL,DE
        CP   (HL)
        POP  HL
        LD   A,MEMOUNT
        JR   Z,MNPRX
MNPRO:
        LD   DE,DSTART
        ADD  HL,DE
        PUSH HL
        PUSH IY
        POP  DE
        CALL CMP32
        POP  HL
        JR   NC,MNPRN
        POP  DE
        PUSH DE
        PUSH IX
        POP  HL
        LD   BC,DSTART
        ADD  HL,BC
        CALL CMP32
        LD   A,MEOVLAP
        JR   C,MNPRX
MNPRN:
        POP  DE
        POP  HL
        POP  BC
        PUSH BC
        LD   BC,DSCSZ
        ADD  HL,BC
        INC  DE
        INC  DE
        INC  DE
        INC  DE
        POP  BC
        DJNZ MNPR
        XOR  A
        RET
MNPRX:
        POP  DE
        POP  HL
        POP  BC
        OR   A
        RET
MNONE:
        PUSH BC
        LD   A,(IX+DMOUNT)
        PUSH AF
        CALL DRVENT
        LD   DE,$FFFA
        ADD  HL,DE
        LD   A,(IX+DSTART)
        LD   (HL),A
        INC  HL
        LD   A,(IX+DSTART+1)
        LD   (HL),A
        INC  HL
        LD   A,(IX+DSTART+2)
        LD   (HL),A
        INC  HL
        LD   A,(IX+DSTART+3)
        LD   (HL),A
        INC  HL
        LD   A,(IX+DLEN)
        LD   (HL),A
        INC  HL
        LD   A,(IX+DLEN+1)
        LD   (HL),A
        INC  HL
        LD   A,(IX+DGEOM)
        LD   (HL),A
        INC  HL
        LD   A,(IX+DFLAGS)
        LD   (HL),A
        POP  AF
        PUSH AF
        LD   L,A
        LD   H,$00
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   DE,DPHTAB
        ADD  HL,DE
        LD   B,$08
MNZ:
        LD   (HL),$00
        INC  HL
        DJNZ MNZ
        LD   DE,DIRBUF
        LD   (HL),E
        INC  HL
        LD   (HL),D
        INC  HL
        PUSH HL
        LD   A,(IX+DGEOM)
        CALL GEOFIND
        LD   DE,$0004
        ADD  HL,DE
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        POP  HL
        LD   (HL),E
        INC  HL
        LD   (HL),D
        INC  HL
        LD   DE,CSVDUM
        LD   (HL),E
        INC  HL
        LD   (HL),D
        INC  HL
        POP  AF
        ADD  A,$B8
        LD   (HL),$23
        INC  HL
        LD   (HL),A
        POP  BC
        RET
UNMOUNT:
        LD   HL,DRVTAB
        LD   B,$20
UNM:
        LD   (HL),$00
        INC  HL
        DJNZ UNM
        XOR  A
        LD   (BUFOK),A
        RET
GEOFIND:
        LD   HL,GEOTAB
        LD   B,GEOCNT
GEOF:
        CP   (HL)
        RET  Z
        LD   DE,GEOESZ
        ADD  HL,DE
        DJNZ GEOF
        OR   $01
        RET
CMP32:
        INC  HL
        INC  HL
        INC  HL
        INC  DE
        INC  DE
        INC  DE
        LD   B,$04
CMPL:
        LD   A,(DE)
        CP   (HL)
        JR   NZ,CMPNE
        DEC  HL
        DEC  DE
        DJNZ CMPL
        RET
CMPNE:
        CCF
        RET  C
        OR   $01
        RET
HDRSUM:
        LD   HL,$0000
        LD   DE,BLKBUF
        LD   BC,HDRSZ
HSL:
        LD   A,(DE)
        ADD  A,L
        LD   L,A
        JR   NC,HSN
        INC  H
HSN:
        INC  DE
        DEC  BC
        LD   A,B
        OR   C
        JR   NZ,HSL
        LD   DE,($B555)
        LD   A,E
        CALL HSSUB
        LD   A,D
HSSUB:
        LD   C,A
        LD   B,$00
        OR   A
        SBC  HL,BC
        RET
SHOWVOL:
        LD   C,$00
        LD   IX,$B561
        LD   A,(MNTCNT)
        LD   B,A
SHV:
        PUSH BC
        LD   A,(IX+DMOUNT)
        CP   DUNMNT
        JR   Z,SHVN
        ADD  A,$41
        CALL PUTA
        LD   A,$3A
        CALL PUTA
        LD   A,$20
        CALL PUTA
        PUSH IX
        POP  HL
        LD   DE,DLABEL
        ADD  HL,DE
        LD   B,$0B
SHVL:
        LD   A,(HL)
        PUSH BC
        PUSH HL
        CALL PUTA
        POP  HL
        POP  BC
        INC  HL
        DJNZ SHVL
        LD   A,(IX+DFLAGS)
        AND  DFREAD
        JR   Z,SHVRW
        LD   HL,ROTXT
        CALL PUTS
SHVRW:
        CALL PUTCRLF
SHVN:
        LD   DE,DSCSZ
        ADD  IX,DE
        POP  BC
        DJNZ SHV
        RET
ROTXT:
        DB   " (read-only)"
        DB   $00
FMTMAG:
        DB   "TECOSVOL"
GEOTAB:
        DB   $01,$00
        DW   $4000,DPB1
        DB   $02,$00
        DW   $0800,DPB2
DPB1:
        DW   $0040
        DB   $05,$1F,$01
        DW   $07FF,$01FF
        DB   $F0,$00
        DW   $0000,$0000
DPB2:
        DW   $0040
        DB   $04,$0F,$00
        DW   $01FF,$00FF
        DB   $F0,$00
        DW   $0000,$0000
DIAG:
        LD   SP,BSTK
        PUSH AF
        LD   HL,DGERR
        CALL PUTS
        POP  AF
        CALL PUTHEX
        CALL PUTCRLF
DGLOOP:
        LD   HL,DGPROM
        CALL PUTS
        CALL BCONIN
        AND  $DF
        PUSH AF
        CALL PUTA
        CALL PUTCRLF
        POP  AF
        CP   $52
        JP   Z,COLDRT
        CP   $48
        JR   NZ,DGLOOP
        LD   HL,BLKBUF
        LD   C,$04
DGROW:
        LD   B,$10
DGCOL:
        LD   A,(HL)
        PUSH BC
        PUSH HL
        CALL PUTHEX
        LD   A,$20
        CALL PUTA
        POP  HL
        POP  BC
        INC  HL
        DJNZ DGCOL
        PUSH BC
        PUSH HL
        CALL PUTCRLF
        POP  HL
        POP  BC
        DEC  C
        JR   NZ,DGROW
        JR   DGLOOP
DGERR:
        DB   "No volume mounted, error "
        DB   $00
DGPROM:
        DB   "R retry, H header> "
        DB   $00
CCPENT:
CCPBAS:
        LD   SP,CSTKTOP
        LD   A,C
        AND  $0F
        LD   (BOOTDRV),A
        LD   A,C
        RRCA
        RRCA
        RRCA
        RRCA
        AND  $0F
        PUSH AF
        LD   C,$0D
        CALL BDOS
        POP  AF
        LD   E,A
        LD   C,$20
        CALL BDOS
        LD   A,(BOOTDRV)
        OR   A
        JR   Z,STARTED
        LD   E,A
        LD   C,$0E
        CALL BDOS
STARTED:
        LD   DE,CRLFMSG
        CALL PUTSTR
MAINLOOP:
        LD   SP,CSTKTOP
        CALL SAVEDU
        ADD  A,$41
        LD   E,A
        CALL PUTCHAR
        LD   E,$3E
        CALL PUTCHAR
        LD   DE,CMDBUF
        LD   C,$0A
        CALL BDOS
        LD   A,(CMDLEN)
        OR   A
        JP   Z,STARTED
        LD   B,A
        LD   HL,CMDTXT
UPLOOP:
        LD   A,(HL)
        CP   $61
        JR   C,UPNEXT
        CP   $7B
        JR   NC,UPNEXT
        AND  $DF
        LD   (HL),A
UPNEXT:
        INC  HL
        DJNZ UPLOOP
        XOR  A
        LD   (HL),A
        LD   HL,CMDTXT
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   Z,STARTED
        CP   $41
        JR   C,NOTDRIVE
        CP   $51
        JR   NC,NOTDRIVE
        LD   B,A
        INC  HL
        LD   A,(HL)
        CP   $3A
        JR   NZ,NOTDRIVE
        INC  HL
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JR   NZ,NOTDRIVE
        LD   A,B
        SUB  $41
        LD   (BOOTDRV),A
        LD   E,A
        LD   C,$0E
        CALL BDOS
        CALL SAVEDU
        JP   STARTED
SAVEDU:
        LD   E,$FF
        LD   C,$20
        CALL BDOS
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        LD   B,A
        PUSH BC
        LD   C,$19
        CALL BDOS
        POP  BC
        LD   C,A
        OR   B
        LD   (CURDSK),A
        LD   A,C
        RET
NOTDRIVE:
        LD   DE,CRLFMSG
        CALL PUTSTR
        LD   HL,CMDTXT
        CALL SKIPSP
        LD   (CMDSTRT),HL
        LD   DE,CMDFCB
        CALL PARSEFCB
        JP   C,BADCMD
        LD   (ARGSTRT),HL
        LD   DE,DIRKEY
        CALL ISCMD
        JP   Z,CMDDIR
        LD   DE,TYPEKEY
        CALL ISCMD
        JP   Z,CMDTYPE
        LD   DE,ERAKEY
        CALL ISCMD
        JP   Z,CMDERA
        LD   DE,RENKEY
        CALL ISCMD
        JP   Z,CMDREN
        LD   DE,SAVEKEY
        CALL ISCMD
        JP   Z,CMDSAVE
        LD   DE,USERKEY
        CALL ISCMD
        JP   Z,CMDUSER
        LD   DE,CONKEY
        CALL ISCMD
        JP   Z,CMDCON
        LD   DE,CMDFCB
        CALL UNAMBIG
        JP   C,BADCMD
        LD   A,$43
        LD   (CMDFCB+9),A
        LD   A,$4F
        LD   (CMDFCB+10),A
        LD   A,$4D
        LD   (CMDFCB+11),A
        CALL LOADCOM
        JR   C,TRYTNX
        CALL PREPPAGE
        LD   SP,CSTKTOP
        LD   HL,WBOOT
        PUSH HL
        JP   TPA
TRYTNX:
        LD   A,$54
        LD   (CMDFCB+9),A
        LD   A,$4E
        LD   (CMDFCB+10),A
        LD   A,$58
        LD   (CMDFCB+11),A
        LD   HL,CMDFCB+12
        LD   B,$18
TNXCLR:
        LD   (HL),$00
        INC  HL
        DJNZ TNXCLR
        CALL PREPPAGE
        LD   DE,CMDFCB
        CALL NATRUN
BADCMD:
        LD   HL,(CMDSTRT)
BADLOOP:
        LD   A,(HL)
        OR   A
        JR   Z,BADEND
        CP   SPACE
        JR   Z,BADEND
        LD   E,A
        PUSH HL
        CALL PUTCHAR
        POP  HL
        INC  HL
        JR   BADLOOP
BADEND:
        LD   E,$3F
        CALL PUTCHAR
        LD   DE,CRLFMSG
        CALL PUTSTR
        JP   STARTED
LOADCOM:
        LD   DE,CMDFCB
        LD   C,$0F
        CALL BDOS
        INC  A
        SCF
        RET  Z
        LD   HL,TPA
LOADLOOP:
        LD   A,H
        CP   $B4
        JR   Z,LOADLIM
        PUSH HL
        EX   DE,HL
        LD   C,$1A
        CALL BDOS
        LD   DE,CMDFCB
        LD   C,$14
        CALL BDOS
        POP  HL
        OR   A
        JR   NZ,LOADEND
        LD   DE,$0080
        ADD  HL,DE
        JR   LOADLOOP
LOADLIM:
        PUSH HL
        LD   DE,LOADBUF
        LD   C,$1A
        CALL BDOS
        LD   DE,CMDFCB
        LD   C,$14
        CALL BDOS
        POP  HL
        CP   $01
        JR   Z,LOADOK
        SCF
        RET
LOADEND:
        CP   $01
        JR   NZ,LOADBAD
LOADOK:
        LD   DE,CMDFCB
        LD   C,$10
        CALL BDOS
        OR   A
        RET
LOADBAD:
        SCF
        RET
CMDDIR:
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   (CMDSTRT),HL
        LD   DE,CMDFCB
        CALL PARSEFCB
        JP   C,BADCMD
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   NZ,BADCMD
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JR   NZ,DIRREADY
        LD   HL,CMDFCB+1
        LD   B,$0B
        LD   A,$3F
DIRWILD:
        LD   (HL),A
        INC  HL
        DJNZ DIRWILD
DIRREADY:
        LD   DE,LOADBUF
        LD   C,$1A
        CALL BDOS
        XOR  A
        LD   (DIRCOL),A
        LD   (DIRANY),A
        LD   H,A
        LD   L,A
        LD   (DIRNUM),HL
        LD   A,(VWID)
        OR   A
        JR   NZ,DIRWID
        LD   A,$50
DIRWID:
        LD   B,$00
DIRWDIV:
        SUB  $0D
        JR   C,DIRWSET
        INC  B
        JR   DIRWDIV
DIRWSET:
        LD   A,B
        OR   A
        JR   NZ,DIRWOK
        INC  A
DIRWOK:
        LD   (DIRNCOL),A
        CALL PGINIT
        LD   DE,CMDFCB
        LD   C,$11
        CALL BDOS
DIRLOOP:
        INC  A
        JP   Z,DIRDONE
        DEC  A
        LD   L,A
        LD   H,$00
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   DE,LOADBUF
        ADD  HL,DE
        PUSH HL
        LD   DE,$000A
        ADD  HL,DE
        BIT  7,(HL)
        POP  HL
        JR   NZ,DIRNEXT
        LD   (DIRENTP),HL
        LD   A,(DIRCOL)
        OR   A
        JR   Z,DIRHEAD
        LD   E,SPACE
        CALL PUTCHAR
        JR   DIRNAME
DIRHEAD:
        LD   A,(DIRANY)
        OR   A
        JR   Z,DIRNAME
        CALL PGCRLF
        JP   C,STARTED
DIRNAME:
        LD   A,$01
        LD   (DIRANY),A
        LD   HL,(DIRNUM)
        INC  HL
        LD   (DIRNUM),HL
        LD   HL,(DIRENTP)
        INC  HL
        LD   B,$08
        LD   C,$00
        CALL PUTTRIM
        LD   A,(HL)
        AND  $7F
        CP   SPACE
        JR   Z,DIRPAD
        PUSH HL
        PUSH BC
        LD   E,$2E
        CALL PUTCHAR
        POP  BC
        POP  HL
        INC  C
        LD   B,$03
        CALL PUTTRIM
DIRPAD:
        LD   A,(DIRCOL)
        INC  A
        LD   HL,DIRNCOL
        CP   (HL)
        JR   C,DIRPADL
        XOR  A
        LD   (DIRCOL),A
        JR   DIRNEXT
DIRPADL:
        LD   (DIRCOL),A
DIRPADC:
        LD   A,C
        CP   $0C
        JR   NC,DIRNEXT
        PUSH BC
        LD   E,SPACE
        CALL PUTCHAR
        POP  BC
        INC  C
        JR   DIRPADC
DIRNEXT:
        LD   DE,CMDFCB
        LD   C,$12
        CALL BDOS
        JP   DIRLOOP
DIRDONE:
        LD   A,(DIRANY)
        OR   A
        JR   NZ,DIRSUM
        LD   DE,NOFILE
        CALL PUTSTR
        JP   STARTED
DIRSUM:
        CALL PGCRLF
        JP   C,STARTED
        LD   HL,(DIRNUM)
        CALL PUTDEC
        LD   DE,FILESMSG
        LD   HL,(DIRNUM)
        DEC  HL
        LD   A,H
        OR   L
        JR   NZ,DIRSUM2
        LD   DE,FILEMSG
DIRSUM2:
        CALL PUTSTR
        LD   A,(CMDFCB)
        OR   A
        JR   Z,DIRFREE
        DEC  A
        LD   E,A
        LD   C,$0E
        CALL BDOS
DIRFREE:
        LD   C,$1F
        CALL BDOS
        PUSH HL
        POP  IX
        LD   C,$1B
        CALL BDOS
        LD   E,(IX+5)
        LD   D,(IX+6)
        INC  DE
        LD   BC,$0000
        LD   A,$80
DIRFBIT:
        PUSH AF
        AND  (HL)
        JR   NZ,DIRFUSED
        INC  BC
DIRFUSED:
        POP  AF
        RRCA
        JR   NC,DIRFSAME
        INC  HL
DIRFSAME:
        DEC  DE
        PUSH AF
        LD   A,D
        OR   E
        JR   Z,DIRFEND
        POP  AF
        JR   DIRFBIT
DIRFEND:
        POP  AF
        LD   H,B
        LD   L,C
        LD   A,(IX+2)
        SUB  $03
        JR   Z,DIRFKB
DIRFSH:
        ADD  HL,HL
        DEC  A
        JR   NZ,DIRFSH
DIRFKB:
        CALL PUTDEC
        LD   DE,FREEMSG
        CALL PUTSTR
        LD   A,(CURDSK)
        AND  $0F
        LD   E,A
        LD   C,$0E
        CALL BDOS
        JP   STARTED
PGINIT:
        XOR  A
        LD   (PGLINE),A
        LD   (PGCOL),A
        LD   A,(VHGT)
        OR   A
        JR   NZ,PGIH
        LD   A,$18
PGIH:
        DEC  A
        LD   (PGROWS),A
        LD   A,(VWID)
        OR   A
        JR   NZ,PGIW
        LD   A,$50
PGIW:
        LD   (PGWID),A
        RET
PGCRLF:
        LD   E,CR
        CALL PGPUT
        RET  C
        LD   E,LF
PGPUT:
        LD   A,E
        CP   LF
        JR   Z,PGLF
        CP   CR
        JR   Z,PGCR
        CP   $08
        JR   Z,PGBS
        CP   $09
        JR   Z,PGTAB
        CP   SPACE
        JR   C,PGOUT
        LD   A,(PGCOL)
        LD   HL,PGWID
        CP   (HL)
        JR   C,PGINC
        PUSH DE
        CALL PGNEWL
        POP  DE
        RET  C
        XOR  A
PGINC:
        INC  A
PGSETC:
        LD   (PGCOL),A
PGOUT:
        CALL PUTCHAR
        OR   A
        RET
PGCR:
        XOR  A
        JR   PGSETC
PGBS:
        LD   A,(PGCOL)
        OR   A
        JR   Z,PGOUT
        DEC  A
        JR   PGSETC
PGTAB:
        LD   A,(PGCOL)
        OR   $07
        INC  A
        JR   PGSETC
PGLF:
        CALL PUTCHAR
PGNEWL:
        LD   A,(PGLINE)
        INC  A
        LD   HL,PGROWS
        CP   (HL)
        JR   C,PGNL1
        LD   DE,MOREMSG
        CALL PUTSTR
PGWAIT:
        LD   E,$FF
        LD   C,$06
        CALL BDOS
        OR   A
        JR   Z,PGWAIT
        PUSH AF
        LD   DE,UNMORE
        CALL PUTSTR
        POP  AF
        AND  $DF
        CP   $03
        JR   Z,PGSTOP
        CP   $1B
        JR   Z,PGSTOP
        CP   $51
        JR   Z,PGSTOP
        XOR  A
PGNL1:
        LD   (PGLINE),A
        XOR  A
        LD   (PGCOL),A
        RET
PGSTOP:
        SCF
        RET
PUTTRIM:
        LD   A,(HL)
        AND  $7F
        CP   SPACE
        JR   Z,PUTTSK
        PUSH BC
        PUSH HL
        LD   E,A
        CALL PUTCHAR
        POP  HL
        POP  BC
        INC  C
PUTTSK:
        INC  HL
        DJNZ PUTTRIM
        RET
PUTDEC:
        LD   DE,DECTAB
        LD   B,$05
        LD   C,$00
PUTDL:
        PUSH BC
        LD   A,(DE)
        LD   C,A
        INC  DE
        LD   A,(DE)
        INC  DE
        PUSH DE
        LD   D,A
        LD   E,C
        LD   A,$2F
PUTDS:
        INC  A
        OR   A
        SBC  HL,DE
        JR   NC,PUTDS
        ADD  HL,DE
        POP  DE
        POP  BC
        CP   $30
        JR   NZ,PUTDO
        BIT  0,C
        JR   NZ,PUTDO
        LD   A,B
        CP   $01
        LD   A,$30
        JR   NZ,PUTDN
PUTDO:
        LD   C,$01
        PUSH BC
        PUSH DE
        PUSH HL
        LD   E,A
        CALL PUTCHAR
        POP  HL
        POP  DE
        POP  BC
PUTDN:
        DJNZ PUTDL
        RET
DECTAB:
        DW   $2710,$03E8,$0064,$000A,$0001
PUTNAME:
        LD   A,(HL)
        AND  $7F
        LD   E,A
        PUSH BC
        PUSH HL
        CALL PUTCHAR
        POP  HL
        POP  BC
        INC  HL
        DJNZ PUTNAME
        RET
CMDTYPE:
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   (CMDSTRT),HL
        LD   A,(HL)
        OR   A
        JR   Z,TYPENO
        LD   DE,CMDFCB
        CALL PARSEFCB
        JP   C,BADCMD
        CALL UNAMBIG
        JP   C,BADCMD
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   NZ,BADCMD
        LD   DE,CMDFCB
        LD   C,$0F
        CALL BDOS
        INC  A
        JR   Z,TYPENO
        LD   DE,LOADBUF
        LD   C,$1A
        CALL BDOS
        CALL PGINIT
TYPEREAD:
        LD   DE,CMDFCB
        LD   C,$14
        CALL BDOS
        OR   A
        JR   NZ,TYPEEND
        LD   HL,LOADBUF
        LD   B,$80
TYPEBYTE:
        LD   A,(HL)
        CP   $1A
        JR   Z,TYPEEND
        LD   E,A
        PUSH BC
        PUSH HL
        CALL PGPUT
        POP  HL
        POP  BC
        JR   C,TYPEEND
        INC  HL
        DJNZ TYPEBYTE
        JR   TYPEREAD
TYPEEND:
        LD   DE,CMDFCB
        LD   C,$10
        CALL BDOS
        JP   STARTED
TYPENO:
        LD   DE,NOFILE
        CALL PUTSTR
        JP   STARTED
CMDERA:
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   (CMDSTRT),HL
        LD   A,(HL)
        OR   A
        JP   Z,BADCMD
        LD   DE,CMDFCB
        CALL PARSEFCB
        JP   C,BADCMD
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   NZ,BADCMD
        XOR  A
        LD   (ERAALL),A
        LD   HL,CMDFCB+1
        LD   B,$0B
ERACHK:
        LD   A,(HL)
        CP   $3F
        JR   NZ,ERADEL
        INC  HL
        DJNZ ERACHK
        LD   DE,ALLQUERY
        CALL PUTSTR
        LD   C,$01
        CALL BDOS
        AND  $DF
        LD   (ERAANS),A
ERADRAIN:
        LD   C,$01
        CALL BDOS
        CP   CR
        JR   NZ,ERADRAIN
        LD   A,(ERAANS)
        CP   $59
        JP   NZ,STARTED
        LD   A,$01
        LD   (ERAALL),A
ERADEL:
        LD   DE,CMDFCB
        LD   C,$13
        CALL BDOS
        INC  A
        JR   Z,ERANO
        LD   A,(ERAALL)
        OR   A
        JP   NZ,STARTED
        JP   MAINLOOP
ERANO:
        LD   DE,NOFILE
        CALL PUTSTR
        JP   STARTED
CMDREN:
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   (CMDSTRT),HL
        LD   A,(HL)
        OR   A
        JP   Z,BADCMD
        CP   $3D
        JP   Z,BADCMD
        LD   DE,RENFCB
        CALL PARSEFCB
        JP   C,BADCMD
        CALL UNAMBIG
        JP   C,BADCMD
        LD   A,(HL)
        CP   $3D
        JP   NZ,BADCMD
        INC  HL
        LD   A,(HL)
        OR   A
        JP   Z,BADCMD
        CP   SPACE
        JP   Z,BADCMD
        CP   $3D
        JP   Z,BADCMD
        LD   DE,CMDFCB
        CALL PARSEFCB
        JP   C,BADCMD
        CALL UNAMBIG
        JP   C,BADCMD
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   NZ,BADCMD
        LD   DE,LOADBUF
        LD   C,$1A
        CALL BDOS
        LD   DE,RENFCB
        LD   C,$11
        CALL BDOS
        INC  A
        JR   NZ,RENEXIST
        LD   HL,RENFCB
        LD   DE,CMDFCB+16
        LD   BC,$000C
        LDIR
        LD   DE,CMDFCB
        LD   C,$17
        CALL BDOS
        INC  A
        JP   Z,ERANO
        JP   MAINLOOP
RENEXIST:
        LD   DE,FILEEX
        CALL PUTSTR
        JP   STARTED
CMDCON:
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   (CMDSTRT),HL
        OR   A
        JR   Z,CONSHOW
        LD   DE,CONNAMS
        LD   B,$00
CONNXT:
        PUSH HL
        LD   C,$03
CONCMP:
        LD   A,(DE)
        CP   (HL)
        JR   NZ,CONNO
        INC  HL
        INC  DE
        DEC  C
        JR   NZ,CONCMP
        POP  AF
        LD   A,(HL)
        CP   $3A
        JR   NZ,CONEND
        INC  HL
CONEND:
        CALL SKIPSP
        OR   A
        JP   NZ,BADCMD
        LD   A,(IOBYTE)
        AND  $FC
        OR   B
        LD   (IOBYTE),A
CONSHOW:
        LD   DE,CONHDR
        CALL PUTSTR
        LD   A,(CONMOD)
        ADD  A,A
        LD   L,A
        LD   H,$00
        LD   DE,CONMSGS
        ADD  HL,DE
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        CALL PUTSTR
        LD   DE,CRLFMSG
        CALL PUTSTR
        JP   MAINLOOP
CONNO:
        POP  HL
CONSKIP:
        INC  DE
        DEC  C
        JR   NZ,CONSKIP
        INC  B
        LD   A,B
        CP   $04
        JR   NZ,CONNXT
        JP   BADCMD
CMDUSER:
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   (CMDSTRT),HL
        LD   A,(HL)
        CP   $30
        JP   C,BADCMD
        CP   $3A
        JP   NC,BADCMD
        SUB  $30
        LD   B,A
        INC  HL
        LD   A,(HL)
        CP   $30
        JR   C,USERDONE
        CP   $3A
        JR   NC,USERDONE
        LD   A,B
        CP   $01
        JP   NZ,BADCMD
        LD   A,(HL)
        CP   $36
        JP   NC,BADCMD
        SUB  $26
        LD   B,A
        INC  HL
USERDONE:
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   NZ,BADCMD
        LD   E,B
        LD   C,$20
        CALL BDOS
        JP   MAINLOOP
CMDSAVE:
        LD   HL,(ARGSTRT)
        CALL SKIPSP
        LD   (CMDSTRT),HL
        LD   A,(HL)
        CP   $30
        JP   C,BADCMD
        CP   $3A
        JP   NC,BADCMD
        LD   B,$00
SAVENUM:
        LD   A,(HL)
        CP   $30
        JR   C,SAVENEND
        CP   $3A
        JR   NC,SAVENEND
        SUB  $30
        LD   E,A
        LD   A,B
        ADD  A,A
        JP   C,BADCMD
        LD   D,A
        ADD  A,A
        ADD  A,A
        ADD  A,D
        JP   C,BADCMD
        ADD  A,E
        JP   C,BADCMD
        LD   B,A
        INC  HL
        JR   SAVENUM
SAVENEND:
        CP   SPACE
        JP   NZ,BADCMD
        LD   A,B
        CP   $B4
        JP   NC,BADCMD
        LD   (SAVEPGS),A
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   Z,BADCMD
        LD   DE,CMDFCB
        CALL PARSEFCB
        JP   C,BADCMD
        CALL UNAMBIG
        JP   C,BADCMD
        CALL SKIPSP
        LD   A,(HL)
        OR   A
        JP   NZ,BADCMD
        LD   DE,CMDFCB
        LD   C,$13
        CALL BDOS
        LD   DE,CMDFCB
        LD   C,$16
        CALL BDOS
        INC  A
        JR   Z,SAVENOSP
        LD   HL,TPA
        LD   (SAVEADR),HL
SAVELOOP:
        LD   A,(SAVEPGS)
        OR   A
        JR   Z,SAVECLS
        CALL SAVE128
        JR   C,SAVENOSP
        CALL SAVE128
        JR   C,SAVENOSP
        LD   A,(SAVEPGS)
        DEC  A
        LD   (SAVEPGS),A
        JR   SAVELOOP
SAVE128:
        LD   DE,(SAVEADR)
        LD   C,$1A
        CALL BDOS
        LD   DE,CMDFCB
        LD   C,$15
        CALL BDOS
        OR   A
        SCF
        RET  NZ
        LD   HL,(SAVEADR)
        LD   DE,$0080
        ADD  HL,DE
        LD   (SAVEADR),HL
        OR   A
        RET
SAVECLS:
        LD   DE,CMDFCB
        LD   C,$10
        CALL BDOS
        INC  A
        JR   Z,SAVENOSP
        JP   MAINLOOP
SAVENOSP:
        LD   DE,NOSPACE
        CALL PUTSTR
        JP   STARTED
PREPPAGE:
        LD   HL,(ARGSTRT)
        PUSH HL
        CALL SKIPSP
        LD   DE,FCBONE
        CALL PARSEFCB
        CALL SKIPSP
        LD   DE,FCBTWO
        CALL PARSEFCB
        POP  HL
        LD   DE,CMDTAIL+1
        LD   B,$00
TAILLOOP:
        LD   A,(HL)
        OR   A
        JR   Z,TAILDONE
        LD   (DE),A
        INC  HL
        INC  DE
        INC  B
        JR   TAILLOOP
TAILDONE:
        LD   A,B
        LD   (CMDTAIL),A
        XOR  A
        LD   (DE),A
        LD   DE,CMDTAIL
        LD   C,$1A
        CALL BDOS
        RET
PARSEFCB:
        LD   (FCBBASE),DE
        PUSH HL
        PUSH DE
        XOR  A
        LD   (DE),A
        INC  DE
        LD   B,$0B
        LD   A,SPACE
FCBSPACE:
        LD   (DE),A
        INC  DE
        DJNZ FCBSPACE
        XOR  A
        LD   B,$18
FCBZERO:
        LD   (DE),A
        INC  DE
        DJNZ FCBZERO
        POP  DE
        POP  HL
        LD   A,(HL)
        OR   A
        RET  Z
        INC  HL
        LD   A,(HL)
        DEC  HL
        CP   $3A
        JR   NZ,FCBNAME
        LD   A,(HL)
        CP   $41
        JR   C,FCBDRBAD
        CP   $51
        JR   NC,FCBDRBAD
        SUB  $40
        LD   (DE),A
        INC  HL
        INC  HL
FCBNAME:
        INC  DE
        LD   B,$08
        CALL PARFLD
        RET  C
        LD   A,(HL)
        CP   $2E
        JR   Z,FCBDOT
        OR   A
        RET
FCBDOT:
        INC  HL
        PUSH HL
        LD   HL,(FCBBASE)
        LD   DE,$0009
        ADD  HL,DE
        EX   DE,HL
        POP  HL
        LD   B,$03
        JP   PARFLD
FCBDRBAD:
        SCF
        RET
PARFLD:
        LD   A,(HL)
        OR   A
        RET  Z
        CP   SPACE
        RET  Z
        CP   $3D
        RET  Z
        CP   $2E
        RET  Z
        CP   $2A
        JR   Z,PARSTAR
        CALL VALIDCHR
        RET  C
        LD   (DE),A
        INC  DE
        INC  HL
        DJNZ PARFLD
PARSKIP:
        LD   A,(HL)
        OR   A
        RET  Z
        CP   SPACE
        RET  Z
        CP   $3D
        RET  Z
        CP   $2E
        RET  Z
PARLONG:
        INC  HL
        LD   A,(HL)
        OR   A
        JP   Z,PLEND
        CP   SPACE
        JP   Z,PLEND
        CP   $3D
        JP   Z,PLEND
        CP   $2E
        JR   NZ,PARLONG
PLEND:
        SCF
        RET
UNAMBIG:
        PUSH HL
        PUSH BC
        LD   HL,(FCBBASE)
        INC  HL
        LD   A,(HL)
        CP   SPACE
        JR   Z,UNAMBAD
        LD   B,$0B
UNAMLOOP:
        LD   A,(HL)
        CP   $3F
        JR   Z,UNAMBAD
        INC  HL
        DJNZ UNAMLOOP
        POP  BC
        POP  HL
        OR   A
        RET
UNAMBAD:
        POP  BC
        POP  HL
        SCF
        RET
VALIDCHR:
        PUSH HL
        PUSH BC
        LD   HL,BADCHARS
        LD   B,$0D
VLDLOOP:
        CP   (HL)
        JR   Z,VALIDBAD
        INC  HL
        DJNZ VLDLOOP
        POP  BC
        POP  HL
        OR   A
        RET
VALIDBAD:
        POP  BC
        POP  HL
        SCF
        RET
PARSTAR:
        LD   A,$3F
STARLOOP:
        LD   (DE),A
        INC  DE
        DJNZ STARLOOP
        INC  HL
PARIGN:
        LD   A,(HL)
        OR   A
        RET  Z
        CP   SPACE
        RET  Z
        CP   $3D
        RET  Z
        CP   $2E
        RET  Z
        INC  HL
        JR   PARIGN
SKIPSP:
        LD   A,(HL)
        CP   SPACE
        RET  NZ
        INC  HL
        JR   SKIPSP
ISCMD:
        LD   HL,(CMDSTRT)
KEYLOOP:
        LD   A,(DE)
        OR   A
        JR   Z,KEYEND
        CP   (HL)
        RET  NZ
        INC  DE
        INC  HL
        JR   KEYLOOP
KEYEND:
        LD   A,(HL)
        OR   A
        RET  Z
        CP   SPACE
        RET
PUTSTR:
        LD   C,$09
        JP   BDOS
PUTCHAR:
        LD   C,$02
        JP   BDOS
CRLFMSG:
        DB   CR,LF,$24
NOFILE:
        DB   "NO FILE"
        DB   $24
FILESMSG:
        DB   " files, "
        DB   $24
FILEMSG:
        DB   " file, "
        DB   $24
FREEMSG:
        DB   "K free"
        DB   $24
MOREMSG:
        DB   "[more]"
        DB   $24
UNMORE:
        DB   CR
        DB   "      "
        DB   CR,$24
DIRKEY:
        DB   "DIR"
        DB   $00
TYPEKEY:
        DB   "TYPE"
        DB   $00
ERAKEY:
        DB   "ERA"
        DB   $00
RENKEY:
        DB   "REN"
        DB   $00
SAVEKEY:
        DB   "SAVE"
        DB   $00
USERKEY:
        DB   "USER"
        DB   $00
CONKEY:
        DB   "CON"
        DB   $00
CONNAMS:
        DB   "TTYCRTBATUC1"
CONHDR:
        DB   "CON: "
        DB   $24
CONTTY:
        DB   "TTY: serial terminal"
        DB   $24
CONCRT:
        DB   "CRT: PICO9918"
        DB   $24
CONBAT:
        DB   "BAT: reader and list"
        DB   $24
CONUC1:
        DB   "UC1: GLCD"
        DB   $24
CONMSGS:
        DW   CONTTY,CONCRT,CONBAT,CONUC1
FILEEX:
        DB   "FILE EXISTS"
        DB   $24
NOSPACE:
        DB   "NO SPACE"
        DB   $24
ALLQUERY:
        DB   "ALL (Y/N)?"
        DB   $24
BADCHARS:
        DB   "<>,;:[]%|()/"
        DB   $5C
BDOSBAS:
CCPROM:
        DB   $00,$00,$00,$00,$00,$00
BENTRY:
        LD   (OLDSP),SP
        LD   SP,STKTOP
        LD   (PARAM),DE
        LD   A,C
        CP   $29
        JR   NC,RETZERO
        ADD  A,A
        LD   E,A
        LD   D,$00
        LD   HL,FNTAB
        ADD  HL,DE
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        BIT  7,D
        RES  7,D
        LD   HL,BDOSBAS
        ADD  HL,DE
        JR   Z,DISPATCH
        PUSH HL
        CALL FCBSEL
        POP  HL
DISPATCH:
        LD   DE,(PARAM)
        JP   (HL)
RETZERO:
        XOR  A
RETA:
        LD   L,A
        LD   H,$00
RETWORD:
        LD   A,L
        LD   B,H
        LD   SP,(OLDSP)
        RET
FNZERO:
        JP   BIOWBT
FNCIN:
        CALL GETCHAR
        LD   C,A
        PUSH AF
        CALL ECHOCHAR
        POP  AF
        JP   RETA
FNCOUT:
        LD   A,(PARAM)
        LD   C,A
        CALL OUTCHAR
        JP   RETZERO
FNREAD:
        CALL BIORDR
        JP   RETA
FNPUNCH:
        LD   A,(PARAM)
        LD   C,A
        CALL BIOPUN
        JP   RETZERO
FNLIST:
        LD   A,(PARAM)
        LD   C,A
        CALL BIOLST
        JP   RETZERO
FNDIRECT:
        LD   A,(PARAM)
        CP   $FF
        JR   NZ,DIROUT
        CALL CONSTAT
        OR   A
        JP   Z,RETZERO
        CALL GETCHAR
        JP   RETA
DIROUT:
        LD   C,A
        CALL BIOCOT
        JP   RETZERO
FNGETIO:
        LD   A,(IOBYTE)
        JP   RETA
FNSETIO:
        LD   A,(PARAM)
        LD   (IOBYTE),A
        JP   RETZERO
FNPRINT:
        LD   HL,(PARAM)
PRLOOP:
        LD   A,(HL)
        CP   $24
        JP   Z,RETZERO
        INC  HL
        PUSH HL
        LD   C,A
        CALL OUTCHAR
        POP  HL
        JR   PRLOOP
FNLINE:
        LD   HL,(PARAM)
        LD   A,(HL)
        LD   (LINMAX),A
        INC  HL
        XOR  A
        LD   (HL),A
        LD   (LINCNT),A
        INC  HL
        LD   (LINPTR),HL
LINLOOP:
        CALL GETCHAR
        LD   C,A
        CP   CR
        JP   Z,LINDONE
        CP   LF
        JP   Z,LINDONE
        CP   CTRLP
        JR   Z,LINTGL
        CP   BACKSP
        JR   Z,LINBACK
        CP   DELETE
        JR   Z,LINDEL
        CP   CTRLC
        JR   Z,LINABRT
        CP   CTRLE
        JP   Z,LINEOL
        CP   CTRLR
        JP   Z,LINRETY
        CP   CTRLU
        JP   Z,LINCTU
        CP   CTRLX
        JP   Z,LINCLEAR
        LD   A,(LINCNT)
        LD   B,A
        LD   A,(LINMAX)
        CP   B
        JP   Z,LINDONE
        LD   A,C
        LD   HL,(LINPTR)
        LD   (HL),A
        INC  HL
        LD   (LINPTR),HL
        LD   A,B
        INC  A
        LD   (LINCNT),A
        CALL ECHOCHAR
        LD   A,(LINCNT)
        LD   B,A
        LD   A,(LINMAX)
        CP   B
        JR   NZ,LINLOOP
        LD   C,CR
        JP   LINDONE
LINTGL:
        CALL TOGLIST
        JR   LINLOOP
LINBACK:
        LD   A,(LINCNT)
        OR   A
        JP   Z,LINLOOP
        DEC  A
        LD   (LINCNT),A
        LD   HL,(LINPTR)
        DEC  HL
        LD   (LINPTR),HL
        CALL ERASE1
        JP   LINLOOP
LINDEL:
        LD   A,(LINCNT)
        OR   A
        JP   Z,LINLOOP
        DEC  A
        LD   (LINCNT),A
        LD   HL,(LINPTR)
        DEC  HL
        LD   (LINPTR),HL
        LD   C,(HL)
        CALL ECHOCHAR
        JP   LINLOOP
LINABRT:
        LD   A,(LINCNT)
        OR   A
        JP   NZ,LINLOOP
        LD   HL,(LINPTR)
        LD   (HL),CTRLC
        LD   C,$5E
        CALL ECHOCHAR
        LD   C,$43
        CALL ECHOCHAR
        JP   BIOWBT
LINEOL:
        LD   C,CR
        CALL ECHOONE
        LD   C,LF
        CALL ECHOONE
        JP   LINLOOP
LINRETY:
        LD   C,$23
        CALL ECHOONE
        LD   C,CR
        CALL ECHOONE
        LD   C,LF
        CALL ECHOONE
        LD   HL,(PARAM)
        INC  HL
        INC  HL
        LD   A,(LINCNT)
        LD   B,A
RETYLP:
        LD   A,B
        OR   A
        JP   Z,LINLOOP
        LD   C,(HL)
        PUSH BC
        PUSH HL
        CALL ECHOCHAR
        POP  HL
        POP  BC
        INC  HL
        DJNZ RETYLP
        JP   LINLOOP
LINCTU:
        LD   C,$23
        CALL ECHOONE
        LD   C,CR
        CALL ECHOONE
        LD   C,LF
        CALL ECHOONE
        XOR  A
        LD   (LINCNT),A
        LD   HL,(PARAM)
        INC  HL
        INC  HL
        LD   (LINPTR),HL
        JP   LINLOOP
LINCLEAR:
        LD   A,(LINCNT)
        OR   A
        JP   Z,LINLOOP
        CALL ERASE1
        LD   A,(LINCNT)
        DEC  A
        LD   (LINCNT),A
        LD   HL,(LINPTR)
        DEC  HL
        LD   (LINPTR),HL
        JR   LINCLEAR
LINDONE:
        CALL ECHOCHAR
        LD   HL,(PARAM)
        INC  HL
        LD   A,(LINCNT)
        LD   (HL),A
        JP   RETZERO
FNSTAT:
        LD   A,(PENDING)
        OR   A
        JR   NZ,STATYES
        CALL BIOCST
        OR   A
        JP   Z,RETZERO
        CALL BIOCIN
        LD   (PENDCHR),A
        LD   A,$01
        LD   (PENDING),A
STATYES:
        LD   A,$01
        JP   RETA
FNVERS:
        LD   A,$22
        JP   RETA
FNRESET:
        XOR  A
        LD   (CURDRV),A
        LD   (USERNO),A
        LD   HL,$0000
        LD   (LOGINV),HL
        LD   (ROVEC),HL
        LD   HL,$0080
        LD   (CURDMA),HL
        LD   B,H
        LD   C,L
        CALL BIODMA
        CALL LOGIN
        JR   SETDEF
FNSEL:
        LD   A,(PARAM)
        CALL SELDRV
SETDEF:
        LD   A,(CURDRV)
        LD   (DEFDRV),A
        LD   HL,(DPBPTR)
        LD   (DEFDPB),HL
        LD   HL,(ALVPTR)
        LD   (DEFALV),HL
        JP   RETZERO
SELDRV:
        CP   $10
        JP   NC,SELFAIL
        LD   B,A
        LD   A,(CURDRV)
        CP   B
        LD   A,B
        LD   (CURDRV),A
        JP   NZ,LOGIN
        CALL LOGTEST
        RET  NZ
        JP   LOGIN
FCBSEL:
        LD   HL,(PARAM)
        LD   A,(HL)
        CP   $3F
        JR   NZ,FCBORD
        LD   A,C
        CP   $11
        JP   NZ,SELFAIL
        XOR  A
FCBORD:
        OR   A
        JR   NZ,FCBEXPL
        LD   A,(DEFDRV)
        JP   SELDRV
FCBEXPL:
        DEC  A
        JP   SELDRV
FNOPEN:
        LD   A,$01
        JR   SETSRCH
FNCLSE:
        CALL CLOSEFCB
        JP   RETA
CLOSEFCB:
        LD   DE,$000E
        CALL FCBOFF
        BIT  7,(HL)
        JR   Z,CLOSEDIR
        XOR  A
        RET
CLOSEDIR:
        CALL FINDEXCT
        CP   $FF
        RET  Z
        LD   HL,(PARAM)
        LD   BC,$000C
        ADD  HL,BC
        LD   DE,(MATCHPTR)
        EX   DE,HL
        ADD  HL,BC
        EX   DE,HL
        LD   BC,$0014
        LDIR
        CALL WRITEDIR
        LD   A,(RETCODE)
        RET
FINDEXCT:
        LD   HL,(PARAM)
        LD   (SRCHFCB),HL
        LD   A,$04
        LD   (OPENMOD),A
        CALL NEWSRCH
        JP   FINDENT
FNSRCHF:
        LD   HL,(PARAM)
        LD   A,(HL)
        CP   $3F
        LD   A,$05
        JR   Z,SETSRCH
        LD   DE,$000E
        ADD  HL,DE
        LD   (HL),$00
        XOR  A
SETSRCH:
        LD   HL,(PARAM)
        LD   (SRCHFCB),HL
        LD   (OPENMOD),A
        CALL NEWSRCH
        CALL FINDENT
        JP   RETA
FNSRCHN:
        CALL FINDENT
        JP   RETA
FNDELETE:
        CALL CHKRO
        LD   HL,(PARAM)
        LD   (SRCHFCB),HL
        LD   A,$02
        LD   (OPENMOD),A
        CALL NEWSRCH
        XOR  A
        LD   (WRTYPE),A
DELLOOP:
        CALL FINDENT
        CP   $FF
        JR   Z,DELDONE
        LD   HL,(MATCHPTR)
        LD   DE,$0009
        ADD  HL,DE
        LD   A,(HL)
        AND  $80
        JR   Z,DELFREE
        LD   HL,ERRFILE
        CALL DISKERR
        JP   BIOWBT
DELFREE:
        CALL FREEENT
        LD   HL,(MATCHPTR)
        LD   (HL),$E5
        CALL WRDIRNOW
        LD   A,$01
        LD   (WRTYPE),A
        JR   DELLOOP
DELDONE:
        LD   A,(WRTYPE)
        OR   A
        LD   A,$FF
        JP   Z,RETA
        XOR  A
        JP   RETA
FNMAKE:
        CALL CHKRO
        XOR  A
        LD   (WRTYPE),A
        CALL MAKEFCB
        JP   RETA
MAKEFCB:
        CALL FCBEX
        LD   A,(WRTYPE)
        OR   A
        JR   Z,MAKESRCH
        LD   A,(HL)
        LD   (TARGEX),A
        INC  HL
        INC  HL
        LD   A,(HL)
        AND  $3F
        LD   (TARGS2),A
MAKESRCH:
        LD   HL,(PARAM)
        LD   (SRCHFCB),HL
        LD   A,$03
        LD   (OPENMOD),A
        CALL NEWSRCH
        CALL FINDENT
        CP   $FF
        RET  Z
        CALL FCBEX
        LD   B,$14
        XOR  A
MAKEZERO:
        LD   (HL),A
        INC  HL
        DJNZ MAKEZERO
        LD   A,(WRTYPE)
        OR   A
        JR   Z,MAKECOPY
        CALL FCBEX
        LD   A,(TARGEX)
        LD   (HL),A
        INC  HL
        INC  HL
        LD   A,(TARGS2)
        LD   (HL),A
MAKECOPY:
        LD   HL,(MATCHPTR)
        LD   A,(USERNO)
        LD   (HL),A
        INC  HL
        EX   DE,HL
        LD   HL,(PARAM)
        INC  HL
        LD   BC,$001F
        LDIR
        LD   DE,$000E
        CALL FCBOFF
        LD   A,(HL)
        OR   $80
        LD   (HL),A
        LD   HL,(SRCHIDX)
        LD   DE,(DIRUSED)
        OR   A
        SBC  HL,DE
        JR   C,MAKEUSED
        LD   HL,(SRCHIDX)
        LD   (DIRUSED),HL
        CALL DUSAVE
MAKEUSED:
        CALL WRITEDIR
        LD   A,(RETCODE)
        RET
FNWRITE:
        CALL CHKRO
        XOR  A
        LD   (ZEROFIL),A
        CALL WRITESEQ
        JP   RETA
FNATTR:
        CALL CHKRO
        LD   HL,(PARAM)
        INC  HL
        JR   MUTALL
FNRENAME:
        CALL CHKRO
        LD   DE,$0011
        CALL FCBOFF
MUTALL:
        LD   (COPYPTR),HL
        LD   HL,(PARAM)
        LD   (SRCHFCB),HL
        LD   A,$02
        LD   (OPENMOD),A
        XOR  A
        LD   (WRTYPE),A
        CALL NEWSRCH
MUTLOOP:
        CALL FINDENT
        CP   $FF
        JP   Z,DELDONE
        LD   HL,(COPYPTR)
        LD   DE,(MATCHPTR)
        INC  DE
        LD   BC,$000B
        LDIR
        CALL WRITEDIR
        LD   A,$01
        LD   (WRTYPE),A
        JR   MUTLOOP
WRITESEQ:
        CALL FCBCR
        LD   A,(HL)
        CP   $80
        JR   C,WRITEPOS
        CALL ADVEXT
        OR   A
        RET  NZ
        CALL FCBCR
        LD   A,(HL)
WRITEPOS:
        LD   (SEQREC),A
        XOR  A
        LD   (WRTYPE),A
        CALL FCBLOCK
        LD   A,D
        OR   E
        JR   NZ,WRITEBLK
        CALL ALLOCBLK
        OR   A
        RET  NZ
        LD   A,$02
        LD   (WRTYPE),A
        LD   A,(ZEROFIL)
        RRA
        CALL C,ZEROBLK
WRITEBLK:
        CALL POSREC
        CALL ADVWRITE
        LD   A,(WRTYPE)
        LD   C,A
        CALL BIOWRS
        OR   A
        JR   NZ,WRITEBAD
        CALL FCBCR
        LD   A,(ZEROFIL)
        ADD  A,(HL)
        CP   $80
        CALL Z,ADVEXT
        XOR  A
        RET
WRITEBAD:
        JP   BADSECT
WRITEEND:
        LD   A,$01
        RET
ADVEXT:
        CALL CLOSEFCB
        CALL NEXTEXT
        OR   A
        JR   Z,EXTCLEAR
        LD   A,$01
        LD   (WRTYPE),A
        CALL MAKEFCB
        CP   $FF
        JR   Z,WRITEEND
EXTCLEAR:
        CALL FCBCR
        XOR  A
        LD   (HL),A
        RET
ADVWRITE:
        CALL FCBCR
        INC  (HL)
        LD   A,(HL)
        LD   B,A
        LD   DE,$000F
        CALL FCBOFF
        CP   (HL)
        JR   C,WRITERC
        LD   (HL),B
WRITERC:
        DEC  HL
        LD   A,(HL)
        AND  $7F
        LD   (HL),A
        XOR  A
        RET
FNREADSQ:
        CALL READSEQ
        JP   RETA
READSEQ:
        CALL FCBCR
        LD   A,(HL)
        CP   $80
        JR   C,READCHK
        CALL NEXTEXT
        OR   A
        JP   NZ,READ_EOF
        CALL FCBCR
        XOR  A
        LD   (HL),A
READCHK:
        LD   A,(HL)
        LD   (SEQREC),A
        LD   B,A
        LD   DE,$000F
        CALL FCBOFF
        LD   A,(HL)
        CP   B
        JP   Z,READ_EOF
        JP   C,READ_EOF
        CALL FCBLOCK
        LD   A,D
        OR   E
        JP   Z,READ_EOF
        CALL POSREC
        CALL FCBCR
        INC  (HL)
        CALL BIORDS
        OR   A
        CALL NZ,BADSECT
        RET
READ_EOF:
        LD   A,$01
        RET
FNRREAD:
        XOR  A
        LD   (ZEROFIL),A
        CALL RANDPREP
        JR   C,RANDRET
        CALL READSEQ
        JR   RANDDONE
FNRWRITE:
        LD   A,$80
        JR   RANDWRT
FNWRZERO:
        LD   A,$81
RANDWRT:
        LD   (ZEROFIL),A
        CALL CHKRO
        CALL RANDPREP
        JR   C,RANDRET
        CALL WRITESEQ
RANDDONE:
        PUSH AF
        CALL FCBCR
        LD   A,(SEQREC)
        LD   (HL),A
        POP  AF
RANDRET:
        JP   RETA
RANDPREP:
        CALL FCBCR
        INC  HL
        LD   C,(HL)
        INC  HL
        LD   D,(HL)
        INC  HL
        LD   E,(HL)
        LD   A,C
        AND  $7F
        LD   (SEQREC),A
        LD   A,C
        AND  $80
        RLCA
        LD   B,A
        LD   A,D
        ADD  A,A
        AND  $1E
        OR   B
        LD   (TARGEX),A
        LD   A,D
        SRL  A
        SRL  A
        SRL  A
        SRL  A
        LD   B,A
        LD   A,E
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        OR   B
        AND  $3F
        LD   (TARGS2),A
        CALL FCBEX
        LD   A,(HL)
        AND  $1F
        LD   B,A
        LD   A,(TARGEX)
        CP   B
        JR   NZ,RANDOPEN
        INC  HL
        INC  HL
        LD   A,(HL)
        AND  $3F
        LD   B,A
        LD   A,(TARGS2)
        CP   B
        JR   Z,RANDPOS
RANDOPEN:
        CALL CLOSEFCB
        INC  A
        LD   A,$03
        JR   Z,RANDFAIL
        CALL FCBEX
        LD   A,(TARGEX)
        LD   (HL),A
        INC  HL
        INC  HL
        LD   A,(HL)
        AND  $80
        LD   B,A
        LD   A,(TARGS2)
        OR   B
        LD   (HL),A
        CALL NEXTFIND
        OR   A
        JR   NZ,RANDMISS
RANDPOS:
        CALL FCBCR
        LD   A,(SEQREC)
        LD   (HL),A
        XOR  A
        RET
RANDMISS:
        LD   A,(ZEROFIL)
        OR   A
        LD   A,$04
        JR   Z,RANDFAIL
        LD   (WRTYPE),A
        CALL MAKEFCB
        INC  A
        JR   NZ,RANDPOS
        LD   A,$05
RANDFAIL:
        SCF
        RET
FCBLOCK:
        CALL FCBADDR
        LD   E,(HL)
        LD   D,$00
        LD   IX,(DPBPTR)
        LD   A,(IX+6)
        OR   A
        RET  Z
        INC  HL
        LD   D,(HL)
        RET
FCBCR:
        LD   DE,$0020
        JR   FCBOFF
FCBEX:
        LD   DE,$000C
FCBOFF:
        LD   HL,(PARAM)
        ADD  HL,DE
        RET
FCBADDR:
        LD   A,(SEQREC)
        LD   HL,(DPBPTR)
        INC  HL
        INC  HL
        LD   B,(HL)
        LD   C,A
        LD   A,B
        OR   A
        LD   A,C
        JR   Z,BLOCKIDX
RECSHFT:
        SRL  A
        DJNZ RECSHFT
BLOCKIDX:
        LD   C,A
        LD   HL,(DPBPTR)
        LD   DE,$0006
        ADD  HL,DE
        LD   A,(HL)
        OR   A
        LD   A,C
        JR   Z,BLOCKBYT
        ADD  A,A
BLOCKBYT:
        LD   E,A
        LD   D,$00
        LD   HL,(PARAM)
        LD   BC,$0010
        ADD  HL,BC
        ADD  HL,DE
        RET
ALLOCBLK:
        LD   HL,(ALVPTR)
        LD   IX,(DPBPTR)
        LD   DE,$0000
        LD   C,$80
ALLOCLOP:
        LD   A,(HL)
        AND  C
        JR   Z,ALFOUND
        LD   A,D
        CP   (IX+6)
        JR   NZ,ALNEXT
        LD   A,E
        CP   (IX+5)
        JR   Z,ALFULL
ALNEXT:
        INC  DE
        SRL  C
        JR   NZ,ALLOCLOP
        INC  HL
        LD   C,$80
        JR   ALLOCLOP
ALFOUND:
        LD   A,(HL)
        OR   C
        LD   (HL),A
        PUSH DE
        CALL FCBADDR
        POP  DE
        LD   (HL),E
        LD   A,(IX+6)
        OR   A
        JR   Z,ALLOCDON
        INC  HL
        LD   (HL),D
ALLOCDON:
        XOR  A
        RET
ALFULL:
        LD   A,$02
        RET
ZEROBLK:
        LD   (ZEROBN),DE
        LD   A,(SEQREC)
        LD   (TARGEX),A
        LD   HL,(DIRPTR)
        LD   (HL),$00
        LD   D,H
        LD   E,L
        INC  DE
        LD   BC,$007F
        LDIR
        LD   HL,(DIRPTR)
        LD   B,H
        LD   C,L
        CALL BIODMA
        LD   IX,(DPBPTR)
        LD   A,(IX+3)
        INC  A
        LD   (ALLEFT),A
        DEC  A
        CPL
        LD   B,A
        LD   A,(SEQREC)
        AND  B
        LD   (SEQREC),A
ZEROLOOP:
        LD   DE,(ZEROBN)
        CALL POSREC
        LD   C,$02
        CALL BIOWRS
        OR   A
        CALL NZ,BADSECT
        LD   A,(SEQREC)
        INC  A
        LD   (SEQREC),A
        LD   A,(ALLEFT)
        DEC  A
        LD   (ALLEFT),A
        JR   NZ,ZEROLOOP
        LD   HL,(CURDMA)
        LD   B,H
        LD   C,L
        CALL BIODMA
        LD   A,(TARGEX)
        LD   (SEQREC),A
        LD   DE,(ZEROBN)
        RET
POSREC:
        CALL CHKBLK
        EX   DE,HL
        LD   DE,(DPBPTR)
        INC  DE
        INC  DE
        LD   A,(DE)
        LD   B,A
        LD   A,B
        OR   A
        JR   Z,BLOCKSCA
BLOCKSHF:
        ADD  HL,HL
        DJNZ BLOCKSHF
BLOCKSCA:
        LD   DE,(DPBPTR)
        INC  DE
        INC  DE
        INC  DE
        LD   A,(DE)
        LD   B,A
        LD   A,(SEQREC)
        AND  B
        LD   E,A
        LD   D,$00
        ADD  HL,DE
        LD   DE,$0000
        LD   IX,(DPBPTR)
        LD   C,(IX+0)
        LD   B,(IX+1)
DIVTRACK:
        OR   A
        SBC  HL,BC
        JR   C,DIVDONE
        INC  DE
        JR   DIVTRACK
DIVDONE:
        ADD  HL,BC
        LD   (IOSEC),HL
        EX   DE,HL
        LD   E,(IX+13)
        LD   D,(IX+14)
        ADD  HL,DE
        LD   (IOTRK),HL
        LD   B,H
        LD   C,L
        CALL BIOTRK
        LD   HL,(IOSEC)
        LD   B,H
        LD   C,L
        LD   DE,(XLTPTR)
        CALL BIOTRN
        LD   B,H
        LD   C,L
        JP   BIOSEC
NEXTEXT:
        CALL FCBEX
        LD   A,(HL)
        INC  A
        AND  $1F
        LD   (HL),A
        JR   NZ,NEXTFIND
        INC  HL
        INC  HL
        LD   A,(HL)
        LD   B,A
        AND  $3F
        INC  A
        AND  $3F
        LD   C,A
        LD   A,B
        AND  $80
        OR   C
        LD   (HL),A
NEXTFIND:
        LD   HL,(PARAM)
        LD   (SRCHFCB),HL
        LD   A,$01
        LD   (OPENMOD),A
        CALL NEWSRCH
        CALL FINDENT
        CP   $FF
        JR   Z,NEXTMISS
        XOR  A
        RET
NEXTMISS:
        LD   A,$01
        RET
FNLOGIN:
        LD   HL,(LOGINV)
        JP   RETWORD
FNCURDSK:
        LD   A,(DEFDRV)
        JP   RETA
FNSETDMA:
        LD   HL,(PARAM)
        LD   (CURDMA),HL
        LD   B,H
        LD   C,L
        CALL BIODMA
        JP   RETZERO
FNGETALV:
        LD   HL,(DEFALV)
        JP   RETWORD
FNWRPROT:
        LD   A,(DEFDRV)
        CALL MASKA
        EX   DE,HL
        LD   HL,(ROVEC)
        LD   A,L
        OR   E
        LD   L,A
        LD   A,H
        OR   D
        LD   H,A
        LD   (ROVEC),HL
        JP   RETZERO
FNGETRO:
        LD   HL,(ROVEC)
        JP   RETWORD
FNGETDPB:
        LD   HL,(DEFDPB)
        JP   RETWORD
FNUSER:
        LD   A,(PARAM)
        CP   $FF
        JR   Z,GETUSER
        LD   (USERNO),A
        JP   RETZERO
GETUSER:
        LD   A,(USERNO)
        JP   RETA
FNSIZE:
        LD   HL,(PARAM)
        LD   (SRCHFCB),HL
        LD   A,$02
        LD   (OPENMOD),A
        XOR  A
        LD   (FSIZE0),A
        LD   (FSIZE1),A
        LD   (FSIZE2),A
        CALL NEWSRCH
SIZELOOP:
        CALL FINDENT
        CP   $FF
        JR   Z,SIZEDONE
        LD   HL,(MATCHPTR)
        CALL RECBASE
        LD   HL,(MATCHPTR)
        LD   DE,$000F
        ADD  HL,DE
        LD   E,(HL)
        LD   D,$00
        LD   HL,(CAND0)
        ADD  HL,DE
        LD   (CAND0),HL
        LD   A,(CAND2)
        ADC  A,$00
        LD   (CAND2),A
        LD   B,A
        LD   A,(FSIZE2)
        CP   B
        JR   C,SIZEKEEP
        JR   NZ,SIZELOOP
        LD   A,(CAND1)
        LD   B,A
        LD   A,(FSIZE1)
        CP   B
        JR   C,SIZEKEEP
        JR   NZ,SIZELOOP
        LD   A,(CAND0)
        LD   B,A
        LD   A,(FSIZE0)
        CP   B
        JR   NC,SIZELOOP
SIZEKEEP:
        LD   HL,(CAND0)
        LD   (FSIZE0),HL
        LD   A,(CAND2)
        LD   (FSIZE2),A
        JR   SIZELOOP
SIZEDONE:
        LD   DE,$0021
        CALL FCBOFF
        LD   A,(FSIZE0)
        LD   (HL),A
        INC  HL
        LD   A,(FSIZE1)
        LD   (HL),A
        INC  HL
        LD   A,(FSIZE2)
        LD   (HL),A
        LD   A,$FF
        JP   RETA
FNSETRR:
        LD   HL,(PARAM)
        CALL RECBASE
        CALL FCBCR
        LD   E,(HL)
        LD   D,$00
        LD   HL,(CAND0)
        ADD  HL,DE
        LD   (CAND0),HL
        LD   A,(CAND2)
        ADC  A,$00
        LD   (CAND2),A
        LD   DE,$0021
        CALL FCBOFF
        LD   A,(CAND0)
        LD   (HL),A
        INC  HL
        LD   A,(CAND1)
        LD   (HL),A
        INC  HL
        LD   A,(CAND2)
        LD   (HL),A
        JP   RETZERO
RECBASE:
        LD   DE,$000C
        ADD  HL,DE
        LD   A,(HL)
        AND  $1F
        LD   C,A
        INC  HL
        INC  HL
        LD   A,(HL)
        AND  $3F
        LD   H,$00
        LD   L,A
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        ADD  HL,HL
        LD   E,C
        LD   D,$00
        ADD  HL,DE
        XOR  A
        LD   B,$07
RECBSHFT:
        ADD  HL,HL
        RLA
        DJNZ RECBSHFT
        LD   (CAND0),HL
        LD   (CAND2),A
        RET
FNRESETD:
        LD   DE,(PARAM)
        LD   A,E
        CPL
        LD   C,A
        LD   A,D
        CPL
        LD   B,A
        LD   HL,(LOGINV)
        LD   A,L
        AND  C
        LD   L,A
        LD   A,H
        AND  B
        LD   H,A
        LD   (LOGINV),HL
        LD   HL,(ROVEC)
        LD   A,L
        AND  C
        LD   L,A
        LD   A,H
        AND  B
        LD   H,A
        LD   (ROVEC),HL
        JP   RETZERO
NEWSRCH:
        LD   HL,$0000
        LD   (SRCHIDX),HL
        CALL BIOHOM
        LD   HL,(DPBPTR)
        LD   BC,$000D
        ADD  HL,BC
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        LD   (CURTRK),DE
        LD   HL,$0000
        LD   (CURSEC),HL
        RET
FINDENT:
        LD   HL,(SRCHIDX)
        LD   DE,(DIRUSED)
        LD   A,(OPENMOD)
        CP   $03
        JR   Z,FULLDIR
        CP   $05
        JR   NZ,FINDLIM
FULLDIR:
        LD   DE,(DIRCNT)
FINDLIM:
        OR   A
        SBC  HL,DE
        JR   NC,NOENTRY
        LD   HL,(SRCHIDX)
        LD   A,L
        AND  $03
        CALL Z,READDIR
        LD   HL,(SRCHIDX)
        LD   A,L
        AND  $03
        LD   (RETCODE),A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        ADD  A,A
        LD   E,A
        LD   D,$00
        LD   HL,(DIRPTR)
        ADD  HL,DE
        LD   (MATCHPTR),HL
        CALL MATCHFCB
        OR   A
        JR   NZ,FOUNDIT
        LD   HL,(SRCHIDX)
        INC  HL
        LD   (SRCHIDX),HL
        JR   FINDENT
FOUNDIT:
        LD   HL,(SRCHIDX)
        INC  HL
        LD   (SRCHIDX),HL
        LD   A,(OPENMOD)
        OR   A
        JR   Z,COPYDIR
        CP   $05
        JR   NZ,OPENHIT
COPYDIR:
        LD   HL,(DIRPTR)
        LD   DE,(CURDMA)
        LD   BC,$0080
        LDIR
        LD   A,(RETCODE)
        RET
OPENHIT:
        CP   $01
        JR   NZ,NOCOPY
        LD   HL,(MATCHPTR)
        INC  HL
        LD   DE,(SRCHFCB)
        INC  DE
        LD   BC,$001F
        LDIR
        LD   HL,(SRCHFCB)
        LD   DE,$000E
        ADD  HL,DE
        LD   A,(HL)
        OR   $80
        LD   (HL),A
        LD   A,(RETCODE)
        RET
NOCOPY:
        LD   A,(RETCODE)
        RET
NOENTRY:
        LD   A,$FF
        RET
MATCHFCB:
        LD   A,(OPENMOD)
        CP   $05
        JR   Z,ISMATCH
        CP   $03
        JR   NZ,MATCHUSR
        LD   A,(HL)
        CP   $E5
        JR   Z,ISMATCH
        JR   NOMATCH
MATCHUSR:
        LD   A,(USERNO)
        LD   B,A
        LD   A,(HL)
        CP   B
        JR   NZ,NOMATCH
        INC  HL
        LD   DE,(SRCHFCB)
        INC  DE
        LD   B,$0B
NAMELOOP:
        LD   A,(DE)
        AND  $7F
        CP   $3F
        JR   Z,NAMEOK
        LD   C,A
        LD   A,(HL)
        AND  $7F
        CP   C
        JR   NZ,NOMATCH
NAMEOK:
        INC  HL
        INC  DE
        DJNZ NAMELOOP
        LD   A,(OPENMOD)
        CP   $02
        JR   Z,ISMATCH
        LD   A,(DE)
        CP   $3F
        JR   Z,ISMATCH
        AND  $1F
        LD   C,A
        LD   A,(HL)
        AND  $1F
        CP   C
        JR   NZ,NOMATCH
        INC  HL
        INC  HL
        INC  DE
        INC  DE
        LD   A,(DE)
        AND  $3F
        LD   C,A
        LD   A,(HL)
        AND  $3F
        CP   C
        JR   NZ,NOMATCH
ISMATCH:
        LD   A,$01
        RET
NOMATCH:
        XOR  A
        RET
READDIR:
        LD   HL,(CURTRK)
        LD   (DIRTRK),HL
        LD   B,H
        LD   C,L
        CALL BIOTRK
        LD   HL,(CURSEC)
        LD   (DIRSEC),HL
        LD   B,H
        LD   C,L
        LD   DE,(XLTPTR)
        CALL BIOTRN
        LD   B,H
        LD   C,L
        CALL BIOSEC
        LD   HL,(DIRPTR)
        LD   B,H
        LD   C,L
        CALL BIODMA
        CALL BIORDS
        PUSH AF
        LD   HL,(CURDMA)
        LD   B,H
        LD   C,L
        CALL BIODMA
        POP  AF
        OR   A
        JP   NZ,RDFAIL
        JP   ADVSEC
WRITEDIR:
        LD   HL,(DIRTRK)
        LD   B,H
        LD   C,L
        CALL BIOTRK
        LD   HL,(DIRSEC)
        LD   B,H
        LD   C,L
        LD   DE,(XLTPTR)
        CALL BIOTRN
        LD   B,H
        LD   C,L
        CALL BIOSEC
WRDIRNOW:
        LD   HL,(DIRPTR)
        LD   B,H
        LD   C,L
        CALL BIODMA
        LD   C,$01
        CALL BIOWRS
        PUSH AF
        LD   HL,(CURDMA)
        LD   B,H
        LD   C,L
        CALL BIODMA
        POP  AF
        OR   A
        CALL NZ,BADSECT
        RET
ADVSEC:
        LD   HL,(CURSEC)
        INC  HL
        EX   DE,HL
        LD   HL,(DPBPTR)
        LD   C,(HL)
        INC  HL
        LD   B,(HL)
        EX   DE,HL
        OR   A
        SBC  HL,BC
        JR   C,SECSAME
        LD   HL,$0000
        LD   (CURSEC),HL
        LD   HL,(CURTRK)
        INC  HL
        LD   (CURTRK),HL
        RET
SECSAME:
        ADD  HL,BC
        LD   (CURSEC),HL
        RET
LOGIN:
        CALL LOGTEST
        PUSH AF
        LD   E,$00
        JR   Z,LOGSEL
        INC  E
LOGSEL:
        LD   A,(CURDRV)
        LD   C,A
        CALL BIOSEL
        LD   A,H
        OR   L
        JR   NZ,LOGOK
        POP  AF
        JP   SELFAIL
LOGOK:
        LD   (DPHPTR),HL
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        LD   (XLTPTR),DE
        LD   BC,$0007
        ADD  HL,BC
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        LD   (DIRPTR),DE
        INC  HL
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        LD   (DPBPTR),DE
        INC  HL
        INC  HL
        INC  HL
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        LD   (ALVPTR),DE
        POP  AF
        JR   NZ,LOGFAST
        CALL INITALV
        CALL DRVMASK
        EX   DE,HL
        LD   HL,(LOGINV)
        LD   A,L
        OR   E
        LD   L,A
        LD   A,H
        OR   D
        LD   H,A
        LD   (LOGINV),HL
        LD   HL,$0000
        LD   (DIRCNT),HL
        LD   (DIRUSED),HL
        LD   HL,(DPBPTR)
        LD   BC,$0007
        ADD  HL,BC
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        EX   DE,HL
        SRL  H
        RR   L
        SRL  H
        RR   L
        INC  HL
        LD   (DIRLEFT),HL
        CALL NEWSRCH
DIRSCAN:
        LD   HL,(DIRLEFT)
        LD   A,H
        OR   L
        JR   Z,DUSAVE
        CALL READDIR
        CALL PARDIR
        LD   HL,(DIRLEFT)
        DEC  HL
        LD   (DIRLEFT),HL
        JR   DIRSCAN
LOGFAST:
        CALL DUPTR
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        LD   (DIRUSED),DE
        LD   HL,(DPBPTR)
        LD   BC,$0007
        ADD  HL,BC
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        INC  DE
        LD   (DIRCNT),DE
        JP   NEWSRCH
DUSAVE:
        CALL DUPTR
        LD   DE,(DIRUSED)
        LD   (HL),E
        INC  HL
        LD   (HL),D
        RET
DUPTR:
        LD   HL,(DPHPTR)
        LD   BC,$0006
        ADD  HL,BC
        RET
INITALV:
        LD   HL,(DPBPTR)
        LD   BC,$0005
        ADD  HL,BC
        LD   C,(HL)
        INC  HL
        LD   B,(HL)
        SRL  B
        RR   C
        SRL  B
        RR   C
        SRL  B
        RR   C
        INC  BC
        LD   HL,(ALVPTR)
CLRAVL:
        LD   (HL),$00
        INC  HL
        DEC  BC
        LD   A,B
        OR   C
        JR   NZ,CLRAVL
        LD   HL,(DPBPTR)
        LD   BC,$0009
        ADD  HL,BC
        LD   DE,(ALVPTR)
        LD   A,(HL)
        LD   (DE),A
        INC  HL
        INC  DE
        LD   A,(HL)
        LD   (DE),A
        RET
PARDIR:
        LD   HL,(DIRPTR)
        LD   (ENTPTR),HL
        LD   A,$04
        LD   (ENTLEFT),A
PARELOOP:
        CALL PARENT
        LD   A,(ENTLEFT)
        DEC  A
        LD   (ENTLEFT),A
        JR   NZ,PARELOOP
        RET
PARENT:
        LD   HL,(ENTPTR)
        PUSH HL
        LD   DE,$0020
        ADD  HL,DE
        LD   (ENTPTR),HL
        POP  HL
        LD   DE,(DIRCNT)
        INC  DE
        LD   (DIRCNT),DE
        LD   A,(HL)
        CP   $E5
        RET  Z
        LD   (DIRUSED),DE
        LD   DE,$0010
        ADD  HL,DE
        LD   DE,(DPBPTR)
        INC  DE
        INC  DE
        INC  DE
        INC  DE
        INC  DE
        INC  DE
        LD   A,(DE)
        OR   A
        JR   NZ,PARWORD
        LD   A,$10
        LD   (ALLEFT),A
PARBYTE:
        LD   E,(HL)
        LD   D,$00
        INC  HL
        PUSH HL
        CALL MARKBLK
        POP  HL
        LD   A,(ALLEFT)
        DEC  A
        LD   (ALLEFT),A
        JR   NZ,PARBYTE
        RET
PARWORD:
        LD   A,$08
        LD   (ALLEFT),A
PARWLOOP:
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        INC  HL
        PUSH HL
        CALL MARKBLK
        POP  HL
        LD   A,(ALLEFT)
        DEC  A
        LD   (ALLEFT),A
        JR   NZ,PARWLOOP
        RET
FREEENT:
        LD   HL,(MATCHPTR)
        LD   DE,$0010
        ADD  HL,DE
        LD   IX,(DPBPTR)
        LD   A,(IX+6)
        OR   A
        JR   NZ,FREEWORD
        LD   A,$10
        LD   (ALLEFT),A
FREEBYTE:
        LD   E,(HL)
        LD   D,$00
        INC  HL
        PUSH HL
        CALL CLRBLK
        POP  HL
        LD   A,(ALLEFT)
        DEC  A
        LD   (ALLEFT),A
        JR   NZ,FREEBYTE
        RET
FREEWORD:
        LD   A,$08
        LD   (ALLEFT),A
FREEWLOP:
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        INC  HL
        PUSH HL
        CALL CLRBLK
        POP  HL
        LD   A,(ALLEFT)
        DEC  A
        LD   (ALLEFT),A
        JR   NZ,FREEWLOP
        RET
MARKBLK:
        CALL BITPTR
        RET  Z
        OR   (HL)
        LD   (HL),A
        RET
CLRBLK:
        CALL BITPTR
        RET  Z
        CPL
        AND  (HL)
        LD   (HL),A
        RET
BITPTR:
        LD   A,D
        OR   E
        RET  Z
        CALL CHKBLK
        LD   A,E
        AND  $07
        LD   B,A
        EX   DE,HL
        SRL  H
        RR   L
        SRL  H
        RR   L
        SRL  H
        RR   L
        LD   DE,(ALVPTR)
        ADD  HL,DE
        LD   A,$80
        LD   C,A
        LD   A,B
        OR   A
        LD   A,C
        JR   Z,BITDONE
SHIFBIT:
        RRCA
        DJNZ SHIFBIT
BITDONE:
        OR   A
        RET
CHKBLK:
        LD   IX,(DPBPTR)
        LD   A,(IX+5)
        CP   E
        LD   A,(IX+6)
        SBC  A,D
        JP   C,BADSECT
        RET
LOGTEST:
        CALL DRVMASK
        LD   DE,(LOGINV)
        LD   A,L
        AND  E
        LD   L,A
        LD   A,H
        AND  D
        OR   L
        RET
DRVMASK:
        LD   A,(CURDRV)
MASKA:
        LD   B,A
        LD   HL,$0001
        OR   A
        RET  Z
MASKLOOP:
        ADD  HL,HL
        DJNZ MASKLOOP
        RET
CHKRO:
        CALL DRVMASK
        LD   DE,(ROVEC)
        LD   A,L
        AND  E
        LD   L,A
        LD   A,H
        AND  D
        OR   L
        RET  Z
        LD   HL,ERRRO
        CALL DISKERR
        JP   BIOWBT
SELFAIL:
        LD   HL,ERRSEL
        CALL DISKERR
        JP   BIOWBT
ERRTEXT:
        LD   A,(HL)
        OR   A
        RET  Z
        INC  HL
        PUSH HL
        LD   C,A
        CALL OUTCHAR
        POP  HL
        JR   ERRTEXT
RDFAIL:
        JP   BIOWBT
BADSECT:
        LD   HL,ERRBAD
        CALL DISKERR
        JP   BIOWBT
DISKERR:
        PUSH HL
        LD   HL,ERRHEAD
        CALL ERRTEXT
        LD   A,(CURDRV)
        ADD  A,$41
        LD   C,A
        CALL OUTCHAR
        POP  HL
        CALL ERRTEXT
        JP   GETCHAR
GETCHAR:
        LD   A,(PENDING)
        OR   A
        JP   Z,BIOCIN
        XOR  A
        LD   (PENDING),A
        LD   A,(PENDCHR)
        RET
CONSTAT:
        LD   A,(PENDING)
        OR   A
        RET  NZ
        JP   BIOCST
CONSTQ:
        LD   A,(PENDING)
        OR   A
        RET  NZ
        JP   BCONST
OUTCHAR:
        LD   A,C
        CP   TAB
        JR   NZ,OUTONE
TABLOOP:
        LD   C,SPACE
        CALL OUTONE
        LD   A,(COLUMN)
        AND  $07
        JR   NZ,TABLOOP
        RET
OUTONE:
        PUSH BC
        CALL CHKKEY
        POP  BC
        JR   ECHORAW
ECHOONE:
        PUSH BC
        CALL CONSTAT
        POP  BC
ECHORAW:
        CALL BIOCOT
        LD   A,(LISTEN)
        OR   A
        CALL NZ,BIOLST
        LD   A,C
        CP   CR
        JR   Z,COLZERO
        CP   BACKSP
        JR   Z,COLBACK
        CP   SPACE
        RET  C
        LD   A,(COLUMN)
        INC  A
        LD   (COLUMN),A
        RET
ECHOCHAR:
        LD   A,C
        CP   TAB
        JR   NZ,ECHOONE
ECHOTAB:
        LD   C,SPACE
        CALL ECHOONE
        LD   A,(COLUMN)
        AND  $07
        JR   NZ,ECHOTAB
        RET
COLZERO:
        XOR  A
        LD   (COLUMN),A
        RET
COLBACK:
        LD   A,(COLUMN)
        OR   A
        RET  Z
        DEC  A
        LD   (COLUMN),A
        RET
CHKKEY:
        CALL CONSTQ
        OR   A
        RET  Z
        CALL GETCHAR
        CP   CTRLS
        JR   NZ,CHKPRN
        JP   GETCHAR
CHKPRN:
        CP   CTRLP
        JR   Z,TOGLIST
        LD   (PENDCHR),A
        LD   A,$01
        LD   (PENDING),A
        RET
TOGLIST:
        LD   A,(LISTEN)
        XOR  $01
        LD   (LISTEN),A
        RET
ERASE1:
        LD   C,BACKSP
        CALL BIOCOT
        LD   C,SPACE
        CALL BIOCOT
        LD   C,BACKSP
        CALL BIOCOT
        JP   COLBACK
FNTAB:
        DW   $0040,$0043,$004F,$0059,$005F,$0069,$0073,$008E,$0094,$009D,$00AF,$01EA,$0207,$020C,$022C,$827B
        DW   $827F,$82C2,$02E5,$82EB,$849F,$83C6,$833B,$83DC,$071C,$0722,$0728,$0736,$073C,$0752,$83D3,$0758
        DW   $075E,$84E6,$84F4,$8771,$07F5,$084E,$0035,$0035,$84F8
ERRHEAD:
        DB   CR,LF
        DB   "Bdos Err On "
        DB   $00
ERRSEL:
        DB   ": Select"
        DB   $00
ERRBAD:
        DB   ": Bad Sector"
        DB   $00
ERRRO:
        DB   ": R/O"
        DB   $00
ERRFILE:
        DB   ": File R/O"
        DB   $00
BDOSROM:
SETBANK:
        PUSH BC
        PUSH HL
        LD   (CURBANK),A
        LD   C,A
        LD   B,$00
        LD   HL,BANKLAT
        ADD  HL,BC
        LD   A,(HL)
        POP  HL
SETB0:
        LD   B,A
        LD   A,I
        PUSH AF
        DI
        LD   A,(LATCHV)
        AND  LATKEEP
        OR   B
        LD   (LATCHV),A
        OUT  (SYSLAT),A
        POP  AF
        JP   PO,SETB1
        EI
SETB1:
        POP  BC
        RET
NATSVC:
        PUSH AF
        LD   A,(OSMODE)
        OR   A
        JR   NZ,NATSVN
        POP  AF
        LD   A,NEMODE
        OR   A
        SCF
        RET
NATSVN:
        POP  AF
        LD   (NARGA),A
        LD   A,B
        LD   (NARGB),A
        LD   (NARGDE),DE
        LD   (NARGHL),HL
        LD   A,C
        CP   NSCALL
        JP   Z,NBCALL
        CP   NSEXIT
        JP   Z,NEXIT
        CP   NSCOUNT
        LD   A,NEBADSV
        JR   NC,NSRET0
        LD   (NCALSP),SP
        LD   SP,NOSSTK
        LD   A,C
        ADD  A,A
        LD   E,A
        LD   D,$00
        LD   HL,NSTAB
        ADD  HL,DE
        LD   E,(HL)
        INC  HL
        LD   D,(HL)
        EX   DE,HL
        LD   DE,NSRET
        PUSH DE
        LD   DE,(NARGDE)
        LD   A,(NARGB)
        LD   B,A
        LD   A,(NARGA)
        JP   (HL)
NSRET:
        LD   SP,(NCALSP)
NSRET0:
        OR   A
        RET
NSTAB:
        DW   NQUERY,NALLOC,NFREE,NCOPY,$0000,NGETBK,NCOUT,NCIN,NCST,NFILE
NQUERY:
        LD   HL,NABIVER
        LD   B,NBANKS
        LD   DE,ROMVER
        XOR  A
        RET
NALLOC:
        LD   HL,(NOWNED)
        LD   B,$01
NAL1:
        LD   A,B
        CP   NBANKS+1
        LD   A,NENOBNK
        RET  NC
        CALL BANKBIT
        LD   A,L
        AND  E
        JR   NZ,NAL2
        LD   A,H
        AND  D
        JR   Z,NAL3
NAL2:
        INC  B
        JR   NAL1
NAL3:
        LD   A,L
        OR   E
        LD   L,A
        LD   A,H
        OR   D
        LD   H,A
        LD   (NOWNED),HL
        XOR  A
        RET
NFREE:
        CALL OWNCHK
        RET  NZ
        CALL BANKBIT
        LD   HL,(NOWNED)
        LD   A,E
        CPL
        AND  L
        LD   L,A
        LD   A,D
        CPL
        AND  H
        LD   H,A
        LD   (NOWNED),HL
        XOR  A
        RET
NGETBK:
        LD   A,(CURBANK)
        LD   B,A
        XOR  A
        RET
BANKBIT:
        LD   DE,$0001
        LD   A,B
BNKB1:
        DEC  A
        RET  Z
        SLA  E
        RL   D
        JR   BNKB1
OWNCHK:
        LD   A,B
        OR   A
        JR   Z,OWNBAD
        CP   NBANKS+1
        JR   NC,OWNBAD
        CALL BANKBIT
        LD   HL,(NOWNED)
        LD   A,L
        AND  E
        JR   NZ,OWNOK
        LD   A,H
        AND  D
        JR   NZ,OWNOK
        LD   A,NEOWNER
        OR   A
        RET
OWNOK:
        XOR  A
        RET
OWNBAD:
        LD   A,NEBANK
        OR   A
        RET
NCOPY:
        LD   A,D
        CP   $80
        LD   A,NEPTR
        RET  NC
        EX   DE,HL
        LD   DE,NCOPYD
        LD   BC,$0008
        LDIR
        LD   HL,(NCOPYD+6)
        LD   A,H
        OR   L
        RET  Z
        LD   A,(NCOPYD)
        LD   HL,(NCOPYD+1)
        CALL RANGECK
        RET  NZ
        LD   A,(NCOPYD+3)
        LD   HL,(NCOPYD+4)
        CALL RANGECK
        RET  NZ
        LD   A,(CURBANK)
        PUSH AF
        CALL NCOPYGO
        POP  AF
        CALL SETBANK
        XOR  A
        RET
RANGECK:
        LD   B,A
        OR   A
        JR   Z,RNGFIX
        PUSH HL
        CALL OWNCHK
        POP  HL
        RET  NZ
        LD   A,H
        CP   $80
        JR   C,RNGBAD
        LD   DE,$C000
        JR   RNGEND
RNGFIX:
        LD   A,H
        OR   A
        JR   Z,RNGBAD
        LD   DE,$8000
RNGEND:
        LD   BC,(NCOPYD+6)
        ADD  HL,BC
        JR   C,RNGBAD
        EX   DE,HL
        OR   A
        SBC  HL,DE
        JR   C,RNGBAD
        XOR  A
        RET
RNGBAD:
        LD   A,NERANGE
        OR   A
        RET
NCOPYGO:
        LD   A,(NCOPYD)
        LD   B,A
        LD   A,(NCOPYD+3)
        CP   B
        JR   NZ,NCFWD
        LD   HL,(NCOPYD+4)
        LD   DE,(NCOPYD+1)
        OR   A
        SBC  HL,DE
        JR   Z,NCDONE
        JR   NC,NCBACK
NCFWD:
        LD   HL,(NCOPYD+6)
        LD   A,H
        OR   L
        JR   Z,NCDONE
        CALL CHUNK
        LD   A,(NCOPYD)
        LD   HL,(NCOPYD+1)
        LD   DE,NXBUF
        CALL BCOPYIN
        LD   A,(NCOPYD+3)
        LD   DE,(NCOPYD+4)
        LD   HL,NXBUF
        CALL BCOPYIN
        LD   HL,(NCOPYD+1)
        ADD  HL,BC
        LD   (NCOPYD+1),HL
        LD   HL,(NCOPYD+4)
        ADD  HL,BC
        LD   (NCOPYD+4),HL
        LD   HL,(NCOPYD+6)
        OR   A
        SBC  HL,BC
        LD   (NCOPYD+6),HL
        JR   NCFWD
NCBACK:
        LD   HL,(NCOPYD+6)
        LD   A,H
        OR   L
        JR   Z,NCDONE
        CALL CHUNK
        LD   HL,(NCOPYD+6)
        OR   A
        SBC  HL,BC
        LD   (NCOPYD+6),HL
        PUSH HL
        LD   DE,(NCOPYD+1)
        ADD  HL,DE
        LD   A,(NCOPYD)
        LD   DE,NXBUF
        CALL BCOPYIN
        POP  HL
        LD   DE,(NCOPYD+4)
        ADD  HL,DE
        EX   DE,HL
        LD   A,(NCOPYD+3)
        LD   HL,NXBUF
        CALL BCOPYIN
        JR   NCBACK
NCDONE:
        RET
CHUNK:
        LD   HL,(NCOPYD+6)
        LD   BC,NXBUFSZ
        PUSH HL
        OR   A
        SBC  HL,BC
        POP  HL
        RET  NC
        LD   B,H
        LD   C,L
        RET
BCOPYIN:
        CALL SETBANK
        PUSH BC
        LDIR
        POP  BC
        RET
NBCALL:
        CALL OWNCHK
        JR   NZ,NBERR
        LD   HL,(NARGHL)
        LD   A,H
        CP   $80
        JR   C,NBRNG
        CP   $C0
        JR   NC,NBRNG
        LD   A,(NFRDEP)
        CP   NDEPTH
        JR   NC,NBDEEP
        LD   E,A
        INC  A
        LD   (NFRDEP),A
        LD   D,$00
        LD   HL,NFRAMES
        ADD  HL,DE
        LD   A,(CURBANK)
        LD   (HL),A
        LD   A,B
        CALL SETBANK
        LD   HL,NBRET
        PUSH HL
        LD   HL,(NARGHL)
        PUSH HL
        LD   DE,(NARGDE)
        LD   A,(NARGA)
        RET
NBRET:
        PUSH AF
        PUSH HL
        LD   A,(NFRDEP)
        DEC  A
        LD   (NFRDEP),A
        LD   L,A
        LD   H,$00
        PUSH DE
        LD   DE,NFRAMES
        ADD  HL,DE
        POP  DE
        LD   A,(HL)
        CALL SETBANK
        POP  HL
        POP  AF
        SCF
        CCF
        RET
NBRNG:
        LD   A,NERANGE
        JR   NBERR
NBDEEP:
        LD   A,NEDEPTH
NBERR:
        SCF
        RET
NCOUT:
        LD   C,E
        LD   HL,BCONOUT
        JR   NCCLAS
NCIN:
        LD   HL,BCONIN
        JR   NCCLAS
NCST:
        LD   HL,BCONST
NCCLAS:
        LD   A,(CURBANK)
        PUSH AF
        XOR  A
        CALL SETBANK
        CALL JPHL
        LD   B,A
        POP  AF
        PUSH BC
        CALL SETBANK
        POP  BC
        XOR  A
        RET
JPHL:
        JP   (HL)
NFILE:
        LD   A,B
        CP   $29
        JR   NC,NFBAD
        LD   C,A
        LD   B,$00
        LD   HL,NFKIND
        ADD  HL,BC
        LD   A,(HL)
        LD   B,C
        OR   A
        JR   Z,NFBAD
        CP   $02
        JR   C,NFGO
        PUSH AF
        PUSH BC
        EX   DE,HL
        LD   BC,$0024
        CALL PTRCK
        EX   DE,HL
        POP  BC
        JR   NZ,NFPTR
        POP  AF
        CP   $03
        JR   C,NFGO
        PUSH AF
        PUSH BC
        LD   HL,(NARGHL)
        LD   BC,$0080
        CALL PTRCK
        POP  BC
        JR   NZ,NFPTR
        POP  AF
NFGO:
        LD   C,A
        LD   A,(CURBANK)
        PUSH AF
        PUSH BC
        PUSH DE
        XOR  A
        CALL SETBANK
        LD   A,C
        CP   $03
        JR   C,NFNOD
        LD   DE,(NARGHL)
        LD   C,$1A
        CALL BENTRY
NFNOD:
        POP  DE
        POP  BC
        LD   C,B
        CALL BENTRY
        LD   B,A
        POP  AF
        PUSH HL
        PUSH BC
        CALL SETBANK
        POP  BC
        POP  HL
        XOR  A
        RET
NFPTR:
        POP  AF
        LD   A,NEPTR
        OR   A
        RET
NFBAD:
        LD   A,NEFUNC
        OR   A
        RET
NFKIND:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$01,$02
        DB   $02,$03,$03,$02,$03,$03,$02,$02,$00,$01,$00,$00,$00,$00,$02,$00
        DB   $01,$03,$03,$02,$02,$00,$00,$00,$03
PTRCK:
        PUSH HL
        LD   A,H
        OR   A
        JR   Z,PTRBAD
        ADD  HL,BC
        JR   C,PTRBAD
        LD   A,H
        CP   $80
        JR   C,PTROK
        JR   NZ,PTRBAD
        LD   A,L
        OR   A
        JR   NZ,PTRBAD
PTROK:
        POP  HL
        XOR  A
        RET
PTRBAD:
        POP  HL
        OR   $01
        RET
NATRUN:
        LD   (NCOPYD),DE
        LD   C,$0F
        CALL BENTRY
        INC  A
        SCF
        RET  Z
        LD   DE,NXBUF
        LD   C,$1A
        CALL BENTRY
        LD   DE,(NCOPYD)
        LD   C,$14
        CALL BENTRY
        OR   A
        SCF
        RET  NZ
        LD   HL,NXBUF
        LD   DE,TNXSIG
        LD   B,$04
NRSIG:
        LD   A,(DE)
        CP   (HL)
        SCF
        RET  NZ
        INC  HL
        INC  DE
        DJNZ NRSIG
        LD   HL,($050A)
        LD   A,H
        CP   $01
        SCF
        RET  NZ
        LD   HL,($0504)
        LD   A,L
        OR   A
        SCF
        RET  NZ
        LD   DE,NAPBASE
        PUSH HL
        OR   A
        SBC  HL,DE
        POP  HL
        RET  C
        LD   DE,($0506)
        EX   DE,HL
        OR   A
        SBC  HL,DE
        EX   DE,HL
        RET  C
        LD   A,D
        OR   E
        SCF
        RET  Z
        LD   ($0506),DE
        LD   B,D
        LD   C,E
        PUSH HL
        ADD  HL,BC
        LD   BC,$007F
        ADD  HL,BC
        LD   A,L
        AND  $80
        LD   L,A
        LD   DE,NAPEND+1
        OR   A
        SBC  HL,DE
        POP  HL
        CCF
        RET  C
        LD   DE,NHDR
        PUSH HL
        LD   HL,NXBUF
        LD   BC,$0010
        LDIR
        POP  HL
NRLOAD:
        PUSH HL
        EX   DE,HL
        LD   C,$1A
        CALL BENTRY
        LD   DE,(NCOPYD)
        LD   C,$14
        CALL BENTRY
        POP  HL
        OR   A
        JR   NZ,NRDONE
        LD   DE,$0080
        ADD  HL,DE
        PUSH HL
        LD   DE,($0124)
        OR   A
        SBC  HL,DE
        LD   DE,($0126)
        OR   A
        SBC  HL,DE
        POP  HL
        JR   C,NRLOAD
NRDONE:
        LD   DE,DEFDMA
        LD   C,$1A
        CALL BENTRY
        DI
        LD   HL,$45ED
        LD   (NMIVEC),HL
        LD   DE,($0128)
        LD   HL,NKSTATE
        LD   B,$00
NRCLR:
        LD   (HL),$00
        INC  HL
        DJNZ NRCLR
        LD   HL,NGUARD
        LD   B,NGUARDN
NRGRD:
        LD   (HL),$A5
        INC  HL
        DJNZ NRGRD
        LD   A,$01
        LD   (OSMODE),A
        XOR  A
        CALL SETBANK
        LD   SP,NAPSTK
        LD   HL,NEXITR
        PUSH HL
        PUSH DE
        LD   HL,NABIVER
        LD   DE,DEFDMA
        XOR  A
        RET
NEXITR:
NEXIT:
        DI
        LD   SP,BOOTSTK
        XOR  A
        CALL SETBANK
        LD   HL,$0000
        LD   (NOWNED),HL
        LD   (OSMODE),A
        LD   HL,NGUARD
        LD   B,NGUARDN
NXG:
        LD   A,(HL)
        CP   $A5
        JR   NZ,NXBAD
        INC  HL
        DJNZ NXG
        JP   WBOOTR
NXBAD:
        LD   HL,NXGMSG
        CALL PUTS
        JP   WBOOTR
BANKLAT:
        DB   $00,$04,$0C,$14,$24,$34,$44,$54,$64,$74
TNXSIG:
        DB   "TNX1"
NXGMSG:
        DB   $0D,$0A
        DB   "Native stack guard damaged"
        DB   $0D,$0A,$00
WSCLRN:
        DW   $0BD5
CPMCLRN:
        DW   $0230
GUARDN:
        DB   $10
CODEEND:
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00
        DB   $00,$00,$00,$00
ABITAB:
        DB   "TNA"
        DB   $01,$00,NBANKS
        JP   NATSVC
        DW   VWID
