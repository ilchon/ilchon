@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/preferences/preferences.dart';
import 'package:ilchon_core/src/domain/shared/currency.dart';
import 'package:ilchon_core/src/domain/shared/lang.dart';
import 'package:test/test.dart';

void main() {
  test('settings defaults, patching, and verified Lightning address updates', () {
    const defaults = AppSettings.defaults();
    expect(defaults.lang, isNull);
    expect(defaults.sort, PreferenceSort.amount);
    expect(defaults.relockMin, RelockMinutes.five);
    expect(defaults.relays, isNull);
    expect(defaults.relayAuto, isTrue);
    expect(defaults.lnAddress, isNull);
    expect(defaults.currency, isNull);
    expect(defaults.push, isFalse);

    final original = defaults.withVerifiedLnAddress('\uFEFFalice@wallet.com\uFEFF'); // public-ok
    final updated = original.applyPatch(const SettingsPatch(lang: Lang.ko, push: true));
    expect(updated.lang, Lang.ko);
    expect(updated.push, isTrue);
    expect(updated.lnAddress, 'alice@wallet.com'); // public-ok
    expect(updated.withVerifiedLnAddress(null).lnAddress, isNull);
    expect(updated.toString(), 'AppSettings(<redacted>)');
    expect(updated.toString(), isNot(contains('alice')));
    expect(const AppSettings.defaults(relays: ['a', 'b']), const AppSettings.defaults(relays: ['a', 'b']));
    expect(
      const AppSettings.defaults(relays: ['a', 'b']).hashCode,
      const AppSettings.defaults(relays: ['a', 'b']).hashCode,
    );
    expect(updated.applyPatch(const SettingsPatch(clearRelays: true)).relays, isNull);
    expect(defaultCurrency(Lang.ko), Currency.krw);
    expect(RelockMinutes.tryFromInt(15), RelockMinutes.fifteen);
    expect(RelockMinutes.tryFromInt(2), isNull);
  });

  test('relay URL normalization and chosen-relay restrictions', () {
    expect(normalizeRelayUrl('\uFEFF WSS://Relay.Example/ \uFEFF'), 'wss://relay.example');
    expect(normalizeRelayUrl('relay.example/room///'), 'wss://relay.example/room');
    expect(normalizeRelayUrl('ws://localhost:8080/'), 'ws://localhost:8080');
    expect(validateChosenRelayUrl('wss://relay.example:443/'), 'wss://relay.example');

    for (final invalid in [
      'ws://relay.example',
      'wss://127.0.0.1',
      'wss://[::1]',
      'wss://localhost',
      'wss://relay.local',
      'wss://relay.example.internal',
      'wss://relay.example.lan',
      'wss://relay.home.arpa',
      'wss://relay.onion',
      'wss://relay.example?token=x',
      'wss://user@relay.example', // public-ok
      'wss://${List<String>.filled(195, 'a').join()}.example',
    ]) {
      expect(validateChosenRelayUrl(invalid), isNull, reason: invalid);
    }
    expect(normalizeRelayUrl('https://relay.example'), isNull);
    expect(normalizeRelayUrl('wss://relay.example/#part'), isNull);
  });

  test('relay list bounds, de-duplication, defaults, and warnings', () {
    expect(cleanRelayList(['wss://one.example']).error, RelayListError.tooFewRelays);
    expect(
      cleanRelayList(List<String>.generate(9, (index) => 'wss://relay$index.example')).error,
      RelayListError.tooManyRelays,
    );
    final cleaned = cleanRelayList(['wss://one.example/', 'one.example', 'wss://two.example']);
    expect(cleaned.error, isNull);
    expect(cleaned.relays, ['wss://one.example', 'wss://two.example']);
    expect(cleanRelayList(defaultRelays).relays, isNull);
    expect(sharesDefaultRelay([defaultRelays.first]), isTrue);

    expect(
      assessRelayLimits(
        reachable: true,
        maxSubscriptions: 99,
        maxMessageLength: 131071,
        authRequired: true,
        paymentRequired: true,
        restrictedWrites: true,
      ),
      [
        RelayWarning.authRequired,
        RelayWarning.paymentRequired,
        RelayWarning.restrictedWrites,
        RelayWarning.fewSubscriptions,
        RelayWarning.smallMessages,
      ],
    );
    expect(assessRelayLimits(reachable: false), [RelayWarning.noInfo]);
  });
}
