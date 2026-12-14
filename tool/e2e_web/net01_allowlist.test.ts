import assert from 'node:assert/strict';
import test from 'node:test';
import { allowedOrigins, classifyOutboundUrl } from './net01_allowlist';

const allow = allowedOrigins('http://localhost:8000/app', ['ws://localhost:9000', 'wss://relay.example']);
const classify = (url: string) => classifyOutboundUrl(url, allow);

test('NET-01 permits application, relay, ticker and local URLs', () => {
  assert.equal(classify('http://localhost:8000/fonts/fallback/a.woff2'), 'same-origin');
  assert.equal(classify('ws://localhost:8000/'), 'same-origin');
  assert.equal(classifyOutboundUrl('wss://app.example', allowedOrigins('https://app.example', [])), 'same-origin');
  assert.equal(classify('ws://localhost:9000/path'), 'session-relay');
  assert.equal(classify('wss://relay.example/'), 'session-relay');
  for (const host of ['api.upbit.com', 'api.bithumb.com', 'data-api.binance.vision', 'api.coinbase.com', 'api.kraken.com']) {
    assert.equal(classify(`https://${host}/ticker?q=1`), 'rate-feed');
  }
  assert.equal(classify('blob:http://localhost:8000/id'), 'local-scheme');
  assert.equal(classify('data:image/png;base64,AA=='), 'local-scheme');
});

test('NET-01 rejects external hosts, other ports and schemes', () => {
  for (const url of [
    'https://fonts.gstatic.com/s/example/a.woff2', 'https://cdn.example', 'wss://other.example',
    'http://localhost:8001', 'ws://localhost:9001', 'https://relay.example', 'ws://relay.example',
    'https://api.upbit.com:444', 'http://api.upbit.com', 'https://api.upbit.com.example',
  ]) assert.equal(classify(url), 'violation', url);
});

test('NET-01 allows only the four exact list relay origins', () => {
  for (const url of ['wss://relay.coinos.io', 'wss://relay.primal.net', 'wss://purplerelay.com', 'wss://relay.nostr.net']) {
    assert.equal(classify(url), 'list-relay', url);
  }
  for (const url of [
    'https://relay.coinos.io', 'ws://relay.coinos.io', 'https://relay.coinos.io:444', 'wss://relay.damus.io',
    'https://relay.primal.net', 'wss://relay.coinos.io:444', 'wss://relay.coinos.io.example',
  ]) assert.equal(classify(url), 'violation', url);
});
