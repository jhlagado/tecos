; TSUCC: list where control can go after the instruction at PC.
; in   IX = the decoded record, IY = the register image, DE = the output
; out  the 8-byte successor record at DE
; The record is built on the stack (step-over, successor 1, successor 0,
; then count and flags) and copied out with one LDIR. The output pointer
; waits in DE' meanwhile, so BC', DE' and HL' are not preserved.
TSUCC:
        exx                     ; park the output pointer in DE'
        ld      hl,TAB          ; descriptor table
        ld      c,(ix+2)        ; flow class
        ld      b,0
        add     hl,bc
        ld      a,(hl)          ; A = descriptor bits
        ld      d,b             ; DE = 0: the zero word, and D = 0
        ld      e,b             ;   for the offset add below
        ld      l,(iy+14)       ; HL = PC
        ld      h,(iy+15)
        ld      c,(ix+0)        ; + length (B is still 0)
        add     hl,bc           ; HL = N, the next address
        ld      c,1             ; BC = flags 0, count 1
        push    de              ; step-over = 0
        rra                     ; bit 0: call or RST
        jr      nc,.n1
        pop     de              ; drop the zero
        push    hl              ; step-over = N
        inc     b               ; flags bit 0
.n1:    push    de              ; successor 1 = 0
        rra                     ; bit 1: two successors
        jr      nc,.n2
        pop     de              ; drop the zero
        push    hl              ; successor 1 = N
        inc     c               ; count 2
.n2:    rra                     ; bit 2: HALT
        jr      nc,.n3
        ld      bc,0200h        ; flags bit 1, count 0
.n3:    rra                     ; bit 3: successor 0 is not N
        jr      nc,.s0          ; seq: successor 0 = N
        rra                     ; bit 4: an operand target
        jr      c,.tgt
        rra                     ; bit 5: the word at SP
        jr      c,.ret
        ld      a,(ix+3)        ; jpind: 0 HL, 1 IX, 2 IY
        add     a,a
        add     a,6             ; image offset of that register
        push    iy              ; base = the image
.j:     pop     hl              ; HL = base
        ld      e,a             ; DE = offset (D = 0)
        add     hl,de
.word:  ld      a,(hl)          ; HL = the word at HL
        inc     hl
        ld      h,(hl)
        ld      l,a
.s0:    push    hl              ; successor 0
        push    bc              ; count, flags
        exx                     ; DE = the output again
        ld      hl,0
        add     hl,sp           ; HL = the record on the stack
        ld      bc,8
        ldir                    ; copy it out
        ld      sp,hl           ; drop it
        ret
.tgt:   ld      a,(ix+4)        ; operand count n: the target is
        add     a,a             ;   the last operand's value, at
        add     a,a             ;   4n+3 (n = 0 for HALT reads the
        add     a,2             ;   zero bytes at +3)
        push    ix              ; base = the record
        jr      .j
.ret:   ld      l,(iy+12)       ; HL = the image's SP
        ld      h,(iy+13)
        jr      .word           ; successor 0 = the word there

; Descriptor per flow class: bit 0 call/RST, 1 two successors, 2 HALT,
; 3 successor 0 not N, 4 operand target, 5 word at SP; JP (rr) has bit 3 only.
TAB:    DB      0               ; 0 seq
        DB      8+16            ; 1 jp
        DB      2+8+16          ; 2 jpcc
        DB      8+16            ; 3 jr
        DB      2+8+16          ; 4 jrcc
        DB      2+8+16          ; 5 djnz
        DB      1+8+16          ; 6 call
        DB      1+2+8+16        ; 7 callcc
        DB      1+8+16          ; 8 rst
        DB      8+32            ; 9 ret
        DB      2+8+32          ; 10 retcc
        DB      8+32            ; 11 retn, reti
        DB      8               ; 12 jpind
        DB      4+8+16          ; 13 halt
