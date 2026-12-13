/// The payment methods of an offer.
library;

import '../wire/messages.dart';

/// The methods named in [names], each once. A name is the exact name of a [PayMethod]. The set iterates
/// in the order [PayMethod] declares, whatever the order of [names].
///
/// Null when [names] is empty or holds anything that is not the name of a method.
MethodSet? canonicalMethods(List<String> names) {
  if (names.isEmpty) return null;
  final found = <PayMethod>{};
  for (final name in names) {
    final method = PayMethod.values.asNameMap()[name];
    if (method == null) return null;
    found.add(method);
  }
  return {
    for (final method in PayMethod.values)
      if (found.contains(method)) method,
  };
}

/// The methods both [a] and [b] hold, in the order [PayMethod] declares, whatever the order of the sets.
/// Empty when they share none.
List<PayMethod> commonMethods(MethodSet a, MethodSet b) => [
  for (final method in PayMethod.values)
    if (a.contains(method) && b.contains(method)) method,
];
