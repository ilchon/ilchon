import 'package:flutter/foundation.dart';

/// The look the person chose for the app. Light is the default.
enum IlchonAppearance { light, dark }

/// Holds the chosen [IlchonAppearance] for every app shell, and tells [onChanged] each time the person picks one,
/// so the composition root can keep the choice for the next start.
final class IlchonThemeController extends ValueNotifier<IlchonAppearance> {
  IlchonThemeController([super.initial = IlchonAppearance.light, this._onChanged]);

  final ValueChanged<IlchonAppearance>? _onChanged;

  IlchonAppearance get appearance => value;

  bool get isDark => value == IlchonAppearance.dark;

  void setAppearance(IlchonAppearance next) {
    value = next;
    _onChanged?.call(next);
  }
}
