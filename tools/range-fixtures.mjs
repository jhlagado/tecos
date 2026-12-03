// Expressions for the range-analysis pipeline, each the value of A% = ...
// or an IF's condition, with integer variables I%, J% and K%. admit says
// whether the pipeline compiles it to integer code; same pairs show where
// a proven range changes the code chosen for the same operations.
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

  // Two variables: no interval guard, so the value is computed in 24
  // bits and checked once. The first two are CAVERNS.BAS's.
  {text: 'I%*4+J%-3', admit: true, note: 'wide: shift, add, add, one check'},
  {text: 'J%+I%*2', admit: true, note: 'J% moves right, then wide'},
  {text: 'I%*2-I%', admit: true, note: 'I% twice: wide'},
  {text: 'I%+J%', admit: true, note: 'one ADC/JP PE check'},
  {text: 'I%-J%*2', admit: true, note: 'wide, the right computed: PUSH BC'},
  {text: '-(I%*4)+J%', admit: true, note: 'wide negation'},
  {text: '(I%\\2)*256+J%', admit: true, note: 'wide * 256 moves bytes, 24 bits'},
  {text: 'I%*256+J%', admit: false, note: '25 bits: past f32 exactness'},
  {text: 'I%*-2+J%', admit: true, note: 'wide shift, then negation'},
  {text: '(I%*4+J%)\\8+K%', admit: true, note: 'a wide dividend, then one ADC'},
  {text: '(I%*4+J%)\\8*4+K%', admit: true, note: '\\ (8*4): one wide dividend'},
  {text: '((I%*4+J%)\\8)*4+K%', admit: true, note: 'two wide regions'},

  // Relations and logic. condition: the value is an IF's, which jumps to
  // its false branch when the value is zero; the rest are A% = ....
  {text: 'I%=255 AND J%=21', condition: true, admit: true, note: 'CAVERNS 720: two compares, two jumps'},
  {text: 'I%<>1 AND I%<>4 AND I%<>6', condition: true, admit: true, note: 'CAVERNS: three jumps'},
  {text: 'I%=0 OR J%<230', condition: true, admit: true, note: 'CAVERNS 1010: truths in A'},
  {text: 'I%', condition: true, admit: true, note: 'IF GT% THEN'},
  {text: 'NOT I%>J%', condition: true, admit: true, note: 'NOT of > is <='},
  {text: 'I%\\2>=J%', condition: true, admit: true, note: 'an order, no swap'},
  {text: 'I%<=J%\\2-1', condition: true, admit: true, note: 'a computed right operand, swapped'},
  {text: 'I%\\2+J%\\2', condition: true, admit: true, note: 'a sum tested for zero'},
  {text: 'I%+J%', condition: true, admit: false, note: 'a condition past a word'},
  {text: '(I%\\2<J%) XOR (J%>0)', condition: true, admit: true, note: 'XOR of truths'},
  {text: 'I%>J%', admit: true, note: 'a relation as a value'},
  {text: 'I% AND 7', admit: true, note: 'bytewise AND with a literal'},
  {text: 'I% OR J%', admit: true, note: 'bytewise OR'},
  {text: 'NOT I%', admit: true, note: 'complement'},
  {text: '(I%+1) AND J%', admit: true, note: 'an operand narrowed: one ADC check'},
  {text: '(I%<0) OR (J%=1)', admit: true, note: 'truths combined in A'},
  {text: 'I%*2 AND 255', admit: true, note: 'a wide operand narrowed'},
  {text: 'I%+1<J%', condition: true, admit: false, note: 'a relation of a value past a word'},

  // Elements of integer arrays A% and P%, one subscript: AR_ONE checks it.
  {text: 'P%(8)=-1 OR P%(8)=I%', condition: true, admit: true, note: 'elements in a condition'},
  {text: 'A%(I%)=1 AND A%(J%)=2', condition: true, admit: true, note: 'no jump chain: the right one can fail'},
  {text: 'A%(I%+1)*2+J%', admit: true, note: 'a computed subscript, narrowed; a wide sum'},
  {text: 'A%(I%)+P%(J%)', admit: true, note: 'two elements, the second after a PUSH'},
  {text: 'I%+A%(3)', admit: true, note: 'a literal subscript after a value'},
  {text: 'A%(A%(I%))', admit: true, note: 'an element as a subscript'},
  {text: 'A%(1,2)', admit: false, note: 'two subscripts'},

  // \ by anything but a positive power of two, and MOD, call the
  // runtime's I16IDV and I16MOD; a divisor not a literal is tested for 0.
  {text: 'I%\\3+1', admit: true, note: 'I16IDV by a literal'},
  {text: 'I%\\J%', admit: true, note: 'a zero test, then I16IDV'},
  {text: 'I%\\-4', admit: true, note: 'a negative divisor'},
  {text: 'I% MOD 7', admit: true, note: 'I16MOD by a literal'},
  {text: 'I% MOD J%+K%', admit: true, note: 'a remainder smaller than J%'},
  {text: '(I%+J%) MOD 10', admit: true, note: 'a narrowed dividend'},
  {text: 'I%*2+I%\\3-J%', admit: true, note: 'a quotient in a wide sum'},
  {text: 'I% MOD 0', admit: false, note: 'always division by zero'},

  // The existing path keeps these.
  {text: 'I%*10+J%', admit: false, note: 'a wide product by 10'},
  {text: 'I%/4+1', admit: false, note: 'fractional division'},
  {text: 'X\\4+1', admit: false, note: 'f32 operand'},
  {text: '(I%\\256)*(J%\\256)+K%', admit: false, note: 'a product of two variables not narrowed'},

  // A product of two values is I16MUL's, which traps one past a word, so
  // only where it is narrowed; / stored in an integer is I16DIV's.
  {text: 'I%*J%', admit: true, note: 'I16MUL: the store narrows it'},
  {text: '(I%*J%)\\4', admit: true, note: 'I16MUL: \\ narrows its dividend'},
  {text: '(I%*J%) AND 255', admit: true, note: 'I16MUL: AND narrows it'},
  {text: 'I%*J%+1', admit: false, note: 'a product not narrowed'},
  {text: 'I%*J%>0', condition: true, admit: false, note: 'a condition does not narrow'},
  {text: 'I%/J%', admit: true, note: 'I16DIV, rounded down, divisor tested'},
  {text: 'I%/4', admit: true, note: 'I16DIV by a literal: no zero test'},
  {text: '(I%+J%)/2', admit: false, note: 'a dividend past a word'},
  {text: 'I%/0', admit: false, note: 'always division by zero'},

  // By 2^k: MOD masks, keeping the dividend's sign; / stored in an
  // integer shifts, rounding down with no bias.
  {text: 'I% MOD 32', admit: true, note: 'mask, sign kept'},
  {text: 'I% MOD 256', admit: true, note: 'L kept, sign kept'},
  {text: 'I% MOD 1024', admit: true, note: 'mask on H, sign kept'},
  {text: 'I% MOD 1', admit: true, note: 'always 0'},
  {text: '(I%\\256+128) MOD 16', admit: true, note: 'never negative: AND alone'},
  {text: '(I%\\2+16384) MOD 4096', admit: true, note: 'never negative: AND on H'},
  {text: '(I%+J%) MOD 32', admit: true, note: 'a sum past a word, narrowed first'},
  {text: 'I% MOD 3', admit: true, note: 'not a power: I16MOD'},
  {text: 'I%/8', admit: true, note: 'SRA, no bias'},
  {text: 'I%/512', admit: true, note: 'a byte down, then SRA L'},
  {text: '(I%\\2+16384)/4', admit: true, note: 'never negative: SRL'},
];

// Pairs whose operations match and whose code must differ.
export const RANGE_PAIRS = [
  ['(I%\\256+128)\\2', '(I%\\256+127)\\2'],
  ['(I%\\4+8192)\\4', '(I%\\4+8191)\\4'],
];

// Inputs: every word for I%, and for J% and K% the edges of a word, of a
// byte and of the 2^14 multiples, with a few others.
export const SAMPLES = [-32768, -32767, -16385, -16384, -12345, -257, -256, -1, 0, 1, 255, 256, 8191, 16383, 16384, 23456, 32766, 32767];
export const WORD_INPUTS = Array.from({length: 65536}, (_, i) => i - 32768);

// The arrays elements read: A%(0) to A%(10) and P%(0) to P%(8).
export const ARRAYS = {'A%()': [-1, 2, 0, 4, 32767, -32768, 7, 1, 2, 3, 5], 'P%()': [0, 1, 2, 3, 4, 5, 6, 7, -1]};

// Each environment for the variables the recording loads.
export function* environments(rpn) {
  const names = new Set(rpn.filter(o => o.op === 'load').map(o => o.name));
  const js = names.has('J%') ? SAMPLES : [0], ks = names.has('K%') ? [-32768, -1, 0, 1, 32767] : [0];
  for (const k of ks) for (const j of js) for (const i of WORD_INPUTS) yield {'I%': i, 'J%': j, 'K%': k, ...ARRAYS};
}
