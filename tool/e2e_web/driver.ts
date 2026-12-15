import { expect, type Browser, type BrowserContext, type Locator, type Page, type TestInfo } from '@playwright/test';
import fs from 'node:fs/promises';
import path from 'node:path';
import { isDeepStrictEqual } from 'node:util';
import { RelayWire } from './wire.mjs';

const tickerResponses: ReadonlyMap<string, object> = new Map<string, object>([
  ['https://api.upbit.com/v1/ticker?markets=KRW-BTC', [{ trade_price: 100000000 }]],
  ['https://api.bithumb.com/public/ticker/BTC_KRW', { data: { closing_price: '100000000' } }],
  ['https://data-api.binance.vision/api/v3/ticker/price?symbol=BTCUSDT', { symbol: 'BTCUSDT', price: '80000' }],
  ['https://api.coinbase.com/v2/prices/BTC-USD/spot', { data: { amount: '80000' } }],
  ['https://api.kraken.com/0/public/Ticker?pair=XBTUSD', { result: { XXBTZUSD: { c: ['80000', '1'] } } }],
]);

/** The app's 400 ms push lock (`_pushLockMs` in nav_reducer.dart) plus margin. Used only by settleNavigation. */
const NAVIGATION_SETTLE_MS = 450;

export async function enableSemantics(page: Page) {
  await page.waitForFunction(() => document.querySelector('flt-semantics-placeholder, flt-semantics [role]'));
  const placeholder = page.locator('flt-semantics-placeholder');
  if (await placeholder.count()) await placeholder.evaluate((element: HTMLElement) => element.click());
  await expect(page.locator('flt-semantics').first()).toBeAttached();
}

export class Profile {
  private static codeClipboard = Promise.resolve();
  private static nameEditing = Promise.resolve();
  page!: Page;
  wire!: RelayWire;
  readonly crashes: { at: string; method: string }[] = [];
  databaseWipes = 0;
  private sequence = 0;
  readonly errors: string[] = [];
  readonly groupFrames: {
    id: string; room: string; group: string; type: string | null; appId: string | null; createdAtS: number; at: number;
  }[] = [];
  private writes: Promise<unknown>[] = [];
  private refusedRelays = new Set<string>();
  private constructor(readonly context: BrowserContext, readonly name: string, readonly baseURL: string, readonly evidenceDir: string, private info?: TestInfo) {
    context.on('page', page => {
      page.on('console', message => {
        const text = message.text();
        const prefix = 'ILCHON_TEST_GROUP_FRAME ';
        if (text.startsWith(prefix)) {
          try { this.groupFrames.push(JSON.parse(text.slice(prefix.length))); }
          catch { this.errors.push('Invalid group frame evidence'); }
        }
        this.log({ type: message.type(), text, url: message.location().url });
        if (message.type() === 'error' && !this.isExpectedRelayRefusal(text)) this.errors.push(text);
      });
      page.on('requestfailed', request => this.log({ type: 'requestfailed', url: request.url(), error: request.failure()?.errorText }));
      page.on('pageerror', error => { this.errors.push(error.message); this.log({ type: 'pageerror', text: error.message }); });
    });
  }
  static async open(browser: Browser, name: string, baseURL: string, evidenceDir: string, info: TestInfo | undefined, relays: string[], core: 'demo' | 'real', observe?: (url: string) => void) {
    const webkit = browser.browserType().name() === 'webkit';
    const context = await browser.newContext({
      viewport: { width: 390, height: 844 },
      locale: 'ko-KR',
      permissions: webkit ? ['clipboard-read'] : ['clipboard-read', 'clipboard-write'],
    });
    if (observe) {
      context.on('request', request => observe(request.url()));
      context.on('page', page => page.on('websocket', socket => observe(socket.url())));
    }
    const origin = new URL(baseURL).origin;
    if (webkit && core === 'real') {
      // WebKit can bypass Playwright request routing once a service worker controls the page.
      await context.addInitScript(entries => {
        const prices = new Map(entries);
        const fetchFromNetwork = window.fetch.bind(window);
        window.fetch = async (...args: Parameters<typeof fetch>) => {
          const [input, init] = args;
          const request = input instanceof Request ? input : undefined;
          const method = init?.method ?? request?.method ?? 'GET';
          const fixture = prices.get(request?.url ?? String(input));
          if (method.toUpperCase() !== 'GET' || fixture === undefined) return fetchFromNetwork(...args);
          return new Response(JSON.stringify(fixture), {
            headers: { 'content-type': 'application/json', 'access-control-allow-origin': '*' },
          });
        };
      }, [...tickerResponses]);
    }
    await context.route(url => url.origin !== origin, route => {
      const request = route.request();
      const json = !webkit && core === 'real' && request.method() === 'GET' ? tickerResponses.get(request.url()) : undefined;
      return json === undefined
        ? route.abort('blockedbyclient')
        : route.fulfill({ json, headers: { 'access-control-allow-origin': '*' } });
    });
    const fallbackFont = process.env.E2E_FALLBACK_FONT;
    if (fallbackFont) {
      await context.route('https://fonts.gstatic.com/s/**/*.woff2', route => route.fulfill({
        path: fallbackFont,
        headers: { 'access-control-allow-origin': '*' },
      }));
    }
    await fs.mkdir(path.join(evidenceDir, name), { recursive: true });
    await fs.writeFile(path.join(evidenceDir, name, 'console.jsonl'), '');
    const profile = new Profile(context, name, baseURL, evidenceDir, info);
    profile.wire = await RelayWire.attach(context, relays, observe);
    await profile.openTab();
    return profile;
  }
  private log(value: object) {
    this.writes.push(fs.appendFile(path.join(this.evidenceDir, this.name, 'console.jsonl'), `${JSON.stringify({ at: new Date().toISOString(), ...value })}\n`));
  }
  allowRelayRefusals(relays: readonly string[]) { this.refusedRelays = new Set(relays); }
  private isExpectedRelayRefusal(text: string) {
    const match = /^WebSocket connection to '(ws:\/\/127\.0\.0\.1:\d+)\/?' failed: Error in connection establishment: net::ERR_CONNECTION_REFUSED$/.exec(text);
    return match !== null && this.refusedRelays.has(match[1]);
  }
  get isWebKit() { return this.context.browser()?.browserType().name() === 'webkit'; }
  button(name: string | RegExp) { return this.page.getByRole('button', { name, exact: typeof name === 'string' }); }
  field(name: string) {
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return this.page.locator('flt-semantics-host').getByRole('textbox', { name: new RegExp(`^${escaped}(?:\\s|$)`) });
  }
  async input(name: string, value: string) {
    await this.field(name).click();
    await this.waitForInputFrames();
    await this.field(name).press('ControlOrMeta+A');
    if (this.isWebKit && name === '비트코인 받을 곳') {
      await this.page.evaluate(text => navigator.clipboard.writeText(text), value);
      await this.page.keyboard.press('ControlOrMeta+V');
    } else {
      await this.field(name).pressSequentially(value, { delay: 20 });
    }
    await this.waitForInputFrames();
    if (name === '비트코인 받을 곳') {
      // The receive sheet announces a valid preview and the flow checks the exact copied address after sending.
      await expect(this.text(/붙여넣었어요/)).toBeVisible();
      return;
    }
    // Flutter's autofocus can keep the named semantic input stale while a separate active editor holds the text.
    const editing = this.page.getByRole('textbox').and(this.page.locator(':focus'));
    if (['금액', '내가 확인할 거래 금액', '받을 금액'].includes(name)) {
      await expect.poll(async () => (await editing.inputValue()).replaceAll(',', '')).toBe(value);
    } else await expect(editing).toHaveValue(value);
  }
  private async waitForInputFrames() {
    await this.page.evaluate(() => new Promise<void>(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))));
  }
  async openTab() {
    this.page = await this.context.newPage();
    await this.page.goto(this.baseURL);
    await enableSemantics(this.page);
    await expect(this.page).toHaveTitle('일촌');
    return this.page;
  }
  async evidence(label: string) {
    const filename = `${String(++this.sequence).padStart(2, '0')}-${label.replace(/[^a-zA-Z0-9가-힣_-]/g, '-')}`;
    const target = path.join(this.evidenceDir, this.name, filename);
    if (!this.isWebKit) {
      await this.page.screenshot({ path: `${target}.png` });
      await fs.writeFile(`${target}.aria.txt`, await this.page.locator('body').ariaSnapshot());
    }
    const counts = await (await fetch(`${this.baseURL}/__e2e/stats`)).json();
    await fs.writeFile(`${target}.json`, JSON.stringify({ label, url: this.page.url(), title: await this.page.title(), viewport: this.page.viewportSize(), relayEvents: counts }, null, 2));
    if (!this.isWebKit) await this.info?.attach(`${this.name}-${label}`, { path: `${target}.png`, contentType: 'image/png' });
  }
  async install(pin = '583927') {
    if (this.isWebKit) await this.page.bringToFront();
    await expect(this.button(/^새로 시작하기/)).toBeVisible();
    await this.evidence('시작');
    await this.button(/^새로 시작하기/).click();
    await expect(this.page.getByRole('heading', { name: '12단어를 적어 두세요' })).toBeVisible();
    await this.button('12단어 복사').click();
    const words = await this.page.evaluate(() => navigator.clipboard.readText());
    expect(words.trim().split(/\s+/)).toHaveLength(12);
    if (!this.isWebKit) await this.evidence('12단어');
    const next = this.button('다음');
    await expect(next).toBeDisabled();
    const acknowledged = this.page.getByRole('checkbox', { name: '12단어를 순서대로 적어 두었어요', exact: true });
    await acknowledged.click();
    await expect(acknowledged).toBeChecked();
    await next.click();
    await this.choosePin(pin);
    return words;
  }
  private async pressPinDigits(digits: string) {
    for (const digit of digits) await this.button(digit).click();
  }
  async choosePin(pin: string) {
    await expect(this.page.getByRole('heading', { name: '6자리 PIN으로 잠그기' })).toBeVisible();
    await expect(this.page.getByRole('heading', { name: 'PIN 6자리를 입력해 주세요', exact: true })).toBeVisible();
    await this.pressPinDigits(pin);
    await expect(this.page.getByRole('heading', { name: '한 번 더 입력해 주세요', exact: true })).toBeVisible();
    await this.pressPinDigits(pin);
    await expect(this.button('매물')).toBeVisible({ timeout: 30_000 });
    await this.evidence('설치완료');
  }
  async beginUnlock(pin = '583927') {
    await expect(this.page.getByRole('heading', { name: '잠겨 있어요' })).toBeVisible();
    await this.pressPinDigits(pin.slice(0, -1));
    const submittedAt = performance.now();
    await this.button(pin.slice(-1)).click();
    return submittedAt;
  }
  async unlock(pin = '583927') {
    const submittedAt = await this.beginUnlock(pin);
    await expect(this.button('매물')).toBeVisible({ timeout: 30_000 });
    const unlockMs = Math.round(performance.now() - submittedAt);
    await this.evidence('잠금해제');
    return unlockMs;
  }
  async reload() {
    await this.page.reload();
    await enableSemantics(this.page);
    await this.evidence('새로고침');
  }
  async crashAndReopen() {
    const page = this.page;
    const cdp = await this.context.newCDPSession(page);
    const crashed = page.waitForEvent('crash');
    void cdp.send('Page.crash').catch(() => {});
    await crashed;
    this.crashes.push({ at: new Date().toISOString(), method: 'CDP Page.crash' });
    await page.close();
    await this.openTab();
    await this.evidence('강제종료후재시작');
  }
  async restore(words: string, pin = '746291', requireBackup = false) {
    await this.button(/^12단어로 복구/).click();
    await this.input('12단어', words);
    await this.button('다음').click();
    if (requireBackup) {
      await expect(this.page.locator('flt-semantics-host')).toMatchAriaSnapshot('- group: /^백업을 찾았어요(?:\\s|$)/');
      await this.button('이대로 이어가기').click();
    } else {
      const continueButton = this.button(/^(이대로 이어가기|확인 없이 이어가기)$/);
      const pinHeading = this.page.getByRole('heading', { name: '6자리 PIN으로 잠그기' });
      await expect(pinHeading.or(continueButton).first()).toBeVisible();
      if (!await pinHeading.isVisible()) await continueButton.click();
    }
    await this.choosePin(pin);
    await this.evidence('12단어복구');
  }
  async openConnect() {
    // The home action comes before the duplicate action in the tab content.
    await this.button('일촌 추가').first().click();
    await expect(this.page.getByRole('heading', { name: '일촌 추가', exact: true })).toBeVisible();
  }
  async copyCode() {
    if (this.isWebKit) await this.page.bringToFront();
    await this.button('코드 복사').click();
    const code = await this.page.evaluate(() => navigator.clipboard.readText());
    expect(code).toMatch(/^ilchon(?:1|:)/);
    return code;
  }
  async submitCode(code: string) {
    const field = this.field('상대 코드');
    const openEditor = async () => {
      await this.button('코드 직접 입력하기').click();
      await this.waitForStableBox(field);
      await expect(field).toBeFocused();
    };
    const webkit = this.isWebKit;
    if (!webkit) await openEditor();
    // Browser contexts share the clipboard. WebKit also needs the active page for the paste.
    const paste = Profile.codeClipboard.then(async () => {
      if (webkit) {
        await this.page.bringToFront();
        await openEditor();
      }
      await this.page.evaluate(value => navigator.clipboard.writeText(value), code);
      await this.page.keyboard.press('ControlOrMeta+A');
      await this.page.keyboard.press('ControlOrMeta+V');
      await expect.poll(async () => {
        const editor = this.page.getByRole('textbox').and(this.page.locator(':focus'));
        const editorValue = await editor.evaluateAll(nodes =>
          (nodes[0] as HTMLInputElement | HTMLTextAreaElement | undefined)?.value,
        );
        if (editorValue === code) return true;
        return (await field.getAttribute('aria-label'))?.split(/\s+/).includes(code) === true;
      }, { message: '붙여넣은 상대 코드가 입력과 일치해야 함' }).toBe(true);
      if (webkit) await this.button('일촌 추가').click();
    });
    Profile.codeClipboard = paste.catch(() => {});
    await paste;
    if (!webkit) await this.button('일촌 추가').click();
  }
  async waitForConnection(timeout = 30_000) {
    await expect(this.text(/(?:^|\s)일촌을 추가했어요(?:\s|$)/)).toBeVisible({ timeout });
  }
  async nameContact(name: string) {
    await this.evidence('연결성공');
    const edit = Profile.nameEditing.then(async () => {
      await this.inputContactNameByKeyboard(name);
      await this.button('저장하고 닫기').click();
      await expect(this.button('매물')).toBeVisible();
    });
    Profile.nameEditing = edit.catch(() => {});
    await edit;
    await this.evidence('일촌등록');
  }
  private async inputContactNameByKeyboard(name: string) {
    const label = '이 사람을 뭐라고 부를까요?';
    const save = this.button('저장하고 닫기');
    const editor = this.page.locator('input:focus, textarea:focus').and(this.page.locator(`[aria-label^="${label}"]`));
    await this.page.bringToFront();
    await expect(this.field(label)).toBeVisible();
    await this.waitForInputFrames();
    const deadline = performance.now() + 15_000;
    // Follow Flutter's focus order while the name sheet is open.
    for (let step = 0; !await editor.count() && step < 8 && performance.now() < deadline; step++) {
      await this.page.keyboard.press('Tab');
      await this.waitForInputFrames();
      if (!await save.isVisible()) throw new Error('일촌 이름 편집 화면이 닫혔어요');
    }
    await expect(editor).toBeFocused({ timeout: Math.max(1, deadline - performance.now()) });
    await this.page.keyboard.press('ControlOrMeta+A');
    await this.page.keyboard.type(name, { delay: 20 });
    await this.waitForInputFrames();
    await expect(editor).toHaveValue(name);
  }
  async pasteCode(code: string, name: string) {
    await this.submitCode(code);
    await this.waitForConnection();
    await this.nameContact(name);
  }
  async openAudience() {
    await this.board();
    await this.button(/^(받는 일촌|받을 일촌 (선택|\d+명))$/).click();
    await expect(this.page.getByRole('heading', { name: '내 매물을 받을 일촌', exact: true })).toBeVisible();
  }
  async selectAudience(name: string, on: boolean) {
    await this.openAudience();
    await this.evidence('받는일촌열기');
    const toggle = this.page.getByRole('switch', { name: new RegExp(name) });
    if ((await toggle.getAttribute('aria-checked')) !== String(on)) await toggle.click();
    await expect(toggle).toBeChecked({ checked: on });
    await this.evidence('받는일촌');
    await this.page.goBack();
    await expect(this.page.getByRole('heading', { name: '일촌이 올린 매물', exact: true })).toBeVisible();
    await this.settleNavigation();
  }
  /**
   * Waits until the app accepts the next navigation push again.
   * No DOM state shows this: nav_reducer.dart (`_pushLockMs`) drops a push within 400 ms of the previous one and
   * the browser popstate is handled asynchronously, so a fixed wait is the only signal. Use this, never a raw wait.
   */
  async settleNavigation() {
    await this.page.waitForTimeout(NAVIGATION_SETTLE_MS);
  }
  /** Keeps watching for something that must NOT happen (a negative assertion needs a window). */
  async observeQuietly(ms: number) {
    await this.page.waitForTimeout(ms);
  }
  private async waitForStableBox(locator: Locator) {
    await expect(locator).toBeVisible();
    let last: { x: number; y: number; width: number; height: number } | null = null;
    let stableSince = performance.now();
    await expect.poll(async () => {
      const box = await locator.boundingBox();
      if (!box) {
        last = null;
        stableSince = performance.now();
        return false;
      }
      const same = last !== null
        && Math.abs(box.x - last.x) < 1
        && Math.abs(box.y - last.y) < 1
        && Math.abs(box.width - last.width) < 1
        && Math.abs(box.height - last.height) < 1;
      if (!same) {
        last = box;
        stableSince = performance.now();
        return false;
      }
      return performance.now() - stableSince >= 300;
    }, { intervals: [50], timeout: 5_000 }).toBe(true);
  }
  async postOffer(amount = '100000', side: '구매' | '판매' = '판매') {
    await this.board();
    if (await this.button('내리기').count()) {
      await this.withdraw();
      await this.settleNavigation();
    }
    await this.button('매물 올리기').click();
    await this.waitForStableBox(this.field('금액'));
    const direction = this.button(side);
    if ((await direction.getAttribute('aria-current')) !== 'true') await direction.click();
    await expect(direction).toHaveAttribute('aria-current', 'true');
    await this.input('금액', amount);
    await expect(direction).toHaveAttribute('aria-current', 'true');
    await expect(this.button('원화 ₩')).toHaveAttribute('aria-current', 'true');
    await this.button('매물 올리기').click();
    await expect(this.page.getByRole('heading', { name: '일촌이 올린 매물', exact: true })).toBeVisible();
    await expect(this.ownOffer(amount, side)).toBeVisible();
    await this.evidence('매물게시');
  }
  ownOffer(amount: string, side: '구매' | '판매', sendingTo?: number) {
    const price = Number(amount).toLocaleString('ko-KR');
    const delivery = sendingTo === undefined
      ? '(?: 일촌 \\d+명에게 보내는 중이에요| 고른 일촌에게 모두 보냈어요)?'
      : ` 일촌 ${sendingTo}명에게 보내는 중이에요`;
    return this.page.getByRole('group', { name: new RegExp(`^내 매물${delivery} ₩${price} ${side} · 원화 · `) });
  }
  receivedOffer(name: string) { return this.page.getByRole('button', { name: new RegExp(`^${name} ·`) }); }
  async openReceived(name: string) {
    await expect(this.receivedOffer(name)).toBeVisible();
    await this.evidence('받은매물');
    await this.receivedOffer(name).click();
    await expect(this.field('메시지 입력')).toBeVisible();
  }
  async acceptReceived(name: string, action: '구매' | '판매') {
    const row = this.receivedOffer(name);
    await expect(row).toBeVisible();
    await this.page.locator('[flt-semantics-identifier="received-offer"]').filter({ has: row })
      .getByRole('button', { name: action, exact: true }).click();
    await expect(this.field('메시지 입력')).toBeVisible();
    await this.evidence('받은매물거래시작');
  }
  async chat(message: string, capture = true) {
    await this.input('메시지 입력', message);
    await this.button('보내기').click();
    await expect(this.chatLine(message)).toBeVisible();
    if (capture) await this.evidence('대화');
  }
  chatLine(message: string) {
    const escaped = message.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return this.text(new RegExp(`^${escaped}(?:\\s+보내는 중\\.\\.\\.)?$`))
      .or(this.failedChat(message));
  }
  failedChat(message: string) { return this.button(`${message} 전송 실패 · 다시 보내기`); }
  sendingChat() { return this.text(/(?:^|\s)보내는 중\.\.\.$/); }
  async openReceive() {
    await this.button('비트코인 받을 곳 보내기').click();
    await expect(this.field('받을 금액')).toBeVisible();
    await expect(this.field('비트코인 받을 곳')).toBeVisible();
    await this.evidence('받을곳');
  }
  async complete(amount = '10000') {
    await this.button(/^(거래 완료|나도 .* 완료로 표시)$/).click();
    await this.input('내가 확인할 거래 금액', amount);
    await this.button('완료로 표시').click();
    const price = Number(amount).toLocaleString('ko-KR');
    await expect(this.page.getByRole('group', {
      name: `₩${price}을 거래 완료로 표시하면 되돌릴 수 없어요. 정말 표시하시겠어요?`, exact: true,
    })).toBeVisible();
    const message = '거래 완료로 표시했어요';
    const announcement = this.page.locator('flt-semantics-host, flt-announcement-host')
      .getByText(message, { exact: true }).or(this.page.getByLabel(message, { exact: true }));
    await Promise.all([
      expect(announcement.filter({ visible: true }).first()).toBeVisible(),
      this.button('완료로 표시').click(),
    ]);
    await this.evidence('거래완료');
  }
  async resetFromLock() {
    await this.button('PIN을 잊으셨나요?').click();
    const navigation = this.page.waitForEvent('framenavigated', frame => frame === this.page.mainFrame());
    await this.button('앱 데이터 삭제').click();
    await navigation;
    await this.page.waitForLoadState('load');
    await enableSemantics(this.page);
    await expect(this.button(/^새로 시작하기/)).toBeVisible();
    await this.evidence('초기화');
  }
  text(value: string | RegExp) { return this.page.locator('flt-semantics-host').getByText(value, { exact: typeof value === 'string' }); }
  async board() {
    const board = this.button('매물');
    const close = this.page.locator('[flt-semantics-identifier="nav-close"]').filter({ visible: true });
    const navigation = board.or(close).filter({ visible: true }).first();
    for (let i = 0; i < 6; i++) {
      await navigation.waitFor({ state: 'visible' });
      if (await board.isVisible()) break;
      // A layer may finish closing while Playwright waits for a stable target.
      await navigation.click();
      await this.settleNavigation();
    }
    await board.click();
    await expect(board).toHaveAttribute('aria-current', 'true');
  }
  async waitForOpenRelays(connected: boolean) {
    await this.board();
    await this.button('앱 설정').click();
    const count = connected ? '[1-9]\\d*' : '0';
    const status = connected ? '연결됨' : '연결 중';
    // Flutter merges the key heading and non-interactive relay status row into the card group.
    const row = this.page.getByRole('group', {
      name: new RegExp(`^내 공개키 \\(npub\\)\\s+${status}\\s+연결된 중계 서버\\s+${count}$`),
    });
    await expect(row).toBeVisible({ timeout: 60_000 });
  }
  async openContacts() {
    await this.board();
    const contacts = this.button(/^일촌(?: · 새 메시지)?$/);
    await contacts.click();
    await expect(contacts).toHaveAttribute('aria-current', 'true');
  }
  async openChats() {
    await this.board();
    const chats = this.button(/^채팅(?:\s+(?:\d+|99\+|•))?$/);
    await chats.click();
    await expect(chats).toHaveAttribute('aria-current', 'true');
  }
  contact(name: string) {
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    return this.button(new RegExp(`^${escaped}, \\d{4}\\.\\d{2}\\.\\d{2}에 추가$`));
  }
  async openRoom(name: string) {
    await this.openContacts();
    await this.contact(name).click();
    await expect(this.page.getByRole('heading', { name, exact: true })).toBeVisible();
    await this.settleNavigation();
    await this.button('대화방 열기').click();
    await expect(this.field('메시지 입력')).toBeVisible();
  }
  async contactCount() {
    await this.openContacts();
    const heading = this.page.getByRole('heading', { name: /^일촌\s+\d+명$/ });
    await expect(heading).toBeVisible();
    const rows = this.button(/, \d{4}\.\d{2}\.\d{2}에 추가$/);
    await expect(rows.first()).toBeVisible();
    const count = await rows.count();
    await expect(heading).toHaveAccessibleName(`일촌 ${count}명`);
    return count;
  }
  async withdraw() {
    await this.board();
    await this.button('내리기').click();
    const title = this.page.getByRole('heading', { name: '매물을 내릴까요?', exact: true });
    const dialog = this.page.getByRole('dialog').filter({ has: title });
    await expect(title).toBeVisible();
    await dialog.getByRole('button', { name: '내리기', exact: true }).click();
    await expect(this.page.getByRole('group', { name: /^내 매물 올려 둔 매물이 없어요/ })
      .getByRole('button', { name: '매물 올리기', exact: true })).toBeVisible();
  }
  async storageCounts() {
    // WebKit can finish the unlock UI while the restored queue is still draining.
    // Sample both sides independently, without using the expected count to decide when to stop.
    let latest = await this.readStorageCounts();
    if (!this.isWebKit) return latest;
    let changedAt = performance.now();
    await expect.poll(async () => {
      const next = await this.readStorageCounts();
      if (!isDeepStrictEqual(next.databases, latest.databases)) changedAt = performance.now();
      latest = next;
      return performance.now() - changedAt >= 3_000;
    }, { intervals: [200], timeout: 15_000, message: 'IndexedDB counts must settle before comparison' }).toBe(true);
    return latest;
  }
  private async readStorageCounts() {
    return this.page.evaluate(async () => {
      const databases: Record<string, Record<string, number>> = {};
      for (const descriptor of await indexedDB.databases()) {
        if (!descriptor.name) continue;
        const name = descriptor.name;
        const db = await new Promise<IDBDatabase>((resolve, reject) => {
          const request = indexedDB.open(name);
          request.onsuccess = () => resolve(request.result);
          request.onerror = () => reject(request.error);
        });
        try {
          databases[name] = {};
          for (const store of Array.from(db.objectStoreNames)) {
            databases[name][store] = await new Promise<number>((resolve, reject) => {
              const request = db.transaction(store, 'readonly').objectStore(store).count();
              request.onsuccess = () => resolve(request.result);
              request.onerror = () => reject(request.error);
            });
          }
        } finally { db.close(); }
      }
      return { persisted: await navigator.storage.persisted(), databases };
    });
  }
  async switchBuild(version: string) {
    const response = await this.context.request.post(`${this.baseURL}/__e2e/build`, { data: { version } });
    expect(response.ok(), await response.text()).toBe(true);
  }
  async watchDatabaseWipes() {
    await this.context.exposeBinding('ilchonE2eRecordWipe', () => { this.databaseWipes++; });
    await this.context.addInitScript(() => {
      const notify = (globalThis as typeof globalThis & { ilchonE2eRecordWipe: () => Promise<void> }).ilchonE2eRecordWipe;
      const deleteDatabase = IDBFactory.prototype.deleteDatabase;
      const clear = IDBObjectStore.prototype.clear;
      IDBFactory.prototype.deleteDatabase = function (name) {
        void notify().catch(() => {});
        return deleteDatabase.call(this, name);
      };
      IDBObjectStore.prototype.clear = function () {
        void notify().catch(() => {});
        return clear.call(this);
      };
    });
  }
  async update(version: string, pin = '583927') {
    await expect.poll(() => this.workerVersion(), { timeout: 30_000 }).not.toBeNull();
    const before = await this.workerVersion();
    expect(before, '실제 업데이트 검증에는 활성 서비스 워커가 필요함').not.toBeNull();
    await this.switchBuild(version);
    await this.page.evaluate(async () => (await navigator.serviceWorker.getRegistration())!.update().then(() => {}));
    await expect.poll(async () => {
      const active = await this.workerVersion();
      return active !== null && active.hash !== before!.hash;
    }, { timeout: 30_000 }).toBe(true);
    const after = await this.workerVersion();
    const documentResponse = this.page.waitForResponse(response => response.request().isNavigationRequest() && response.url() === `${this.baseURL}/`);
    await this.reload();
    const document = await documentResponse;
    expect(document.headers()['x-e2e-build'], '새 문서도 선택한 판으로 로드되어야 함').toBe(version);
    await this.unlock(pin);
    await expect.poll(() => this.workerVersion()).toEqual(after);
    await this.evidence(`판-${version}`);
    return { before, after };
  }
  async workerVersion() {
    return this.page.evaluate(async () => {
      const active = navigator.serviceWorker.controller;
      if (active?.state !== 'activated') return null;
      // The running worker removes old app caches during activation. Fetching sw.js
      // would return the server's selected build before the new worker controls this page.
      const versions = (await caches.keys()).filter(name => /^ilchon-[0-9a-f]{16}$/.test(name));
      if (versions.length !== 1 || navigator.serviceWorker.controller !== active) return null;
      return { scriptURL: active.scriptURL, hash: versions[0].slice('ilchon-'.length) };
    });
  }
  async conversation(prefix: string, capture = false) {
    // Flutter virtualizes its reverse ListView; a tall viewport exposes every measured row without reading core state.
    const viewport = this.page.viewportSize()!;
    try {
      await this.page.setViewportSize({ width: viewport.width, height: 12000 });
      await this.page.evaluate(() => new Promise<void>(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))));
      if (capture) await this.evidence(`${prefix}-전체대화`);
      return await this.text(new RegExp(`^${prefix}-\\d{3}$`)).evaluateAll(elements => elements.map(element => ({ text: element.textContent ?? '', y: element.getBoundingClientRect().top })).sort((a, b) => a.y - b.y).map(item => item.text));
    } finally { await this.page.setViewportSize(viewport); }
  }
  async clearSiteData() {
    const origin = new URL(this.baseURL).origin;
    await this.page.close();
    const blank = await this.context.newPage();
    const cdp = await this.context.newCDPSession(blank);
    await cdp.send('Storage.clearDataForOrigin', { origin, storageTypes: 'all' });
    await cdp.detach();
    await blank.close();
    await this.openTab();
    await expect(this.button(/^새로 시작하기/)).toBeVisible();
    await this.evidence('사이트데이터삭제후');
  }
  async close() { await this.context.close(); await Promise.all(this.writes); }
}
