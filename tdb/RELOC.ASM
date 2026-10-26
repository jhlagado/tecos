TRELOC: EXX                 ; switch to the spare set
        LD C,A              ; C' holds the page difference
        LD B,0              ; B' is the empty bitmap shifter
        EXX                 ; back to the copy registers
.LP:    LD A,B              ; test the remaining count
        OR C                ; zero when nothing is left
        RET Z               ; done
        LD A,(HL)           ; fetch the source byte
        EXX                 ; to the bitmap registers
        SLA B               ; next mark bit into carry
        JR NZ,.G            ; shifter still holds bits
        LD B,(IX+0)         ; load the next bitmap byte
        INC IX              ; advance the bitmap pointer
        SLL B               ; bit 7 to carry, sentinel in
.G:     JR NC,.N            ; unmarked byte: copy as is
        ADD A,C             ; marked byte: add the difference
.N:     EXX                 ; back to the copy registers
        LD (DE),A           ; store the byte
        INC HL              ; next source byte
        INC DE              ; next destination byte
        DEC BC              ; one fewer to go
        JR .LP              ; loop
