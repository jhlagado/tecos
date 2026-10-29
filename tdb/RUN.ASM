; Running the program: breakpoints, the filter, the stops and stepping.
;
; The register image is F A C B E D L H, IX, IY, SP, PC, as TSUCC reads it.
; A stop saves every register into it, takes the breakpoints out and puts
; the warm-boot entry back; going reverses that.

NBP         EQU     8                   ; Permanent breakpoints.
NACT        EQU     12                  ; Breakpoints written at once.

; Stop reasons: what stopped the program.

whyBp       EQU     0                   ; A breakpoint.
whyRet      EQU     1                   ; It returned.
whyJp0      EQU     2                   ; JP 0.
whyFn0      EQU     3                   ; BDOS function 0.

;@ROUTINE
; The BDOS filter, where 0006h points: function 0 stops the program, every
; other call goes on to the BDOS with the registers as they came, and
; the DMA address that functions 26 and 13 set is kept. Function 13 takes
; no arguments, so its DE is free.

tdbFilt: ; Filter a BDOS call.
    LD   A,C                            ; The function.
    OR   A                              ; Zero?
    JR   Z,filtZ                        ; The program ends here.
    CP   13                             ; Resetting the disks?
    JR   NZ,.d26                        ; No.
    LD   DE,DEFTAIL                     ; The DMA address is 0080h again.
    JR   .dma                           ; Kept.
.d26: ; Setting the DMA address?
    CP   26                             ; Function 26?
    JR   NZ,.on                         ; No.
.dma: ; The program's DMA address.
    LD   (pDma),DE                      ; Kept, for each run after a stop.
.on: ; On to the BDOS.
    DB   $C3                            ; JP to the real BDOS,
filtTo:  DW      0                      ; set at load.
filtZ: ; BDOS function 0: stop with PC at the call's return.
    LD   (rHL),HL                       ; Keep HL.
    LD   (rBC),BC                       ; Keep BC.
    POP  HL                             ; The return address.
    LD   C,whyFn0                       ; Why.
    JR   tdbHold                        ; Keep PC and AF.

;@ROUTINE
; The breakpoint handler, at RST 30h: PC backs up over the RST. Every stop
; keeps AF through the two bytes below the program's SP that the stop has
; already used, so a breakpoint costs the program two bytes of stack.

tdbBrk: ; A breakpoint.
    LD   (rHL),HL                       ; Keep HL.
    POP  HL                             ; The return address, past the RST.
    DEC  HL                             ; The breakpoint's address.
    LD   (rBC),BC                       ; Keep BC: C carries the reason.
    LD   C,whyBp                        ; Why.
tdbHold: ; HL is PC, C the reason, BC and HL kept.
    LD   (rPC),HL                       ; PC.
    PUSH AF                             ; AF, into the bytes just used,
    POP  HL                             ; as F, A.
    LD   (rAF),HL                       ; Kept.
    LD   A,C                            ; The reason.
    JR   tdbStop                        ; Save the rest.

;@ROUTINE
; The program returned through the address TDB put on its stack.

tdbRet: ; The program returned.
    LD   (rHL),HL                       ; Keep HL.
    LD   (rBC),BC                       ; Keep BC.
    LD   HL,0                           ; PC: none.
    LD   C,whyRet                       ; Why.
    JR   tdbHold                        ; Keep PC and AF.

;@ROUTINE
; JP 0 reached the RAM BIOS warm-boot entry, which points here.

tdbBoot: ; JP 0.
    LD   (rHL),HL                       ; Keep HL.
    LD   (rBC),BC                       ; Keep BC.
    LD   HL,0                           ; PC: none.
    LD   C,whyJp0                       ; Why.
    JR   tdbHold                        ; Keep PC and AF.

; The common stop: A the reason, PC, AF, BC and HL saved, SP the program's.

tdbStop: ; Save the rest and stop.
    LD   (rSP),SP                       ; The program's SP.
    LD   (rDE),DE                       ; DE.
    LD   SP,hndStk                      ; The handler's own stack.
    LD   (why),A                        ; Keep the reason.
    LD   (rIX),IX                       ; IX.
    LD   (rIY),IY                       ; IY.
    EX   AF,AF'                         ; The alternate set:
    PUSH AF                             ; AF',
    EXX                                 ; BC', DE', HL'.
    LD   (rBC2),BC                      ; Kept,
    LD   (rDE2),DE                      ; kept,
    LD   (rHL2),HL                      ; kept.
    EXX                                 ; Back.
    POP  HL                             ; AF'.
    LD   (rAF2),HL                      ; Kept.
    EX   AF,AF'                         ; Back.
    LD   A,I                            ; I, and IFF2 in P/V.
    LD   (rI),A                         ; Kept.
    LD   A,0                            ; IFF2 as 0 or 1.
    JP   PO,.iff                        ; Off.
    INC  A                              ; On.
.iff: ; Keep it.
    LD   (rIFF),A                       ; Kept.
    CALL bpOut                          ; Take the breakpoints out.
    CALL unBoot                         ; And the warm-boot entry back.
    LD   HL,(stopTo)                    ; Where a stop goes: the command
    JP   (HL)                           ; loop, or the stepper.

;@ROUTINE
; Put the RAM BIOS warm-boot entry back as it was.

unBoot: ; Restore the warm-boot entry.
    LD   HL,oWboot                      ; Its three bytes.
toBoot: ; Copy three bytes from HL over the warm-boot entry.
    LD   DE,(wbAt)                      ; Back.
copy3: ; Copy three bytes from HL to DE.
    LD   BC,3                           ; Three.
    LDIR                                ; Copied.
    RET                                 ; Return.
jpBoot:  DB   $C3                        ; JP tdbBoot, for the warm-boot
         DW   tdbBoot                    ; entry while the program runs.

;@ROUTINE
; Run the program from rPC with the breakpoints in actList. A stop comes
; back through stopTo.

goNow: ; Go, unless the program has taken the vector.
vPat8       EQU     $+1                 ; The loader sets the vector here.
    LD   HL,(VECTOR+1)                  ; Still JP tdbBrk?
    LD   DE,tdbBrk                      ; Ours.
    OR   A                              ; Compare.
    SBC  HL,DE                          ; The same?
    JR   NZ,vTaken                      ; No: a breakpoint would not stop.
    LD   DE,(pDma)                      ; The program's DMA address,
    LD   C,26                           ; which TDB's own reads
    CALL bdos                           ; moved.
    CALL bpIn                           ; Write the breakpoints.
    LD   HL,jpBoot                      ; Point the warm-boot entry
    CALL toBoot                         ; at us.
    LD   HL,(rPC)                       ; Resume at PC
    LD   (resume+1),HL                  ; through a JP set here.
    LD   HL,(rAF2)                      ; The alternate set.
    PUSH HL                             ; AF'.
    EX   AF,AF'                         ; Switch.
    POP  AF                             ; Loaded.
    EX   AF,AF'                         ; Back.
    EXX                                 ; BC', DE', HL'.
    LD   BC,(rBC2)                      ; Loaded,
    LD   DE,(rDE2)                      ; loaded,
    LD   HL,(rHL2)                      ; loaded.
    EXX                                 ; Back.
    LD   A,(rI)                         ; I.
    LD   I,A                            ; Loaded.
    LD   IX,(rIX)                       ; IX.
    LD   IY,(rIY)                       ; IY.
    LD   A,(rIFF)                       ; Interrupts on?
    OR   A                              ; Test.
    LD   A,$F3                          ; DI if not,
    JR   Z,.ie                          ; set it.
    LD   A,$FB                          ; EI if so.
.ie: ; Write it before the jump.
    LD   (resIe),A                      ; DI or EI.
    LD   SP,rImg                        ; Pop the image:
    POP  AF                             ; AF,
    POP  BC                             ; BC,
    POP  DE                             ; DE,
    POP  HL                             ; HL.
    LD   SP,(rSP)                       ; The program's SP.
resIe: ; DI or EI, written above.
    NOP                                 ; Set before each run.
resume: ; Resume.
    JP   0                              ; Set to PC above.

;@ROUTINE
; The program holds the breakpoint vector, or the step would store to it:
; nothing is run, and the command ends where the program stands.

vTaken: ; The vector is the program's.
    CALL say                            ; Say so.
    DB   "vector taken",13,10,0         ; With /V another vector serves.
    JP   afterGo                        ; Show where, and on.

;@ROUTINE IN HL OUT CARRY
; Carry when HL is outside the program's memory, 0100h to the arena.

outside: ; Outside the program?
    PUSH DE                             ; Keep DE.
    LD   A,H                            ; Below 0100h?
    OR   A                              ; Page zero.
    SCF                                 ; Outside.
    JR   Z,.out                         ; Yes.
    LD   DE,(arBase)                    ; At or above the arena?
    LD   A,L                            ; Compare HL
    SUB  E                              ; with it.
    LD   A,H                            ; High byte.
    SBC  A,D                            ; Carry when below.
    CCF                                 ; Carry when outside.
.out: ; Return.
    POP  DE                             ; Restore DE.
    RET                                 ; Carry: outside.

;@ROUTINE IN HL
; Add HL to the breakpoints of the next run, unless it is outside the
; program, at PC, already there, or the list is full.

actAdd: ; One more breakpoint.
    CALL outside                        ; Outside?
    RET  C                              ; Never patched.
    LD   DE,(rPC)                       ; where the program
    CALL cpHD                           ; instruction would
    RET  Z                              ; Skip it.
    PUSH BC                             ; Keep BC.
    LD   DE,actList                     ; The list.
    LD   A,(actN)                       ; Its length.
    LD   B,A                            ; Count.
    OR   A                              ; Empty?
    JR   Z,.add                         ; Add it.
.scan: ; Already there?
    LD   A,(DE)                         ; Low byte.
    CP   L                              ; Same?
    INC  DE                             ; High byte.
    JR   NZ,.skip                       ; No.
    LD   A,(DE)                         ; High byte.
    CP   H                              ; Same?
    JR   Z,.done                        ; Yes: once is enough.
.skip: ; The next entry.
    INC  DE                             ; Past the high byte,
    INC  DE                             ; and the saved byte.
    DJNZ .scan                          ; All of them.
.add: ; Append it.
    LD   A,(actN)                       ; Full?
    CP   NACT                           ; At the limit?
    JR   NC,.done                       ; Then not.
    INC  A                              ; One more.
    LD   (actN),A                       ; Counted.
    EX   DE,HL                          ; DE the address, HL the slot.
    LD   (HL),E                         ; Low byte.
    INC  HL                             ; High byte.
    LD   (HL),D                         ; Kept.
    EX   DE,HL                          ; HL the address again.
.done: ; Return.
    POP  BC                             ; Restore BC.
    RET                                 ; Return.

;@ROUTINE
; Write an RST over each active breakpoint, keeping its byte.

bpIn: ; Patch them in.
    LD   HL,actList                     ; The list.
    LD   A,(actN)                       ; Its length.
    OR   A                              ; None?
    RET  Z                              ; Nothing to do.
    LD   B,A                            ; Count.
.one: ; One breakpoint.
    CALL ldDE                           ; Its address.
    LD   A,(DE)                         ; The original.
    LD   (HL),A                         ; Kept.
    INC  HL                             ; The next entry.
vPat5       EQU     $+1                 ; The loader sets the vector here.
    LD   A,RSTOP                        ; The RST.
    LD   (DE),A                         ; Written.
    DJNZ .one                           ; All.
    RET                                 ; Return.

;@ROUTINE
; Put back every active breakpoint's byte, last first, and empty the list.
; A breakpoint the program has stored over keeps the program's byte, and
; owAt is its address, for the stop to report.

bpOut: ; Take them out.
    XOR  A                              ; None overwritten
    LD   (owAt+1),A                     ; yet.
    LD   A,(actN)                       ; How many.
    OR   A                              ; None?
    RET  Z                              ; Nothing to do.
    LD   B,A                            ; Count.
    LD   C,A                            ; Address the last entry:
    LD   HL,actList-3                   ; three bytes each,
.end: ; Step to it.
    INC  HL                             ; One,
    INC  HL                             ; two,
    INC  HL                             ; three.
    DEC  C                              ; Count.
    JR   NZ,.end                        ; There.
.one: ; One breakpoint, from the last.
    CALL ldDE                           ; Its address.
    LD   A,(DE)                         ; Still the breakpoint?
vPat7       EQU     $+1                 ; The loader sets the vector here.
    CP   RSTOP                          ; Test.
    LD   A,(HL)                         ; The byte it replaced.
    JR   Z,.put                         ; Yes: put that back.
    LD   (owAt),DE                      ; No: the program wrote here,
    LD   A,(DE)                         ; and its byte stays.
.put: ; Write the byte.
    LD   (DE),A                         ; Restored.
    DEC  HL                             ; Back to this entry's start,
    DEC  HL                             ; then
    DEC  HL                             ; to the
    DEC  HL                             ; one
    DEC  HL                             ; before.
    DJNZ .one                           ; All.
    XOR  A                              ; The list is empty.
    LD   (actN),A                       ; Kept.
    RET                                 ; Return.

;@ROUTINE
; Add the permanent breakpoints to the active list.

actPerm: ; Permanent breakpoints.
    LD   IX,bpTab                       ; The table.
    LD   B,NBP                          ; All slots.
.one: ; One slot.
    LD   L,(IX+0)                       ; Its address,
    LD   H,(IX+1)                       ; zero when free.
    LD   A,H                            ; Free?
    OR   L                              ; Test.
    CALL NZ,actAdd                      ; Add it.
    INC  IX                             ; The next slot,
    INC  IX                             ; two bytes on.
    DJNZ .one                           ; All.
    RET                                 ; Return.

;@ROUTINE OUT CARRY
; Is there a permanent breakpoint at PC? Carry if so.

bpAtPc: ; A breakpoint here?
    LD   DE,(rPC)                       ; PC.
    LD   HL,bpTab                       ; The table.
    LD   B,NBP                          ; All slots.
.one: ; One slot.
    LD   A,(HL)                         ; Low byte.
    INC  HL                             ; High byte.
    CP   E                              ; Same?
    JR   NZ,.next                       ; No.
    LD   A,(HL)                         ; High byte.
    CP   D                              ; Same?
    SCF                                 ; Yes.
    RET  Z                              ; Carry.
.next: ; The next.
    INC  HL                             ; Past it.
    DJNZ .one                           ; All.
    OR   A                              ; None.
    RET                                 ; No carry.

;@ROUTINE
; G [addr] [,bp...]: run from PC, or addr, with temporary breakpoints.

cmdGo: ; Go.
    CALL argPeek                        ; A start, unless the first
    CP   ','                            ; is a comma's breakpoint.
    JR   Z,.off                         ; No start.
    CALL getAddr                        ; A start?
    JR   C,.off                         ; None.
    LD   (rPC),HL                       ; Run from there.
.off: ; Step off a breakpoint at PC first.
    CALL bpAtPc                         ; One here?
    JR   NC,.bps                        ; No.
    LD   A,1                            ; Into calls.
    CALL step1                          ; One step, off the breakpoint.
    JP   C,showStop                     ; The step stopped elsewhere.
.bps: ; The temporary breakpoints, after the step's.
    XOR  A                              ; None yet.
    LD   (actN),A                       ; Empty.
.bp: ; One?
    CALL getAddr                        ; Its address.
    JR   C,.go                          ; No more.
    CALL actAdd                         ; Add it.
    JR   .bp                            ; More.
.go: ; Run.
    CALL actPerm                        ; With the permanent breakpoints.
    LD   HL,afterGo                     ; A stop comes back here.
    LD   (stopTo),HL                    ; Set.
    JP   goNow                          ; Run.
afterGo: ; Stopped.
    LD   SP,tdbStk                      ; The command stack.
    CALL showStop                       ; Show where.
    JP   cmdLoop                        ; And on.

;@ROUTINE
; T [n] and U [n]: n steps, into calls or over them.

cmdT: ; Into calls.
    LD   A,1                            ; Into.
    JR   steps                          ; Step.
cmdU: ; Over calls.
    XOR  A                              ; Over.
steps: ; Step n times, A the mode.
    LD   (stepIn),A                     ; Keep the mode.
    CALL getAddr                        ; A count?
    JR   NC,.n                          ; Yes.
    LD   HL,1                           ; One.
.n: ; Count them.
    LD   (stepN),HL                     ; Kept.
.loop: ; One step.
    LD   A,(stepIn)                     ; The mode.
    CALL step1                          ; Step.
    JP   C,showStop                     ; It stopped for another reason.
    LD   HL,(stepN)                     ; Count.
    DEC  HL                             ; One done.
    LD   (stepN),HL                     ; Kept.
    LD   A,H                            ; Any left?
    OR   L                              ; Test.
    JP   Z,showStop                     ; Done: show where.
    LD   HL,(rPC)                       ; Show this line
    LD   B,1                            ; as one listed line.
    CALL listN                          ; Show it.
    JR   .loop                          ; The next.

;@ROUTINE IN A OUT CARRY
; One step, into calls when A is 1. Carry when the program stopped for a
; reason other than the step: an exit, HALT, a permanent breakpoint, a
; vector RST, or bytes that are no instruction.

step1: ; One step.
    LD   (stepIn),A                     ; The mode.
    LD   HL,(rPC)                       ; Decode at PC.
    LD   IX,decRec                      ; Into the record.
    CALL TDECODE                        ; Decode it.
    JR   NC,.valid                      ; An instruction.
    CALL say                            ; Not one.
    DB   "no form",0                    ; Say so.
    SCF                                 ; Stop.
    RET                                 ; Return.
.valid: ; Where can it go?
    LD   IX,decRec                      ; The record.
    LD   IY,rImg                        ; The registers.
    LD   DE,sucRec                      ; The successors.
    CALL TSUCC                          ; Find them.
    LD   A,(sucRec+1)                   ; HALT?
    BIT  1,A                            ; Test.
    JR   Z,.notHalt                     ; No.
    CALL say                            ; Report it.
    DB   "HALT",0                       ; Not taken.
    SCF                                 ; Stop.
    RET                                 ; Return.
.notHalt: ; An RST on the breakpoint vector?
    LD   A,(decRec+2)                   ; The flow.
    CP   8                              ; RST?
    JR   NZ,.notRst                     ; No.
    LD   A,(sucRec+2)                   ; Its address.
vPat6       EQU     $+1                 ; The loader sets the vector here.
    CP   VECTOR                         ; The vector?
    JR   NZ,.notRst                     ; No.
    CALL say                            ; Report it.
    DB   "RST 30h",0                    ; Not taken.
    SCF                                 ; Stop.
    RET                                 ; Return.
.notRst: ; A store to the vector, LD (nn),r with nn at it?
    LD   A,(decRec+5)                   ; The first operand's kind:
    CP   4                              ; (nn)?
    JR   NZ,.self                       ; No.
    LD   HL,(decRec+7)                  ; nn.
    LD   A,H                            ; In page zero?
    OR   A                              ; Test.
    JR   NZ,.self                       ; No.
    LD   A,L                            ; Its offset
vPat9       EQU     $+1                 ; The loader sets the vector here.
    SUB  VECTOR                         ; from the vector:
    CP   3                              ; one of its three bytes?
    JP   C,vTaken                       ; Yes: the step would lose control.
.self: ; Successors equal to PC are executed here.
    CALL selfStep                       ; DJNZ $, JR $ and the like.
    RET  NC                             ; Done without running.
    XOR  A                              ; Build the breakpoints.
    LD   (actN),A                       ; Empty.
    LD   A,(sucRec+1)                   ; A call?
    RRCA                                ; Bit 0.
    JR   NC,.succs                      ; No.
    LD   A,(stepIn)                     ; Into calls?
    OR   A                              ; Test.
    JR   Z,.over                        ; Over: break after it.
    LD   HL,(sucRec+2)                  ; Into: the target,
    CALL outside                        ; if it is the program's.
    JR   NC,.succs                      ; It is: step into it.
.over: ; Break at the step-over address.
    LD   HL,(sucRec+6)                  ; PC plus the length.
    CALL actAdd                         ; Break there,
    JR   .run                           ; and only there.
.succs: ; Every successor in the program's memory.
    LD   A,(sucRec)                     ; How many.
    OR   A                              ; None?
    JR   Z,.run                         ; Run.
    LD   HL,(sucRec+2)                  ; The first.
    CALL .place                         ; Break there.
    LD   A,(sucRec)                     ; A second?
    CP   2                              ; Test.
    JR   C,.run                         ; No.
    LD   HL,(sucRec+4)                  ; The second.
    CALL .place                         ; Break there.
.run: ; Run to one of them.
    CALL actPerm                        ; Permanent breakpoints too.
    LD   HL,aftStep                   ; A stop comes back here.
    LD   (stopTo),HL                    ; Set.
    LD   (stepSP),SP                    ; Our place.
    JP   goNow                          ; Run.
.place: ; Break at HL; outside the program, at the return on the stack.
    CALL outside                        ; Outside?
    JP   NC,actAdd                      ; Inside: break there.
    LD   HL,(rSP)                       ; Outside: the word at SP,
    LD   A,(decRec+2)                   ; or for a RET, which pops
    SUB  9                              ; the word at SP, the one
    CP   3                              ; above it.
    JR   NC,.word                       ; Not a RET.
    INC  HL                             ; Two bytes
    INC  HL                             ; up.
.word: ; Where a jump or a return out of the program comes back.
    LD   E,(HL)                         ; Its
    INC  HL                             ; low and high bytes.
    LD   D,(HL)                         ; Complete.
    EX   DE,HL                          ; In HL.
    JP   actAdd                         ; Break there.
aftStep: ; The step stopped.
    LD   SP,(stepSP)                    ; Back in step1's frame.
    LD   A,(why)                        ; At a breakpoint?
    OR   A                              ; whyBp is 0.
    SCF                                 ; An exit, which the caller
    RET  NZ                             ; shows.
    JP   bpAtPc                         ; A permanent one stops too.

;@ROUTINE OUT CARRY
; Execute DJNZ $, JR $, JR cc,$ and JP $ here: a successor equal to PC
; cannot carry a breakpoint. No carry when done without running; carry
; when the instruction must run.

selfStep: ; A successor at PC?
    LD   HL,(rPC)                       ; PC.
    LD   DE,(sucRec+2)                  ; The first successor.
    OR   A                              ; Clear carry.
    SBC  HL,DE                          ; The same?
    SCF                                 ; No: run it.
    RET  NZ                             ; Return.
    LD   A,(decRec+2)                   ; The flow.
    CP   5                              ; DJNZ?
    JR   NZ,.loop                       ; No.
    LD   HL,rBC+1                       ; B.
    DEC  (HL)                           ; Count down.
    RET  NZ                             ; Still looping: done, no carry.
.next: ; Fall through to the next instruction.
    LD   HL,(sucRec+4)                  ; PC plus the length.
    LD   (rPC),HL                       ; Is PC.
    OR   A                              ; Done.
    RET                                 ; No carry.
.loop: ; JR $, JP $ or a condition: taken or not?
    CP   4                              ; JR cc?
    JR   Z,.cond                        ; Test it.
    CP   2                              ; JP cc?
    JR   NZ,.self                       ; No: JR $ or JP $.
.cond: ; The condition, from F.
    CALL condTrue                       ; Taken?
    JR   NC,.next                       ; No: on.
.self: ; Taken: forever.
    CALL say                            ; Say so.
    DB   "loops on itself",0            ; The message.
    POP  HL                             ; Leave step1 too:
    SCF                                 ; it stopped.
    RET                                 ; To step1's caller.

;@ROUTINE OUT CARRY
; Carry when decRec's condition holds in the saved F.

condTrue: ; Test the condition.
    LD   A,(decRec+3)                   ; 0-7: NZ Z NC C PO PE P M.
    LD   B,A                            ; Keep it.
    SRL  A                              ; The flag:
    LD   C,$40                          ; Z for 0, 1;
    JR   Z,.flag                        ; chosen.
    LD   C,$01                          ; C for 2, 3;
    DEC  A                              ; test.
    JR   Z,.flag                        ; chosen.
    LD   C,$04                          ; P/V for 4, 5;
    DEC  A                              ; test.
    JR   Z,.flag                        ; chosen.
    LD   C,$80                          ; S for 6, 7.
.flag: ; Is it set?
    LD   A,(rAF)                        ; F.
    AND  C                              ; The flag.
    JR   Z,.clear                       ; Clear.
    LD   A,1                            ; Set.
.clear: ; A is 1 when set.
    XOR  B                              ; Odd conditions want it set:
    AND  1                              ; matching
    RET  NZ                             ; is "true" when they differ.
    SCF                                 ; Matched.
    RET                                 ; Carry.
