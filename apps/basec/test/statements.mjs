// A statement, what the program then prints and its historical limit. The
// check of the stack slows those with a fourth figure past the baseline. That
// is their limit over an empty statement, the measured cycles and 10 more. A
// fifth is the limit of the whole loop, the measured cycles and 1,000 more.
// The baseline limits every other statement.
export const benchmarks = [
  ['IF A$="" THEN T%=T%+1', '100 0 0', 3920],
  ['IF B$="" THEN T%=T%+1', '0 0 0', 4031],
  ['K%=(A$="")', '0 0 -1', 3822],
  ['X=LEN(B$)', '0 1 0', 3034, 2969],
  ['X=ASC(B$)', '0 88 0', 2874, 2809],
  ['X(3)=X', '0 0 0', 3206],
  ['X=X', '0 0 0', 1507],
  ['X=LEN(A$)', '0 0 0', 2570, 2505],
  ['K%=LEN(B$)', '0 0 1', 2836],
  ['K%=ASC(B$)', '0 0 88', 2976],
  ['X=ASC(CHR$(1))', '0 1 0', 4496, 4530, 608702],
  ['IF X THEN T%=T%+1', '0 0 0', 2519],
  ['X(3)=LEN(B$)', '0 0 0', 4745, 4694],
  ['FOR J%=1 TO 1:NEXT', '0 0 0', 8551],
]
