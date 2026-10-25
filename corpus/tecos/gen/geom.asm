; Generated from format/format.json. Do not edit.
FMTMAG: DB      "TECOSVOL"
; Geometry table: id, 0, payload blocks, DPB address.
GEOTAB:
        DB      1,0
        DW      16384,DPB1
        DB      2,0
        DW      2048,DPB2
; G8M: 8 MiB, 4 KiB allocation blocks, 512 directory entries
DPB1:   DW      64
        DB      5,31,1
        DW      2047,511
        DB      240,0
        DW      0,0
; G1M: 1 MiB, 2 KiB allocation blocks, 256 directory entries
DPB2:   DW      64
        DB      4,15,0
        DW      511,255
        DB      240,0
        DW      0,0
