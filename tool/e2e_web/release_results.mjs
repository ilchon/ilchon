import { readFileSync } from 'node:fs';

const migrationPoints = ['afterSnapshot', 'afterApply', 'beforeDelete'];
const shardA = ['R1', 'R2', 'R3', 'R4', ...migrationPoints.map(point => `R5 (${point})`), 'R6'];
const demoFaults = ['FAULT-RESTART', 'FAULT-TABS'];
const shardB = [
  'R7', ...demoFaults, 'FAULT-RELAY', 'FAULT-RELAY-HANDED', 'FAULT-SLOW', 'FAULT-ORDER',
  'FAULT-DUPLICATE', 'MEASURE-60', 'MEASURE-KILL19',
];
const expected = {
  full: [...shardA, ...shardB],
  profiles: [...shardA, 'R7'],
  demo: ['DEMO-INSTALL', 'DEMO-PROFILES', 'DEMO-TRADE', 'DEMO-TRADE-REOPEN', 'DEMO-RESTORE', ...demoFaults],
};

function scenarioKey(title) {
  if (typeof title !== 'string') return undefined;
  const id = /^([A-Z0-9-]+) /.exec(title)?.[1];
  if (id !== 'R5') return id;
  const point = /\(([A-Za-z]+)\)$/.exec(title)?.[1];
  return migrationPoints.includes(point) ? `R5 (${point})` : undefined;
}

function coverageProblems(results, required) {
  const missing = new Set(required);
  const seen = new Set();
  const problems = [];
  for (const [index, result] of results.entries()) {
    const key = scenarioKey(result?.title);
    if (!required.includes(key)) {
      problems.push(`Unexpected scenario at result ${index + 1}`);
      continue;
    }
    if (seen.has(key)) problems.push(`Duplicate scenario: ${key}`);
    seen.add(key);
    missing.delete(key);
  }
  if (missing.size) problems.push(`Missing required scenarios: ${[...missing].join(', ')}`);
  return problems;
}

export function playwrightLists(report) {
  const entries = [];
  function visit(suite, parents) {
    for (const spec of suite.specs ?? []) {
      if (spec.tests.length !== 1) throw new Error('Expected one Playwright project per release scenario');
      const line = [spec.file, ...parents, spec.title].join(' › ');
      entries.push({ title: spec.title, line });
    }
    for (const child of suite.suites ?? []) visit(child, [...parents, child.title]);
  }
  for (const file of report.suites) visit(file, []);
  const problems = coverageProblems(entries, expected.full);
  if (problems.length) throw new Error(problems.join('\n'));
  const linesFor = keys => entries.filter(entry => keys.includes(scenarioKey(entry.title))).map(entry => entry.line).join('\n') + '\n';
  return { A: linesFor(shardA), B: linesFor(shardB) };
}

export function releaseProblems(summary, scope) {
  const required = expected[scope];
  if (!required || !Array.isArray(summary?.tests)) return ['Invalid release summary'];
  const problems = coverageProblems(summary.tests, required);
  if (summary.status !== 'passed') problems.push('Playwright did not report a successful run');
  for (const [index, result] of summary.tests.entries()) {
    if (result?.status !== 'passed' || result.expectedStatus !== 'passed') {
      problems.push(`Scenario did not pass as required: ${scenarioKey(result?.title) ?? index + 1}`);
    }
  }
  if (summary.counts?.passed !== required.length || summary.counts?.failed !== 0 || summary.counts?.skipped !== 0) {
    problems.push(`Expected exactly ${required.length} passes, no failures and no skips`);
  }
  return problems;
}

export function reportReleaseResult(filename, scope, exitCode) {
  let summary;
  try {
    summary = JSON.parse(readFileSync(filename, 'utf8'));
  } catch {
    console.error(`Flutter release scenarios did not produce a result (exit ${exitCode})`);
    return exitCode || 1;
  }
  const problems = releaseProblems(summary, scope);
  if (Array.isArray(summary?.tests) && summary.counts) {
    for (const test of summary.tests) {
      const key = scenarioKey(test?.title);
      if (key && ['passed', 'failed', 'timedOut', 'skipped', 'interrupted'].includes(test.status)) {
        console.log(`${test.status} ${key}`);
      }
    }
    const { passed, failed, skipped } = summary.counts;
    if ([passed, failed, skipped].every(Number.isInteger)) console.log(`${passed} passed, ${failed} failed, ${skipped} skipped`);
  }
  for (const problem of problems) console.error(problem);
  return exitCode || (problems.length ? 1 : 0);
}
