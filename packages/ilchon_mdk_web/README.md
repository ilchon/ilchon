# ilchon_mdk_web

```dart
import 'package:ilchon_mdk_web/ilchon_mdk_web.dart';

final pool = WebRelayPool();
final lifecycle = WebHostLifecycle();
const codec = WebStateCodec();
const digest = WebHostDigest();

final relaySignals = pool.signals.listen(onRelaySignal);
final pageSignals = lifecycle.signals.listen(onLifecycleSignal);
await pool.connect(configuredRelays);

// On host shutdown:
await pool.close();
await relaySignals.cancel();
await pageSignals.cancel();
await lifecycle.dispose();
```

`configuredRelays` is the set of addresses supplied by the application.
`connect` starts connection attempts. `RelayOpened` signals when a socket is
ready and the host can install subscriptions, including its catch-up filters.
`wakeDisconnectedRelays` interrupts pending reconnect delays when the browser
comes back online. Ordinary calls to `connect` keep those delays intact.
`close` releases sockets and timers. The pool can be used again by calling
`connect`.

When at least one requested relay is open, a one-time query waits for the
open, connecting and newly requested relays. It skips sockets already waiting
for a scheduled reconnect. If none of the requested relays is open, the
query can still wait for reconnection within its timeout. The background
reconnect schedule and pending publications stay in place.

Run the [query regression tests](test/query_backoff_rf01_test.dart) from
this package after resolving workspace dependencies. Set `CHROME_EXECUTABLE`
if Chrome is outside the usual search paths.

```sh
bash ../../tool/pinned.sh dart test -p chrome -c dart2js,dart2wasm test/query_backoff_rf01_test.dart
```

Pass known event byte limits as `eventSizeLimits` when constructing the pool.
A relay with no supplied limit reports `null`. A bounded `query` combines
events by ID and reports completion if at least one relay sends `EOSE`.
Publication deadlines and obligation retry delays belong to the host.

The browser supplies WebSocket, page lifecycle events, gzip streams and SHA-256.
The relay pool reads from the socket through `web_socket_channel` and preserves direct
send reporting for Marmot publication attempts.
The application handles profile lock and state revision checks on resume.
