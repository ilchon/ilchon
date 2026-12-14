import { chromium } from '@playwright/test';
import assert from 'node:assert/strict';
import { mkdtemp, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { Profile } from './driver';
import { launch } from './runtime.mjs';

async function withBoardPage(content: string, exercise: (profile: Profile) => Promise<void>, observe?: (url: string) => void) {
  const root = await mkdtemp(path.join(tmpdir(), 'ilchon-board-'));
  await writeFile(path.join(root, 'index.html'), `<title>일촌</title><flt-semantics>${content}</flt-semantics>`);
  const run = await launch({ build: false, webRoot: root, evidenceRoot: root });
  let browser;
  try {
    browser = await chromium.launch({
      headless: true, executablePath: process.env.E2E_CHROME, args: ['--no-sandbox', '--disable-gpu'],
    });
    const profile = await Profile.open(browser, 'A', run.baseURL, root, undefined, run.relays, 'demo', observe);
    profile.page.setDefaultTimeout(1_500);
    await exercise(profile);
    await profile.close();
  } finally {
    await browser?.close();
    await run.close();
  }
}

test('board navigation waits for the tab during a semantics rebuild', async () => {
  await withBoardPage(`
    <div role="group">
      <button id="board" aria-current="false" hidden>조건</button>
    </div>
    <script>
      document.getElementById('board').onclick = (event) => {
        event.currentTarget.setAttribute('aria-current', 'true');
      };
    </script>`, async profile => {
    await profile.page.evaluate(() => {
      setTimeout(() => { document.getElementById('board')!.hidden = false; }, 500);
    });
    await profile.board();
  });
});

test('board navigation closes both layers before opening the tab', async () => {
  await withBoardPage(`
    <div role="group">
      <button id="first" flt-semantics-identifier="nav-close">닫기</button>
      <button id="second" flt-semantics-identifier="nav-close" hidden>닫기</button>
      <button id="board" aria-current="false" hidden>조건</button>
      <output id="closed">0</output>
    </div>
    <script>
      const closed = document.getElementById('closed');
      for (const [from, to] of [['first', 'second'], ['second', 'board']]) {
        const button = document.getElementById(from);
        button.onclick = () => {
          closed.textContent = Number(closed.textContent) + 1;
          button.hidden = true;
          document.getElementById(to).hidden = false;
        };
      }
      document.getElementById('board').onclick = (event) => {
        event.currentTarget.setAttribute('aria-current', 'true');
      };
    </script>`, async profile => {
    await profile.board();
    assert.equal(await profile.page.locator('#closed').textContent(), '2');
  });
});

test('NET-01 observes initial navigation, fulfilled fonts and blocked sockets', async () => {
  const seen: string[] = [];
  const font = 'https://fonts.gstatic.com/s/example/font.woff2';
  const socket = 'wss://outside.invalid/';
  await withBoardPage('<div role="group"></div>', async ({ page }) => {
    assert.ok(seen.includes(page.url()));
    await page.route(font, route => route.fulfill({ body: '', headers: { 'access-control-allow-origin': '*' } }));
    await page.evaluate(async ({ font, socket }) => {
      await fetch(font);
      await new Promise<void>(resolve => { new WebSocket(socket).onclose = () => resolve(); });
    }, { font, socket });
    assert.ok(seen.includes(font));
    assert.ok(seen.includes(socket));
  }, url => seen.push(url));
});
