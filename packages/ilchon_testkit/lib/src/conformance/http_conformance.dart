typedef HttpObservation = ({int? status, String? body, bool redirectRefused, bool tooLarge, bool timedOut});

typedef HttpGet = Future<HttpObservation> Function(
  String path, {
  required Duration timeout,
  required int? maxBytes,
  required bool omitCredentials,
  required bool refuseRedirect,
});

/// Registers the same transport cases for a real or simulated HTTP fixture.
void httpConformance(
  HttpGet get, {
  required void Function(String, Future<void> Function()) test,
  required void Function(Object?, Object?) expect,
  required Future<void> Function() seedCredentials,
  required Future<bool> Function() receivedCredentials,
  required Future<bool> Function() followedRedirect,
}) {
  Future<HttpObservation> request(String path, {int? maxBytes, Duration timeout = const Duration(seconds: 5)}) =>
      get(path, timeout: timeout, maxBytes: maxBytes, omitCredentials: true, refuseRedirect: true);

  test('HTTP-1 자격 증명 없음', () async {
    await seedCredentials();
    expect(await request('/credentials'), (
      status: 200,
      body: '{}',
      redirectRefused: false,
      tooLarge: false,
      timedOut: false,
    ));
    expect(await receivedCredentials(), false);
  });

  test('HTTP-2 넘겨주기 거절', () async {
    final result = await request('/redirect');
    expect(result.redirectRefused, true);
    expect(result.body, null);
    expect(result.tooLarge, false);
    expect(result.timedOut, false);
    expect(await followedRedirect(), false);
  });

  test('HTTP-3 크기 상한', () async {
    final result = await request('/large', maxBytes: 64 * 1024);
    expect(result, (status: 200, body: null, redirectRefused: false, tooLarge: true, timedOut: false));
    final exact = await request('/credentials', maxBytes: 2);
    expect(exact.body, '{}');
    expect(exact.tooLarge, false);
  });

  test('HTTP-4 시간 제한', () async {
    final result = await request('/slow', timeout: const Duration(milliseconds: 750));
    expect(result, (status: 200, body: null, redirectRefused: false, tooLarge: false, timedOut: true));
  });
}
