; Load services and publish records.
; A .SVC file holds the page-0 header
; and image, dependencies and relocation
; data in that order. Command paths read
; directly to final pages via svcfile.
; The private staged entry accepts the
; same file at 0100h. Reserve whole pages
; downwards from the current ceiling.
; Relocate image high bytes by the final
; page. Reuse dead header fields.
;
; SVCHEAD is the lowest service's page.
; DOWN links to the previous owner above
; it. Zero ends the owner list.
;
; INIT returns linked records: link,
; eight-byte name, version and entry
; table address. REGHEAD points to the
; newest record, 0 with none.

; Magic: 'D' followed by SVCFMT.

DMAGIC EQU SVCFMT*256+'D'
DF EQU $0100     ; LOADCOM staging base
DDEP EQU 2       ; dependency count
DFLG EQU 3       ; bit 0 removable, bit
                 ; 7 RST 7 claimed
DREM EQU 4       ; header-relative
                 ; REMOVE
DSIZ EQU 6       ; header/image bytes
DOLD EQU 6       ; saved REGHEAD
DXTR EQU 8       ; extra RAM after image
DOWN EQU 8       ; previous owner page
DREL EQU 10      ; relocation bytes
DSTK EQU 12      ; BDOS/BIOS/CCP stacks

; DSTK: declared stack use in the file,
; remaining room when resident.

DINI EQU 15      ; header-relative INIT
DNAM EQU 17      ; 8 bytes
DHLEN EQU 25     ; image starts here
DRECSZ EQU 13    ; registry record bytes

; Set PZTOP and the word at 0006h to the
; lowest owner's page or the stub
; address when no owner remains.
; Returns carry clear, A = SVCHEAD and
; HL = top. Clobbers AF and HL.

SLTOP:

  ld a,(SVCHEAD)
  ld h,a
  ld l,0         ; page-aligned top
  or a           ; clear return carry
  jr nz,SLT1     ; resident top

; No resident: use the stub address.

  ld hl,(STUBAD)

SLT1:
  ld (PZTOP),hl  ; warm-boot ceiling

  ld (PZBDOS+1),hl
  ret

; Return carry set. Clobbers F. No
; memory writes.

SLFAIL:
  scf
  ret

; Remove the newest resident service.
; Reject removal if INIT/REMOVE is
; active, the top page differs from
; SVCHEAD or removal is disabled. No
; owner: fail.
; Carry set: a check failed or REMOVE
; set carry.
; No loader rollback of REMOVE effects.
; REMOVE must undo any partial changes
; before returning carry set.
; Success frees a claimed RST 7 slot,
; restores REGHEAD/SVCHEAD and the top,
; increments SVCGEN and resets vectors
; into the freed pages.
; Returns carry clear on success.
; Clobbers AF, BC, DE, HL and whatever
; REMOVE changes.

SVCUNL:
  ld a,(SVCBSY)  ; busy guard
  or a
  jr nz,SLFAIL   ; callback active
  ld hl,(PZTOP)
  ld l,a         ; HL at the top's page
  ld a,(SVCHEAD)
  cp h           ; top must match owner
  jr nz,SLFAIL   ; different top
  ld l,DFLG
  bit 0,(hl)     ; the removable flag
  jr z,SLFAIL    ; removal disabled
  push hl        ; save service page
  ld l,DREM
  call SVCCALL   ; REMOVE carry: failure
  call SVCSHUT   ; clear guard, keep C
  pop hl
  ret c          ; REMOVE must undo
  push hl        ; save page for cleanup
  call SVCFRE
  pop hl
  ld l,DOLD      ; saved registry head
  ld de,REGHEAD  ; restore saved heads
  ld bc,3        ; REGHEAD then SVCHEAD
  ldir
  ex de,hl       ; HL at SVCGEN
  inc (hl)
  ex de,hl
  call SLTOP     ; restore next ceiling
  jp PZSWP       ; reset freed vectors

; Install the staged service at 0100h,
; bounded by LOADTOP.
; Carry clear: installed. Carry set:
; SVCRC 0 rejected before INIT, 1 failed
; with pages released, 2 failed with
; pages retained but no records.
; SVCRA is INIT's A after INIT or 0
; after record rejection. Early failures
; leave SVCRA unchanged.
; Clobbers AF, BC, DE, HL and whatever
; INIT and REMOVE change.

SVCLOAD:
  xor a
  ld (SVCRC),a   ; pre-INIT status
  ld a,(SVCBSY)  ; callback busy guard
  or a
  jr nz,SLFAIL
  ld (SlDisk),a  ; private staged caller
  push iy        ; header base is local
  ld iy,DF
  call svcCore
  pop iy
  ret

; IY is the file header, at DF for the
; private staged entry or in LOADBUF.
; SlDisk selects sequential metadata.
; Common validation and installation.

svcCore:
  ld l,(iy)      ; file signature
  ld h,(iy+1)
  ld de,DMAGIC
  sbc hl,de      ; carry clear from OR
  jr nz,SLFAIL   ; wrong magic/format

; Validate header/image extent in file.

  ld c,(iy+DSIZ)
  ld b,(iy+DSIZ+1)
  ld hl,DF       ; legacy extent origin
  call SVCEXT    ; bound header/image
  ret c

; INIT must lie inside the image.

  ld l,(iy+DINI)
  ld h,(iy+DINI+1)
  call SVCIN
  ret c

; REMOVE must also lie inside it.

  ld l,(iy+DREM)
  ld h,(iy+DREM+1)
  call SVCIN
  ret c

SVCNX:

; Allocate pages with base >= SVCFLOOR.

  ld l,(iy+DXTR)
  ld h,(iy+DXTR+1)
  add hl,bc      ; image plus extra RAM
  ret c          ; past 64K
  dec hl         ; H=pages-1
  ld a,(PZTOP+1)
  dec a          ; page below ceiling
  sub h          ; subtract pages-1
  ret c          ; no room under the top
  cp HIGH(SVCFLOOR)
  ret c          ; base below the service floor
  ld (SLDL),a    ; base/relocation delta
  ld a,(SlDisk)
  or a
  jr z,svcStage
  call svcBase   ; final image start
  ld de,(SlLimit)
  or a
  sbc hl,de      ; equality is an exact fit
  ret c

; Transfer BC image bytes, first record
; already in LOADBUF. Full later records
; DMA directly to final memory. A mixed
; tail stays in scratch. Fall through
; with HL at metadata, BC=0 and no carry.
; Refusal returns from svcCore directly;
; no separate transfer frame is needed.

svcImage:
  ld a,(SLDL)    ; selected base page
  ld d,a         ; allocated page
  ld e,0         ; image DMA begins at
                 ; base
  ld hl,LOADBUF
  ld a,b
  or a
  jr nz,.first   ; at least one whole
                 ; record
  ld a,c
  cp 128
  jr c,.tail     ; short image in first
                 ; record

.first:
  push bc        ; total image bytes
  ld bc,128
  ldir           ; first record has the
                 ; header
  pop bc         ; subtract that first
                 ; record

.less:
  ld hl,-128
  add hl,bc      ; remaining count minus
                 ; 128
  ld b,h
  ld c,l         ; image bytes still to
                 ; read
  ld hl,LOADBUF+128
  ld a,b
  or c
  jr z,svcPut ; metadata in next
                 ; record
  ld a,b
  or a
  jr nz,.direct  ; another full image
                 ; record
  ld a,c
  cp 128
  jr c,.mixed    ; partial record only

.direct:
  call svcRead
  ret c          ; failure dirties free
                 ; image only
  ld hl,128
  add hl,de
  ex de,hl       ; next final DMA record
  jr .less

.mixed:
  push de        ; save final image
                 ; cursor
  ld de,LOADBUF
  call svcRead   ; mixed tail stays in
                 ; scratch
  pop de
  ret c
  ld hl,LOADBUF

.tail:
  ldir           ; 1..127 image bytes
                 ; only
  or a

svcPut:
  push hl        ; metadata cursor in scratch
  call svcBase   ; reads may clobber IY
  ld c,(iy+DSIZ)
  ld b,(iy+DSIZ+1)
  jr svcExChk

svcStage:
  ld h,b         ; dependencies follow
  ld l,c
  inc h          ; staged at 0100h
  push hl

svcExChk:
  ld hl,DHLEN+2
  or a
  call SVCIN     ; magic must fit inside image
  jr c,.noEntry
  push iy
  pop hl
  call EXMAG     ; entry follows the header
  jr nz,.noEntry
  ld hl,DHLEN+5
  call SVCIN     ; both entry bytes must fit
  jr c,.checked
  ld l,(iy+DHLEN+4)
  ld h,(iy+DHLEN+5)
  call SVCIN
  jr .checked

.noEntry:
  or a           ; absent entry is valid

.checked:
  pop hl         ; file metadata cursor
  ret c

  ld a,(iy+DDEP)

SVCDL:
  or a
  jr z,SVCDE     ; dependencies checked
  push af        ; dependency count
  push hl
  ld bc,9
  call SVCEXT    ; staged extent or streamed read
  ex (sp),hl     ; retain staged end, read start
  jr c,SVCDX
  ld a,(SlDisk)
  or a
  jr z,.staged
  call svcDeps   ; nine bytes in dead phase slots
  jr c,SVCDX
  ex (sp),hl     ; retain streamed end
  ld hl,(SlName6)
  push hl
  ld hl,(SlName4)
  push hl
  ld hl,(SlName2)
  push hl
  ld hl,(SlName0)
  push hl        ; contiguous name only for lookup
  ld hl,0
  add hl,sp
  ex de,hl
  ld a,(SlVer)
  ld c,a
  ld b,0
  call REGFIND
  pop bc         ; release the eight name bytes
  pop bc
  pop bc
  pop bc
  jr SVCDX

.staged:
  ex de,hl
  ld a,(de)
  ld c,a
  inc de
; SVCEXT received BC=9 and keeps B=0.
  call REGFIND

SVCDX:
  pop hl         ; next dependency
  pop bc         ; B: remaining count
  ret c
  ld a,b
  dec a
  jr SVCDL

SVCDE:
  push hl        ; save relocation start
  ld c,(iy+DREL)
  ld b,(iy+DREL+1)
  call SVCEXT    ; bound relocation data
  jr c,SVCSX
  ld hl,SVCLIM   ; ROM stack allowances

; Use the lowest resident's remaining
; allowances when present.

  ld a,(SVCHEAD)
  or a           ; resident allowances
  jr z,SVCS0
  ld h,a
  ld l,DSTK

SVCS0:
  push iy
  pop de
  ld e,DSTK      ; IY is page aligned here
  ld b,3         ; BDOS, BIOS and CCP

SVCSL:
  ld a,(hl)      ; remaining allowance
  ex de,hl
  sub (hl)       ; subtract declared use
  jr c,SVCSX     ; insufficient stack
  ld (hl),a      ; store remaining room
  ex de,hl
  inc hl
  inc de
  djnz SVCSL

SVCSX:
  pop de         ; DE: relocation start
  ret c

; Relocate marked image high bytes by
; the base page. DE addresses gap bytes.
; The first gap starts one byte before
; the image. A 255 gap advances without
; patching. Reject a position at or
; beyond the header/image end.

  ld c,(iy+DREL)
  ld b,(iy+DREL+1)

  push iy
  pop hl
  ld l,DHLEN-1   ; byte before the image

SVCR1:
  ld a,b
  or c
  jr z,SVCMOV    ; the list done
  dec bc
  ex de,hl       ; sequential metadata cursor
  call svcByte
  ex de,hl       ; restore patch pointer
  ret c
  push de
  ld e,a
  ld d,0
  add hl,de      ; advance fixup pointer
  inc a          ; 255: advance only
  push hl
  push iy
  pop de
  or a
  sbc hl,de      ; offset from header

; Compare with the header/image length.

  ld e,(iy+DSIZ)
  ld d,(iy+DSIZ+1)
  sbc hl,de      ; carry: below end
  pop hl
  pop de
  ccf
  ret c          ; outside image extent
  or a           ; restore gap Z test
  jr z,SVCR1     ; 255: no patch
  ld a,(SLDL)
  add a,(hl)     ; relocate high byte
  ld (hl),a
  jr SVCR1

; Before the move or INIT: a service
; may claim RST 7 alone (flags bit 7).
; Reject a claim of RST 1 to 6, bits 1
; to 6, and an RST 7 claim while 0038h
; already holds a JP.

SVCMOV:
  call svcClose  ; close before any callback
  ld a,(iy+DFLG)
  and $FE        ; the claims
  jr z,SVCMN     ; none
  cp $80         ; RST 7 alone?
  scf
  ret nz         ; RST 1 to 6: refused
  ld a,(RST7)
  cp $C3         ; JP already installed
  scf
  ret z          ; as SLFAIL

SVCMN:

; Save copy size before DOLD overwrites
; DSIZ.

  ld c,(iy+DSIZ)
  ld b,(iy+DSIZ+1)
  push bc
  ld hl,REGHEAD  ; saved resident heads
  push iy
  pop de
  ld e,DOLD      ; DOLD then DOWN
  ld bc,3        ; REGHEAD then SVCHEAD
  ldir
  ld hl,BENTRY   ; page entry to BDOS
  ld (iy+1),l
  ld (iy+2),h
  ld a,$C3       ; replace file magic
  ld (iy),a
  pop bc
  push iy
  pop hl         ; header/image source
  ld a,(SLDL)
  ld d,a         ; resident base page
  ld e,0
  cp h           ; direct image already there
  jr z,.resident
  ldir

.resident:
  ld h,a
  ld l,0         ; accepted base page

  ld (PZBDOS+1),hl

; INIT runs with 0006h lowered and PZTOP
; at the previous ceiling.
; Warm boot restores that ceiling and
; abandons the load without REMOVE.
; INIT must undo its external changes
; before returning carry set.
; Carry clear: HL is the first record or
; 0. Carry set goes to SVCSCAN.

; BC is the eight-byte name the file was
; read by, for an execution record.

  ld bc,CMDFCB+1
  ld l,DINI
  call SVCCALL   ; INIT record result

  ld (SVCRA),a   ; INIT A for status1
  call SVCBND    ; D/E: service interval
  jr c,SVCSCAN   ; INIT failed
  push hl        ; the first record

; Bound INIT's record chain to 255 new
; records and 256 records in total.
; TN_FIND walks at most 256.
; With N existing records, B = 1-N
; limits the new chain. For N=0 or 1,
; B=0 rejects its 256th record.

  ld hl,(REGHEAD)
  ld b,0
  ld a,h
  or l
  jr z,SVCNE     ; none in: 255 allowed

SVCNT:
  ld a,(hl)      ; next registry link
  inc hl
  ld h,(hl)
  ld l,a
  or h
  jr z,SVCNE     ; the last counted
  dec b          ; decrease new limit
  jr nz,SVCNT    ; bound existing walk
  jr SVCRF       ; record-check failure

SVCNE:
  pop hl         ; INIT record head
  push hl

SVCWK:
  ld a,h
  or l
  jr z,SVCLK     ; chain end: link it
  ld (SLN),hl    ; the last so far
  call SVCCK     ; bound record start
  jr c,SVCRF
  push bc        ; save count limit
  ld c,(hl)
  inc hl
  ld b,(hl)
  push bc        ; the link
  ld bc,DRECSZ-2
  add hl,bc      ; record last byte
  call SVCCK
  jr c,SVCWX
  ld a,(hl)      ; entry-table page
  call SVCCKA    ; in them too

SVCWX:
  pop hl         ; the next record
  pop bc
  jr c,SVCRF     ; a check failed
  djnz SVCWK     ; new-record limit

SVCRF:
  pop hl         ; discard saved head
  xor a          ; no INIT error cause
  ld (SVCRA),a   ; record rejection A=0
  ld h,d         ; the service's page
  ld l,DREM
  call SVCCALL   ; REMOVE after bad list
  call SVCBND    ; bounds, carry kept
  jr c,SVCKEEP   ; keep unlisted pages

; After failed INIT or successful
; cleanup of rejected records, scan the
; RAM BIOS JP targets. If a RAM BIOS JP
; targets the service, retain its pages
; with removal disabled and no records:
; SVCRC 2.
; Otherwise free claimed slots, restore
; 0006h from PZTOP, sweep vectors and
; return SVCRC 1.

SVCSCAN:

; First RAM BIOS target high byte.

  ld hl,RAMBIOS+2

; Each JP entry is three bytes.

  ld b,BIOSLEN/3

SVCSC1:
  ld a,(hl)
  call SVCCKA    ; target in service?
  jr nc,SVCHIT
  inc hl         ; next target high byte
  inc hl
  inc hl
  djnz SVCSC1
  ld h,d         ; service page for free
  call SVCFRE    ; clear claimed slots
  ld hl,(PZTOP)  ; previous ceiling
  ld (PZBDOS+1),hl
  call PZSWP
  ld a,1         ; pages released
  jr SVCRET

SVCHIT:
  ld e,DFLG      ; DE at its flags
  xor a
  ld (de),a      ; disable flag bits

SVCKEEP:
  ld a,2         ; failed, pages kept
  ld (SVCRC),a
  jr SVCCOM      ; commit no records

SVCLK:
  pop hl         ; INIT record head
  ld a,h
  or l
  jr z,SVCCOM    ; INIT gave none

; Prepend the new chain. Its last link
; points to the old REGHEAD.

  ld bc,(REGHEAD)

  ld (REGHEAD),hl
  ld hl,(SLN)
  ld (hl),c      ; last new record link
  inc hl
  ld (hl),b

SVCCOM:
  ld a,d         ; lowest resident page
  ld (SVCHEAD),a
  ld h,a
  ld l,0
  ld (PZTOP),hl  ; the commit
  ld a,(SVCRC)   ; 0 loaded, 2 retained

SVCRET:
  ld (SVCRC),a
  cp 1           ; C for 0 before CCF
  ccf            ; C for failures 1/2

; Clear SVCBSY after INIT/REMOVE.
; Keeps flags. Clobbers A.

SVCSHUT:
  ld a,0         ; LD preserves carry
  ld (SVCBSY),a
  ret

; Clear 0038h's first byte if service
; page H claimed RST 7. PZSWP then
; restores its default. Clobbers AF and
; L.

SVCFRE:
  ld l,DFLG
  bit 7,(hl)     ; RST 7 claimed?
  ret z
  xor a
  ld (RST7),a    ; mark for default
  ret

; Call the header-relative offset stored
; at HL, with header page in H.
; Set SVCBSY=80h until SVCSHUT to block
; loads and removals during INIT/REMOVE.
; The callback returns directly to
; SVCCALL's caller. Clobbers A, E and HL
; before entering the callback.

SVCCALL:
  ld a,$80       ; callback busy guard
  ld (SVCBSY),a
  ld e,(hl)      ; the offset's low byte
  inc l
  ld a,(hl)
  add a,h        ; offset high + page
  ld h,a
  ld l,e
  jp (hl)        ; returns to the caller

; Return D = SLDL base page and E =
; exclusive upper page, from the
; resident DOWN byte or the stub page.
; Keeps carry and HL. Clobbers A.

SVCBND:
  ld a,(SLDL)    ; the base page
  ld d,a
  ld e,DOWN      ; DOWN byte offset
  ld a,(de)
  call SVCABV
  ld e,a
  ret

; A = previous owner page or 0.
; Return that page or the stub page for
; 0 as the exclusive upper boundary.
; Keeps carry. Other flags change.

SVCABV:
  inc a          ; INC/DEC keep carry
  dec a          ; Z: original A was 0
  ret nz         ; the owner's page

; No owner above: use the stub page.

  ld a,(STUBAD+1)
  ret

; Test page H or A at SVCCKA against D
; <= page < E. Carry set: outside.
; SVCCK loads A from H.

SVCCK:
  ld a,h

SVCCKA:
  cp d
  ret c          ; below the service
  cp e
  ccf            ; carry at or above E
  ret

; Return HL+BC in HL. Carry set on
; overflow or an endpoint beyond
; LOADTOP. An endpoint equal to LOADTOP
; is valid. Clobbers DE.

SVCEXT:
  ld a,(SlDisk)
  or a
  ret nz         ; stream reads bound metadata
  add hl,bc
  ret c          ; past 64K
  ex de,hl

  ld hl,(LOADTOP)
  sbc hl,de      ; carry: endpoint past
  ex de,hl
  ret

; Check DHLEN <= HL < BC, where BC is
; header/image length.
; Requires carry clear on entry,
; supplied by the callers' preceding
; checks.
; Carry set: invalid offset. Clobbers DE
; and HL.

SVCIN:
  ld de,DHLEN
  sbc hl,de      ; carry clear required
  ret c          ; inside the header
  add hl,de      ; restore valid offset
  sbc hl,bc
  ccf            ; carry: at/past end
  ret

; Find an entry table by record name.
; TN_FIND: DE = eight-byte name padded
; with spaces, B = minimum version.
; Carry clear: HL = entry table, A =
; generation. Carry set: no match.
; Keeps DE. Clobbers BC. See abi.inc.

SVFND:
  ld c,b         ; private version in C
  ld b,0         ; 256 records at most
  jr REGFIND

; Read a registry record by index.
; TN_LIST: B = index, newest first at 0.
; Carry clear: HL = record, A =
; generation. Carry set: past the end.
; Clobbers C. See abi.inc.

SVLST:
  ld c,b

  ld hl,(REGHEAD)
  inc c          ; index 0 means count1

SVCS1:
  ld a,h
  or l
  scf
  ret z          ; end: carry set
  dec c
  jr z,REGGEN    ; requested record
  ld a,(hl)      ; follow record link
  inc hl
  ld h,(hl)
  ld l,a
  jr SVCS1

; Find the newest record matching the
; eight-byte name at DE, with version
; at least C.
; Walk at most B records or 256 for B=0.
; Carry clear: HL = entry table, A =
; generation, BC = record address. Carry
; set: no match. Keeps DE.

REGFIND:
  ld hl,(REGHEAD)

REGF1:
  ld a,h
  or l
  scf
  ret z          ; the list's end: none
  push hl        ; save record/inputs
  push de
  push bc
  inc hl         ; skip link to name
  inc hl
  ld b,8

REGF2:
  ld a,(de)
  cp (hl)
  jr nz,REGF3    ; another name
  inc de
  inc hl
  djnz REGF2
  ld a,(hl)      ; the version
  cp c
  jr c,REGF3     ; version too old
  inc hl         ; HL = its entry table
  ld a,(hl)
  inc hl
  ld h,(hl)
  ld l,a
  pop bc         ; discard saved inputs
  pop de         ; restore name pointer
  pop bc         ; BC = the record

; Return A = SVCGEN with carry clear.

REGGEN:
  ld a,(SVCGEN)  ; changes on removal
  or a           ; carry clear: found
  ret

REGF3:
  pop bc         ; on to the next record
  pop de
  pop hl
  ld a,(hl)      ; by its link
  inc hl
  ld h,(hl)
  ld l,a
  djnz REGF1     ; until the limit
  scf
  ret

; NAME.SVC: enter the one installed
; service whose ready record asks to be
; entered and holds CMDFCB's name, with
; no file read. With none, install the
; file, from the current drive or, with
; no drive named, A:, as FINDCOM reads
; a COM; if its record asks, enter it,
; removing it if it never became ready.
; Two or more are refused. Text after
; the name is the entry's tail.

SVCRUN:
  call EXFIND    ; A=matches, C=page
  dec a
  jr z,SVCENT    ; one: enter it
  inc a
  jr nz,SVBAD    ; two or more
  call SVCGO     ; install
  jp c,SVCFAIL   ; CCP failure path
  ld a,(SVCHEAD)
  ld h,a
  call EXMAG     ; a record?
  jp nz,STARTED  ; none: installed only
  inc l
  bit 1,(hl)     ; enter on install?
  jp z,STARTED
  call EXFIND    ; ready, same name?
  dec a
  jr z,SVCENT
  call SVCUNL    ; never ready: remove
  jr SVBAD

; C is the service's page. Add it to the
; record's entry offset, which SVCLOAD
; bounded in the staged image. A word
; that was relocated carries here: page
; plus page, each at least 80h.

SVCENT:
  ld h,c
  ld l,DHLEN+4   ; entry offset
  ld e,(hl)
  inc l
  ld a,(hl)
  add a,h        ; offset high + page
  jr c,SVBAD     ; relocated word
  ld d,a
  ex de,hl       ; HL = entry address
  jp CMDRN1

SVBAD:
  jp BADCMD

; Count installed services whose ready
; execution record holds CMDFCB's eight
; name bytes. Walk SVCHEAD and DOWN.
; Returns A = B = count and C = the
; last match's page. Clobbers DE and HL.

EXFIND:
  ld bc,0        ; count, page
  ld a,(SVCHEAD)

EXF1:
  or a
  jr z,EXFE      ; owner list ended
  ld h,a
  call EXREC     ; ready record?
  jr nz,EXFN
  ld l,DHLEN+6   ; its install name
  ld de,CMDFCB+1
  push bc        ; keep count, page
  ld b,8

EXF2:
  ld a,(de)      ; the command's name
  cp (hl)
  jr nz,EXF3     ; another name
  inc de
  inc hl
  djnz EXF2      ; Z after all eight

EXF3:
  pop bc
  jr nz,EXFN
  inc b          ; one more match
  ld c,h

EXFN:
  ld l,DOWN
  ld a,(hl)      ; next owner page
  jr EXF1

EXFE:
  ld a,b
  ret

; Z if page H's image starts with an
; execution record that INIT has set
; ready and that asks to be entered.
; Clobbers A and L.

EXREC:
  call EXMAG
  ret nz         ; no record
  inc l
  ld a,(hl)      ; state byte
  cpl
  and 3          ; Z: ready and enter
  ret

; Z if page H's image starts with "EX"
; and version 1. Leaves L at the
; version byte and carry clear on Z.
; Clobbers A and L.

EXMAG:
  ld l,DHLEN     ; image offset 0
  ld a,(hl)
  cp 'E'
  ret nz         ; no magic
  inc l
  ld a,(hl)
  cp 'X'
  ret nz         ; no magic
  inc l
  ld a,(hl)
  dec a          ; version 1
  ret

; Loaded display drivers

; CON CRT: load A:VDP.SVC through SVCGO
; unless CRT already has a table. CON
; GLCD: load A:GLCD.SVC unless UC1 has
; GLCD.SVC's. Carry clear: installed.
; On returned carry-set failure,
; restore the CON: field to CONMOD.
; Default BDOS disk errors may exit
; without returning here. Clobbers AF,
; BC, DE and HL.

VDPLD:
  ld a,(VDVEC+1)
  ld hl,VDPFCB   ; A:VDP.SVC name
  jr DSPLD

GLCLD:
  ld a,(GLVEC+1)
  ld hl,GLCFCB   ; A:GLCD.SVC name

DSPLD:
  or a
  ret nz         ; loaded, carry clear
  ld de,CMDFCB
  ld bc,12       ; drive, name and type
  ldir
  call SVCGO
  ret nc         ; installed
  call CONRST    ; restore current mode
  scf            ; refused
  ret

; Read the service named by CMDFCB and
; install it. If its page holds VDP.SVC's
; or GLCD.SVC's table, select its mode,
; CRT or UC1, unless the other display
; service's console is in effect. A
; display service's load ends CON LCD's
; choice. Carry set: read/install
; failed. SVCRC=4 no file staged, 0
; before INIT, 1 clean
; failure, 2 pages retained. SVCRA
; holds INIT's A or 0 after record
; rejection. Early failures leave it
; unchanged. Clobbers AF, BC, DE and
; HL.

SVCGO:
  ld hl,TPA      ; ordinary CCP has no live image

; Private live-load entry. HL bounds
; all live image, stack and workspace
; bytes exclusively. Include the return
; frame if the caller's SP is in TPA.
; Fixed OS stacks are in WSBASE..BFFFh.
; The public bridge captures its frame
; before calling the shared bound check.

svcLive:
  xor a
  ld (SVCRC),a   ; bounds refuse before file I/O
  ex de,hl       ; caller's protected bound
  ld hl,0
  add hl,sp      ; first saved return byte

; HL is the captured entry SP, before
; any shared-check CALL. DE protects the
; explicit image/stack/workspace end.

svcFrame:
  ld bc,WSBASE
  push hl        ; ADD would replace comparison C
  or a
  sbc hl,bc
  pop hl         ; restore SP, retain comparison C
  jr nc,.limit   ; fixed OS workspace stack
  inc hl
  inc hl         ; exclusive end of both bytes
  or a
  sbc hl,de
  jr c,.limit   ; explicit bound already higher
  add hl,de
  ex de,hl

.limit:
  ld (SlLimit),de
  ld hl,(PZTOP)
  or a
  sbc hl,de      ; no allocation can reach the top
  ret c
  scf
  ret z          ; equality refuses before file I/O
  ld a,4         ; no file staged
  ld (SVCRC),a   ; SVCLOAD clears it
  ld a,(SVCBSY)
  or a
  jp nz,SLFAIL   ; no reads in a callback
  push iy        ; save caller's IY
  call svcFind   ; direct records, A: too
  pop iy         ; restore caller's IY
  ret c
  ld hl,VDVEC+1  ; VDP table page
  ld b,CMCRT

.mode:
  ld a,(SVCHEAD)
  xor (hl)       ; not this: carry clear
  jr z,.show
  inc hl
  inc hl         ; GLVEC+1, the GLCD's
  inc b
  inc b          ; UC1
  bit 2,b
  jr z,.mode
  ret            ; no display's

.show:
  ld hl,CONDEV
  res 5,(hl)     ; CDLCW: CON LCD's
  ld a,(hl)
  and CDGLC+CDVDC
  ret nz

CONSET:
  ld a,b         ; field and active mode
  jp CONSW

; Public resident-control bridge. Keep
; ownership policy in the supervisor.
; Load copies the caller's FCB before
; using the existing command machinery.
; Every ordinary result includes the
; accepted top and removal generation.

svcRes:
  ld a,i         ; IFF2 must be disabled
  jp pe,.bad
  ld a,(HKBUSY)
  or a
  jr nz,.bad     ; no worker callback
                 ; entry
  ld a,(SVCBSY)
  or a
  jr nz,.bad     ; no INIT/REMOVE entry
  ld a,b
  cp RES_TOP
  jr z,.state    ; query changes no
                 ; residents
  or a
  jr z,.load
  dec a
  jr nz,.bad     ; only LOAD, UNLD and
                 ; TOP
  ld de,(PZTOP)
  or a
  sbc hl,de      ; caller's expected top
  jr nz,.bad
  call SVCUNL
  jr .state

.load:
  push hl        ; protected exclusive
                 ; end
  ex de,hl       ; caller's readable FCB
  ld de,CMDFCB
  ld bc,36
  ldir
  pop hl
  xor a          ; no image read on bad
                 ; bounds
  ld (SVCRC),a
  ex de,hl       ; protected bound in DE
  ld hl,0
  add hl,sp      ; bridge caller's frame
  call svcFrame
  ld de,(SVCRC)  ; E outcome, D INIT
                 ; status
  jr .state

.bad:
  scf

.state:
  ld hl,(PZTOP)  ; actual accepted top
  ld a,(SVCGEN)
  ld b,a         ; includes successful
                 ; removals
  jp c,HWSNO
  xor a
  ret

