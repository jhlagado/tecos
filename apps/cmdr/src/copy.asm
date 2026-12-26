; CMDR's verified copy of one file,
; included by cmdr.asm after its notes,
; whose table these continue. C and
; M copy each file of a batch here,
; to the other panel's volume under
; the same name. A name typed for it
; is used instead, for one file.
; Nothing is overwritten and the
; source is only read.
;
; CMDR checks both volumes, the user,
; the listed size, a name without ?,
; a writable destination and that
; neither NAME.EXT nor NAME.$$$ is
; there, hidden or not. A move also
; needs a writable source volume and
; file. CMDR writes NAME.$$$, closes and
; flushes it, compares every record
; and both ends with the source, then
; renames it and flushes again. A
; failure leaves any NAME.$$$ named
; on row 2, and Split name says the
; rename stopped part way.

  DB "Many mark",'s'+80h
  DB "Same fil",'e'+80h
  DB "Read-onl",'y'+80h
  DB "Exist",'s'+80h
  DB "Dir ful",'l'+80h
  DB "Disk ful",'l'+80h
  DB "Write fai",'l'+80h
  DB "Bad cop",'y'+80h
  DB "Split nam",'e'+80h
SaveMsg:  DB    "Save",'d'+80h
  DB "Copie",'d'+80h
  DB "Move",'d'+80h
  DB "Delete",'d'+80h
  DB "Rename",'d'+80h
  DB "Bad nam",'e'+80h
  DB "Too bi",'g'+80h
  DB "Panel ful",'l'+80h
  DB "File too larg",'e'+80h

NMANY     EQU   11
NSAMEF    EQU   12
NRO       EQU   13
NEXIST    EQU   14
NSKIP     EQU   $7F        ; never shown
NDIRF     EQU   15
NFULL     EQU   16
NWRIT     EQU   17
NBAD      EQU   18
NSPLIT    EQU   19
NCOPY     EQU   21         ; plus Op
NMOVED    EQU   22
NDELD     EQU   23
NRENAM    EQU   24
NBADN     EQU   25
NBIG      EQU   26

; Records the buffer at WsEnd must
; hold: the copy's chunks and later
; the other panel's marked names.

NEED      EQU   (CAP+1)*11/128+1

; A copy or a move starts at once, NC.
; Delete asks first: its file or count
; and the first one, and its volume.

ask:
  ld a,(Op)
  xor 2
  ret nz         ; not a delete
  call verb
  call what
  call one
  ld de,Scr+40
  ld hl,DelOneTx
  jr z,.count    ; one file
  ld hl,FirstTx

.count:
  push af
  call text
  pop af
  call nz,srcAt

; Row 1 names IX's volume and row 3 the
; keys. IX: the active panel after.
; Enter or Y confirms. N or Esc: CY
; with the key in A. A is Y but for a
; delete, and sets (All).

yesNo:
  ld de,Scr+20
  call volTag
  call act
  ld hl,EntTx
  ld de,Scr+60
  call text

.key:
  call shwKey
  call upper
  cp CR
  ret z
  cp 'Y'
  ret z          ; NC
  cp 'A'
  jr nz,.not
  ld a,(Op)
  sub 2
  jr z,.key      ; not for a delete
  ld (All),a
  or a           ; NC
  ret

.not:
  cp ESC
  jr z,.no
  cp 'N'
  jr nz,.key

.no:
  scf
  ret

; Clear Scr but for the operation's
; verb. DE: the cell for its file.

verb:
  call clrScr
  ld a,(Op)
  ld hl,Verbs
  call textA
  inc de
  ret

; DNm is on the other panel's volume:
; ask before replacing it, or not after
; an A. NC for Y or A. CY: A is NSKIP
; for N, which keeps the file and goes
; on, NCANC for Escape. Keys typed
; before the question are dropped.

askRep:
  ld a,(All)
  or a
  ret nz         ; NC
  ld hl,ReplTx
  call title     ; Replace
  ld hl,DNm
  call nameAt
  ld de,Scr+40   ; batch choices
  ld hl,AllTx
  call text

.drop:
  call poll
  jr nz,.drop
  call other
  call yesNo     ; IX active again
  ret nc
  cp ESC
  ld a,NCANC
  jr z,.stop
  ld a,NSKIP

.stop:
  scf
  ret

; At DE "on", then IX's drive and
; label.

volTag:
  ld hl,OnTx
  call text
  ld a,SPACE
  push ix
  pop hl
  jp volName

; At DE the name of (Src) or, for more
; than one, the count and files.

what:
  call one
  jp z,srcAt
  ld hl,(Total)
  call numL
  ld hl,Files
  jp text

; HL in decimal at DE, left past it.

numL:
  push de
  ld de,NumTx+5
  ld c,0
  call putNum
  ld hl,NumTx+4
  set 7,(hl)     ; its last digit
  ex de,hl
  pop de
  jp text

; Z when (Total) is one file.

one:
  ld hl,(Total)
  dec hl
  ld a,h
  or l
  ret

; Copy (Src) of the active panel to
; the other one. A: the note. From
; the make on, a failure closes what
; it can, names what is left and
; reads the other panel again.

copy:
  call user      ; and the DMA
  call roomy
  ret c          ; too little
  call other
  ld a,(ix+PDRV)
  ld (Dd),a
  call ident
  jp nz,.gone
  call wrOK
  ret c          ; read-only
  call act
  ld a,(ix+PDRV)
  ld (Sd),a
  call ident
  jp nz,.gone
  ld a,(Op)
  or a
  jr z,.vol      ; a copy only reads
  call wrOK
  ret c          ; the source's too

.vol:
  call oneVol
  jr nz,.src     ; two volumes
  ld a,(Op)
  or a
  ld a,NSAMEF
  ret nz         ; a move: F2 renames

; The file as listed: its name, then
; its size from the BDOS. On one
; volume, or for a chord, DNm is set.

.src:
  push af        ; Z: one volume
  call srcNm     ; HL: its end record
  pop af
  push hl
  jr z,.alt
  call mods
  jr nz,.alt     ; a name typed
  ld hl,Nm
  ld de,DNm
  rst name11    ; the same name

.alt:
  ld hl,Tmp
  ld de,Dollar
  ld bc,DNm
  call altOf     ; NAME.$$$ or $$0
  call wild
  call nc,srcOpen
  pop hl
  ret c          ; A: its note
  ld a,(Op)
  or a
  jr z,.size
  call roFile
  ret c

.size:
  call sizeAt
  ret c          ; A: its note

; Neither name on the destination, in
; any extent, SYS or not.

  xor a
  ld (Repl),a
  ld hl,DNm
  call absent
  jr nc,.tmp
  cp NEXIST
  scf
  ret nz         ; a failed search
  call oneVol
  ld a,NEXIST
  ret z          ; no Replace on one
  ld a,b
  rrca
  rrca
  rrca           ; 32 bytes an entry
  add a,LOW(DEFDMA+9)
  ld l,a
  ld h,0
  ld a,(hl)
  rla            ; T1: a read-only file
  ld a,NRO
  ret c
  call askRep
  ret c          ; N or Escape
  ld a,1
  ld (Repl),a    ; Y: after the copy
  call draw      ; the panels again
  call step

; Both volumes may have changed while
; the question waited.

  call other
  call ident
  push af
  call act
  pop af
  jr nz,.gone
  call ident
  jr nz,.gone

.tmp:
  call absTmp
  ret c
  jr tryMk

.gone:
  ld a,NGONE
  ret
