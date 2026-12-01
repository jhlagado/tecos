// Expressions for the range-analysis pipeline, each the value of A% = ...
// with one integer variable, I%. admit says whether the pipeline compiles
// it to integer code; same pairs show where a proven range changes the
// code chosen for the same operations.
export const FIXTURES = [
  // The three acceptance seeds, through one path.
  {text: '(I%\\2)+3', admit: true, note: 'seed: 16 signed bits, so no store check'},
  {text: '(I%\\4)+1', admit: true, note: 'seed: 14 then 15 signed bits'},
  {text: '(I%\\8)-2', admit: true, note: 'seed: - C becomes + -C'},

  // A proven range changes the code chosen.
  {text: '(I%\\256+128)\\2', admit: true, note: 'dividend 0..255: SRL L alone, no bias'},
  {text: '(I%\\256+127)\\2', admit: true, note: 'dividend may be negative: bias, then SRA H, RR L'},
  {text: '(I%\\4+8192)\\4', admit: true, note: 'dividend never negative: no bias'},
  {text: '(I%\\4+8191)\\4', admit: true, note: 'dividend may be negative: bias'},
  {text: 'I%+3', admit: true, note: '17 bits: one ADC/JP PE check at the store'},
  {text: '-(I%+1)', admit: true, note: 'exact interval proves the store fits: no check'},

  // Constant rewrites that keep results and errors.
  {text: 'I%\\4+1+2', admit: true, note: 'merge additions'},
  {text: 'I%-3+5', admit: true, note: 'merge to + 2, then one check'},
  {text: '(I%+3-3)\\4', admit: true, note: 'merge to + 0, drop it'},
  {text: '1+I%\\4', admit: true, note: 'constant moves right'},
  {text: 'I%\\2\\2', admit: true, note: 'merge divisions: truncation composes'},
  {text: '(I%\\16)*10', admit: true, note: 'shift and add, proven to fit'},

  // Order that must stay: \ narrows and truncates between the steps.
  {text: '(I%+3)\\4-1', admit: true, note: 'no merge across \\; dividend checked'},
  {text: '(I%*4)\\4', admit: true, note: 'not I%: the dividend can leave a word'},

  // Products and negation, with one check each.
  {text: 'I%*-4', admit: true, note: 'negate, window on H, shift'},
  {text: '(I%\\2)*-2', admit: true, note: 'product reaches 32768'},
  {text: '-I%', admit: true, note: 'only -32768 fails'},
  {text: '2*I%+1', admit: true, note: 'one guard on I% for the whole chain'},
  {text: '(I%+1)*2', admit: true, note: 'guard absorbs the inner overflow'},
  {text: 'I%*10+5', admit: true, note: 'guard, then shift and add'},

  // The existing path keeps these.
  {text: 'I%*2-I%', admit: false, note: 'I% twice: no single guard proves it'},
  {text: 'I%\\3+1', admit: false, note: 'divisor not a power of two'},
  {text: 'I%/4+1', admit: false, note: 'fractional division'},
  {text: 'X\\4+1', admit: false, note: 'f32 operand'},
  {text: 'I%\\D%+1', admit: false, note: 'variable divisor'},
];

// Pairs whose operations match and whose code must differ.
export const RANGE_PAIRS = [
  ['(I%\\256+128)\\2', '(I%\\256+127)\\2'],
  ['(I%\\4+8192)\\4', '(I%\\4+8191)\\4'],
];
