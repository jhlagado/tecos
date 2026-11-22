; Running the program: breakpoints, the
; filter, the stops and stepping.
;
; The register image is F A C B E D L H,
; IX, IY, SP, PC, as TSUCC reads it. A
; stop saves every register into it,
; takes the breakpoints out and puts the
; warm-boot entry back; going
; reverses that.

; Permanent breakpoints.

NBP       EQU   8

; Breakpoints written at once.

NACT      EQU   12

; Stop reasons: what stopped
; the program.

; A breakpoint.

whyBp     EQU   0

; It returned.

whyRet    EQU   1

; JP 0.

whyJp0    EQU   2

; BDOS function 0.

whyFn0    EQU   3

;@ROUTINE
; The BDOS filter, where 0006h points:
; function 0 stops the program, every
; other call goes on to the BDOS with
; the registers as they came, and the
; DMA address that functions 26 and 13
; set is kept. Function 13 takes no
; arguments, so its DE is free.
;
; Filter a BDOS call.

tdbFilt:
%IF TBGSVC
  push af
  ld a,c
  cp 10
  jr z,saveLine
  pop af
%ENDIF
  ld a,c         ; The function.
  or a           ; Zero?
  jr z,filtZ     ; The program ends
                 ; here.
  cp 13          ; Resetting the disks?
  jr nz,.d26     ; No.
  ld de,DEFTAIL  ; The DMA address is
                 ; 0080h again.
  jr .dma        ; Kept.

; Setting the DMA address?

.d26:
  cp 26          ; Function 26?
  jr nz,.on      ; No.

; The program's DMA address.

.dma:
  ld (pDma),de   ; Kept, for each run
                 ; after a stop.

; On to the BDOS.

.on:
  DB $C3         ; JP to the real BDOS,

; set at load.

filtTo:   DW    0

%IF TBGSVC
; Snapshot the target at entry to BDOS 10. The OS owns the live
; CPU registers by the time the keyboard pause is requested.
saveLine:
  ld (rHL),hl
  ld (rDE),de
  ld (rBC),bc
  ld (rIX),ix
  ld (rIY),iy
  pop hl
  ld (rAF),hl
  pop de
  ld (rPC),de
  ld (rSP),sp
  push de
  exx
  ld (rBC2),bc
  ld (rDE2),de
  ld (rHL2),hl
  exx
  ex af,af'
  push af
  pop hl
  ld (rAF2),hl
  ex af,af'
  ld a,i
  ld (rI),a
  ld a,0
  jp po,.iff
  inc a
.iff:
  ld (rIFF),a
  ld hl,(rAF)
  push hl
  pop af
  ld hl,(rHL)
  ld de,(rDE)
  jp filtTo-1
%ENDIF

; BDOS function 0: stop with PC at the
; call's return.

filtZ:
  ld (rHL),hl    ; Keep HL.
  ld (rBC),bc    ; Keep BC.
  pop hl         ; The return address.
  ld c,whyFn0    ; Why.
  jr tdbHold     ; Keep PC and AF.

;@ROUTINE
; The breakpoint handler, at RST 30h: PC
; backs up over the RST. Every stop
; keeps AF through the two bytes below
; the program's SP that the stop has
; already used, so a breakpoint costs
; the program two bytes of stack.
;
; A breakpoint.

tdbBrk:
  ld (rHL),hl    ; Keep HL.
  pop hl         ; The return address,
                 ; past the RST.
  dec hl         ; The breakpoint's
                 ; address.
  ld (rBC),bc    ; Keep BC: C carries
                 ; the reason.
  ld c,whyBp     ; Why.

; HL is PC, C the reason, BC and
; HL kept.

tdbHold:
  ld (rPC),hl    ; PC.
  push af        ; AF, into the bytes
                 ; just used,
  pop hl         ; as F, A.
  ld (rAF),hl    ; Kept.
  ld a,c         ; The reason.
  jr tdbStop     ; Save the rest.

;@ROUTINE
; The program returned through the
; address TDB put on its stack.
;
; The program returned.

tdbRet:
  ld (rHL),hl    ; Keep HL.
  ld (rBC),bc    ; Keep BC.
  ld hl,0        ; PC: none.
  ld c,whyRet    ; Why.
  jr tdbHold     ; Keep PC and AF.

;@ROUTINE
; JP 0 reached the RAM BIOS warm-boot
; entry, which points here.
;
; JP 0.

tdbBoot:
  ld (rHL),hl    ; Keep HL.
  ld (rBC),bc    ; Keep BC.
  ld hl,0        ; PC: none.
  ld c,whyJp0    ; Why.
  jr tdbHold     ; Keep PC and AF.

; The common stop: A the reason, PC, AF,
; BC and HL saved, SP the program's.
;
; Save the rest and stop.

tdbStop:
  ld (rSP),sp    ; The program's SP.
  ld (rDE),de    ; DE.
  ld sp,hndStk   ; The handler's own
                 ; stack.
  ld (why),a     ; Keep the reason.
  ld (rIX),ix    ; IX.
  ld (rIY),iy    ; IY.
  ex af,af'      ; The alternate set:
  push af        ; AF',
  exx            ; BC', DE', HL'.
  ld (rBC2),bc   ; Kept,
  ld (rDE2),de   ; kept,
  ld (rHL2),hl   ; kept.
  exx            ; Back.
  pop hl         ; AF'.
  ld (rAF2),hl   ; Kept.
  ex af,af'      ; Back.
  ld a,i         ; I, and IFF2 in P/V.
  ld (rI),a      ; Kept.
  ld a,0         ; IFF2 as 0 or 1.
  jp po,.iff     ; Off.
  inc a          ; On.

; Keep it.

.iff:
  ld (rIFF),a    ; Kept.
  call bpOut     ; Take the breakpoints
                 ; out.
  call unBoot    ; And the warm-boot
                 ; entry back.

; Where a stop goes: the command

  ld hl,(stopTo)
  jp (hl)        ; loop, or the stepper.

;@ROUTINE
; Put the RAM BIOS warm-boot entry back
; as it was.
;
; Restore the warm-boot entry.

unBoot:
  ld hl,oWboot   ; Its three bytes.

; Copy three bytes from HL over the
; warm-boot entry.

toBoot:
  ld de,(wbAt)   ; Back.

; Copy three bytes from HL to DE.

copy3:
  ld bc,3        ; Three.
  ldir           ; Copied.
  ret            ; Return.

; JP tdbBoot, for the warm-boot

jpBoot:   DB    $C3
  DW tdbBoot     ; entry while the
                 ; program runs.

;@ROUTINE
; Run the program from rPC with the
; breakpoints in actList. A stop comes
; back through stopTo.
;
; Go, unless the program has taken
; the vector.

goNow:

; The loader sets the vector here.

vPat8     EQU   $+1

; Still JP tdbBrk?

  ld hl,(VECTOR+1)
  ld de,tdbBrk   ; Ours.
  or a           ; Compare.
  sbc hl,de      ; The same?
  jr nz,vTaken   ; No: a breakpoint
                 ; would not stop.
  ld de,(pDma)   ; The program's DMA
                 ; address,
  ld c,26        ; which TDB's own reads
  call bdos      ; moved.
  call bpIn      ; Write the
                 ; breakpoints.
  ld hl,jpBoot   ; Point the warm-boot
                 ; entry
  call toBoot    ; at us.
  ld hl,(rPC)    ; Resume at PC

; through a JP set here.

  ld (resume+1),hl
  ld hl,(rAF2)   ; The alternate set.
  push hl        ; AF'.
  ex af,af'      ; Switch.
  pop af         ; Loaded.
  ex af,af'      ; Back.
  exx            ; BC', DE', HL'.
  ld bc,(rBC2)   ; Loaded,
  ld de,(rDE2)   ; loaded,
  ld hl,(rHL2)   ; loaded.
  exx            ; Back.
  ld a,(rI)      ; I.
  ld i,a         ; Loaded.
  ld ix,(rIX)    ; IX.
  ld iy,(rIY)    ; IY.
  ld a,(rIFF)    ; Interrupts on?
  or a           ; Test.
  ld a,$F3       ; DI if not,
  jr z,.ie       ; set it.
  ld a,$FB       ; EI if so.

; Write it before the jump.

.ie:
  ld (resIe),a   ; DI or EI.
  ld sp,rImg     ; Pop the image:
  pop af         ; AF,
  pop bc         ; BC,
  pop de         ; DE,
  pop hl         ; HL.
  ld sp,(rSP)    ; The program's SP.

; DI or EI, written above.

resIe:
  nop            ; Set before each run.

; Resume.

resume:
  jp 0           ; Set to PC above.

;@ROUTINE
; The program holds the breakpoint
; vector, or the step would store to it:
; nothing is run, and the command ends
; where the program stands.
;
; The vector is the program's.

vTaken:
  call say       ; Say so.

; With /V another vector serves.

  DB "vector taken",13,10,0
  jp afterGo     ; Show where, and on.

;@ROUTINE IN HL OUT CARRY
; Carry when HL is outside the program's
; memory, 0100h to the arena.
;
; Outside the program?

outside:
  push de        ; Keep DE.
  ld a,h         ; Below 0100h?
  or a           ; Page zero.
  scf            ; Outside.
  jr z,.out      ; Yes.

; At or above the resident image or the standalone arena?

%IF TBGSVC
  ld de,hdr-SVCGAP
%ELSE
  ld de,(arBase)
%ENDIF
  ld a,l         ; Compare HL
  sub e          ; with it.
  ld a,h         ; High byte.
  sbc a,d        ; Carry when below.
  ccf            ; Carry when outside.

; Return.

.out:
  pop de         ; Restore DE.
  ret            ; Carry: outside.

;@ROUTINE IN HL
; Add HL to the breakpoints of the next
; run, unless it is outside the program,
; at PC, already there, or the list
; is full.
;
; One more breakpoint.

actAdd:
  call outside   ; Outside?
  ret c          ; Never patched.
  ld de,(rPC)    ; where the program
  call cpHD      ; instruction would
  ret z          ; Skip it.
  push bc        ; Keep BC.
  ld de,actList  ; The list.
  ld a,(actN)    ; Its length.
  ld b,a         ; Count.
  or a           ; Empty?
  jr z,.add      ; Add it.

; Already there?

.scan:
  ld a,(de)      ; Low byte.
  cp l           ; Same?
  inc de         ; High byte.
  jr nz,.skip    ; No.
  ld a,(de)      ; High byte.
  cp h           ; Same?
  jr z,.done     ; Yes: once is enough.

; The next entry.

.skip:
  inc de         ; Past the high byte,
  inc de         ; and the saved byte.
  djnz .scan     ; All of them.

; Append it.

.add:
  ld a,(actN)    ; Full?
  cp NACT        ; At the limit?
  jr nc,.done    ; Then not.
  inc a          ; One more.
  ld (actN),a    ; Counted.
  ex de,hl       ; DE the address, HL
                 ; the slot.
  ld (hl),e      ; Low byte.
  inc hl         ; High byte.
  ld (hl),d      ; Kept.
  ex de,hl       ; HL the address again.

; Return.

.done:
  pop bc         ; Restore BC.
  ret            ; Return.

;@ROUTINE
; Write an RST over each active
; breakpoint, keeping its byte.
;
; Patch them in.

bpIn:
  ld hl,actList  ; The list.
  ld a,(actN)    ; Its length.
  or a           ; None?
  ret z          ; Nothing to do.
  ld b,a         ; Count.

; One breakpoint.

.one:
  call ldDE      ; Its address.
  ld a,(de)      ; The original.
  ld (hl),a      ; Kept.
  inc hl         ; The next entry.

; The loader sets the vector here.

vPat5     EQU   $+1
  ld a,RSTOP     ; The RST.
  ld (de),a      ; Written.
  djnz .one      ; All.
  ret            ; Return.

;@ROUTINE
; Put back every active breakpoint's
; byte, last first, and empty the list.
; A breakpoint the program has stored
; over keeps the program's byte, and
; owAt is its address, for the stop
; to report.
;
; Take them out.

bpOut:
  xor a          ; None overwritten
  ld (owAt+1),a  ; yet.
  ld a,(actN)    ; How many.
  or a           ; None?
  ret z          ; Nothing to do.
  ld b,a         ; Count.
  ld c,a         ; Address the last
                 ; entry:

; three bytes each,

  ld hl,actList-3

; Step to it.

.end:
  inc hl         ; One,
  inc hl         ; two,
  inc hl         ; three.
  dec c          ; Count.
  jr nz,.end     ; There.

; One breakpoint, from the last.

.one:
  call ldDE      ; Its address.
  ld a,(de)      ; Still the breakpoint?

; The loader sets the vector here.

vPat7     EQU   $+1
  cp RSTOP       ; Test.
  ld a,(hl)      ; The byte it replaced.
  jr z,.put      ; Yes: put that back.
  ld (owAt),de   ; No: the program wrote
                 ; here,
  ld a,(de)      ; and its byte stays.

; Write the byte.

.put:
  ld (de),a      ; Restored.
  dec hl         ; Back to this entry's
                 ; start,
  dec hl         ; then
  dec hl         ; to the
  dec hl         ; one
  dec hl         ; before.
  djnz .one      ; All.
  xor a          ; The list is empty.
  ld (actN),a    ; Kept.
  ret            ; Return.

;@ROUTINE
; Add the permanent breakpoints to the
; active list.
;
; Permanent breakpoints.

actPerm:
  ld ix,bpTab    ; The table.
  ld b,NBP       ; All slots.

; One slot.

.one:
  ld l,(ix+0)    ; Its address,
  ld h,(ix+1)    ; zero when free.
  ld a,h         ; Free?
  or l           ; Test.

; Add it.

  call nz,actAdd
  inc ix         ; The next slot,
  inc ix         ; two bytes on.
  djnz .one      ; All.
  ret            ; Return.

;@ROUTINE OUT CARRY
; Is there a permanent breakpoint at PC?
; Carry if so.
;
; A breakpoint here?

bpAtPc:
  ld de,(rPC)    ; PC.
  ld hl,bpTab    ; The table.
  ld b,NBP       ; All slots.

; One slot.

.one:
  ld a,(hl)      ; Low byte.
  inc hl         ; High byte.
  cp e           ; Same?
  jr nz,.next    ; No.
  ld a,(hl)      ; High byte.
  cp d           ; Same?
  scf            ; Yes.
  ret z          ; Carry.

; The next.

.next:
  inc hl         ; Past it.
  djnz .one      ; All.
  or a           ; None.
  ret            ; No carry.

;@ROUTINE
; G [addr] [,bp...]: run from PC, or
; addr, with temporary breakpoints.
;
; Go.

cmdGo:
  call argPeek   ; A start, unless the
                 ; first
  cp ','         ; is a comma's
                 ; breakpoint.
  jr z,.off      ; No start.
  call getAddr   ; A start?
  jr c,.off      ; None.
  ld (rPC),hl    ; Run from there.

; Step off a breakpoint at PC first.

.off:
  call bpAtPc    ; One here?
  jr nc,.bps     ; No.
  ld a,1         ; Into calls.
  call step1     ; One step, off the
                 ; breakpoint.
  jp c,showStop  ; The step stopped
                 ; elsewhere.

; The temporary breakpoints, after
; the step's.

.bps:
  xor a          ; None yet.
  ld (actN),a    ; Empty.

; One?

.bp:
  call getAddr   ; Its address.
  jr c,.go       ; No more.
  call actAdd    ; Add it.
  jr .bp         ; More.

; Run.

.go:
  call actPerm   ; With the permanent
                 ; breakpoints.
  ld hl,afterGo  ; A stop comes back
                 ; here.

; Set.

  ld (stopTo),hl
  jp goNow       ; Run.

; Stopped.

afterGo:
  ld sp,tdbStk   ; The command stack.
  call showStop  ; Show where.
  jp cmdLoop     ; And on.

;@ROUTINE
; T [n] and U [n]: n steps, into calls
; or over them.
;
; Into calls.

cmdT:
  ld a,1         ; Into.
  jr steps       ; Step.

; Over calls.

cmdU:
  xor a          ; Over.

; Step n times, A the mode.

steps:
  ld (stepIn),a  ; Keep the mode.
  call getAddr   ; A count?
  jr nc,.n       ; Yes.
  ld hl,1        ; One.

; Count them.

.n:
  ld (stepN),hl  ; Kept.

; One step.

.loop:
  ld a,(stepIn)  ; The mode.
  call step1     ; Step.
  jp c,showStop  ; It stopped for
                 ; another reason.
  ld hl,(stepN)  ; Count.
  dec hl         ; One done.
  ld (stepN),hl  ; Kept.
  ld a,h         ; Any left?
  or l           ; Test.
  jp z,showStop  ; Done: show where.
  ld hl,(rPC)    ; Show this line
  ld b,1         ; as one listed line.
  call listN     ; Show it.
  jr .loop       ; The next.

;@ROUTINE IN A OUT CARRY
; One step, into calls when A is 1.
; Carry when the program stopped for a
; reason other than the step: an exit,
; HALT, a permanent breakpoint, a vector
; RST, or bytes that are no instruction.
;
; One step.

step1:
  ld (stepIn),a  ; The mode.
  ld hl,(rPC)    ; Decode at PC.
  ld ix,decRec   ; Into the record.
  call TDECODE   ; Decode it.
  jr nc,.valid   ; An instruction.
  call say       ; Not one.

; Say so.

  DB "no form",0
  scf            ; Stop.
  ret            ; Return.

; Where can it go?

.valid:
  ld ix,decRec   ; The record.
  ld iy,rImg     ; The registers.
  ld de,sucRec   ; The successors.
  call TSUCC     ; Find them.

; HALT?

  ld a,(sucRec+1)
  bit 1,a        ; Test.
  jr z,.notHalt  ; No.
  call say       ; Report it.
  DB "HALT",0    ; Not taken.
  scf            ; Stop.
  ret            ; Return.

; An RST on the breakpoint vector?

.notHalt:

; The flow.

  ld a,(decRec+2)
  cp 8           ; RST?
  jr nz,.notRst  ; No.

; Its address.

  ld a,(sucRec+2)

; The loader sets the vector here.

vPat6     EQU   $+1
  cp VECTOR      ; The vector?
  jr nz,.notRst  ; No.
  call say       ; Report it.

; Not taken.

  DB "RST 30h",0
  scf            ; Stop.
  ret            ; Return.

; A store to the vector, LD (nn),r with
; nn at it?

.notRst:

; The first operand's kind:

  ld a,(decRec+5)
  cp 4           ; (nn)?
  jr nz,.self    ; No.

; nn.

  ld hl,(decRec+7)
  ld a,h         ; In page zero?
  or a           ; Test.
  jr nz,.self    ; No.
  ld a,l         ; Its offset

; The loader sets the vector here.

vPat9     EQU   $+1
  sub VECTOR     ; from the vector:
  cp 3           ; one of its three
                 ; bytes?
  jp c,vTaken    ; Yes: the step would
                 ; lose control.

; Successors equal to PC are
; executed here.

.self:
  call selfStep  ; DJNZ $, JR $ and the
                 ; like.
  ret nc         ; Done without running.
  xor a          ; Build the
                 ; breakpoints.
  ld (actN),a    ; Empty.

; A call?

  ld a,(sucRec+1)
  rrca           ; Bit 0.
  jr nc,.succs   ; No.
  ld a,(stepIn)  ; Into calls?
  or a           ; Test.
  jr z,.over     ; Over: break after it.

; Into: the target,

  ld hl,(sucRec+2)
  call outside   ; if it is the
                 ; program's.
  jr nc,.succs   ; It is: step into it.

; Break at the step-over address.

.over:

; PC plus the length.

  ld hl,(sucRec+6)
  call actAdd    ; Break there,
  jr .run        ; and only there.

; Every successor in the
; program's memory.

.succs:
  ld a,(sucRec)  ; How many.
  or a           ; None?
  jr z,.run      ; Run.

; The first.

  ld hl,(sucRec+2)
  call .place    ; Break there.
  ld a,(sucRec)  ; A second?
  cp 2           ; Test.
  jr c,.run      ; No.

; The second.

  ld hl,(sucRec+4)
  call .place    ; Break there.

; Run to one of them.

.run:
  call actPerm   ; Permanent breakpoints
                 ; too.
  ld hl,aftStep  ; A stop comes back
                 ; here.

; Set.

  ld (stopTo),hl

; Our place.

  ld (stepSP),sp
  jp goNow       ; Run.

; Break at HL; outside the program, at
; the return on the stack.

.place:
  call outside   ; Outside?
  jp nc,actAdd   ; Inside: break there.
  ld hl,(rSP)    ; Outside: the word at
                 ; SP,

; or for a RET, which pops

  ld a,(decRec+2)
  sub 9          ; the word at SP, the
                 ; one
  cp 3           ; above it.
  jr nc,.word    ; Not a RET.
  inc hl         ; Two bytes
  inc hl         ; up.

; Where a jump or a return out of the
; program comes back.

.word:
  ld e,(hl)      ; Its
  inc hl         ; low and high bytes.
  ld d,(hl)      ; Complete.
  ex de,hl       ; In HL.
  jp actAdd      ; Break there.

; The step stopped.

aftStep:

; Back in step1's frame.

  ld sp,(stepSP)
  ld a,(why)     ; At a breakpoint?
  or a           ; whyBp is 0.
  scf            ; An exit, which the
                 ; caller
  ret nz         ; shows.
  jp bpAtPc      ; A permanent one stops
                 ; too.

;@ROUTINE OUT CARRY
; Execute DJNZ $, JR $, JR cc,$ and JP $
; here: a successor equal to PC cannot
; carry a breakpoint. No carry when done
; without running; carry when the
; instruction must run.
;
; A successor at PC?

selfStep:
  ld hl,(rPC)    ; PC.

; The first successor.

  ld de,(sucRec+2)
  or a           ; Clear carry.
  sbc hl,de      ; The same?
  scf            ; No: run it.
  ret nz         ; Return.

; The flow.

  ld a,(decRec+2)
  cp 5           ; DJNZ?
  jr nz,.loop    ; No.
  ld hl,rBC+1    ; B.
  dec (hl)       ; Count down.
  ret nz         ; Still looping: done,
                 ; no carry.

; Fall through to the next instruction.

.next:

; PC plus the length.

  ld hl,(sucRec+4)
  ld (rPC),hl    ; Is PC.
  or a           ; Done.
  ret            ; No carry.

; JR $, JP $ or a condition: taken
; or not?

.loop:
  cp 4           ; JR cc?
  jr z,.cond     ; Test it.
  cp 2           ; JP cc?
  jr nz,.self    ; No: JR $ or JP $.

; The condition, from F.

.cond:
  call condTrue  ; Taken?
  jr nc,.next    ; No: on.

; Taken: forever.

.self:
  call say       ; Say so.

; The message.

  DB "loops on itself",0
  pop hl         ; Leave step1 too:
  scf            ; it stopped.
  ret            ; To step1's caller.

;@ROUTINE OUT CARRY
; Carry when decRec's condition holds in
; the saved F.
;
; Test the condition.

condTrue:

; 0-7: NZ Z NC C PO PE P M.

  ld a,(decRec+3)
  ld b,a         ; Keep it.
  srl a          ; The flag:
  ld c,$40       ; Z for 0, 1;
  jr z,.flag     ; chosen.
  ld c,$01       ; C for 2, 3;
  dec a          ; test.
  jr z,.flag     ; chosen.
  ld c,$04       ; P/V for 4, 5;
  dec a          ; test.
  jr z,.flag     ; chosen.
  ld c,$80       ; S for 6, 7.

; Is it set?

.flag:
  ld a,(rAF)     ; F.
  and c          ; The flag.
  jr z,.clear    ; Clear.
  ld a,1         ; Set.

; A is 1 when set.

.clear:
  xor b          ; Odd conditions want
                 ; it set:
  and 1          ; matching
  ret nz         ; is "true" when they
                 ; differ.
  scf            ; Matched.
  ret            ; Carry.
