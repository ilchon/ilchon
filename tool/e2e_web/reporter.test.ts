import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import type { TestCase, TestResult } from '@playwright/test/reporter';
import EvidenceReporter from './reporter';

test('the first failed scenario is visible before the final summary, without its private evidence', t => {
  const evidence = mkdtempSync(join(tmpdir(), 'scenario-event-'));
  const progress = join(evidence, 'progress');
  t.after(() => rmSync(evidence, { recursive: true, force: true }));
  const reporter = new EvidenceReporter({ evidence, progress });
  const result = { status: 'failed', duration: 32, errors: [{message: 'private error'}], attachments: [] } as unknown as TestResult;
  reporter.onTestEnd({ title: 'R5 private title (afterSnapshot)' } as TestCase, result);
  assert.equal(existsSync(join(evidence, 'summary.json')), false);
  const first = readFileSync(progress, 'utf8');
  assert.match(first, /^scenario \d+ R5-afterSnapshot failed 32ms\n$/);
  reporter.onTestEnd({ title: 'private title' } as TestCase, result);
  const events = readFileSync(progress, 'utf8');
  assert.ok(events.startsWith(first));
  assert.match(events, / unknown failed 32ms\n$/);
  assert.doesNotMatch(events, /private/);
});
