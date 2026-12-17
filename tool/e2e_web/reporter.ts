import fs from 'node:fs';
import path from 'node:path';
import type { FullResult, Reporter, TestCase, TestResult } from '@playwright/test/reporter';

export default class EvidenceReporter implements Reporter {
  private results: object[] = [];
  constructor(private options: { evidence: string; progress?: string }) {}
  onTestEnd(test: TestCase, result: TestResult) {
    // The full title, attachments and errors stay in the private evidence directory.
    const progress = this.options.progress ?? process.env.E2E_PROGRESS_FILE;
    if (progress) {
      const id = /^(R[1-7]|(?:FAULT|MEASURE|DEMO)-[A-Z0-9-]{1,32})(?: |$)/.exec(test.title)?.[1] ?? 'unknown';
      const boundary = id === 'R5' && /\((afterSnapshot|afterApply|beforeDelete)\)$/.exec(test.title)?.[1];
      const name = boundary ? id + '-' + boundary : id;
      fs.appendFileSync(progress, `scenario ${Date.now()} ${name} ${result.status} ${result.duration}ms\n`, { mode: 0o600 });
    }
    this.results.push({ title: test.title, status: result.status, expectedStatus: test.expectedStatus, durationMs: result.duration, annotations: test.annotations,
      errors: result.errors.map(error => error.message), attachments: result.attachments.map(item => ({ name: item.name, path: item.path })) });
  }
  onEnd(result: FullResult) {
    fs.mkdirSync(this.options.evidence, { recursive: true });
    const counts = { passed: 0, failed: 0, skipped: 0 };
    for (const test of this.results as { status: string }[]) {
      if (test.status === 'passed') counts.passed++;
      else if (test.status === 'skipped') counts.skipped++;
      else counts.failed++;
    }
    fs.writeFileSync(path.join(this.options.evidence, 'summary.json'), JSON.stringify({ status: result.status, counts, tests: this.results }, null, 2));
  }
}
