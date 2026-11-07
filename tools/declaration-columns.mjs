// Origo's fixed columns for handwritten labelled data/EQU declarations.
// The caller supplies the pinned TEC-OS parseLine result; quoted text is never
// split on semicolons or rewritten here. Columns are one-based, spaces only.
export const declarationColumns={label:1,directive:11,operand:17};
const data=new Set(['DB','DW','DS','DEFB','DEFW','DEFS','DEFM']);
export function isSharedDeclaration(p){return !!p.label&&!!p.mnemonic&&(data.has(p.mnemonic.toUpperCase())||p.mnemonic.toUpperCase()==='EQU');}
export function declarationCode(p){if(!isSharedDeclaration(p))return null;if(p.label.length>=declarationColumns.directive-1)throw new Error('Label needs its own data line or a reviewed EQU exception');if(!p.operand)throw new Error('Declaration operand required');return p.label.padEnd(declarationColumns.directive-1)+p.mnemonic.padEnd(declarationColumns.operand-declarationColumns.directive)+p.operand;}
export function declarationFaults(line,p){if(!p.label&&p.kind==='directive'&&/^EQU\b/i.test(p.operand??''))return[{rule:'declaration-columns',what:'Put the EQU name at column1'}];if(!isSharedDeclaration(p))return[];try{const expected=declarationCode(p);if(p.mnemonic!==p.mnemonic.toUpperCase())return[{rule:'declaration-case',what:'Use uppercase data/EQU directives'}];return p.code.trimEnd()===expected?[]:[{rule:'declaration-columns',what:'label column1, directive11, operand17; use spaces'}];}catch(e){return[{rule:'declaration-columns',what:e.message}];}}
