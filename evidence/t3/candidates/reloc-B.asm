TRELOC: LD (DL+1),A     ; patch the difference into the code
 LD A,B                 ; test for zero length
 OR C
 RET Z                  ; nothing to copy
 EXX                    ; shadow B holds the bitmap bits
 JR LD0                 ; first byte needs a bitmap load
LOOP: EXX               ; switch to the bit state
 SLA B                  ; next bit into carry
 JR NZ,GO               ; sentinel not reached yet
LD0: LD B,(IX+0)        ; fetch the next bitmap byte
 INC IX                 ; advance the bitmap pointer
 SCF                    ; sentinel bit
 RL B                   ; bit 7 into carry, sentinel in
GO: EXX                 ; back to the copy registers
 JR NC,CP               ; unmarked byte: plain copy
DL: LD A,0              ; the page difference (patched)
 ADD A,(HL)             ; add the source byte
 LD (DE),A              ; store it
 INC DE                 ; advance destination
 CPI                    ; advance source, count down
 JR J                   ; join
CP: LDI                 ; copy one byte
J: JP PE,LOOP           ; more bytes left
 RET                    ; done
