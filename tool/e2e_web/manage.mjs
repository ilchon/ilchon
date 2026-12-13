import { readFile, readdir, stat, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { readSession } from './runtime.mjs';

const [action, filename, ...args] = process.argv.slice(2);
if (!['doctor', 'evidence', 'cleanup', 'relay'].includes(action) || !filename) {
  throw new Error('Usage: node tool/e2e_web/manage.mjs <doctor|evidence|cleanup|relay> <session.json> [command] [R1|R2|R3|all]');
}
if (action === 'cleanup') {
  const stored = JSON.parse(await readFile(filename, 'utf8'));
  if (!stored.cleanedUp) {
    const live = await (await fetch(`${stored.baseURL}/__e2e/session`)).json();
    if (live.runId !== stored.runId) throw new Error('Refusing cleanup of a different run');
    const response = await fetch(`${stored.baseURL}/__e2e/cleanup`, { method: 'POST' });
    if (!response.ok) throw new Error('Cleanup failed');
    const deadline = Date.now() + 10_000;
    while (!JSON.parse(await readFile(filename, 'utf8')).cleanedUp) {
      if (Date.now() > deadline) throw new Error('Cleanup did not complete');
      await new Promise(resolve => setTimeout(resolve, 100));
    }
  }
  const files = await Promise.all(['session.json', 'relay-events.json', 'summary.json'].map(async name => ({ name, bytes: (await stat(path.join(stored.evidenceDir, name))).size })));
  const screenshots = (await readdir(stored.evidenceDir, { recursive: true })).filter(name => name.endsWith('.png'));
  process.stdout.write(`${JSON.stringify({ cleanedUp: true, evidenceRetained: files, screenshotsRetained: screenshots.length, evidenceDir: stored.evidenceDir }, null, 2)}\n`);
} else {
  const session = await readSession(filename);
  const response = await fetch(`${session.baseURL}/__e2e/session`);
  const live = await response.json();
  if (!response.ok || live.runId !== session.runId) throw new Error('Session mismatch');
  if (action === 'doctor') {
    const { chromium } = await import('@playwright/test');
    const { enableSemantics } = await import('./driver.ts');
    const browser = await chromium.launch({ executablePath: process.env.E2E_CHROME, args: ['--no-sandbox', '--disable-gpu'] });
    try {
      const page = await browser.newPage({ viewport: { width: 390, height: 844 }, locale: 'ko-KR' });
      const errors = [];
      const consoleMessages = [];
      page.on('console', message => {
        consoleMessages.push({ level: message.type(), text: message.text() });
        if (message.type() === 'error') errors.push(message.text());
      });
      page.on('pageerror', error => errors.push(error.message));
      await page.goto(session.baseURL);
      await enableSemantics(page);
      await page.getByRole('button', { name: /^새로 시작하기/ }).waitFor();
      const title = await page.title();
      if (title !== '일촌' || errors.length) throw new Error(`Doctor failed: ${title}; ${errors.join(',')}`);
      await page.screenshot({ path: path.join(session.evidenceDir, 'doctor.png') });
      const health = { url: page.url(), title, meaningfulScreen: true, semantics: true, pageErrors: errors, consoleMessages, relays: await (await fetch(`${session.baseURL}/__e2e/stats`)).json(), core: session.core, relayBuildInput: session.relayBuildInput };
      await writeFile(path.join(session.evidenceDir, 'doctor.json'), JSON.stringify(health, null, 2));
      process.stdout.write(`${JSON.stringify(health, null, 2)}\n`);
    } finally { await browser.close(); }
  } else if (action === 'evidence') {
    const summary = JSON.parse(await readFile(path.join(session.evidenceDir, 'summary.json'), 'utf8'));
    const relays = await (await fetch(`${session.baseURL}/__e2e/stats`)).json();
    process.stdout.write(`${JSON.stringify({ evidenceDir: session.evidenceDir, summary: summary.counts, relays }, null, 2)}\n`);
  } else {
    const result = await fetch(`http://127.0.0.1:${session.ports.ctl}/ctl`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ cmd: args[0], relay: args[1] ?? 'all' }) });
    const body = await result.json();
    if (!body.ok) throw new Error(body.error);
    process.stdout.write(`${JSON.stringify(body)}\n`);
  }
}
