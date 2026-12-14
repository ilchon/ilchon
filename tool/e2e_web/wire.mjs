import { createHash } from 'node:crypto';

function messageOf(frame) {
  try { return JSON.parse(typeof frame === 'string' ? frame : frame.toString()); }
  catch { return null; }
}

const backupRelays = ['wss://relay.coinos.io', 'wss://relay.primal.net', 'wss://purplerelay.com'];

export class EventFrames {
  mode = 'pass';
  held = [];
  received = [];
  replayed = [];
  receive(frame, deliver) {
    const message = messageOf(frame);
    const event = message?.[0] === 'EVENT' && message.length === 3 ? message[2] : null;
    if (event) this.received.push({ id: event.id, kind: event.kind });
    if (this.mode === 'hold' && (event || message?.[0] === 'EOSE')) {
      this.held.push({ frame, deliver, event: event ? { id: event.id, kind: event.kind } : null });
      return;
    }
    deliver(frame);
    if (event && this.mode === 'duplicate') {
      deliver(frame);
      this.replayed.push(event.id);
    }
  }
  release(reverse = false) {
    const held = this.held.splice(0);
    const events = held.filter(item => item.event);
    if (reverse) events.reverse();
    for (const item of [...events, ...held.filter(item => !item.event)]) item.deliver(item.frame);
    this.mode = 'pass';
    return events.map(item => item.event.id);
  }
}

/** Intercepts existing relay frames; it never creates or signs an application event. */
export class RelayWire extends EventFrames {
  published = [];
  outgoing = [];
  holdOutgoing = false;
  static async attach(context, relays, observe) {
    const wire = new RelayWire();
    const allowed = new Set(relays);
    const routes = new Map(backupRelays.slice(0, relays.length).map((url, index) => [url, relays[index]]));
    await context.routeWebSocket('**/*', socket => {
      const url = socket.url().replace(/\/$/, '');
      const backup = routes.get(url);
      // Blocked and remapped sockets never reach the page's native WebSocket event.
      if (!allowed.has(url)) observe?.(socket.url());
      if (!backup && !allowed.has(url)) {
        socket.close({ code: 1008, reason: 'Outside the local test session' });
        return;
      }
      const forward = send => frame => {
        const message = messageOf(frame);
        const event = message?.[0] === 'EVENT' && message.length === 2 ? message[1] : null;
        if (event) {
          wire.published.push({
            id: event.id,
            kind: event.kind,
            ...(event.kind === 445 ? {
              group: Array.isArray(event.tags) ? event.tags.find(tag => tag?.[0] === 'h')?.[1] : undefined,
              createdAtS: event.created_at,
              at: Date.now(),
              frameHash: createHash('sha256').update(frame).digest('hex'),
            } : {}),
          });
          if (wire.holdOutgoing) {
            wire.outgoing.push({ frame, send, id: event.id });
            return;
          }
        }
        send(frame);
      };
      const receive = frame => wire.receive(frame, value => socket.send(value));
      if (backup) {
        const server = new WebSocket(backup);
        const pending = [];
        server.onopen = () => { for (const frame of pending.splice(0)) server.send(frame); };
        server.onmessage = event => receive(event.data);
        server.onclose = () => socket.close();
        server.onerror = () => socket.close({ code: 1011, reason: 'Local backup relay unavailable' });
        socket.onClose(() => server.close());
        socket.onMessage(forward(frame => {
          if (server.readyState === WebSocket.OPEN) server.send(frame);
          else if (server.readyState === WebSocket.CONNECTING) pending.push(frame);
        }));
      } else {
        const server = socket.connectToServer();
        server.onMessage(receive);
        socket.onMessage(forward(frame => server.send(frame)));
      }
    });
    return wire;
  }
  releaseOutgoing({ discard = false } = {}) {
    this.holdOutgoing = false;
    const outgoing = this.outgoing.splice(0);
    if (!discard) for (const item of outgoing) item.send(item.frame);
    return outgoing.map(item => item.id);
  }
}
