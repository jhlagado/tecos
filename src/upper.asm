; Fold an ASCII lowercase letter in A to
; uppercase, for names, keywords and
; file names. Any other byte comes back
; unchanged. Only AF changes. String
; literals never pass through here.

UPPER:
  cp 'a'         ; below the letters?
  ret c
  cp 'z'+1       ; past them?
  ret nc
  sub 32         ; the uppercase letter
  ret
