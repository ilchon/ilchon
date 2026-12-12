import fs from 'node:fs';
import path from 'node:path';
import type { FullResult, Reporter, TestCase, TestResult } from '@playwright/test/reporter';

export default class EvidenceReporter implements Reporter {
  private results: object[] = [];
  constructor(private options: { evidence: string }) {}
  onTestEnd(test: TestCase, result: TestResult) {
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
