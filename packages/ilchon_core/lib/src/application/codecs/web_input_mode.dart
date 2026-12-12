import '../../domain/payments/payments.dart';

const Set<String> _compositionInputs = {'insertCompositionText', 'insertFromComposition', 'deleteCompositionText'};
const Set<String> _pasteInputs = {'insertFromPaste', 'insertFromDrop', 'insertReplacementText'};

/// The mode of a browser input event from its `inputType`, `data` and `isComposing`.
///
/// Composition is always [AmountInputMode.type]: while composing, [data] is the whole text composed so far.
/// Otherwise a paste, a drop, a replacement, or [data] of two or more characters (code points) is
/// [AmountInputMode.paste].
AmountInputMode amountInputMode({String? inputType, String? data, bool composing = false}) {
  if (composing || _compositionInputs.contains(inputType)) return AmountInputMode.type;
  if (_pasteInputs.contains(inputType)) return AmountInputMode.paste;
  return data != null && data.runes.length >= 2 ? AmountInputMode.paste : AmountInputMode.type;
}
