@Tags(['web'])
library;

import 'package:ilchon_core/src/domain/shared/instant.dart';
import 'package:ilchon_core/src/domain/support_log/support_log.dart';
import 'package:test/test.dart';

const Instant _start = Instant(1760000000000);

void main() {
  test('relay labels omit sensitive URL components and redact host identifiers', () {
    expect(relayLabel('wss://user:pass@relay.example:443/path?key=x#part'), 'wss://relay.example'); // public-ok
    expect(relayLabel('ws://relay.example:80/path'), 'ws://relay.example');
    expect(relayLabel('https://relay.example/path'), '<relay>');
    expect(relayLabel('wss://0123456789abcdef.example'), 'wss://<hex>.example');
    expect(relayLabel('wss://npub1qqqqqq.example'), 'wss://<redacted>.example');
  });

  test('support text scrubbing masks secrets, contact details, amounts, and controls', () {
    final words =
        '1. abandon 2. ability 3. able 4. about\n5. above 6. absent 7. absorb 8. abstract 9. absurd 10. abuse 11. access 12. accident';
    for (final secret in [
      words,
      'nsec1qqqqqq',
      'npub1qqqqqq',
      'lnbc1qqqqqq',
      'bc1q${List<String>.filled(30, 'q').join()}',
      '1${List<String>.filled(26, 'A').join()}',
      'ilchon:${List<String>.filled(24, 'A').join()}',
      'alice@wallet.com', // public-ok
      '0123456789abcdef',
    ]) {
      expect(scrubSupportText(secret), isNot(contains(secret)));
    }
    expect(scrubSupportText('account 123456 paid 1,234.50'), 'account <num> paid <num>');
    expect(scrubSupportText('app version 1.2.3', scrubDigits: false), 'app version 1.2.3');
    expect(scrubSupportText('safe\u0000line'), 'safe line');
  });

  test('support policies reduce server values and allow only fixed event details', () {
    expect(bucketForMessageKind('hello'), SupportLogMessageBucket.link);
    expect(bucketForMessageKind('application'), SupportLogMessageBucket.other);
    expect(classifyServerCode('auth-required: member only'), SupportLogServerCode.auth);
    expect(classifyServerCode('request timed out'), SupportLogServerCode.timeout);
    expect(classifyServerCode('socket closed'), SupportLogServerCode.closed);
    expect(classifyServerCode('blocked: not permitted'), SupportLogServerCode.refused);
    expect(
      formatAllowedSupportEvent(AllowedSupportEvent.txFailed, detail: 'hello')!.text,
      'send failing (link), retrying',
    );
    expect(
      formatAllowedSupportEvent(AllowedSupportEvent.unlockFailed, detail: '123456 secret')!.text,
      'unlock failed: other',
    );
    expect(
      formatAllowedSupportEvent(AllowedSupportEvent.storageDamaged, detail: 'unexpected key')!.text,
      'damaged: app',
    );
    expect(
      formatAllowedSupportEvent(AllowedSupportEvent.listSync, detail: 'partial')!.text,
      'contact list sync incomplete',
    );
    expect(formatAllowedSupportEvent(AllowedSupportEvent.listSync), isNull);
  });

  test('buffer folding, suppression, interval buckets, ring capacity, and dump redaction', () {
    final buffer = SupportLogBuffer(capacity: 3);
    buffer.addEvery(SupportLogSource.app, 'online', _start);
    buffer.addEvery(SupportLogSource.app, 'online', const Instant(1760000001000));
    expect(buffer.lines().last, endsWith('app  online (x2)'));

    final repeated = SupportLogBuffer();
    for (var index = 0; index < 51; index++) {
      repeated.addEvery(SupportLogSource.app, 'online', Instant(_start.epochMs + index));
      repeated.addEvery(SupportLogSource.net, 'offline', Instant(_start.epochMs + index));
    }
    expect(repeated.suppressed, 1);
    expect(repeated.lines().last, endsWith('net  offline (x2)'));
    repeated.addEvery(SupportLogSource.app, 'online', Instant(_start.epochMs + 51));
    expect(repeated.suppressed, 2);
    expect(repeated.size, 100);

    final interval = SupportLogBuffer();
    interval.addInterval(SupportLogSource.engine, 'task error', _start);
    interval.addInterval(SupportLogSource.engine, 'task error', Instant(_start.epochMs + 599000));
    expect(interval.size, 1);
    interval.addInterval(SupportLogSource.engine, 'task error', Instant(_start.epochMs + 600000));
    expect(interval.size, 2);

    final ring = SupportLogBuffer();
    for (var index = 0; index < 1001; index++) {
      ring.addInterval(SupportLogSource.app, 'line $index', Instant(_start.epochMs + index * 1000));
    }
    expect(ring.size, 1000);
    expect(ring.lines().first, contains('line 1'));

    final protected = SupportLogBuffer();
    protected.addAllowedEvent(AllowedSupportEvent.connectFailed, _start, detail: 'already');
    expect(protected.size, 0);
    protected.addEvery(SupportLogSource.app, 'failed: ', _start, detail: 'alice@wallet.com'); // public-ok
    final dump = protected.dump({'app': 'version 1.2.3', 'relays': 'wss://user@relay.example/path'}); // public-ok
    expect(dump, contains('version 1.2.3'));
    expect(dump, contains('wss://relay.example'));
    expect(dump, isNot(contains('alice@wallet.com'))); // public-ok
    expect(dump, isNot(contains('user@')));
  });
}
