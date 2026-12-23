; The compiler's ways out. A fatal error
; prints its message, closes what this
; run has open and names each file it
; made and keeps, so a failed build
; loses nothing: the temporary and an
; old COM moved aside stay on disk. A
; close that fails during cleanup is a
; warning after the first message, which
; stays the error reported. Every exit
; ends in finish, which gives back RST 1
; to RST 5, settles TED.ERR and warm
; boots with a return code.

; TED.ERR is the one-record file TED
; reads after a failed build: the place,
; NAME.BAS:line:1:, then the first line
; of the message. errCh keeps those
; bytes in SRCBUF as they are printed,
; and ERRLEN counts them.

; The entries from usage to orderErr
; take no arguments. Each puts its
; message in DE and goes to error, so
; none returns.

; The command line does not name one
; valid source file. No file is open.

usage:
  ld de,UseMsg
  jr error       ; nothing to clean up

; The TPA is too small for the compiler
; and its workspace. start has not yet
; cleared the workspace or moved the
; stack, so the message is printed and
; TED.ERR written from page zero alone,
; and finishX exits without the RST
; vectors, which are not claimed yet.

noMem:
  ld de,MemMsg
  call pr9       ; print the message
  ld hl,MemMsg   ; TED.ERR's record,
  ld c,MEMLEN    ; with no place
  call tedrec
  ld de,$FF00    ; failure return code
  jp finishX     ; nothing claimed yet

; The final COM exists and is read-only.
; noFinal finds it before compiling, and
; it is kept.

proTecT:
  ld de,ExistMsg
  jr error       ; keep existing final

; A BDOS file operation failed: an open,
; read, write, make, close or rename.
; Its cause is the error reported, even
; when the cleanup fails too.

ioErr:
  ld de,IoMsg
  jr error       ; keep first I/O cause

; Pass 2 did not agree with pass 1: the
; source's CRC, the image size, a line's
; address or a bound name differs, so
; the source changed between passes.
; The compiler's invariant traps use it
; too.

changed:
  ld de,ChngMsg
  jr error       ; abandon publication

; A size or count limit was exceeded,
; such as a line over 255 bytes, code
; past FFFFh, an image too big for the
; TPA, a full table or nesting, or no
; temporary name free.

capacity:
  ld de,CapMsg
  jr error       ; overflow is refused

; The source holds a byte that is not
; text: a control byte other than tab,
; CR or LF, or DEL and above. readByte
; finds it.

badSrc:
  ld de,BadMsg
  jr error       ; reject invalid text

; A statement or form this compiler
; does not take, reported as "Not
; implemented". An unnumbered line, or
; one numbered past 63999, comes here
; too.

slice:
  ld de,SliceMsg
  jr error       ; not implemented

; A line number not above the one before
; it. The source is compiled as written,
; never sorted or replaced line by line
; as the BASIC editor would.

orderErr:
  ld de,OrdMsg   ; out-of-order line
  jr error       ; never returns

; Print the $-ended text at DE, then
; " close failed" and a newline. pr9
; prints only the text. All registers
; may change.

prWarn:
  call pr9       ; the file's word
  ld de,CloseF   ; then the rest

pr9:
  ld c,9         ; BDOS print string
  jp 5

; Fail with the dollar-ended message at
; DE. Begin TED.ERR's record with the
; place, then print the message and keep
; it. Warn if the probe of the final COM
; failed to close. Close the source and
; the temporary if open, warning if a
; close fails. Name the temporary and
; any backup of the old COM, which stay
; on disk, then finish with FF00h.
; Never returns.

error:
  call errPre    ; TED.ERR's place
  call errStr    ; print and keep it
  ld a,(FINFAIL)
  or a           ; the probe close?
  jr z,errSrc    ; no secondary warning
  ld de,FinWarn
  call prWarn    ; and close failed

errSrc:
  ld a,(SRCOPEN)
  or a           ; the source open?
  jr z,errClose
  ld de,SRCFCB
  ld c,16        ; BDOS close
  call bdosFf    ; Z: it failed
  jr nz,errClose
  ld de,SrcWarn
  call prWarn    ; and close failed

errClose:
  ld a,(OUTOPEN)
  or a           ; the temporary open?
  jr z,errTemp
  ld de,OUTFCB
  ld c,16        ; BDOS close
  call bdosFf    ; Z: it failed
  jr nz,errTemp
  ld de,OutWarn
  call prWarn    ; and close failed

; Name the exact temporary this run
; made, with its type, so it can be
; recovered.

errTemp:
  ld a,(OWNED)
  or a           ; a temporary kept?
  jr z,errDone
  ld hl,OUTFCB+1
  call reportMp  ; its name
  ld a,(BAKOWN)
  or a           ; the old COM put by?
  jr z,errDone
  ld hl,BAKNAME+1
  call reportMp  ; where the old COM is

; FF00h, as TAS gives. Under Tecos, as
; under CP/M 3, a code from FF00h to
; FFFEh is a failure, so the shell skips
; an & piece after it. Lower codes are
; successes.

errDone:
  ld de,$FF00    ; failure return code
  jr finish

; Print "Temporary retained: " and the
; eight-byte name and three-byte type at
; HL as NAME.TYP, then a newline. The
; caller passes only a file this run
; made and keeps. Printed only, not kept
; for TED.ERR. All registers may
; change.

reportMp:
  push hl        ; the name
  ld de,TempMsg
  call pr9       ; print the prefix
  pop hl
  ld b,11        ; name and type bytes

errName:
  ld a,b
  cp 3           ; the type next?
  jr nz,errChar
  push bc
  push hl
  ld e,'.'
  ld c,2         ; print the dot
  call 5
  pop hl
  pop bc

errChar:
  push bc
  push hl        ; BDOS may change them
  ld e,(hl)
  ld c,2         ; print the byte
  call 5
  pop hl
  pop bc
  inc hl
  djnz errName   ; all eleven bytes
  ld de,EndMsg
  call pr9       ; then the newline
  ret

; Exit with the return code in DE. Give
; back RST 1 to RST 5, settle TED.ERR,
; set the DMA back to 80h, set the code
; through BDOS 108 and jump to 0000h,
; the warm boot, wherever it leads.
; finishX is the same exit for noMem,
; which has claimed no vectors and has
; written its own TED.ERR. Never
; returns.

finish:
  push de        ; the return code
  call rstSwap   ; the old vectors
  call tedDo     ; TED.ERR
  jr findMa

finishX:
  push de        ; the return code

findMa:
  ld de,$80
  ld c,26        ; the default DMA
  call 5
  pop de         ; the return code
  ld c,108       ; Tecos return code
  call 5
  jp 0

; Exchange the three bytes at each of
; RST 1 to RST 5, 0008h to 0028h, with
; the five JPs in RstImg. start's call
; claims the vectors and keeps what they
; held, and finish's puts that back,
; even a service's jump. AF, BC, DE and
; HL change.

rstSwap:
  ld hl,RstImg
  ld de,8        ; RST 1's vector
  ld b,5         ; five vectors

rswvec:
  ld c,3         ; JP and its target

rswByte:
  ld a,(de)      ; the vector's byte
  push af
  ld a,(hl)      ; the image's byte
  ld (de),a
  pop af
  ld (hl),a      ; kept in the image
  inc hl
  inc de
  dec c          ; the next of three
  jr nz,rswByte
  ld a,e
  add a,5        ; the next vector
  ld e,a
  djnz rswvec
  ret

; Report a BASIC error found while
; compiling, as BASIC prints it, such
; as ?SYNTAX error IN 120. Syntax, a
; missing line target, a type mismatch
; the source fixes and an oversized
; literal are found here. Errors that
; depend on data stay at run time. Then
; the usual cleanup, so no program is
; published.

synErr:
  ld hl,CsynMsg  ; ?SYNTAX error IN
  ld b,CSYNLEN
  jr cError

underR:
  ld hl,CundMsg  ; ?UNDEF'D STATEMENT
  ld b,CUNDLEN
  jr cError

typErr:
  ld hl,NtyMsg   ; ?TYPE MISMATCH
  ld b,NTYLEN
  jr cError

; An expression past the recording's
; window: more than RG_MAX steps or
; eight literals that are not words.

cplxErr:
  ld hl,CfcMsg   ; ?FORMULA TOO COMPLEX
  ld b,CFCLEN
  jr cError

overR:
  ld hl,NovMsg   ; ?OVERFLOW
  ld b,NOVLEN

; Print and keep, after TED.ERR's
; place, the error text at HL, B bytes
; with ErrIn's, and then NUMBER, the
; BASIC line. Erase the temporary, then
; go to error with the newline. Never
; returns.

cError:
  call errPre    ; TED.ERR's place
  ld a,b
  sub ERRINLEN   ; the text's own part
  ld b,a
  call cErrTxt
  ld hl,ErrIn    ; then " error IN "
  ld b,ERRINLEN
  call cErrTxt
  ld hl,(NUMBER)
  call prDec     ; the BASIC line

; A source error leaves nothing worth
; recovering, so this run's temporary,
; made before pass 2, is closed and
; erased. A failed close leaves OUTOPEN
; set, and a failed erase leaves OWNED
; set, so error reports it.

  ld a,(OWNED)
  or a           ; temporary made?
  jr z,cErrDone
  ld de,OUTFCB
  ld c,16        ; close it first
  call 5
  inc a          ; FFh is failure
  jr z,cErrDone  ; error reports it
  xor a
  ld (OUTOPEN),a
  ld de,OUTFCB
  ld c,19        ; erase this run's file
  call 5
  inc a          ; FFh is failure
  jr z,cErrDone
  xor a
  ld (OWNED),a   ; nothing to report

cErrDone:
  ld de,EndMsg   ; newline
  jp error

; Print and keep the B bytes at HL.
; AF, B, E and HL change.

cErrTxt:
  ld e,(hl)      ; next text byte
  call errCh     ; print and keep it
  inc hl
  djnz cErrTxt
  ret

; Print HL, 0 to 65535, in decimal with
; no leading zeros, through errCh, so it
; is kept for TED.ERR as well. AF, BC,
; DE and HL change.

prDec:
  ld b,0         ; no digit printed yet
  ld de,10000
  call prDig     ; ten thousands
  ld de,1000
  call prDig     ; thousands
  ld de,100
  call prDig     ; hundreds
  ld de,10
  call prDig     ; tens
  ld a,l         ; units remain
  add a,'0'      ; units always print
  jr prChar

prDig:
  ld a,'0'-1     ; count subtractions

prdLoop:
  inc a
  or a           ; clear borrow
  sbc hl,de
  jr nc,prdLoop  ; digit not complete
  add hl,de      ; undo the extra one
  cp '0'         ; a zero digit?
  jr nz,prdOut
  ld c,a         ; keep the digit
  ld a,b
  or a           ; leading zero?
  ld a,c
  ret z          ; skip it

prdOut:
  ld b,1         ; later zeros print

prChar:
  ld e,a         ; character to print
  jp errCh       ; HL and BC survive

; Print the character in E and keep it
; for TED.ERR, up to the first line's
; LF, in SRCBUF, which no failure reads
; again. ERRQT set keeps it without
; printing. ERRLEN counts the bytes
; kept, at most 126, which leaves room
; for ^Z, and gets bit 7 once the line
; ends. AF changes. BC, DE and HL
; survive.

errCh:
  push hl
  push bc
  push de        ; the character
  ld a,(ERRQT)
  or a           ; only kept?
  ld c,2         ; console output
  call z,5
  pop de
  ld a,(ERRLEN)
  cp 126         ; full, or line ended
  jr nc,errChX
  ld hl,SRCBUF
  ld c,a         ; bytes kept so far
  ld b,0
  add hl,bc
  ld (hl),e      ; kept
  inc a          ; one more
  ld b,a
  ld a,e
  cp 10          ; the line's end?
  ld a,b
  jr nz,errChS
  or $80         ; nothing more kept

errChS:
  ld (ERRLEN),a

errChX:
  pop bc
  pop hl         ; the caller's
  ret

; Print and keep the dollar-ended text
; at DE, through errCh. DE ends at the
; dollar. AF and DE change.

errStr:
  ld a,(de)
  cp '$'         ; its end
  ret z
  push de
  ld e,a         ; the character
  call errCh
  pop de
  inc de         ; the next
  jr errStr

; Begin TED.ERR's record with the place
; TED opens, NAME.BAS:line:1:, before
; the first error text. The line is the
; one in the file, from 1, and the
; column is always 1. Nothing is kept
; when no line is being read, PHYSLN 0,
; or text is kept already. Only AF
; changes.

errPre:
  ld a,(ERRLEN)
  or a           ; text kept already?
  ret nz
  push hl
  push de        ; all kept
  push bc
  ld hl,(PHYSLN)
  ld a,h
  or l           ; reading a line?
  jr z,erpDone
  push hl        ; its number
  ld a,1         ; keep, don't print
  ld (ERRQT),a
  ld hl,SRCFCB+1
  ld b,11        ; name and type

; The name without its blanks, a dot
; before the type.

erpName:
  ld a,b
  cp 3           ; the type next?
  ld e,'.'
  call z,errCh
  ld a,(hl)
  and $7F        ; no attribute bit
  ld e,a
  cp ' '         ; a blank pads it
  call nz,errCh
  inc hl         ; the next byte
  djnz erpName
  ld e,':'       ; then the line
  call errCh
  pop hl
  call prDec     ; kept, not printed
  ld de,ErpTail  ; the column, 1
  call errStr
  xor a          ; print again
  ld (ERRQT),a

erpDone:
  pop bc         ; the caller's
  pop de
  pop hl
  ret

; Settle TED.ERR at the exit: a
; failure's record is the line errCh
; kept, and a good compile has none, so
; only the old one is removed. Falls
; into tedrec.

tedDo:
  ld a,(ERRLEN)
  and $7F        ; bytes kept
  ld c,a
  ld hl,SRCBUF

; Settle TED.ERR, only when TED.SES is
; on the current drive. The old one is
; deleted unless it is read-only, which
; keeps it and writes nothing. HL is the
; new record's text and C its length, or
; 0 for none: one record, the text then
; ^Z. It uses only the default FCB at
; 5Ch and the buffer at 80h, so it works
; before the workspace is cleared. BDOS
; statuses are not checked: the return
; code says how the build went. All
; registers change.

tedrec:
  push hl        ; the text
  push bc        ; its length
  ld hl,Tedses
  call thOpen    ; Z: no session
  jr z,thDone
  ld hl,TedErr
  call thOpen
  jr z,thNew     ; none to remove
  ld a,(DEFFCB+9)
  rlca           ; t1 bit 7: read-only
  jr c,thDone    ; it stays
  ld de,DEFFCB
  ld c,19        ; delete the old one
  call 5

thNew:
  pop bc
  pop hl
  ld a,c
  or a           ; a good compile?
  ret z
  ld de,DEFDMA
  ld b,0         ; BC = the length
  ldir           ; the text

thFill:
  ld a,$1A       ; ^Z to the end
  ld (de),a
  inc de
  ld a,e
  or a           ; reached 0100h?
  jr nz,thFill
  ld hl,TedErr
  call thName    ; a fresh FCB
  ld c,22        ; make TED.ERR
  call 5
  ld de,DEFDMA
  ld c,26        ; the record's DMA
  call 5
  ld de,DEFFCB
  ld c,21        ; write it
  call 5
  ld de,DEFFCB
  ld c,16        ; close it
  jp 5

thDone:
  pop bc
  pop hl         ; nothing to write
  ret

; Open the file named at HL, a drive
; byte and 8.3 name, in the default FCB.
; Z when it is absent. Neither file it
; opens is written, so it is not
; closed. AF, BC, DE and HL change.

thOpen:
  call thName
  ld c,15        ; BDOS open
  jp bdosFf

; Copy the drive and 8.3 name at HL into
; a fresh default FCB. Returns DE at it.
; AF, BC and HL change.

thName:
  ld de,DEFFCB
  ld bc,12       ; drive and 8.3 name
  ldir
  ld hl,DEFFCB
  call initFcb   ; no inherited state
  ld de,DEFFCB
  ret
