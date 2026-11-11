; The expression compiler: the callbacks
; XPPARSE calls to emit code, and the
; PRINT and LET forms that use them.
; Generated code holds every value in a
; five-byte slot of the arena at
; NOUTEVL, never on the CPU stack: a tag
; byte, 0 for a number and 1 for a
; string, then a four-byte payload, an
; f32 value or a string's three-byte
; descriptor. Value n of a parse is in
; slot n, and XPTYPES holds each slot's
; type at compile time. A DEF body's
; slots are a region of their own, from
; slot XPSBASE.

; At run time evalTop, word 8 of the
; runtime context, points just past the
; last live slot. The string collector
; keeps the strings in the slots below
; it, so a slot is tagged and evalTop
; moved only once its payload is
; written.

; Code goes out through EMIT, WORDOUT,
; EMITS, LDHLW and EMITW (RST 1, 2, 3, 5
; and 6). Each advances POS, and a full
; record is written through the BDOS,
; which may change IX, IY and the
; alternates. So every callback starts
; with XSAVE and leaves through XPCBRET,
; which restore them for the parser.

; A callback returns status A: 0 for
; success, 2 for a form not implemented
; and 4 for a literal out of range. A
; type mismatch is TYPERR, a full layout
; CAPACITY and a module first needed
; after pass 1 CHANGED, each jumped to
; at once.

; Select the 16-bit conversions and the
; floor they use, as XPSELECT does.

SELCV:
  ld a,64+8      ; conversions, floor
  jr XPSELECT

; Select the runtime modules in mask A,
; MODMATH's bits: 1 arithmetic, 2 unary,
; 4 the loader and slots, 8 floor, 16
; compare, 32 logic and 64 the 16-bit
; conversions. Pass 1 adds them. Later
; passes have a fixed layout, so a new
; one is CHANGED. A, B, C and F change.

XPSELECT:
  ld b,a         ; the request
  ld a,(MODMATH)
  ld c,a
  or b           ; add it
  cp c           ; nothing new?
  ret z
  ld c,a         ; the new mask
  ld a,(PASS)
  cp 1           ; pass 1?
  jp nz,CHANGED  ; no: too late
  ld a,c
  ld (MODMATH),a
  ret

; Return NZ when the next byte at HL,
; after spaces, is a binary operator or
; relation sign, + to <, \\, XOR or MOD,
; so a simple
; form must go to the parser, and Z
; otherwise. HL moves past the spaces.
; A changes.

XPHASOP:
  rst $20        ; A = the next byte
  cp $5C         ; the \ operator
  jr z,XPISOP
  cp $DC         ; XOR
  jr z,XPISOP
  cp $DD         ; MOD
  jr z,XPISOP
  cp $AA         ; below +
  jr c,XPNOOP
  cp $B4         ; above <
  jr nc,XPNOOP

XPISOP:
  ld a,1         ; NZ: an operator
  or a
  ret

XPNOOP:
  xor a          ; Z: none
  ret

; Compile the expression at XPSOURCE, up
; to the zero that ends the line. Return
; the parser's status A, but not in the
; flags, HL and B at the tail, DE at
; slot 0's payload, which holds the
; result, and its type in XPRTYPE. A DEF
; body, in FNMODE, records its peak in
; FNPEAK. Otherwise pass 1 reserves the
; peak in XPMAXALL, and a later pass
; needing more is CHANGED. Main
; registers change.

XPRUN:
  ld hl,(XPSOURCE)
  push hl        ; the start
  ld b,0         ; its length

XPCOUNTL:
  ld a,(hl)
  or a           ; the line's end?
  jr z,XPSTART
  inc hl
  inc b          ; one more byte
  jr XPCOUNTL

XPSTART:
  pop hl         ; the start
  push bc        ; B = the length
  push hl
  ld a,4         ; the slots
  call XPSELECT
  call SETGO     ; it raises errors

; The main parse frees every slot first.
; A DEF body keeps the caller's.

  ld a,(FNMODE)  ; inside a DEF body?
  or a
  call z,XPEMPTY
  pop hl
  pop bc         ; HL, B = the span
  call XPPARSE   ; A = the status
  ld (XPCALLST),a
  ld (XPTAIL),hl
  ld a,b
  ld (XPREST),a  ; the tail
  ld a,(FNMODE)
  or a           ; a DEF body?
  jr z,XPRMAIN
  ld a,c         ; its own peak
  ld (FNPEAK),a
  jr XPRREADY

XPRMAIN:
  ld a,(XPMAXALL)
  cp c           ; peak reserved?
  jr nc,XPRREADY
  ld a,(PASS)
  cp 1           ; pass 1?
  jp nz,CHANGED  ; no: too late
  ld a,c         ; the new peak
  ld (XPMAXALL),a

; Slot 0 holds the result, in a DEF body
; the first of its region.

XPRREADY:
  ld a,(XPTYPES)
  ld (XPRTYPE),a
  xor a          ; slot 0
  call XPSLOT    ; DE = its payload
  ld hl,(XPTAIL)
  ld a,(XPREST)  ; the tail
  ld b,a
  ld a,(XPCALLST)
  ret

; PRINT of an expression, entered by JP
; from PRINT's dispatch with the item at
; XPSOURCE. Emit the display of its
; value, a number's through NGENDISP and
; a string's through RT_PRINT, then free
; the slots and go on through PRINTEND
; at the tail. A parser failure is its
; error, through XPSTAT. Main registers
; change.

EXPRPNT:
  call XPRUN     ; compile it
  call XPSTAT    ; its errors
  push hl        ; the tail
  ld a,(XPRTYPE)
  or a           ; a string?
  jr nz,EXPRPST
  call NGENDISP  ; show the number

EXPRPEND:
  call XPEMPTY   ; free the slots
  pop hl         ; the tail
  jp PRINTEND

; Print the string whose descriptor is
; in slot DE: the length, then the
; address of its bytes.

EXPRPST:
  ld a,$2A       ; LD HL,(slot+1)
  rst $08
  inc de         ; the address field
  rst $10
  dec de         ; the length byte
  ld a,$3A       ; LD A,(slot)
  rst $30

; LD B,A then CALL RT_PRINT, which
; prints B bytes from HL.

  rst $18
  DB 2,$47,$CD
  ld de,RT_PRINT
  call RTWORD    ; with the console
  jr EXPRPEND

; LET of a value that needs the parser,
; entered by JP from TRYLET with the
; target's cell in TARGCELL, its kind in
; TARGTYPE and the value at XPSOURCE.
; The callbacks reuse TARGCELL, so the
; cell is kept in XPTARGET. A string's
; descriptor or a number's four bytes
; are copied to the cell, and an integer
; target goes to EXPRINT. A kind
; mismatch is TYPERR and anything after
; the value SLICE. Then free the slots
; and go on to the next statement. Main
; registers change.

EXPRLET:
  ld hl,(TARGCELL)
  ld (XPTARGET),hl
  call XPRUN     ; compile it
  call XPSTAT    ; its errors

; The result's slot.

  ld (SRCCELL),de
  call VBOUND    ; nothing after it
  ld a,(XPRTYPE)
  ld c,a         ; the value's type
  ld a,(TARGTYPE)
  cp 2           ; a string target
  ld a,1         ; wants type 1
  jr z,EXLTYPE
  xor a          ; a number wants 0

EXLTYPE:
  cp c
  jp nz,TYPERR   ; the types differ
  or a           ; a string?
  jr z,EXLNUM
  push hl        ; for XPEMPNX
  ld de,(SRCCELL)
  rst $28        ; LD HL,slot
  ld de,(XPTARGET)
  ld (XPVALADR),de
  call XPCOPY3   ; LD DE,cell: LDIR
  jp XPEMPNX     ; next statement

EXLNUM:
  ld a,(TARGTYPE)
  cp 1           ; an integer target?
  jp z,EXPRINT
  or a           ; only 0 is left
  jp nz,TYPERR

; NCOPYVAL copies SRCCELL to TARGCELL,
; which the callbacks changed.

  push hl        ; the tail
  ld hl,(XPTARGET)
  ld (TARGCELL),hl
  pop hl
  call NCOPYVAL  ; the four bytes
  push hl        ; for XPEMPNX
  jp XPEMPNX     ; next statement

; The parser's value callback, with HL
; and B at a number, string literal,
; variable, INKEY$, ERR, ERL, or an
; array or FN name. Emit code that puts
; it in the next free slot, at XPDEPTH,
; and publish it, then return status 0
; with HL and B after it. An array or FN
; returns status 5, its cell in XPARCEL,
; its marker in XPAMARK and HL and B at
; its bracket. A bad FN is 1, a literal
; out of range 4 and any other form 2.

XPATOM:
  call XSAVE     ; the callback ABI
  ld a,(hl)
  cp 34          ; a string literal
  jp z,XPASTR
  cp $A5         ; FN
  jp z,XPAFN
  cp $CD         ; INKEY$
  jp z,XPAKEY
  cp $D3         ; ERR
  jp z,XPAERR
  cp $D4         ; ERL
  jp z,XPAERL
  cp $D9         ; REG
  jp z,XPAREG

  call NLMARK    ; a numeric literal?
  cp 1           ; out of range
  jp z,XPATOMOV
  cp 2           ; not a literal
  jr z,XPANAME

; A literal: store its f32 value in the
; slot.

  ld (XPTAIL),hl
  ld a,b
  ld (XPREST),a  ; the tail
  call XPDVAL    ; DE = the free slot
  ld (TARGCELL),de
  call NGENVAL   ; store the value
  call XPPUBL    ; publish it
  jr XPATOMOK

; A name. An integer is read through the
; 16-bit conversions, so they are
; selected first.

XPANAME:
  call VPARG     ; inside VARPTR(?
  jp z,XPAVAR
  call NAMEKEY   ; A = its kind
  jp c,XPAUNSUP  ; not a name
  ld (XPAKIND),a
  ld a,(hl)
  cp '('         ; an array element
  jp z,XPAOPEN
  ld a,(XPAKIND)
  cp 1           ; an integer?
  jr nz,XPANUM
  call SELCV     ; its conversions
  ld a,1         ; SELCV took A
  jr XPACELL

XPANUM:
  or a           ; a number?
  jp nz,XPASVAR  ; no: a string

XPACELL:
  call VCELL     ; DE = its cell
  ld (SRCCELL),de
  call XPATAIL   ; the tail after it
  call XPDVAL    ; DE = the free slot
  ld a,(XPAKIND)
  or a           ; an integer?
  jp nz,XPAINT

; An f32 variable: LD HL,cell, then CALL
; the loader, which refuses an invalid
; value and returns it in HL and DE, and
; store both words in the slot.

  ld a,$21       ; LD HL,cell
  rst $08
  ld de,(SRCCELL)
  rst $10        ; the cell
  ld a,$CD       ; CALL the loader
  rst $08
  ld de,(NOUTLOAD)
  rst $10        ; its address
  ld a,$22       ; LD (slot),HL
  rst $08
  ld de,(XPVALADR)
  rst $10        ; the low word

; EX DE,HL, then LD (slot+2),HL for the
; high word.

  rst $18
  DB 2,$EB,$22
  inc de
  inc de         ; slot+2
  rst $10

XPAPUB:
  call XPPUBL    ; publish a number
  jr XPATOMOK

XPAPUBT:
  call XPPUBT    ; publish type A

XPATOMOK:
  ld hl,(XPTAIL)
  ld a,(XPREST)  ; the tail
  ld b,a
  jp XPCBOK      ; success

; A string literal: store its
; descriptor in the slot, then publish
; it as a string.

XPASTR:
  call QLIT      ; HL after the literal
  call XPATAIL   ; its tail
  call XPDVAL    ; DE = the free slot
  ld (TARGCELL),de
  call GENSTORE  ; descriptor and bytes
  ld a,1         ; a string
  jr XPAPUBT

; INKEY$: ST_KEY puts the key pressed,
; or "", in the slot. A DEF body may not
; allocate strings, so there it is
; status 2.

XPAKEY:
  ld a,(FNMODE)
  or a           ; in a DEF body?
  jp nz,XPAUNSUP
  inc hl         ; past the token
  call XPATAIL
  call XPDVAL    ; DE = the free slot
  ld a,1         ; strings selected
  ld (MODSTR),a
  call LDDEW     ; LD DE,slot
  ld hl,(NOUTSTR)
  ld de,SR_KEY
  call CALLREL   ; CALL ST_KEY
  ld a,1         ; a string
  jr XPAPUBT

; ERR and ERL: the transfer module's
; entry puts the last trapped error's
; number or line in the slot as an f32
; value.

XPAERR:
  ld de,GOERRF   ; the number
  jr XPAERX

XPAERL:
  ld de,GOERLF   ; the line

XPAERX:
  push de        ; the entry
  inc hl         ; past the token
  call XPATAIL
  call SETGO     ; the transfer module
  call XPDVAL    ; DE = the free slot
  call LDDEW     ; LD DE,slot
  ld a,$CD       ; CALL the entry
  rst $08
  pop de
  call GOWORD    ; relocated with it
  xor a          ; a number
  jp XPAPUBT

; A string variable: copy its three-byte
; descriptor into the slot.

XPASVAR:
  ld a,2         ; a string
  call VCELL     ; DE = its cell
  ld (SRCCELL),de
  call XPATAIL   ; the tail after it
  call XPDVAL    ; DE = the free slot
  ld de,(SRCCELL)
  rst $28        ; LD HL,cell
  call XPCOPY3   ; LD DE,slot: LDIR
  ld a,1         ; a string
  jp XPAPUBT

; Emit LD DE,n, with n the address in
; XPVALADR, then LD BC,3 and LDIR, which
; copy a descriptor from HL to it. Main
; registers change.

XPCOPY3:
  ld de,(XPVALADR)
  call LDDEW     ; LD DE,n

; LD BC,3, a descriptor's length.

  rst $18
  DB 2,$01,3     ; LD BC, low byte 3
  xor a          ; high byte 0
  rst $08
  ld a,$ED       ; LDIR
  rst $08
  ld a,$B0
  jp EMIT        ; its second byte

; An array name: return status 5 with
; its cell in XPARCEL, marker F0h in
; XPAMARK and HL and B at its bracket,
; for the parser to push.

XPAOPEN:
  ld a,$F0       ; an array's marker
  ld (XPAMARK),a
  ld a,(XPAKIND)
  call ACELL     ; DE = the array's cell
  ld (XPARCEL),de

XPAOPEN2:
  call XPATAIL   ; the tail at (
  ld hl,(XPTAIL)
  ld a,(XPREST)
  ld b,a         ; HL, B at it
  ld a,5         ; it opens
  jp XPCBRET

; FN name( opens as an array does, with
; the function's cell and marker F2h. A
; string name, or no bracket, is
; SYNTAX.

XPAFN:
  inc hl         ; past FN
  rst $20        ; spaces may follow
  call NAMEKEY   ; the function's name
  jr c,XPAFNBAD
  cp 2           ; numeric only
  jr nc,XPAFNBAD
  ld a,(hl)
  cp '('         ; its argument
  jr nz,XPAFNBAD
  call FCELL     ; DE = its cell
  ld (XPARCEL),de
  ld a,$F2       ; FN's marker
  ld (XPAMARK),a
  jr XPAOPEN2

XPAFNBAD:
  ld a,1         ; SYNTAX
  jp XPCBRET

; Record the tail at HL in XPTAIL, and
; in XPREST its count of bytes left,
; from the parser's cursor at this
; value. A tail outside the span is
; CAPACITY. B survives; A, C, DE and HL
; change.

XPATAIL:
  ld (XPTAIL),hl
  ld de,(XPINPUT)
  or a
  sbc hl,de      ; bytes consumed
  ld a,h
  or a           ; over 255?
  jp nz,CAPACITY
  ld c,l
  ld a,(XPLEFT)  ; the span left
  sub c
  jp c,CAPACITY  ; past its end
  ld (XPREST),a  ; the tail's count
  ret

XPATOMOV:
  ld a,4         ; out of range
  jp XPCBRET

XPAUNSUP:
  ld a,2         ; not implemented
  jp XPCBRET

; The parser's operation callback, for
; operator A, with XPDEPTH already
; lowered for a binary one. Emit the
; operation on the top slots: the result
; replaces the left, or only, operand,
; and a binary one then frees the right
; slot. Numbers take every operator, and
; strings + and the relations, which
; give a number. Return status A, 2 for
; a form not implemented. A type
; mismatch is TYPERR.

XPREDUCE:
  ld (XPGOP),a   ; the operator
  call XSAVE     ; the callback ABI
  ld a,(XPDEPTH)
  dec a          ; left or only one
  call XPTYGET
  ld c,a         ; its type
  ld a,(XPGOP)
  call XPUNOP    ; unary?
  jr nz,XPRBIN
  ld a,c
  or a           ; numbers only
  jp nz,TYPERR
  jr XPRDISP

XPRBIN:
  ld a,(XPDEPTH)
  call XPTYGET   ; the right one's
  cp c           ; the same?
  jp nz,TYPERR
  or a           ; two numbers?
  jr z,XPRDISP
  ld a,(XPGOP)
  cp $AA         ; + joins strings
  jp z,XPRCAT
  cp $E1         ; relations compare
  jp nc,XPRSCMP
  jp TYPERR      ; nothing else does

XPRDISP:
  ld a,(XPGOP)
  cp $BA         ; below SQR
  jr c,XPRDSP1
  cp $C2         ; SQR to ATN
  jp c,XPRMATH

XPRDSP1:
  cp $B5         ; INT
  jp z,XPRFLOOR
  cp $B4         ; SGN
  jr z,XPRNEG
  cp $B6         ; ABS
  jr z,XPRNEG
  cp $D0         ; unary minus
  jr z,XPRNEG
  cp $E1         ; a relation
  jp nc,XPRREL
  cp $A8         ; NOT
  jp z,XPRNOT
  cp 175         ; AND, AFh
  jp z,XPRLOG
  cp $B0         ; OR
  jp z,XPRLOG
  cp $DC         ; XOR
  jp z,XPRLOG
  cp $5C         ; the \ operator
  jp z,XPRIDM
  cp $DD         ; MOD
  jp z,XPRIDM

; + - * and / are left, and ^. The
; parser gives no other operator.

  cp $AA         ; below +
  jp c,XPAUNSUP
  cp $AE         ; ^
  jp z,XPRPOW
  jp nc,XPAUNSUP

; LD HL,left, LD DE,right and LD A,n,
; n 0 to 3 for + - * /, then CALL the
; binary helper.

  ld a,1         ; arithmetic
  call XPSELECT
  call XPPAIR    ; LD HL,l: LD DE,r
  ld a,$3E       ; LD A,n
  rst $08
  ld a,(XPGOP)
  sub $AA        ; n
  rst $08
  ld a,$CD       ; CALL the helper
  rst $08
  ld de,(NOUTBIN)
  rst $10
  jp XPSETOK     ; free the right slot

; Minus, ABS and SGN: LD HL,slot and LD
; A,n, then CALL the unary helper, with
; n 0 for minus, 1 ABS and 2 SGN.

XPRNEG:
  ld a,2         ; unary
  call XPSELECT
  ld a,(XPDEPTH)
  dec a          ; the operand
  call XPSLOT
  rst $28        ; LD HL,slot
  ld a,$3E       ; LD A,n
  rst $08
  ld a,(XPGOP)
  cp $B4         ; SGN is 2
  ld a,2
  jr z,XPRUNID
  ld a,(XPGOP)
  cp $B6         ; ABS is 1
  ld a,1
  jr z,XPRUNID
  xor a          ; minus is 0

XPRUNID:
  rst $08        ; n
  ld a,$CD       ; CALL the helper
  rst $08
  ld de,(NOUTUNA)
  rst $10
  jp XPCBOK      ; the depth stays

; INT: CALL the floor helper on the
; slot, in place.

XPRFLOOR:
  ld a,8         ; the floor
  call XPSELECT
  ld a,(XPDEPTH)
  dec a          ; the operand
  call XPSLOT
  rst $28        ; LD HL,slot
  ld a,$CD       ; CALL the floor
  ld de,(NOUTFLO)
  rst $30
  jp XPCBOK      ; the depth stays

; A relation compares the two top values
; and leaves -1 or 0 in the left one;
; AND and OR combine them as signed
; 16-bit integers. Both release the
; right value as binary arithmetic does.

XPRREL:
  ld a,16        ; comparison
  call XPSELECT
  ld a,(XPGOP)
  and 7          ; the relation mask
  ld hl,(NOUTCMP)
  jr XPRPAIR

XPRLOG:
  ld a,32+8      ; logic and floor
  call XPSELECT
  ld a,(XPGOP)
  ld b,1         ; AND is 1
  cp 175
  jr z,XPRLOGOP
  inc b          ; OR is 2
  cp $B0
  jr z,XPRLOGOP
  inc b          ; XOR is 3

XPRLOGOP:
  ld a,b
  ld hl,(NOUTLOG)

XPRPAIR:
  ld (XPHELP),hl
  ld (XPHSEL),a  ; its selector
  call XPPAIR    ; left and right
  call XPRCALL   ; LD A,n: CALL it
  jp XPSETOK     ; free the right slot

; Join two strings, or compare them
; into a number. Both leave the result
; in the left slot and release the
; right one. A DEF body may not allocate
; strings, so a join there is status 2.

XPRCAT:
  ld a,(FNMODE)
  or a           ; a DEF body?
  ld a,2         ; not implemented
  jp nz,XPCBRET
  xor a          ; no relation mask
  ld de,SR_CAT   ; ST_CAT's offset
  jr XPRSTR

XPRSCMP:
  and 7          ; the relation mask
  ld de,SR_CMP   ; ST_CMP's offset

XPRSTR:
  ld (XPHSEL),a  ; the selector
  ld hl,(NOUTSTR)
  add hl,de      ; relocated entry
  ld (XPHELP),hl
  ld a,1         ; strings selected
  ld (MODSTR),a
  ld (MODGO),a   ; errors use transfer
  call XPPAIR    ; left and right
  call XPRCALL   ; LD A,n: CALL it
  ld a,(XPGOP)
  cp $AA         ; a join stays string
  ld a,1
  jr z,XPRSTY
  xor a          ; a comparison is f32

XPRSTY:
  call XPTYSET   ; the result's type
  jp XPSETOK     ; free the right slot

; SQR to ATN on the top value, and x^y
; on the top two, through the maths
; module.

XPRMATH:
  sub $BA        ; n, SQR 0 to ATN 7
  ld (XPHSEL),a
  call MFUSE
  ld a,(XPDEPTH)
  dec a          ; the argument
  call XPSLOT
  rst $28        ; LD HL,slot
  ld de,MF_ENT
  call MFCALLA   ; LD A,n: CALL MF_FN
  jp XPCBOK      ; the depth stays

XPRPOW:
  call MFUSE     ; the maths module
  call XPPAIR    ; left and right
  ld hl,(NOUTMF)
  ld de,MF_PWR
  call CALLREL   ; CALL MF_POW
  jp XPSETOK     ; free the right slot

; Select the maths module and the
; arithmetic, floor and conversions it
; uses. A, B, C and F change.

MFUSE:
  ld a,1
  ld (MODMF),a   ; the maths module
  ld (MODGO),a   ; errors use transfer
  ld a,1+8+64    ; arithmetic, floor
  jp XPSELECT    ; and conversions

; Emit LD A,XPHSEL then CALL the maths
; entry at offset DE.

MFCALLA:
  ld a,$3E       ; LD A,function
  rst $08
  ld a,(XPHSEL)
  rst $08
  ld hl,(NOUTMF)
  jp CALLREL     ; relocated entry

; Return Z when operator A is unary:
; minus, NOT, SGN, INT, ABS or SQR to
; ATN. A survives a Z return and is FFh
; after NZ.

XPUNOP:
  cp $D0         ; minus
  ret z
  cp $A8         ; NOT
  ret z
  call ISUNFN    ; a function?
  jr nc,XPUNO
  cp a           ; Z: a function
  ret

XPUNO:
  or $FF         ; NZ: binary
  ret

; Record type A for the slot XPSLOT last
; named, by its index in this parse. A
; survives; HL and DE change.

XPTYSET:
  ld hl,XPTYPES
  ld de,(XPLASTI)
  add hl,de      ; its type byte
  ld (hl),a
  ret

; Return in A the type of slot A, 0 for
; a number and 1 for a string. HL and
; DE change.

XPTYGET:
  ld hl,XPTYPES
  ld e,a
  ld d,0         ; slot index
  add hl,de      ; its type byte
  ld a,(hl)
  ret

; NOT: CALL the logic helper, selector
; 0, on the top value, in place.

XPRNOT:
  ld a,32+8      ; logic and floor
  call XPSELECT
  xor a          ; NOT is 0
  ld (XPHSEL),a  ; the selector
  ld hl,(NOUTLOG)
  ld (XPHELP),hl
  ld a,(XPDEPTH)
  dec a          ; the operand
  call XPSLOT
  rst $28        ; LD HL,slot
  call XPRCALL   ; LD A,0: CALL it
  jr XPCBOK      ; the depth stays

; Emit LD A,XPHSEL then CALL XPHELP.
; Main registers change.

XPRCALL:
  ld a,$3E       ; LD A,n
  rst $08
  ld a,(XPHSEL)  ; n
  rst $08
  ld a,$CD       ; CALL the helper
  rst $08
  ld de,(XPHELP)
  jp WORDOUT     ; its address

; The callbacks' exits. XPSETOK first
; moves evalTop past the slot at
; XPVALADR, freeing any above it. XPCBOK
; returns success and XPCBRET status A.
; Each restores what XSAVE saved, with
; the stack as XSAVE left it, and
; returns to the parser.

XPSETOK:
  call XPSETTOP

XPCBOK:
  xor a          ; success

XPCBRET:
  ex af,af'      ; keep the status
  pop af         ; the saved AF'
  ex af,af'      ; back in place
  exx
  pop hl         ; HL'
  pop de         ; DE'
  pop bc         ; BC'
  exx
  pop iy         ; the caller's IY
  pop ix         ; and IX
  ret

; DE = the payload of slot A of this
; parse, at NOUTEVL+5*(XPSBASE+A)+1,
; with XPLASTI = A for XPTYSET. A slot
; past 255 or the top of memory is
; CAPACITY. BC survives; AF, DE and HL
; change.

XPSLOT:
  ld l,a
  ld h,0         ; HL = the index
  ld (XPLASTI),hl
  ld a,(XPSBASE)
  add a,l        ; a DEF body's region
  ld l,a
  jp c,CAPACITY  ; past slot 255
  ld e,l
  ld d,h         ; DE = the index
  add hl,hl
  add hl,hl      ; times 4
  add hl,de      ; times 5
  ld de,(NOUTEVL)
  call MADD      ; the slot's tag
  inc hl         ; its payload
  ex de,hl       ; DE = the payload
  ret

; DE = the payload of the next free
; slot, at XPDEPTH, where a new value
; goes, also kept in XPVALADR. XPSLOTV
; does the same for slot A. BC survives.

XPDVAL:
  ld a,(XPDEPTH)

XPSLOTV:
  call XPSLOT    ; DE = its payload
  ld (XPVALADR),de
  ret

; For the top two values, the right one
; at XPDEPTH: keep the right payload in
; XPRIGHT and the left one, which takes
; the result, in XPVALADR, then emit LD
; HL,left and LD DE,right. XPPAIRL stops
; after LD HL. BC survives.

XPPAIR:
  call XPPAIRL
  ld de,(XPRIGHT)
  jp LDDEW       ; LD DE,right

XPPAIRL:
  ld a,(XPDEPTH)
  call XPSLOT    ; the right value
  ld (XPRIGHT),de
  ld a,(XPDEPTH)
  dec a          ; the left one
  call XPSLOTV   ; also the result
  jp LDHLW       ; LD HL,left

; Save IX, IY, BC', DE', HL' and AF' in
; the order XPCBRET restores them, above
; the callback's return to the parser.
; IX is left holding XSAVE's return
; address. AF and the main registers
; survive.

XSAVE:
  ex (sp),ix     ; IX = the return
  push iy        ; the caller's IY
  exx
  push bc        ; the alternates
  push de
  push hl
  exx
  ex af,af'
  push af        ; AF'
  ex af,af'
  jp (ix)        ; back to the callback

; Finish a value in the slot at
; XPVALADR: emit the store of its tag,
; then evalTop past it. XPPUBL makes it
; a number and XPPUBT type A, 1 for a
; string, also recorded in XPTYPES. Main
; registers change.

XPPUBL:
  xor a          ; a number

XPPUBT:
  call XPTYSET   ; its type in XPTYPES
  or a
  ld a,175       ; XOR A, tag 0
  jr z,XPPTAG
  ld a,$3E       ; LD A,1, tag 1
  rst $08
  ld a,1

XPPTAG:
  rst $08
  ld a,$32       ; LD (tag),A
  rst $08
  ld de,(XPVALADR)
  dec de         ; the tag byte
  rst $10

; Emit LD HL,n and LD (evalTop),HL with
; n just past the slot at XPVALADR, so
; that it is the last live one. Main
; registers change.

XPSETTOP:
  ld hl,(XPVALADR)
  ld de,4        ; a payload's size
  call MADD      ; the next slot's tag
  jr XPTOPCD

; Emit LD HL,n and LD (evalTop),HL with
; n the arena's base, which frees every
; slot. Main registers change.

XPEMPTY:
  ld hl,(NOUTEVL)

XPTOPCD:
  ex de,hl
  rst $28        ; LD HL,n
  ld a,$22       ; LD (evalTop),HL
  ld de,RT_CTX+8
  jp EMITRT      ; with the console

; An integer variable: CALL I16F32 with
; HL at its cell and DE at the slot,
; then publish the f32 value.

XPAINT:
  ld de,(SRCCELL)
  rst $28        ; LD HL,cell
  ld de,(XPVALADR)
  call LDDEW     ; LD DE,slot
  ld de,I6_TOF   ; I16F32
  call I16CALL
  jp XPAPUB

; LET into an integer, from EXPRLET with
; the value in the slot at SRCCELL, the
; cell in XPTARGET and HL at the tail.
; Emit a CALL of F32I16, which floors
; the value and raises ILLEGAL QUANTITY
; outside -32768..32767, then free the
; slots and go on to the next statement.

EXPRINT:
  push hl        ; for XPEMPNX
  call SELCV     ; the conversions
  ld de,(SRCCELL)
  rst $28        ; LD HL,slot
  ld de,(XPTARGET)
  call LDDEW     ; LD DE,cell
  ld de,I6_TOI   ; F32I16
  call I16CALL
  jp XPEMPNX     ; next statement

; Emit a CALL of the conversion module's
; entry at offset DE. BC survives; A, DE
; and HL change.

I16CALL:
  ld hl,(NOUTI16)
  jp CALLREL     ; relocated entry
