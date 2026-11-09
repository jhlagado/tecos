; Optional arithmetic layout/emission.
; Modules are native source templates,
; bound through the checked byte writer.

; HL=end of optional display prefix.
; Bind selected math groups and5D zero
; slots. Main regs/flags scratch. Calls
; never execute resident arithmetic.

MLAYOUT:

; selected math groups

  ld a,(MODMATH)
  or a           ; no expression prefix
  jp z,MLDONE
  and 1          ; binary error hooks
  jr z,MLLOAD

; bind division hook

  ld (NOUTDIV),hl
  ld de,11+NDIVLEN
  call MADD      ; checked layout extent

; bind overflow hook

  ld (NOUTOV),hl
  ld de,11+NOVLEN
  call MADD      ; checked layout extent

MLLOAD:

; bind checked loader

  ld (NOUTLOAD),hl
  ld de,AL_LEN   ; common checked load
  call MADD      ; checked layout extent

; selected math groups

  ld a,(MODMATH)
  and 2          ; unary dependency
  jr z,MLCORE

; bind unary helper

  ld (NOUTUNA),hl
  ld de,AU_LEN
  call MADD      ; checked layout extent

MLCORE:

; selected math groups

  ld a,(MODMATH)
  and 1          ; binary dependency
  jr z,MLFLOOR

; bind arithmetic core

  ld (NOUTCORE),hl
  ld de,AC_LEN
  call MADD      ; checked layout extent

; bind binary adapter

  ld (NOUTBIN),hl
  ld de,AB_LEN
  call MADD      ; checked layout extent

; bind core scratch

  ld (NOUTMW),hl
  ld de,24       ; distinct core work
  call MADD      ; checked layout extent

MLFLOOR:
  ld a,(MODMATH)
  and 8          ; exact floor closure
  jr z,MLCMP
  ld (NOUTFLO),hl
  ld de,IF_LEN   ; no scratch needed
  call MADD      ; checked floor extent

; Comparison, then the 16-bit
; conversions, Boolean logic and its
; four work bytes.

MLCMP:
  ld a,(MODMATH)
  and 16         ; relations used?
  jr z,MLLOGIC
  ld (NOUTCMP),hl
  ld de,CM_LEN
  call MADD      ; checked layout extent

MLLOGIC:
  ld a,(MODMATH)
  and 96         ; any 16-bit conversion
  jr z,MLFOR
  ld (NOUTI16),hl
  ld de,I6_LEN
  call MADD      ; checked layout extent
  ld a,(MODMATH)
  and 32         ; AND, OR or NOT used?
  jr z,MLFOR     ; plain conversions
  ld (NOUTLOG),hl
  ld de,LG_LEN
  call MADD      ; checked layout extent
  ld (NOUTLW),hl
  ld de,4        ; Boolean work
  call MADD      ; checked layout extent

; FOR and NEXT frames follow.

MLFOR:
  ld a,(MODMATH)
  and 128        ; FOR used?
  jr z,MLARR
  ld (NOUTFOR),hl
  ld de,FR_LEN
  call MADD      ; checked layout extent

; Arrays follow.

MLARR:
  ld a,(MODARR)  ; selection flag
  or a           ; arrays used?
  jr z,MLSTR
  ld (NOUTARR),hl
  ld de,AR_LEN
  call MADD      ; checked layout extent

; Strings follow.

MLSTR:
  ld a,(MODSTR)  ; selection flag
  or a           ; strings used?
  jr z,MLVAL
  ld (NOUTSTR),hl
  ld de,SR_LEN
  call MADD      ; checked layout extent

; VAL's parser and its work follow.

MLVAL:
  ld a,(MODVAL)  ; selection flag
  or a           ; VAL used?
  jr z,MLDATA
  ld (NOUTVAL),hl
  ld de,DV_LEN
  call MADD      ; checked layout extent
  ld (NOUTDVW),hl
  ld de,400      ; decimal work
  call MADD      ; checked layout extent

; READ's module follows.

MLDATA:
  ld a,(MODDATA)
  or a           ; READ used?
  jr z,MLIN
  ld (NOUTDT),hl
  ld de,DT_LEN
  call MADD      ; checked layout extent

; INPUT's module follows.

MLIN:
  ld a,(MODIN)   ; selection flag
  or a           ; INPUT used?
  jr z,MLFN
  ld (NOUTIN),hl
  ld de,IN_LEN
  call MADD      ; checked layout extent

; DEF FN's module follows.

MLFN:
  ld a,(MODFN)   ; selection flag
  or a           ; FN used?
  jr z,MLMF
  ld (NOUTFN),hl
  ld de,FN_LEN
  call MADD      ; checked layout extent

; The maths module follows.

MLMF:
  ld a,(MODMF)   ; selection flag
  or a           ; maths used?
  jr z,MLSLOTS
  ld (NOUTMF),hl
  ld de,MF_LEN
  call MADD      ; checked layout extent

MLSLOTS:

; bind tagged arena

  ld (NOUTEVL),hl
  push hl        ; retain slot base
  call MSLOTLEN  ; exact5D bytes in BC
  ld d,b
  ld e,c
  pop hl         ; restore source or
                 ; altHL
  call MADD      ; checked layout extent

MLDONE:

; bound application entry

  ld (NOUTAPP),hl
  ret

; Add admitted extent DE to HL. Reject
; wrap before using resulting addresses.
; Only HL/flags change; no IO.

MADD:
  add hl,de
  jp c,CAPACITY
  ret

; Return BC=5times frozen maximum value
; depth. Main registers/flags scratch.
; D derives from the counted parser,
; not an invented expression limit.

MSLOTLEN:

; frozen maximum depth

  ld a,(XPMAXALL)
  ld hl,FNACC    ; and DEF regions
  add a,(hl)
  jp c,CAPACITY
  ld l,a
  ld h,0         ; unsigned depth
  ld e,l
  ld d,h
  add hl,hl
  add hl,hl
  add hl,de      ; five-byte tagged
                 ; slots
  ld b,h
  ld c,l
  ret

; Emit selected arithmetic/source-error
; hooks and canonical zero work/slots.
; NDELTAS is reused only after each
; stream returns. Main regs scratch;
; live binder registers use NM_BYTE.

MPREF:

; selected math groups

  ld a,(MODMATH)
  or a
  ret z
  and 1          ; binary fatal hooks
  jr z,MPLOAD
  ld hl,NDIVMSG
  ld b,NDIVLEN
  ld a,$2A       ; load current BASIC
                 ; line
  ld de,RT_CTX   ; source-context line
                 ; word
  call NGENHED
  ld hl,NOVMSG
  ld b,NOVLEN
  ld a,$2A
  ld de,RT_CTX   ; source-context line
                 ; word
  call NGENHED

MPLOAD:
  call MDQTY     ; loader class0 hook

; current class0 delta

  ld (NDELTAS),hl
  ld hl,RL_AL    ; library module
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call LIBCOPY   ; selected bytes

; selected math groups

  ld a,(MODMATH)
  and 2          ; optional unary source
  jr z,MPCORE
  call MDLOAD    ; loader class delta

; current class0 delta

  ld (NDELTAS),hl
  call MDQTY     ; quantity class delta

; current class1 delta

  ld (NDELTAS+2),hl
  ld hl,RL_AU    ; library module
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call LIBCOPY   ; selected bytes

MPCORE:

; selected math groups

  ld a,(MODMATH)
  and 1
  jp z,MPFLOOR
  call MDCORE    ; core self class delta

; current class0 delta

  ld (NDELTAS),hl

; actual core work

  ld hl,(NOUTMW)
  ld de,CB_WORK  ; library scratch base
  call MDIFF     ; modular class delta

; current class1 delta

  ld (NDELTAS+2),hl

; actual division hook

  ld hl,(NOUTDIV)

; source division hook

  ld de,CB_DIV
  call MDIFF     ; modular class delta

; current class2 delta

  ld (NDELTAS+4),hl

; actual overflow hook

  ld hl,(NOUTOV)

; source overflow hook

  ld de,CB_OV
  call MDIFF     ; modular class delta

; current class3 delta

  ld (NDELTAS+6),hl
  ld hl,RL_AC    ; library module
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call LIBCOPY   ; selected bytes
  call MDLOAD    ; loader class delta

; current class0 delta

  ld (NDELTAS),hl
  call MDCORE    ; core self class delta

; current class1 delta

  ld (NDELTAS+2),hl
  call MDQTY     ; quantity class delta

; current class2 delta

  ld (NDELTAS+4),hl
  ld hl,RL_AB    ; library module
  ld iy,NDELTAS  ; admitted class
                 ; directory
  call LIBCOPY   ; selected bytes
  ld bc,24       ; no resident scratch
  call NMZERO

MPFLOOR:
  ld a,(MODMATH)
  and 8          ; optional INT source
  jr z,MPCMP
  ld hl,(NOUTFLO)
  ld de,CB_FLOOR
  call MDIFF     ; floor self delta
  ld (NDELTAS),hl
  call MDQTY     ; quantity fatal hook
  ld (NDELTAS+2),hl
  ld hl,RL_IF    ; floor module
  ld iy,NDELTAS
  call LIBCOPY   ; real checked writer

MPCMP:
  ld a,(MODMATH)
  and 16         ; relations used?
  jr z,MPLOGIC
  ld hl,(NOUTCMP)
  ld de,CB_CMP
  call MDIFF     ; comparison self delta
  ld (NDELTAS),hl
  call MDLOAD    ; loader class delta
  ld (NDELTAS+2),hl
  call MDQTY     ; quantity class delta
  ld (NDELTAS+4),hl
  ld hl,RL_CM    ; comparison module
  ld iy,NDELTAS
  call LIBCOPY

MPLOGIC:
  ld a,(MODMATH)
  and 96         ; any 16-bit conversion
  jr z,MPFOR
  call MDI16     ; conversion delta
  ld (NDELTAS),hl
  ld hl,(NOUTFLO)
  ld de,CB_FLOOR
  call MDIFF     ; floor class delta
  ld (NDELTAS+2),hl
  call MDQTY     ; quantity class delta
  ld (NDELTAS+4),hl
  ld hl,RL_I6    ; conversion module
  ld iy,NDELTAS
  call LIBCOPY
  ld a,(MODMATH)
  and 32         ; AND, OR or NOT used?
  jr z,MPFOR     ; conversions only
  ld hl,(NOUTLOG)
  ld de,CB_LOG
  call MDIFF     ; logic self delta
  ld (NDELTAS),hl
  call MDI16     ; conversion delta
  ld (NDELTAS+2),hl
  ld hl,(NOUTLW)
  ld de,CB_LWORK
  call MDIFF     ; work class delta
  ld (NDELTAS+4),hl
  call MDQTY     ; quantity class delta
  ld (NDELTAS+6),hl
  ld hl,RL_LG    ; Boolean module
  ld iy,NDELTAS
  call LIBCOPY
  ld bc,4        ; zeroed Boolean work
  call NMZERO

; The FOR module's classes: itself, the
; console, transfer and control
; templates, binary arithmetic, the
; comparison helper and conversions.

MPFOR:
  ld a,(MODMATH)
  and 128        ; FOR used?
  jr z,MPARR
  ld hl,(NOUTFOR)
  ld de,CB_FOR
  call MDIFF     ; FOR self delta
  ld (NDELTAS),hl

; Templates use their module deltas.

  ld hl,RTDELTA  ; console, transfer and
  ld de,NDELTAS+2
  ld bc,6        ; control, in order
  ldir
  ld hl,(NOUTBIN)
  ld de,CB_BIN
  call MDIFF     ; binary class delta
  ld (NDELTAS+8),hl
  ld hl,(NOUTCMP)
  ld de,CB_CMP
  call MDIFF     ; comparison delta
  ld (NDELTAS+10),hl
  call MDI16     ; conversion delta
  ld (NDELTAS+12),hl
  ld hl,RL_FR    ; FOR module
  ld iy,NDELTAS  ; seven classes
  call LIBCOPY

; The array module's classes: itself,
; the console and transfer templates
; and the conversions.

MPARR:
  ld a,(MODARR)  ; selection flag
  or a           ; arrays used?
  jr z,MPSTR
  ld hl,(NOUTARR)
  ld de,CB_ARR
  call MDIFF     ; array self delta
  ld (NDELTAS),hl
  ld hl,RTDELTA  ; console and transfer
  ld de,NDELTAS+2
  ld bc,4        ; in order
  ldir
  call MDI16     ; conversion delta
  ld (NDELTAS+6),hl
  ld hl,RL_AR    ; array module
  ld iy,NDELTAS  ; four classes
  call LIBCOPY

; The string module's classes: itself
; and the console and transfer.

MPSTR:
  ld a,(MODSTR)  ; selection flag
  or a           ; strings used?
  jr z,MPVAL
  ld hl,(NOUTSTR)
  ld de,CB_STR
  call MDIFF     ; string self delta
  ld (NDELTAS),hl
  ld hl,RTDELTA  ; console and transfer
  ld de,NDELTAS+2
  ld bc,4        ; in order
  ldir
  ld hl,RL_SR    ; string module
  ld iy,NDELTAS  ; three classes
  call LIBCOPY

; VAL's classes: itself, its work, the
; console and the transfer.

MPVAL:
  ld a,(MODVAL)  ; selection flag
  or a           ; VAL used?
  jr z,MPDATA
  ld hl,(NOUTVAL)
  ld de,CB_DEC
  call MDIFF     ; parser self delta
  ld (NDELTAS),hl
  ld hl,(NOUTDVW)
  ld de,CB_DWORK
  call MDIFF     ; work delta
  ld (NDELTAS+2),hl
  ld hl,RTDELTA  ; console and transfer
  ld de,NDELTAS+4
  ld bc,4        ; in order
  ldir
  ld hl,RL_DV    ; parser module
  ld iy,NDELTAS  ; four classes
  call LIBCOPY
  ld bc,400      ; zeroed work
  call NMZERO

; READ's classes: itself, the console
; and the transfer.

MPDATA:
  ld a,(MODDATA)
  or a           ; READ used?
  jr z,MPIN
  ld hl,(NOUTDT)
  ld de,CB_DT
  call MDIFF     ; module self delta
  ld (NDELTAS),hl
  ld hl,RTDELTA  ; console and transfer
  ld de,NDELTAS+2
  ld bc,4        ; in order
  ldir
  ld hl,RL_DT    ; READ module
  ld iy,NDELTAS  ; three classes
  call LIBCOPY

; INPUT's classes: itself, the console,
; the transfer, strings and VAL.

MPIN:
  ld a,(MODIN)   ; selection flag
  or a           ; INPUT used?
  jr z,MPFN
  ld hl,(NOUTIN)
  ld de,CB_IN
  call MDIFF     ; module self delta
  ld (NDELTAS),hl
  ld hl,RTDELTA  ; console and transfer
  ld de,NDELTAS+2
  ld bc,4        ; in order
  ldir
  ld hl,(NOUTSTR)
  ld de,CB_STR
  call MDIFF     ; string delta
  ld (NDELTAS+6),hl
  ld hl,(NOUTVAL)
  ld de,CB_DEC
  call MDIFF     ; parser delta
  ld (NDELTAS+8),hl
  ld hl,RL_IN    ; INPUT module
  ld iy,NDELTAS  ; five classes
  call LIBCOPY

; FN's classes: itself, the console and
; the transfer.

MPFN:
  ld a,(MODFN)   ; selection flag
  or a           ; FN used?
  jr z,MPMF
  ld hl,(NOUTFN)
  ld de,CB_FN
  call MDIFF     ; module self delta
  ld (NDELTAS),hl
  ld hl,RTDELTA  ; console and transfer
  ld de,NDELTAS+2
  ld bc,4        ; in order
  ldir
  ld hl,RL_FN    ; FN module
  ld iy,NDELTAS  ; three classes
  call LIBCOPY

; The maths module's classes: itself,
; the console, the transfer, binary
; arithmetic, the floor and the
; conversions.

MPMF:
  ld a,(MODMF)   ; selection flag
  or a           ; maths used?
  jr z,MPZERO
  ld hl,(NOUTMF)
  ld de,CB_MF
  call MDIFF     ; module self delta
  ld (NDELTAS),hl
  ld hl,RTDELTA  ; console and transfer
  ld de,NDELTAS+2
  ld bc,4        ; in order
  ldir
  ld hl,(NOUTBIN)
  ld de,CB_BIN
  call MDIFF     ; binary delta
  ld (NDELTAS+6),hl
  ld hl,(NOUTFLO)
  ld de,CB_FLOOR
  call MDIFF     ; floor delta
  ld (NDELTAS+8),hl
  call MDI16     ; conversion delta
  ld (NDELTAS+10),hl
  ld hl,RL_MF    ; maths module
  ld iy,NDELTAS  ; six classes
  call LIBCOPY

MPZERO:
  call MSLOTLEN
  call NMZERO    ; owned tagged slots
  call XPEMPTY   ; empty root frontier
  ld a,(MODSTR)  ; selection flag
  or a           ; strings used?
  jr z,MPJUMP

; Hand the collector its roots.

  ld a,$21       ; LD HL,string cells
  call EMIT
  ld de,(STRCELL0)
  call WORDOUT
  ld a,$11       ; LD DE,their bytes
  call EMIT
  ld de,(STRCLEN)
  call WORDOUT
  ld a,$01       ; LD BC,arena
  call EMIT
  ld de,(NOUTEVL)
  call WORDOUT
  ld a,$CD       ; CALL ST_INIT
  call EMIT
  ld hl,(NOUTSTR)
  ld de,SR_INIT  ; its offset
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT

MPJUMP:
  ld a,(MODDATA)
  or a           ; READ used?
  jr z,MPJMPAPP

; Link the DATA blocks.

  ld a,$21       ; LD HL,last block
  call EMIT
  ld de,(LASTDT)
  call WORDOUT
  ld a,$CD       ; CALL DT_INIT
  call EMIT
  ld hl,(NOUTDT)
  ld de,DT_INIT
  add hl,de      ; relocated entry
  ex de,hl
  call WORDOUT

MPJMPAPP:

; The entry runs this initialisation
; first, then control's boot if it is
; selected, then the application.

  ld a,$C3       ; JP next startup step
  call EMIT
  ld a,(MODCTRL)
  or a
  ld de,$0103    ; application entry
  jp z,WORDOUT
  ld de,CT_BOOT  ; control boot
  jp CTWORD

; Return loader binding delta in HL.
; Main DE/flags change; no allocation.

MDLOAD:

; actual loader base

  ld hl,(NOUTLOAD)
  ld de,CB_LOAD  ; library loader base
  jr MDIFF

; Return core binding delta in HL.
; Main DE/flags change; no allocation.

MDCORE:

; actual core base

  ld hl,(NOUTCORE)
  ld de,CB_CORE  ; library core base
  jr MDIFF

; Return the conversion module's delta
; in HL. Main DE/flags change.

MDI16:
  ld hl,(NOUTI16)
  ld de,CB_I16   ; library conversion
  jr MDIFF

; Return quantity-hook delta in HL.
; Main DE/flags change; no allocation.

MDQTY:

; actual quantity hook

  ld hl,(NOUTERR)
  ld de,CB_QTY   ; library quantity hook

; HL actual, DE source address. Return
; modular binding delta HL. AF scratch.

MDIFF:
  or a           ; clear compare borrow
  sbc hl,de
  ret
