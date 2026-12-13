import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';

const goodPin = '482915';
const otherPin = '135790';

/// A setup flow on in-memory fakes, with the navigation events its screens sent.
final class SetupHarness {
  SetupHarness._(this.clock, this.vault, this.lock, this.derivation, this.flow);

  final VirtualClock clock;
  final MemoryProfileVault vault;
  final LockSession lock;
  final FakeIdentityDerivation derivation;
  final SetupFlow flow;
  final List<NavEvent> events = [];

  void dispatch(NavEvent event) => events.add(event);

  static Future<SetupHarness> open({String seed = 'setup'}) async {
    final clock = VirtualClock(const Instant(1767225600000));
    final vault = MemoryProfileVault(clock);
    final lock = await LockSession.open(
      vault: vault,
      clock: clock,
      page: () => (hidden: false, focused: true, blurCovers: false),
    );
    final derivation = FakeIdentityDerivation();
    final flow = SetupFlow(entropy: SeededEntropy(seed), derivation: derivation, lock: lock, clock: clock);
    return SetupHarness._(clock, vault, lock, derivation, flow);
  }
}

/// 12 words with a right checksum that no seeded flow made.
String restoreWords() => Mnemonic.fromEntropy(SeededEntropy('typed-by-hand').bytes(16)).words.join(' ');
