; Running the program: breakpoints, the
; filter, the stops and stepping.
;
; The register image is F A C B E D L H,
; IX, IY, SP, PC, as tSucc reads it. A
; stop saves every register into it,
; takes the breakpoints out and puts the
; warm-boot entry back; going
; reverses that.

; Permanent breakpoints.

NBP       EQU   8

; Stop reasons: what stopped
; the program.

; A breakpoint.

WHYBP     EQU   0

; It returned.

WHYRET    EQU   1

; JP 0.

WHYJP0    EQU   2

; BDOS function 0.

WHYFN0    EQU   3

; The BDOS filter, where 0006h points:
; function 0 stops the program, every
; other call goes on to the BDOS with
; the registers as they came, and the
; DMA address that functions 26 and 13
; set is kept. Function 13 takes no
; arguments, so its DE is free.

; Calls that may change a file or a
; drive's volume. The last three do so
; only through a changed FCB.

filtTab:  DB    19,21,22,23,30,34
          DB    37,40,16,20,33

tdbFilt:
  push af
  push bc
  push de
  push hl
  ld a,c
  ld hl,filtTab
  ld bc,11
  cpir
  jr nz,.keep
  ld a,c         ; Entries after it.
  cp 3
  jr nc,.file
  ld hl,14       ; S2 bit 7 set: the
  add hl,de      ; FCB is unchanged.
  bit 7,(hl)
  jr nz,.keep

.file:
  call noIndex   ; A is free here.

.keep:
  call keyScan   ; Ctrl+Esc held breaks
                 ; in,
  cp K_ESC       ; before the call goes
  jr nz,.pass    ; into the OS.
  ld a,c
  cp KM_CTRL

.pass:
  pop hl
  pop de
  pop bc
  jr z,filtBrk
  pop af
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
  cp 45
  jr nz,.testDma
  ld a,e
  ld (ErrMode),a    ; Keep the guest's
                    ; error mode across
                    ; breakpoint I/O.
  jr .on

.testDma:
  cp 26          ; Function 26?
  jr nz,.on      ; No.

; The program's DMA address.

.dma:
  ld (PDma),de   ; Kept, for each run
                 ; after a stop.

; On to the BDOS.

.on:
realCall  EQU   $
  jp 0           ; patched at entry
FiltTo    EQU   realCall+1

; Ctrl+Esc at a BDOS call: an ordinary
; stop at 0005h with the call's return
; on the program's stack, so Fn+5 goes
; on into the call.

filtBrk:
  pop af
  ld (RegHL),hl  ; Keep HL.
  ld hl,BDOSV    ; PC: the BDOS entry,
  ld (BrkIn),hl  ; and broken in, so a
  jr brkAt       ; step stops here too.

; BDOS function 0: stop with PC at the
; call's return.

filtZ:
  ld (RegHL),hl  ; Keep HL.
  ld (RegBC),bc  ; Keep BC.
  pop hl         ; The return address.
  ld c,WHYFN0    ; Why.
  jr tdbHold     ; Keep PC and AF.

; The program returned through the
; address the Debugger put on its stack.

tdbRet:
  ld (RegHL),hl  ; Keep HL.
  ld l,WHYRET    ; Why.
  jr noPc

; JP 0 reached the RAM BIOS warm-boot
; entry, which points here.

tdbBoot:
  ld (RegHL),hl  ; Keep HL.
  ld l,WHYJP0    ; Why.

noPc:
  ld (RegBC),bc  ; Keep BC.
  ld c,l         ; The reason.
  ld hl,0        ; PC: none.
  jr tdbHold     ; Keep PC and AF.

; The breakpoint handler, at RST 30h: PC
; backs up over the RST. Every stop
; keeps AF through the two bytes below
; the program's SP that the stop has
; already used, so a breakpoint costs
; the program two bytes of stack.

tdbBrk:
  ld (RegHL),hl  ; Keep HL.
  pop hl         ; The return address,
                 ; past the RST.
  dec hl         ; The breakpoint's
                 ; address.

brkAt:
  ld (RegBC),bc  ; Keep BC: C carries
                 ; the reason.
  ld c,WHYBP     ; Why.

; HL is PC, C the reason, BC and
; HL kept.

tdbHold:
  ld (RegPC),hl  ; PC.
  push af        ; AF, into the bytes
                 ; just used,
  pop hl         ; as F, A.
  ld (RegAF),hl  ; Kept.
  ld a,c         ; The reason.

; The common stop: A the reason, PC, AF,
; BC and HL saved, SP the program's.
;
; Save the rest and stop.

tdbStop:
  ld (RegSP),sp  ; The program's SP.
  ld (RegDE),de  ; DE.
StepSP    EQU   $+1
  ld sp,0        ; On under stepRun's
                 ; frame.
  ld (Why),a     ; Keep the reason.
  ld (RegIX),ix  ; IX.
  ld (RegIY),iy  ; IY.
  ex af,af'      ; The alternate set:
  push af        ; AF',
  exx            ; BC', DE', HL'.
  ld (RegBC2),bc    ; Kept,
  ld (RegDE2),de    ; kept,
  ld (RegHL2),hl    ; kept.
  exx            ; Back.
  pop hl         ; AF'.
  ld (RegAF2),hl    ; Kept.
  ex af,af'      ; Back.
  ld a,i         ; I, and IFF2 in P/V.
  ld (RegI),a    ; Kept.
  ld a,$F3       ; DI for the next run
  jp po,.iff     ; when IFF2 is off,
  ld a,$FB       ; EI when it is on:

; before its jump.

.iff:
  ld (resIe),a   ; Kept.
  call bpOut     ; Take the breakpoints
                 ; out.
  call unBoot    ; And the warm-boot
                 ; entry back.

; Every run starts in stepRun, so every
; stop returns to stepRun's caller, on
; the stack stepRun left. Carry when the
; program stopped for a reason other
; than the step's own breakpoints.

BrkIn     EQU   $+1
  ld hl,0        ; Ctrl+Esc broke in:
  ld a,h         ; the step and the
  or l           ; command it serves
  scf            ; stop.
  ret nz
  ld a,(Why)     ; At a breakpoint?
  or a           ; WHYBP is 0.
  scf            ; An exit, which the
                 ; caller
  ret nz         ; shows.

; Is there a permanent breakpoint at PC?
; Carry if so.
; Out carry.

bpAtPc:
  ld hl,(RegPC)  ; PC.
  call bpFind    ; In a slot?
  ccf            ; Carry if so.
  ret

; Put the RAM BIOS warm-boot entry back
; as it was.

unBoot:
  ld hl,OWboot   ; Its three bytes.

; Copy three bytes from HL over the
; warm-boot entry.

toBoot:
WbAt      EQU   $+1
  ld de,0        ; Back.

; Copy three bytes from HL to DE.

copy3:
  ld bc,3        ; Three.
  ldir           ; Copied.
  ret            ; Return.

; JP tdbBoot, for the warm-boot

JpBoot:   DB    $C3
  DW tdbBoot     ; entry while the
                 ; program runs.

; One step, into calls when A is 1.
; Carry when the program stopped for a
; reason other than the step: an exit,
; HALT, a permanent breakpoint, a vector
; RST, or bytes that are no instruction.
; In A. Out carry.

stepInto:
  ld a,1         ; Into calls.

step1:
  ld (StepIn),a  ; The mode.
  call cgFree    ; SucRec and ActList
                 ; take the row buffer.
  ld hl,0        ; No call stepped over
  ld (OverAt),hl    ; yet.
  ld hl,(RegPC)  ; Decode at PC
  call tDecode   ; into the record.
  jr nc,.valid   ; An instruction.
  call refuse    ; Not one: say so.
  ISTR "no form"

; Where can it go?

.valid:
  call tSucc     ; Its successors.

; HALT?

  ld a,(SucRec+1)
  bit 1,a        ; Test.
  jr z,.notHalt  ; No.
  call refuse    ; Report it.
  ISTR "HALT"    ; Not taken.

; An RST on the breakpoint vector?

.notHalt:

; The flow.

  ld a,(DecFlow)
  cp 8           ; RST?
  jr nz,.notRst  ; No.

; Its address.

  ld a,(SucRec+2)

; The loader sets the vector here.

  cp VECTOR      ; The vector?
  jr nz,.notRst  ; No.
  call refuse    ; Report it: not taken.
  ISTR "RST 30h"

; A store to the vector, LD (nn),r with
; nn at it?

.notRst:

; The kind of its word:

  ld a,(DecKind)
  cp K_ADRD      ; (nn) stored to?
  jr nz,.self    ; No.

; nn.

  ld hl,(DecVal)
  ld a,h         ; In page zero?
  or a           ; Test.
  jr nz,.self    ; No.
  ld a,l         ; Its offset

; The loader sets the vector here.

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
  ld (ActN),a    ; Empty.

; A call?

  ld a,(SucRec+1)
  rrca           ; Bit 0.
  jr nc,.succs   ; No.
StepIn    EQU   $+1
  ld a,0         ; Into calls?
  or a           ; Test.
  jr z,.over     ; Over: break after it.

; Into: the target,

  ld hl,(SucRec+2)
  call stepOk    ; if it is the
                 ; program's or a
                 ; restart slot.
  jr nc,.succs   ; It is: step into it.

; Break at the step-over address.

.over:

; PC plus the length.

  ld hl,(SucRec+6)
  ld (OverAt),hl    ; For O's SP check.
  jr runAdd      ; Break there, and only
                 ; there.

; Every successor in the
; program's memory.

.succs:
  ld a,(SucRec)  ; How many.
  or a           ; None?
  jr z,stepRun   ; Run.
  dec a          ; A second?
  push af

; The first.

  ld hl,(SucRec+2)
  call stepAt    ; Break there.
  pop af
  jr z,stepRun   ; No.

; The second.

  ld hl,(SucRec+4)
  call stepAt    ; Break there.
  jr stepRun

; One step into calls, off PC, then run
; to OvX unless the step arrived there.
; Carry when the program stopped for
; another reason.
; Out carry.

offTo:
  call stepInto
  ret c
  ld hl,(OvX)
  call cpPc
  ret z          ; Already there.

; Run to HL and the permanent
; breakpoints. Carry when the program
; stopped for another reason. O runs on
; to its address this way.
; In HL. Out carry.

runTo:
  xor a
  ld (ActN),a

runAdd:
  call actAdd

; Run to the active breakpoints and the
; permanent ones, and come back as a
; step does.
; Out carry.

stepRun:
  call actPerm   ; Permanent breakpoints
                 ; too.
  ld (StepSP),sp    ; The stop returns
                    ; from here.

; Run the program from RegPC with the
; breakpoints in ActList. A stop returns
; to stepRun's caller.

goNow:

; The loader sets the vector here.

; Still JP tdbBrk?

  ld hl,(VECTOR+1)
  ld de,tdbBrk   ; Ours.
  or a           ; Compare.
  sbc hl,de      ; The same?
  jr nz,vTaken   ; No: a breakpoint
                 ; would not stop.
  call dmaBack   ; The program's DMA
                 ; address.
  call bpIn      ; Write the
                 ; breakpoints.
  ld hl,JpBoot   ; Point the warm-boot
                 ; entry
  call toBoot    ; at us.
  ld a,h         ; Not 0. The guest may
  ld (Change),a  ; write anywhere.
  call lcdPlay
  ld hl,0        ; Not broken in yet.
  ld (BrkIn),hl

; Before ABI 6.10 TEC_SVC could change
; the project's volume.

  ld a,($C007)   ; Tecos ABI, minor
  cp 10
  jr nc,.svcSafe
  call noIndex

.svcSafe:
  ld hl,(RegPC)  ; Resume at PC

; through a JP set here.

  ld (resume+1),hl
  ld a,(RegI)    ; I.
  ld i,a         ; Loaded.
  di             ; No interrupt may push
                 ; while SP is in the
                 ; image.
  ld sp,RegAF2   ; Pop the alternate
                 ; set:
  ex af,af'      ; switch,
  exx            ; and
  pop af         ; AF',
  pop bc         ; BC',
  pop de         ; DE',
  pop hl         ; HL'.
  exx            ; Back,
  ex af,af'      ; and back.
  ld sp,RegAF    ; Pop the image:
  pop af         ; AF,
  pop bc         ; BC,
  pop de         ; DE,
  pop hl         ; HL,
  pop ix         ; IX,
  pop iy         ; IY.
  ld sp,(RegSP)  ; The program's SP.

; DI or EI, written above.

resIe:
  nop            ; Set before each run.

; Resume.

resume:
  jp 0           ; Set to PC above.

; The program holds the breakpoint
; vector, or the step would store to it:
; nothing is run, and the command ends
; where the program stands.

vTaken:
  call say       ; Say so.

; With /V another vector serves.

  ISTR "vector taken"

; Back to the key loop from any depth.

  ld sp,TdbStk   ; The command stack.
  call showStop  ; Show where.
  jp cmdLoop     ; And on.

; Carry when HL is outside the program's
; memory, 0100h to the arena.
; In HL. Out carry.

outside:
  push de        ; Keep DE.
  ld a,h         ; Below 0100h?
  or a           ; Page zero.
  scf            ; Outside.
  jr z,.out      ; Yes.

; At or above the session?

  ld de,SESSION-3-SVCGAP
  call cpHD      ; Carry when below.
  ccf            ; Carry when outside.

; Return.

.out:
  pop de         ; Restore DE.
  ret            ; Carry: outside.

; Carry when a step may not break at HL:
; outside the program and outside the
; slots of RST 1 to RST 5, 0008h to
; 002Fh. RST 0's slot, the trap at RST 6
; and RST 7's are never patched.
; In HL. Out carry.

stepOk:
  ld a,h         ; Above page zero:
  or a           ; the program's
  jr nz,outside  ; memory or not.
  ld a,l
  sub 8          ; 0008h to 002Fh.
  cp $30-8
  ccf            ; Carry outside them.
  ret

; Break at HL; outside the program, at
; the return on the stack.
; In HL.

stepAt:
  call stepOk    ; Outside?
  jr nc,actAdd   ; Inside: break there.
  ld hl,(RegSP)  ; Outside: the word at
                 ; SP,

; or for a RET, which pops

  ld a,(DecFlow)
  sub 9          ; the word at SP, the
                 ; one
  cp 3           ; above it.
  jr nc,.word    ; Not a RET.
  inc hl         ; Two bytes
  inc hl         ; up.

; Where a jump or a return out of the
; program comes back.

.word:
  call ldDE      ; Its two bytes,
  ex de,hl       ; in HL: break there.

; Add HL to the breakpoints of the next
; run, unless it is outside the program
; and the restart slots, at PC, already
; there, or the list is full.
; In HL.

actAdd:
  call stepOk    ; Outside?
  ret c          ; Never patched.
  call cpPc      ; instruction would
  ret z          ; Skip it.
  push bc        ; Keep BC.
  ld de,ActList  ; The list.
  ld a,(ActN)    ; Its length.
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
  ld a,(ActN)    ; Full?
  cp NACT        ; At the limit?
  jr nc,.done    ; Then not.
  inc a          ; One more.
  ld (ActN),a    ; Counted.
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

; Write an RST over each active
; breakpoint, keeping its byte.

bpIn:
  ld hl,ActList  ; The list.
  ld a,(ActN)    ; Its length.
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

  ld a,RSTOP     ; The RST.
  ld (de),a      ; Written.
  djnz .one      ; All.
  ret            ; Return.

; Put back every active breakpoint's
; byte, last first, and empty the list.
; A breakpoint the program has stored
; over keeps the program's byte, and
; OwAt is its address, for the stop to
; report.

bpOut:
  xor a          ; None overwritten
  ld (OwAt+1),a  ; yet.
  ld a,(ActN)    ; How many.
  or a           ; None?
  ret z          ; Nothing to do.
  ld b,a         ; Count.
  ld c,a         ; The last entry's
  add a,a        ; last byte: three
  add a,c        ; bytes each.
  ld hl,ActList-1
  call addA

; One breakpoint, from the last.

.one:
  ld c,(hl)      ; The byte it replaced.
  dec hl
  ld d,(hl)      ; Its address.
  dec hl
  ld e,(hl)
  dec hl         ; The entry before.
  ld a,(de)      ; Still the breakpoint?

; The loader sets the vector here.

  cp RSTOP       ; Test.
  ld a,c
  jr z,.put      ; Yes: put that back.
  ld (OwAt),de   ; No: the program wrote
                 ; here,
  ld a,(de)      ; and its byte stays.

; Write the byte.

.put:
  ld (de),a      ; Restored.
  djnz .one      ; All.
  xor a          ; The list is empty.
  ld (ActN),a    ; Kept.
  ret            ; Return.

; Add the permanent breakpoints to the
; active list.

actPerm:
  ld hl,BpTab    ; The table.
  ld b,NBP       ; All slots.

; One slot.

.one:
  call ldDE      ; Its address,
  push hl        ; zero when free.
  ex de,hl
  ld a,h         ; Free?
  or l           ; Test.

; Add it.

  call nz,actAdd
  pop hl         ; The next slot.
  djnz .one      ; All.
  ret            ; Return.

; Execute DJNZ $, JR $, JR cc,$ and JP $
; here: a successor equal to PC cannot
; carry a breakpoint. No carry when done
; without running; carry when the
; instruction must run.
; Out carry.

selfStep:
  ld hl,(RegPC)  ; PC.

; The first successor.

  ld de,(SucRec+2)
  or a           ; Clear carry.
  sbc hl,de      ; The same?
  scf            ; No: run it.
  ret nz         ; Return.

; The flow.

  ld a,(DecFlow)
  cp 5           ; DJNZ?
  jr nz,.loop    ; No.
  ld hl,RegBC+1  ; B.
  dec (hl)       ; Count down.
  ret nz         ; Still looping: done,
                 ; no carry.

; Fall through to the next instruction.

.next:

; PC plus the length.

  ld hl,(SucRec+4)
  ld (RegPC),hl  ; Is PC.
  or a           ; Done.
  ret            ; No carry.

; A return, JR $, JP $ or a condition:
; taken or not?

.loop:
  cp 9           ; A return to PC, as
  jr c,.jumps    ; when a recursive
  cp 12          ; call returns to the
  jr nc,.jumps   ; address O stops at,
  cp 10          ; is no loop. RET cc?
  jr nz,.pop     ; No: taken.
  call condTrue  ; Taken?
  jr nc,.next    ; No: on.

.pop:
  ld hl,(RegSP)  ; Pop the return
  inc hl         ; address, which is
  inc hl         ; PC.
  ld (RegSP),hl
  or a           ; Done.
  ret            ; No carry.

; JR $, JP $ or JR cc,$.

.jumps:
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
  pop hl         ; Leave step1 too: it
                 ; stopped.
  call refuse    ; Say so, to step1's
                 ; caller.
  ISTR "loops on itself"

; Print the message after the call and
; return to the caller's caller with
; carry: a step or a check that stops
; there.
; Out carry.

refuse:
  pop hl         ; The message.
  call istr      ; Printed.
  scf            ; Refused.
  ret            ; To the caller's
                 ; caller.

; Carry when DecRec's condition holds in
; the saved F.
; Out carry.

condTrue:

; 0-7: NZ Z NC C PO PE P M.

  ld a,(DecCond)
  ld b,a         ; Keep it.
  srl a          ; The flag:
  ld hl,CcFlag   ; Z, C, P/V or S.
  call addA

; Is it set?

  ld a,(RegAF)   ; F.
  and (hl)       ; The flag.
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

; The flag each condition pair tests: Z,
; C, P/V, S.

CcFlag:   DB    $40,$01,$04,$80

; Fn+5 runs from PC to a permanent
; breakpoint or an exit, stepping off a
; breakpoint at PC first. In Code with
; the selection moved off PC, it runs to
; the selected line instead.

lcdRun:
  ld a,(LcdView)
  or a
  jr nz,.run     ; Not Code.
  ld a,(CdFree)
  or a
  jr z,.run      ; The selection is PC.
  call markCode
  jr c,.run
  call cdType
  jr c,.run
  call cpPc
  jp nz,lcdHere

.run:
  call cdFollow
  call cgFree    ; ActList takes the row
                 ; buffer.
  call bpAtPc    ; A breakpoint at PC?
  jr nc,.bps     ; No.
  call stepInto  ; One step, off the
                 ; breakpoint.
  jr c,showStop  ; The step stopped
                 ; elsewhere.

; Only the permanent breakpoints.

.bps:
  ld hl,0        ; actAdd takes no stop
                 ; at 0000h.
  call runTo
  jp coTest

; Fn+8: one step into calls, then the
; stop display.

lcdStep:
  call cdFollow
  call stepInto  ; Step.
