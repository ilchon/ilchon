// Each case runs the analyzer over a copy of the workspace; on a shared check host that takes well past the 30 second default.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/check_arch_harness.dart';

void main() {
  group('code that must not compile', () {
    // A ticket in the shape the matching zone uses: a final class whose constructor is private to its file.
    const ticket = '''
/// Proof that something was checked.
final class Ticket {
  const Ticket._();
}

/// The only way to get a [Ticket].
Ticket? issue({required bool checked}) => checked ? const Ticket._() : null;
''';
    const ticketFile = '$domain/matching/mint/ticket.dart';
    const ticketUri = 'package:ilchon_core/src/domain/matching/mint/ticket.dart';

    test('a fixture passes only when the analyzer reports its expected code', () async {
      final found = await violationsAfter({
        ticketFile: ticket,
        '$core/test/no_compile/forge_private_constructor.dart':
            "// expect: new_with_undefined_constructor\nimport '$ticketUri';\nfinal t = Ticket._();\n",
        '$core/test/no_compile/forge_by_implementing.dart':
            "// expect: invalid_use_of_type_outside_library\nimport '$ticketUri';\nclass Fake implements Ticket {}\n",
        '$core/test/no_compile/forge_by_extending.dart':
            "// expect: invalid_use_of_type_outside_library\nimport '$ticketUri';\nclass Fake extends Ticket {}\n",
        '$core/test/no_compile/ok.dart': '// expect: some_error\nvoid main() {}',
        '$core/test/no_compile/none.dart': 'void main() {}',
      }, resolve: true);
      expect(found.map((v) => '${p.basename(v.path)} ${v.rule}').toSet(), {
        'ok.dart must-not-compile',
        'none.dart must-not-compile',
      });
    });

    test('another library of the same package cannot build a ticket, even from inside lib/src', () async {
      final tmp = await copyWorkspace();
      File(p.join(tmp.path, ticketFile))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(ticket);
      final forge = File(p.join(tmp.path, '$domain/matching/forge.dart'))
        ..writeAsStringSync("import 'mint/ticket.dart';\nfinal forged = Ticket._();\n");
      final collection = AnalysisContextCollection(includedPaths: [forge.path]);
      final result = await collection.contextFor(forge.path).currentSession.getErrors(forge.path);
      await collection.dispose();
      expect(result, isA<ErrorsResult>());
      expect([
        for (final d in (result as ErrorsResult).diagnostics) d.diagnosticCode.lowerCaseName,
      ], contains('new_with_undefined_constructor'));
    });
  });
}
