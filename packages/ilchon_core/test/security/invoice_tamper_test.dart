@Tags(['web'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _coffee =
    'lnbc2500u1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdq5xysxxatsyp3k7enxv4jsxqzpu9qrsgquk0rl77nj30yxdy8j9vdx85fkpmdla2087ne0xh8nhedh8w27kyke0lp53ut353s06fv3qfegext0eh0ymjpf39tuven09sam30g4vgpfna3rh';
const _noAmount =
    'lnbc1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqdpl2pkx2ctnv5sxxmmwwd5kgetjypeh2ursdae8g6twvus8g6rfwvs8qun0dfjkxaq9qrsgq357wnc5r2ueh7ck6q93dj32dlqnls087fxdwk8qakdyafkq3yap9us6v52vjjsrvywa6rt52cm9r9zqt8r2t7mlcwspyetp5h2tztugp9lfyql';
const _testnet =
    'lntb20m1pvjluezsp5zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zyg3zygshp58yjmdan79s6qqdhdzgynm4zwqd5d7xmw5fk98klysy043l2ahrqspp5qqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqqqsyqcyq5rqwzqfqypqfpp3x9et2e20v6pu37c5d9vax37wxq72un989qrsgqdj545axuxtnfemtpwkc45hx9d2ft7x04mt8q7y6t0k2dge9e7h8kpy9p34ytyslj3yu569aalz2xdk8xkd7ltxqld94u8h2esmsmacgpghe9k8';
const _descriptionHashInvoice =
    'lnbc300u1p45n5sqpp5qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurswpc8qurshp5cjrzzl5sycs020hlh6g7wpdcck5zvfvsw46w3xdjpl39qj7nn75sqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqm548sv';
const _metadata = '[["text/plain","\uFFFD"]]';
const _lnAddress = 'alice@example.com'; // public-ok
const _firstUrl = 'https://example.com/.well-known/lnurlp/alice';

String _repeat(String value, int count) => List<String>.filled(count, value).join();

String _payRequest({String callback = 'https://pay.example.net/cb', String metadata = '[["text/plain","x"]]'}) =>
    jsonEncode({
      'tag': 'payRequest',
      'callback': callback,
      'minSendable': 1000,
      'maxSendable': 100000000000,
      'metadata': metadata,
    });

final class _Http implements HttpPort {
  final List<HttpResult> answers;
  final List<(Uri, Duration, int?, bool, bool)> calls = [];

  _Http(this.answers);

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) async {
    calls.add((url, timeout, maxBytes, omitCredentials, refuseRedirect));
    return answers.isEmpty
        ? const HttpResult(status: null, body: null, redirectRefused: false, tooLarge: false, timedOut: false)
        : answers.removeAt(0);
  }
}

HttpResult _body(String text) => HttpResult(
  status: 200,
  body: Uint8List.fromList(utf8.encode(text)),
  redirectRefused: false,
  tooLarge: false,
  timedOut: false,
);

HttpResult _failed({bool redirect = false, bool large = false, bool timedOut = false}) =>
    HttpResult(status: null, body: null, redirectRefused: redirect, tooLarge: large, timedOut: timedOut);

void main() {
  test('invoice amount, length and expiry mismatches are rejected', () {
    final coffee = decodeInvoice(_coffee)!;
    final now = Instant(coffee.createdAt * 1000);
    expect(coffee.createdAt, 1496314658);
    expect(coffee.expiresAt, 1496314718);
    expect(coffee.amountMsat, BigInt.from(250000000));
    expect(verifyLnurlInvoice(_coffee, askedMsat: BigInt.from(250000001), metadata: 'x', now: now), isNull);
    expect(verifyLnurlInvoice(_noAmount, askedMsat: BigInt.from(250000000), metadata: 'x', now: now), isNull);
    expect(
      verifyLnurlInvoice(
        '$_coffee${_repeat(' ', maxLnurlInvoiceChars - _coffee.length + 1)}',
        askedMsat: BigInt.from(250000000),
        metadata: 'x',
        now: now,
      ),
      isNull,
    );
    expect(invoiceIssues(decodeInvoice(_noAmount)!, now), contains(InvoiceIssue.noAmount));

    final soon = Instant((coffee.expiresAt - 120) * 1000);
    expect(secondsLeft(coffee, soon), 120);
    expect(verifyLnurlInvoice(_coffee, askedMsat: BigInt.from(250000000), metadata: 'x', now: soon), isNull);
    expect(invoiceIssues(coffee, soon), contains(InvoiceIssue.expiringSoon));
    final expired = Instant(coffee.expiresAt * 1000);
    expect(verifyLnurlInvoice(_coffee, askedMsat: BigInt.from(250000000), metadata: 'x', now: expired), isNull);
    expect(invoiceIssues(coffee, expired), contains(InvoiceIssue.expired));
  });

  test('testnet invoices and addresses cannot be paid as mainnet requests', () {
    final testnet = decodeInvoice(_testnet)!;
    expect(testnet.descriptionHash, '3925b6f67e2c340036ed12093dd44e0368df1b6ea26c53dbe4811f58fd5db8c1');
    expect(testnet.expiresAt, 1496318258);
    expect(invoiceIssues(testnet, Instant(testnet.createdAt * 1000)), contains(InvoiceIssue.notMainnet));
    expect(
      verifyLnurlInvoice(
        _testnet,
        askedMsat: testnet.amountMsat!,
        metadata: 'x',
        now: Instant(testnet.createdAt * 1000),
      ),
      isNull,
    );
    for (final address in [
      'tb1qrp33g0q5c5txsp9arysrx4k6zdkfs4nce4xj0gdcccefvpysxf3q0sl5k7',
      'mipcBbFg9gMiCh81Kj8tqqdgoZub1ZJRfn',
    ]) {
      expect(addressProblem(address), AddressProblem.testnet, reason: address);
    }
    expect(addressProblem('lnbc1not-an-address'), AddressProblem.lightning);
    expect(addressProblem('1BoatSLRHtKNngkdXEeobR76b53LETtpyU'), AddressProblem.typo);
    expect(addressProblem('not a payment address'), AddressProblem.invalid);
  });

  test('only matched, live mainnet cards may be paid', () {
    final offer = MyOffer.create(
      id: _repeat('a', 32),
      side: Side.sell,
      currency: Currency.krw,
      amount: Money.fromMinor(100000)!,
      premium: 0,
      methods: {PayMethod.lightning},
      createdAt: const Instant(1000),
      version: 1,
      postedAt: const Instant(1000),
    ).offer!;
    TradeCardRef card({required bool mainnet, required int expiresAtS}) => TradeCardRef(
      key: 'secret-card',
      messageIndex: 0,
      fromMine: false,
      sendFailed: false,
      requestId: 'secret-request',
      method: PayMethod.lightning,
      mainnet: mainnet,
      expiresAtS: expiresAtS,
    );
    for (final (candidate, matched, now) in [
      (card(mainnet: false, expiresAtS: 200), true, const Instant(100000)),
      (card(mainnet: true, expiresAtS: 99), true, const Instant(100000)),
      (card(mainnet: true, expiresAtS: 200), false, const Instant(100000)),
    ]) {
      final result = evaluateTradeCards(
        myOffer: offer,
        isMatched: matched,
        entries: const [],
        cards: [candidate],
        now: now,
      );
      expect(result['secret-card']!.canPay, isFalse);
    }
  });

  test('description hashes are checked against exact normalized UTF-8 metadata', () {
    final invoice = decodeInvoice(_descriptionHashInvoice)!;
    expect(invoice.amountMsat, BigInt.from(30000000));
    final freshNow = Instant((invoice.createdAt + 10) * 1000);
    expect(secondsLeft(invoice, freshNow), greaterThan(expiringSoonSeconds));
    expect(
      verifyLnurlInvoice(_descriptionHashInvoice, askedMsat: invoice.amountMsat!, metadata: _metadata, now: freshNow),
      _descriptionHashInvoice,
    );
    final loneSurrogate = '[["text/plain","${String.fromCharCode(0xd800)}"]]';
    expect(
      verifyLnurlInvoice(
        _descriptionHashInvoice,
        askedMsat: invoice.amountMsat!,
        metadata: loneSurrogate,
        now: freshNow,
      ),
      _descriptionHashInvoice,
    );
    expect(
      verifyLnurlInvoice(
        _descriptionHashInvoice,
        askedMsat: invoice.amountMsat!,
        metadata: '[["text/plain","tampered"]]',
        now: freshNow,
      ),
      isNull,
    );
  });

  test('amount tolerance, on-chain display consistency and reused-address review are enforced', () {
    final bound = Money.fromMinor(100)!;
    expect(asksOver(10300, bound, Currency.usd, 10000, 0), isFalse);
    expect(asksOver(10301, bound, Currency.usd, 10000, 0), isTrue);
    expect(asksOver(12000, bound, Currency.usd, 10000, 0), isTrue);
    const address = 'bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4';
    final values = onchainCardValues(OnchainRequest(address, Sats.fromInt(123456)!));
    expect(values.btc, btcText(Sats.fromInt(123456)!));
    expect(values.link, bip21(address, Sats.fromInt(123456)!));
    expect(values.link, endsWith('amount=${values.btc}'));
    final policy = policyFor(AppFailureCode.onchainReused);
    expect(policy.severity, FailureSeverity.recoverable);
    expect(policy.retryPolicy, isA<NoAutoRetry>());
    expect(policy.actions, [RecoveryAction.reviewAndConfirm]);
  });

  test('LNURL address validation blocks private and malformed hosts', () {
    for (final address in [
      'alice@localhost',
      'alice@127.0.0.1',
      'alice@10.0.0.1',
      'alice@192.168.1.1',
      'alice@169.254.169.254',
      'alice@[::1]',
      'alice@pay.local', // public-ok
      'alice@pay.internal', // public-ok
      'alice@pay.home.arpa', // public-ok
      'alice@pay.onion', // public-ok
      'alice@example.0x7f000001',
      '../etc@example.com', // public-ok
    ]) {
      expect(parseLnAddress(address), isNull, reason: address);
    }
    for (final host in [
      'localhost',
      '127.0.0.1',
      '10.0.0.1',
      '192.168.1.1',
      '169.254.169.254',
      '[::1]',
      'pay.local',
      'pay.internal',
      'pay.home.arpa',
      'pay.onion',
      'example.0x7f000001',
    ]) {
      expect(isPublicHost(host), isFalse, reason: host);
    }
    for (final callback in [
      'http://pay.example.net/cb',
      'https://localhost/cb',
      'https://127.0.0.1/cb',
      'https://pay.internal/cb',
    ]) {
      final result = judgeLnurl(_lnAddress, 30000, _payRequest(callback: callback), null, const Instant(1800000000000));
      expect(result.requests, [_firstUrl], reason: callback);
      expect(result.failure?.code, LnurlFailureCode.refused, reason: callback);
    }
    final metadataTooLarge = '[["text/plain","${_repeat('x', 8 * 1024)}"]]';
    expect(
      judgeLnurl(
        _lnAddress,
        30000,
        _payRequest(metadata: metadataTooLarge),
        null,
        const Instant(1800000000000),
      ).failure?.code,
      LnurlFailureCode.refused,
    );
    final bodyTooLarge = '${_payRequest()}${_repeat(' ', 64 * 1024)}';
    expect(
      judgeLnurl(_lnAddress, 30000, bodyTooLarge, null, const Instant(1800000000000)).failure?.code,
      LnurlFailureCode.refused,
    );
  });

  test('resolver refuses private addresses before HTTP and hardens every request', () async {
    final clock = VirtualClock(const Instant(1800000000000));
    final rejectedHttp = _Http([]);
    final rejectResolver = ResolveLightningInvoiceUseCase(http: rejectedHttp, clock: clock, judge: lnurlCodecStep);
    const invalidAddresses = [
      'alice@localhost',
      'alice@127.0.0.1',
      'alice@pay.internal', // public-ok
      'nope',
    ];
    for (final address in invalidAddresses) {
      final result = await rejectResolver.resolveInvoice(address: address, sats: 30000);
      expect(result, isA<Err<String, LnurlFailure>>(), reason: address);
    }
    expect(rejectedHttp.calls, isEmpty);

    final first = _Http([_body(_payRequest()), _failed()]);
    final resolver = ResolveLightningInvoiceUseCase(http: first, clock: clock, judge: lnurlCodecStep);
    final result = await resolver.resolveInvoice(address: _lnAddress, sats: 30000);
    expect(result, isA<Err<String, LnurlFailure>>());
    expect(first.calls.map((call) => call.$1.toString()), [
      'https://example.com/.well-known/lnurlp/alice',
      'https://pay.example.net/cb?amount=30000000',
    ]);
    for (final call in first.calls) {
      expect(call.$2, const Duration(seconds: 6));
      expect(call.$3, 65536);
      expect(call.$4, isTrue);
      expect(call.$5, isTrue);
    }
  });

  test('redirect refusal, oversized bodies and timeouts become unreachable', () async {
    for (final failure in [_failed(redirect: true), _failed(large: true), _failed(timedOut: true)]) {
      final http = _Http([failure]);
      final resolver = ResolveLightningInvoiceUseCase(
        http: http,
        clock: VirtualClock(const Instant(1800000000000)),
        judge: lnurlCodecStep,
      );
      final result = await resolver.resolveInvoice(address: _lnAddress, sats: 30000);
      expect(result, isA<Err<String, LnurlFailure>>());
      expect((result as Err<String, LnurlFailure>).error.code, LnurlFailureCode.unreachable);
      expect(http.calls, hasLength(1));
      expect(http.calls.single.$3, 65536);
      expect(http.calls.single.$4, isTrue);
      expect(http.calls.single.$5, isTrue);
    }
  });
}
