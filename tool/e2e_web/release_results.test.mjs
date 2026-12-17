import assert from 'node:assert/strict';
import test from 'node:test';
import { playwrightLists, releaseProblems } from './release_results.mjs';

const titles = [
  'R1 fixture', 'R2 fixture', 'R3 fixture', 'R4 fixture',
  'R5 fixture (afterSnapshot)', 'R5 fixture (afterApply)', 'R5 fixture (beforeDelete)',
  'R6 fixture', 'R7 fixture', 'FAULT-RESTART fixture', 'FAULT-TABS fixture', 'FAULT-RELAY fixture',
  'FAULT-RELAY-HANDED fixture', 'FAULT-SLOW fixture', 'FAULT-ORDER fixture', 'FAULT-DUPLICATE fixture',
  'MEASURE-60 fixture', 'MEASURE-KILL19 fixture',
];

function success() {
  return {
    status: 'passed',
    counts: { passed: titles.length, skipped: 0, failed: 0 },
    tests: titles.map(title => ({ title, status: 'passed', expectedStatus: 'passed' })),
  };
}

function listing(scenarios) {
  const file = 'fixture.spec.ts';
  return { suites: [{ file, specs: scenarios.map(title => ({ file, title, tests: [{}] })) }] };
}

test('partitions the discovered Playwright titles into 8 and 10 scenarios', () => {
  const { A, B } = playwrightLists(listing(titles));
  assert.equal(A.trim().split('\n').length, 8);
  assert.equal(B.trim().split('\n').length, 10);
  assert.match(A, / › R5 fixture \(afterApply\)/);
  assert.doesNotMatch(B, / › R5 /);
  assert.match(B, / › R7 fixture/);
  assert.throws(() => playwrightLists(listing(titles.slice(1))), /Missing required scenarios: R1/);
});

test('accepts exactly one pass per release scenario', () => {
  assert.deepEqual(releaseProblems(success(), 'full'), []);
  const summary = success();
  summary.tests[6].title = summary.tests[5].title;
  assert.deepEqual(releaseProblems(summary, 'full'), [
    'Duplicate scenario: R5 (afterApply)',
    'Missing required scenarios: R5 (beforeDelete)',
  ]);
  summary.tests[6].title = 'R5 fixture (unknownStop)';
  assert.match(releaseProblems(summary, 'full').join('\n'), /Unexpected scenario/);
});

test('rejects failed, skipped, interrupted, expected to fail, or inconsistent outcomes', () => {
  for (const status of ['failed', 'timedOut', 'skipped', 'interrupted']) {
    const summary = success();
    summary.tests[0].status = status;
    assert.match(releaseProblems(summary, 'full').join('\n'), /Scenario did not pass as required: R1/);
  }
  const summary = success();
  summary.tests[0].expectedStatus = 'failed';
  assert.match(releaseProblems(summary, 'full').join('\n'), /Scenario did not pass as required: R1/);
  summary.status = 'interrupted';
  summary.counts.passed--;
  assert.match(releaseProblems(summary, 'full').join('\n'), /Playwright did not report a successful run/);
  assert.match(releaseProblems(summary, 'full').join('\n'), /Expected exactly 18 passes/);
});
