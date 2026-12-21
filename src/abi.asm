; Public entry at C003h. Clients check
; the signature and version before
; calling TEC_SVC in classic RAM.

  DB "TNA"
  DB 6
  DB 11

; Refuse calls to the retired ROM entry.

oldSvc:
  jp HWSNO
