; Fixed eight-byte compiler symbols.
; Four immutable key bytes contain name,
; kind and namespace flags. Four payload
; bytes hold runtime offset and aux.
; Binary search needs no row index.
; Private scratch is nonreentrant.

; Init disjoint owned arena HL..DE.
; Base is at least0100h. Empty/partial
; record spans are valid. Existing rows
; are discarded without zeroing bytes.
; A0/clear succeeds; A3/set preserves
; old bounds. AF/BC/DE/HL change.
; IX/IY and alternate banks survive.
; No IO or heap allocation.

SINIT:
  ld a,h
  or a           ; page zero not owned
  jp z,SIBAD
  push hl        ; save proposed base
  or a
  sbc hl,de      ; base versus limit
  pop hl
  jr c,SIOK
  jp nz,SIBAD    ; inverted:refuse

SIOK:
  ld (SBASE),hl  ; publish arena base
  ld (SEND),hl   ; empty allocated span

; owned exclusive limit

  ld (SLIMIT),de
  xor a          ; success, clear carry
  ret

SIBAD:
  ld a,3         ; invalid bounds/state
  scf
  ret

; Find packet HL's four immutable keys.
; Packet is eight readable owned bytes,
; disjoint from private scratch/stack.
; It may overlap live rows/free space.
; A0/clear returns owned row HL; A1/set
; gives insertion cursor, not live row.
; A3/set means invalid bounds/state.
; Only scratch and CPU frames change.
; Table rows/bounds remain intact.
; AF/BC/DE/HL change; IX/IY and
; alternate banks survive.
; All four key bytes stay immutable.

SLOOKUP:
  call SCOPY     ; copy key and payload
  jp SLOCATE

; Get or insert eight-byte packet HL.
; Same packet ownership as SLOOKUP.
; Existing keys keep old payload.
; A0/clear means existing; A1/clear new.
; A2/set means no full row fits;
; A3/set means invalid bounds/state.
; Whole reservation precedes writes.
; Failure preserves live rows and end.
; AF/BC/DE/HL change; IX/IY and
; alternate banks survive. Row pointers
; expire at next structural insertion.
; No IO.

SENTER:
  call SCOPY     ; source may alias row
  call SLOCATE
  jr nc,SEXIST
  cp 1           ; insert missing only
  jr z,SMISSING
  scf            ; keep failure carry
  ret

SEXIST:
  xor a          ; keep existing payload
  ret

SMISSING:
  ld (SMID),hl   ; save candidate cursor

; owned exclusive limit

  ld hl,(SLIMIT)
  ld de,(SEND)   ; allocated end
  or a
  sbc hl,de      ; unallocated bytes
  ld bc,8        ; whole symbol record
  or a
  sbc hl,bc
  jr c,SFULL     ; whole row must fit
  ld hl,(SEND)   ; allocated end
  ld de,(SMID)   ; insertion cursor
  or a
  sbc hl,de      ; upward move length
  ld b,h         ; move count high byte
  ld c,l         ; move count low byte
  ld a,b         ; test complete count
  or c           ; skip zero-byte LDDR
  jr z,SSTORE
  ld hl,(SEND)   ; allocated end
  ld de,7        ; last moved byte
  add hl,de
  ex de,hl
  ld hl,(SEND)   ; allocated end
  dec hl         ; last live byte
  lddr           ; move overlapping rows

SSTORE:
  ld hl,SREC     ; saved input packet
  ld de,(SMID)   ; insertion cursor
  ld bc,8        ; saved packet bytes
  ldir           ; copy complete packet
  ld hl,(SEND)   ; allocated end
  ld de,8        ; one complete row
  add hl,de      ; new extent fits
  ld (SEND),hl   ; publish new live end
  ld hl,(SMID)   ; candidate row cursor
  ld a,1         ; new row, clear carry
  or a
  ret

SFULL:
  ld a,2         ; arena full
  scf
  ret

; Copy eight readable packet bytes HL to
; SREC before search/overlapping move.
; Source may span live rows and
; free bytes, outside scratch/stack.
; A survives; flags/BC/DE/HL change.

SCOPY:
  ld de,SREC     ; private packet copy
  ld bc,8        ; key and payload
  ldir           ; copy complete packet
  ret

; Check initialized ordered bounds and
; complete eight-byte live extent.
; Caller owns disjoint arena and
; preserves bounds/key invariants.
; A0/clear means valid; A3/set invalid.
; Main registers change. Only private
; bound words are read; no arena access.

SRANGE:
  ld hl,(SBASE)  ; owned arena base
  ld a,h
  or a           ; initialized base
  jp z,SIBAD
  ld de,(SEND)   ; allocated end
  or a
  sbc hl,de      ; base <= live end
  jr c,SRLIMIT
  jp nz,SIBAD

SRLIMIT:
  ld hl,(SEND)   ; allocated end

; owned exclusive limit

  ld de,(SLIMIT)
  or a
  sbc hl,de      ; live end <= limit
  jr c,SRALIGN
  jp nz,SIBAD

SRALIGN:
  ld hl,(SEND)   ; allocated end
  ld de,(SBASE)  ; owned arena base
  or a
  sbc hl,de
  ld a,l         ; low offset byte
  and 7          ; complete rows only
  jp nz,SIBAD
  xor a
  ret

; Binary lower bound on four key bytes.
; A0/clear returns live row HL; A1/set
; gives insert cursor; A3/set invalid.
; Midpoint is row-aligned half(high-low)
; plus low, never wrapping addresses.
; Main registers/search scratch change;
; no arena writes. Keys stay immutable.

SLOCATE:
  call SRANGE
  ret c          ; refuse invalid state
  ld hl,(SBASE)  ; owned arena base
  ld (SLO),hl    ; lower search bound
  ld hl,(SEND)   ; allocated end
  ld (SHI),hl    ; upper search bound

SLOOP:
  ld hl,(SHI)    ; upper search bound
  ld de,(SLO)    ; lower search bound
  or a
  sbc hl,de      ; interval byte size
  ld a,h
  or l           ; empty search interval
  jr z,SABSENT
  srl h          ; unsigned half offset
  rr l           ; half byte distance
  ld a,l         ; low offset byte
  and $F8        ; whole record offset
  ld l,a         ; row-aligned offset
  add hl,de      ; midpoint fits
  ld (SMID),hl   ; save candidate cursor
  ld de,SREC     ; private packet copy
  ld b,4         ; four key bytes

SCMP:
  ld a,(de)      ; packet key byte
  cp (hl)        ; packet vs row byte
  jr c,SLOWER
  jr nz,SHIGHER
  inc de         ; next packet key byte
  inc hl         ; next stored key byte
  djnz SCMP
  ld hl,(SMID)   ; candidate row cursor
  xor a          ; match, clear carry
  ret

SLOWER:
  ld hl,(SMID)   ; candidate row cursor
  ld (SHI),hl    ; upper search bound
  jr SLOOP       ; discard upper half

SHIGHER:
  ld hl,(SMID)   ; candidate row cursor
  ld de,8        ; one complete row
  add hl,de      ; exclude tested row
  ld (SLO),hl    ; lower search bound
  jr SLOOP

SABSENT:
  ld hl,(SLO)    ; insertion position
  ld a,1         ; not allocated yet
  scf
  ret
SBASE:    DW    0
SEND:     DW    0
SLIMIT:   DW    0
SLO:      DW    0
SHI:      DW    0
SMID:     DW    0
SREC:     DS    8
