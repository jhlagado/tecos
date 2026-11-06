; Fold ASCII lowercase in A for names
; and keywords. Other bytes stay
; unchanged. Only AF changes. String
; literal bytes never pass through this
; entry.

UPPER:
  cp 'a'         ; lowercase lower bound
  ret c
  cp 'z'+1       ; lowercase upper bound
  ret nc
  sub 32         ; ASCII case only
  ret
