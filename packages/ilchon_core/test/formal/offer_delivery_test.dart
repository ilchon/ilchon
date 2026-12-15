// Every bounded order of offer commands, relay results, restarts and room moves, run on the real ledger.
// Each profile below adds one kind of fault to a few commands.
// `-DOFFER_DELIVERY_BUDGET='{"command":4,...}'` replaces the profiles with one wider budget; kinds it leaves out
// stay at zero.
@Tags(['formal'])
@Timeout(Duration(minutes: 30))
library;

import 'dart:convert';

import 'package:test/test.dart';

import 'offer_delivery_world.dart';

const _faults = ['reject', 'fail', 'zombie', 'crash', 'restart', 'offline', 'time', 'rebind'];
const _budgetOverride = String.fromEnvironment('OFFER_DELIVERY_BUDGET');

const Budget _quiet = {
  'contacts': 2,
  'command': 2,
  'reject': 0,
  'fail': 0,
  'zombie': 0,
  'crash': 0,
  'restart': 0,
  'offline': 0,
  'time': 0,
  'rebind': 0,
};

List<Budget> _profiles() {
  if (_budgetOverride.isNotEmpty) {
    return [
      {..._quiet, ...(jsonDecode(_budgetOverride) as Map<String, dynamic>).cast<String, int>()},
    ];
  }
  return [
    for (final shape in [
      {'contacts': 2, 'command': 2},
      {'contacts': 1, 'command': 3},
    ])
      for (final fault in _faults) {..._quiet, ...shape, fault: 1},
  ];
}

void main() {
  for (final budget in _profiles()) {
    final name = [
      for (final e in budget.entries)
        if (e.value > 0) '${e.key} ${e.value}',
    ].join(', ');
    test('offers stay private and views converge within $name', () async {
      final outcome = await explore(budget: budget);
      final report = [
        'explored ${outcome.states} worlds',
        if (outcome.failure != null) ...[
          outcome.failure!,
          for (final (i, line) in outcome.trace.indexed) '  ${i + 1}. $line',
        ],
      ].join('\n');
      printOnFailure('$name: $report');
      expect(outcome.failure, isNull, reason: report);
    });
  }
}
