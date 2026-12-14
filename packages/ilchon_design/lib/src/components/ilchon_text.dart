library;

import 'package:material_ui/material_ui.dart';

import '../coconut/korean_line_break.dart';

/// Text widget that prevents mid-word Hangul line breaks using [keepKoreanWords]
/// while preserving a clean [semanticsLabel] for screen readers.
///
/// Do not use this widget for copyable values, addresses, invoices, or codes,
/// because [keepKoreanWords] inserts invisible U+2060 word joiner characters.
final class IlchonText extends StatelessWidget {
  const IlchonText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.softWrap,
    this.semanticsLabel,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Text(
    keepKoreanWords(data),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    softWrap: softWrap,
    semanticsLabel: semanticsLabel ?? data,
  );
}
