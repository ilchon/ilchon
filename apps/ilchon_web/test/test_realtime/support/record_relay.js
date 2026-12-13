(() => {
  const native = globalThis.WebSocket;
  const events = new Map();
  const control = { available: true, restore: () => { globalThis.WebSocket = native; } };
  const CONNECTING = 0;
  const OPEN = 1;
  const CLOSING = 2;
  const CLOSED = 3;
  class RecordRelay extends EventTarget {
    static CONNECTING = CONNECTING;
    static OPEN = OPEN;
    static CLOSING = CLOSING;
    static CLOSED = CLOSED;
    readyState = CONNECTING;
    #handlers = {};
    constructor(url) {
      super();
      this.url = String(url);
      // Each network step is its own task, as a browser queues one task per WebSocket event.
      setTimeout(() => {
        if (this.readyState !== CONNECTING) return;
        if (control.available) {
          this.readyState = OPEN;
          this.dispatchEvent(new Event('open'));
        } else {
          this.readyState = CLOSED;
          this.dispatchEvent(new Event('error'));
          this.dispatchEvent(new CloseEvent('close', { code: 1006, wasClean: false }));
        }
      });
    }
    // A browser adds an on* handler to the listener list where it is first assigned, inside the same dispatch.
    #handler(type) {
      return this.#handlers[type]?.value ?? null;
    }
    #setHandler(type, value) {
      const handler = (this.#handlers[type] ??= { value: null });
      if (!handler.listening) {
        handler.listening = true;
        this.addEventListener(type, (event) => handler.value?.call(this, event));
      }
      handler.value = typeof value === 'function' ? value : null;
    }
    get onopen() { return this.#handler('open'); }
    set onopen(value) { this.#setHandler('open', value); }
    get onmessage() { return this.#handler('message'); }
    set onmessage(value) { this.#setHandler('message', value); }
    get onerror() { return this.#handler('error'); }
    set onerror(value) { this.#setHandler('error', value); }
    get onclose() { return this.#handler('close'); }
    set onclose(value) { this.#setHandler('close', value); }
    send(raw) {
      if (this.readyState === CONNECTING) throw new DOMException('WebSocket is still connecting', 'InvalidStateError');
      if (this.readyState !== OPEN) return;
      const [kind, value] = JSON.parse(raw);
      if (kind === 'REQ') {
        const event = events.get(this.url);
        if (event) this.deliver(['EVENT', value, event]);
        this.deliver(['EOSE', value]);
      } else if (kind === 'EVENT') {
        events.set(this.url, value);
        this.deliver(['OK', value.id, true, '']);
      }
    }
    deliver(message) {
      setTimeout(() => {
        if (this.readyState === OPEN) this.dispatchEvent(new MessageEvent('message', { data: JSON.stringify(message) }));
      });
    }
    close() {
      if (this.readyState === CLOSING || this.readyState === CLOSED) return;
      const connecting = this.readyState === CONNECTING;
      this.readyState = CLOSING;
      setTimeout(() => {
        this.readyState = CLOSED;
        // Closing before the handshake fails the connection: error, then an unclean 1006 close.
        if (connecting) this.dispatchEvent(new Event('error'));
        this.dispatchEvent(new CloseEvent('close', connecting ? { code: 1006, wasClean: false } : { code: 1000, wasClean: true }));
      });
    }
  }
  globalThis.WebSocket = RecordRelay;
  globalThis.u7aRecordRelay = control;
})();
