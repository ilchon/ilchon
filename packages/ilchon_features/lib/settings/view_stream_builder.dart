library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart';

/// Builds from a core [ViewStream]: its value now, then each later value.
final class ViewStreamBuilder<T> extends StatelessWidget {
  const ViewStreamBuilder({super.key, required this.stream, required this.builder});

  final ViewStream<T> stream;
  final Widget Function(BuildContext context, T value) builder;

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: stream.changes,
    initialData: stream.current,
    builder: (context, snapshot) => builder(context, snapshot.hasData ? snapshot.data as T : stream.current),
  );
}
