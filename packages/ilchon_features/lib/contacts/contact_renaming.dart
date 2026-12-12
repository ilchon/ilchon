library;

import 'package:ilchon_core/ilchon_core.dart';

/// What a core offers when a contact's name can be changed. The screens show the naming fields only for
/// a core that implements it; the [IlchonCore] facade has no rename command yet.
abstract interface class ContactRenaming {
  /// Stores [name] for [peer] on this device. Returns whether it was saved.
  Future<bool> rename(PeerId peer, String name);
}

/// The renaming [core] offers, or null.
ContactRenaming? contactRenamingOf(IlchonCore core) {
  final Object candidate = core;
  return candidate is ContactRenaming ? candidate : null;
}
