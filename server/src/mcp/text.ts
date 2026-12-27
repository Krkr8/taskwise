/**
 * Lower case, and one spelling for the Arabic letters people write in more
 * than one way: `foldText` in shared, which the Lists tab searches with.
 */
export function foldText(text: string): string {
  return text
    .toLowerCase()
    .replaceAll(/[\u0623\u0625\u0622\u0671]/g, '\u0627')
    .replaceAll(/[\u0649\u06cc\u0626]/g, '\u064a')
    .replaceAll('\u0629', '\u0647')
    .replaceAll('\u0624', '\u0648')
    .replaceAll('\u06a9', '\u0643')
    .replaceAll(/[\u0640\u064b-\u065f\u0670]/g, '')
    .replaceAll(/[\u0660-\u0669]/g, (digit) => String(digit.charCodeAt(0) - 0x0660))
    .replaceAll(/[\u06f0-\u06f9]/g, (digit) => String(digit.charCodeAt(0) - 0x06f0));
}
