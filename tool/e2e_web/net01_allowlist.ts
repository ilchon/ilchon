const listRelays = new Set([
  'wss://relay.coinos.io',
  'wss://relay.primal.net',
  'wss://purplerelay.com',
  'wss://relay.nostr.net',
]);

const rates = new Set([
  'https://api.upbit.com',
  'https://api.bithumb.com',
  'https://data-api.binance.vision',
  'https://api.coinbase.com',
  'https://api.kraken.com',
]);

export function allowedOrigins(baseURL: string, relays: string[]) {
  const base = new URL(baseURL);
  const http = base.origin;
  base.protocol = base.protocol === 'https:' ? 'wss:' : 'ws:';
  return { http, socket: base.origin, relays: new Set(relays.map(url => new URL(url).origin)) };
}

export function classifyOutboundUrl(raw: string, allow: ReturnType<typeof allowedOrigins>) {
  const { protocol, origin } = new URL(raw);
  if (protocol === 'blob:' || protocol === 'data:') return 'local-scheme';
  if (origin === allow.http || origin === allow.socket) return 'same-origin';
  if ((protocol === 'ws:' || protocol === 'wss:') && allow.relays.has(origin)) return 'session-relay';
  if (protocol === 'wss:' && listRelays.has(origin)) return 'list-relay';
  if (rates.has(origin)) return 'rate-feed';
  return 'violation';
}
