import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/l10n/generated/ilchon_localizations.dart';

final RegExp _placeholderPattern = RegExp(r'\{([A-Za-z][A-Za-z0-9_]*)\}');

/// Locates the `ilchon_features` package directory whether tests run from the package or workspace root.
Directory _packageDir() {
  if (Directory('lib/l10n').existsSync()) return Directory.current;
  final nested = Directory('packages/ilchon_features');
  if (Directory('${nested.path}/lib/l10n').existsSync()) return nested;
  throw StateError('Cannot locate packages/ilchon_features from ${Directory.current.path}');
}

/// Locates the workspace root directory containing `spec/i18n/failure_keys.tsv`.
Directory _repoRoot() {
  if (File('spec/i18n/failure_keys.tsv').existsSync()) return Directory.current;
  final up = Directory('../..');
  if (File('${up.path}/spec/i18n/failure_keys.tsv').existsSync()) return up;
  throw StateError('Cannot locate workspace root from ${Directory.current.path}');
}

Map<String, dynamic> _readArb(String locale) {
  final file = File('${_packageDir().path}/lib/l10n/app_$locale.arb');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

Map<String, String> _messagesOf(Map<String, dynamic> arb) => {
  for (final entry in arb.entries)
    if (!entry.key.startsWith('@')) entry.key: entry.value as String,
};

Set<String> _placeholdersIn(String message) => {for (final m in _placeholderPattern.allMatches(message)) m.group(1)!};

List<String> _placeholdersInOrder(String message) {
  final ordered = <String>[];
  final seen = <String>{};
  for (final m in _placeholderPattern.allMatches(message)) {
    final name = m.group(1)!;
    if (seen.add(name)) ordered.add(name);
  }
  return ordered;
}

/// Exercises every parameterized localization accessor with representative values and verifies substitution.
Map<String, ({String text, List<String> expectedSubstrings})> _renderAllParameterized(IlchonLocalizations l10n) => {
  'boardExpiresDays': (text: l10n.boardExpiresDays(5), expectedSubstrings: const ['5']),
  'boardExpiresHours': (text: l10n.boardExpiresHours(4), expectedSubstrings: const ['4']),
  'boardOfferMeta': (text: l10n.boardOfferMeta('Buy', 'KRW'), expectedSubstrings: const ['Buy', 'KRW']),
  'boardOfferMetaMethod': (
    text: l10n.boardOfferMetaMethod('Buy', 'KRW', 'Lightning'),
    expectedSubstrings: const ['Buy', 'KRW', 'Lightning'],
  ),
  'boardOpeningBuy': (text: l10n.boardOpeningBuy('₩100,000'), expectedSubstrings: const ['₩100,000']),
  'boardOpeningSell': (text: l10n.boardOpeningSell('₩100,000'), expectedSubstrings: const ['₩100,000']),
  'boardPostedDaysAgo': (text: l10n.boardPostedDaysAgo(2), expectedSubstrings: const ['2']),
  'boardPostedHoursAgo': (text: l10n.boardPostedHoursAgo(3), expectedSubstrings: const ['3']),
  'boardPreviewBuy': (text: l10n.boardPreviewBuy('100,000', '+1%'), expectedSubstrings: const ['100,000', '+1%']),
  'boardPreviewBuyFlat': (text: l10n.boardPreviewBuyFlat('100,000'), expectedSubstrings: const ['100,000']),
  'boardPreviewSats': (text: l10n.boardPreviewSats('75,000'), expectedSubstrings: const ['75,000']),
  'boardPreviewSell': (text: l10n.boardPreviewSell('100,000', '-1%'), expectedSubstrings: const ['100,000', '-1%']),
  'boardPreviewSellFlat': (text: l10n.boardPreviewSellFlat('100,000'), expectedSubstrings: const ['100,000']),
  'boardProgress': (text: l10n.boardProgress(5, 3), expectedSubstrings: const ['5', '3']),
  'boardProgressAll': (text: l10n.boardProgressAll(5), expectedSubstrings: const ['5']),
  'boardProgressOne': (text: l10n.boardProgressOne(1, 1), expectedSubstrings: const ['1']),
  'boardRateLabel': (text: l10n.boardRateLabel('₩100,000,000'), expectedSubstrings: const ['₩100,000,000']),
  'boardRates': (text: l10n.boardRates('140,000,000 KRW'), expectedSubstrings: const ['140,000,000 KRW']),
  'boardRefKrw': (text: l10n.boardRefKrw('₩50,000'), expectedSubstrings: const ['₩50,000']),
  'boardRefSats': (text: l10n.boardRefSats('50,000'), expectedSubstrings: const ['50,000']),
  'boardSendSending': (text: l10n.boardSendSending(4), expectedSubstrings: const ['4']),
  'boardSats': (text: l10n.boardSats('50,000'), expectedSubstrings: const ['50,000']),
  'boardSatsUnit': (text: l10n.boardSatsUnit('50,000'), expectedSubstrings: const ['50,000']),
  'boardSideBuy': (text: l10n.boardSideBuy('KRW'), expectedSubstrings: const ['KRW']),
  'boardSideSell': (text: l10n.boardSideSell('KRW'), expectedSubstrings: const ['KRW']),
  'boardStatusChecking': (text: l10n.boardStatusChecking(2, 4), expectedSubstrings: const ['2', '4']),
  'boardStatusMatchOne': (text: l10n.boardStatusMatchOne(1), expectedSubstrings: const ['1']),
  'boardStatusMatches': (text: l10n.boardStatusMatches(3), expectedSubstrings: const ['3']),
  'boardViewersCount': (text: l10n.boardViewersCount(5), expectedSubstrings: const ['5']),
  'chatsDonePreview': (text: l10n.chatsDonePreview('₩50,000'), expectedSubstrings: const ['₩50,000']),
  'connectRotatesIn': (text: l10n.connectRotatesIn(45), expectedSubstrings: const ['45']),
  'contactsCount': (text: l10n.contactsCount(7), expectedSubstrings: const ['7']),
  'contactsSince': (text: l10n.contactsSince('2026-12-01'), expectedSubstrings: const ['2026-12-01']),
  'contactsKeyLabel': (text: l10n.contactsKeyLabel('npub1abc'), expectedSubstrings: const ['npub1abc']),
  'lockErrPinWait': (text: l10n.lockErrPinWait('30s'), expectedSubstrings: const ['30s']),
  'lockRestoreCount': (text: l10n.lockRestoreCount(9), expectedSubstrings: const ['9']),
  'lockRestoreNotInList': (text: l10n.lockRestoreNotInList('3'), expectedSubstrings: const ['3']),
  'lockRestoreNotInListMany': (text: l10n.lockRestoreNotInListMany('3, 5'), expectedSubstrings: const ['3, 5']),
  'lockRestoreUnknown': (text: l10n.lockRestoreUnknown('4'), expectedSubstrings: const ['4']),
  'lockRestoreUnknownMany': (text: l10n.lockRestoreUnknownMany('4, 8'), expectedSubstrings: const ['4, 8']),
  'pinStepProgress': (text: l10n.pinStepProgress(1), expectedSubstrings: const ['1']),
  'roomBuyRole': (text: l10n.roomBuyRole('KRW'), expectedSubstrings: const ['KRW']),
  'roomBuyTransfer': (text: l10n.roomBuyTransfer('KRW'), expectedSubstrings: const ['KRW']),
  'roomDoneApply': (text: l10n.roomDoneApply('50,000'), expectedSubstrings: const ['50,000']),
  'roomDoneAsk': (text: l10n.roomDoneAsk('50,000'), expectedSubstrings: const ['50,000']),
  'roomDoneErrTooMuch': (text: l10n.roomDoneErrTooMuch('100,000'), expectedSubstrings: const ['100,000']),
  'roomDoneHelper': (text: l10n.roomDoneHelper('100,000'), expectedSubstrings: const ['100,000']),
  'roomDoneMismatchStatus': (
    text: l10n.roomDoneMismatchStatus('50,000', '75,000'),
    expectedSubstrings: const ['50,000', '75,000'],
  ),
  'roomDoneNotice2': (text: l10n.roomDoneNotice2('Minsu'), expectedSubstrings: const ['Minsu']),
  'roomDonePeerMarkedLabel': (text: l10n.roomDonePeerMarkedLabel('50,000'), expectedSubstrings: const ['50,000']),
  'roomDoneWaitingStatus': (text: l10n.roomDoneWaitingStatus('50,000'), expectedSubstrings: const ['50,000']),
  'roomFee': (text: l10n.roomFee('+2%'), expectedSubstrings: const ['+2%']),
  'roomInvExpiresAt': (text: l10n.roomInvExpiresAt('14:30'), expectedSubstrings: const ['14:30']),
  'roomInvFiat': (text: l10n.roomInvFiat('50,000'), expectedSubstrings: const ['50,000']),
  'roomInvIssueNetwork': (text: l10n.roomInvIssueNetwork('testnet'), expectedSubstrings: const ['testnet']),
  'roomInvLeftDays': (text: l10n.roomInvLeftDays(2), expectedSubstrings: const ['2']),
  'roomInvLeftHours': (text: l10n.roomInvLeftHours(3), expectedSubstrings: const ['3']),
  'roomInvLeftMinutes': (text: l10n.roomInvLeftMinutes(15), expectedSubstrings: const ['15']),
  'roomInvLeftSeconds': (text: l10n.roomInvLeftSeconds(20), expectedSubstrings: const ['20']),
  'roomInvMemoQuote': (text: l10n.roomInvMemoQuote('trade memo'), expectedSubstrings: const ['trade memo']),
  'roomPeerBuyer': (text: l10n.roomPeerBuyer('Minsu'), expectedSubstrings: const ['Minsu']),
  'roomPeerSeller': (text: l10n.roomPeerSeller('Minsu'), expectedSubstrings: const ['Minsu']),
  'roomReopenAt': (text: l10n.roomReopenAt('15:00'), expectedSubstrings: const ['15:00']),
  'roomReqErrRange': (text: l10n.roomReqErrRange(1000, 500000), expectedSubstrings: const ['1000', '500000']),
  'roomReqPreset': (text: l10n.roomReqPreset('50,000'), expectedSubstrings: const ['50,000']),
  'roomReqSats': (text: l10n.roomReqSats('35,000'), expectedSubstrings: const ['35,000']),
  'roomReqTooMuch': (text: l10n.roomReqTooMuch('100,000 KRW'), expectedSubstrings: const ['100,000 KRW']),
  'roomSatsAtBoth': (text: l10n.roomSatsAtBoth('+1%'), expectedSubstrings: const ['+1%']),
  'roomSatsAtMine': (text: l10n.roomSatsAtMine('+1%'), expectedSubstrings: const ['+1%']),
  'roomSatsAtTheirs': (text: l10n.roomSatsAtTheirs('-1%'), expectedSubstrings: const ['-1%']),
  'roomSellPayTo': (text: l10n.roomSellPayTo('Minsu'), expectedSubstrings: const ['Minsu']),
  'roomSellRole': (text: l10n.roomSellRole('KRW'), expectedSubstrings: const ['KRW']),
  'roomStepGo': (text: l10n.roomStepGo(1, 'Agree'), expectedSubstrings: const ['1', 'Agree']),
  'roomStepGoChecked': (text: l10n.roomStepGoChecked(2, 'Invoice'), expectedSubstrings: const ['2', 'Invoice']),
  'roomStepGoCheckedOnchain': (
    text: l10n.roomStepGoCheckedOnchain(2, 'Address'),
    expectedSubstrings: const ['2', 'Address'],
  ),
  'roomStepSummary': (text: l10n.roomStepSummary(2, 4, 'Pay'), expectedSubstrings: const ['2', '4', 'Pay']),
  'roomSysChangedAmount': (
    text: l10n.roomSysChangedAmount('100,000', '200,000'),
    expectedSubstrings: const ['100,000', '200,000'],
  ),
  'roomSysChangedBoth': (
    text: l10n.roomSysChangedBoth('100,000', '200,000', '+1%', '+2%'),
    expectedSubstrings: const ['100,000', '200,000', '+1%', '+2%'],
  ),
  'roomSysChangedFee': (text: l10n.roomSysChangedFee('+1%', '+2%'), expectedSubstrings: const ['+1%', '+2%']),
  'roomSysDoneMine': (text: l10n.roomSysDoneMine('50,000'), expectedSubstrings: const ['50,000']),
  'roomSysDoneTheirs': (text: l10n.roomSysDoneTheirs('50,000'), expectedSubstrings: const ['50,000']),
  'roomSysMoneyJPY': (text: l10n.roomSysMoneyJPY('10,000'), expectedSubstrings: const ['10,000']),
  'roomSysMoneyKRW': (text: l10n.roomSysMoneyKRW('100,000'), expectedSubstrings: const ['100,000']),
  'roomSysMoneyUSD': (text: l10n.roomSysMoneyUSD('100'), expectedSubstrings: const ['100']),
  'roomTooLong': (text: l10n.roomTooLong(2000), expectedSubstrings: const ['2000']),
  'roomTradableShort': (text: l10n.roomTradableShort('100,000'), expectedSubstrings: const ['100,000']),
  'settingsBackupImported': (text: l10n.settingsBackupImported(3), expectedSubstrings: const ['3']),
  'settingsBackupLastChecked': (
    text: l10n.settingsBackupLastChecked('2026-12-14'),
    expectedSubstrings: const ['2026-12-14'],
  ),
  'settingsBackupRelayCount': (text: l10n.settingsBackupRelayCount(4, 3), expectedSubstrings: const ['4', '3']),
  'settingsRelayErrMax': (text: l10n.settingsRelayErrMax(8), expectedSubstrings: const ['8']),
  'settingsRelayErrMin': (text: l10n.settingsRelayErrMin(2), expectedSubstrings: const ['2']),
  'settingsRelayMinNote': (text: l10n.settingsRelayMinNote(2), expectedSubstrings: const ['2']),
  'settingsRelayRemove': (text: l10n.settingsRelayRemove('relay.example'), expectedSubstrings: const ['relay.example']),
  'settingsRelockMin': (text: l10n.settingsRelockMin(5), expectedSubstrings: const ['5']),
  'settingsSupportVersion': (text: l10n.settingsSupportVersion('1.0.0'), expectedSubstrings: const ['1.0.0']),
};

void main() {
  test('every ARB key exists in ko, en, and ja with matching placeholders and metadata', () {
    final koArb = _readArb('ko');
    final enArb = _readArb('en');
    final jaArb = _readArb('ja');

    expect(koArb['@@locale'], 'ko');
    expect(enArb['@@locale'], 'en');
    expect(jaArb['@@locale'], 'ja');

    final koMessages = _messagesOf(koArb);
    final enMessages = _messagesOf(enArb);
    final jaMessages = _messagesOf(jaArb);

    expect(koMessages, isNotEmpty);
    expect(enMessages.keys.toSet(), koMessages.keys.toSet());
    expect(jaMessages.keys.toSet(), koMessages.keys.toSet());

    final sorted = koMessages.keys.toList()..sort();
    expect(koArb.keys, [
      '@@locale',
      for (final key in sorted) ...[key, '@$key'],
    ]);
    expect(enMessages.keys, sorted);
    expect(jaMessages.keys, sorted);

    for (final key in koMessages.keys) {
      final koText = koMessages[key]!;
      final enText = enMessages[key]!;
      final jaText = jaMessages[key]!;

      expect(koText, isNotEmpty, reason: 'empty ko message for $key');
      expect(enText, isNotEmpty, reason: 'empty en message for $key');
      expect(jaText, isNotEmpty, reason: 'empty ja message for $key');

      final koPh = _placeholdersIn(koText);
      final enPh = _placeholdersIn(enText);
      final jaPh = _placeholdersIn(jaText);

      expect(enPh, koPh, reason: 'en placeholders differ from ko for $key');
      expect(jaPh, koPh, reason: 'ja placeholders differ from ko for $key');

      final meta = koArb['@$key'];
      expect(meta, isA<Map<String, dynamic>>(), reason: 'missing @$key metadata in app_ko.arb');
      final metaMap = meta as Map<String, dynamic>;
      final description = metaMap['description'];
      expect(description, isA<String>(), reason: 'missing description for @$key');
      expect((description as String).trim(), isNotEmpty, reason: 'empty description for @$key');

      final expectedOrder = _placeholdersInOrder(koText);
      if (expectedOrder.isEmpty) {
        expect(metaMap.containsKey('placeholders'), isFalse, reason: 'unexpected placeholders metadata on $key');
      } else {
        final declared = metaMap['placeholders'] as Map<String, dynamic>?;
        expect(declared, isNotNull, reason: 'missing placeholders metadata on $key');
        expect(declared!.keys.toList(), expectedOrder, reason: 'placeholder order mismatch on $key');
        for (final phEntry in declared.entries) {
          final phSpec = phEntry.value as Map<String, dynamic>;
          expect(phSpec['type'], anyOf('String', 'int'), reason: 'unexpected type for $key.${phEntry.key}');
        }
      }
    }
  });

  test('relay terminology stays in settings and existing privacy, restore, and connection notices', () {
    final relayWord = RegExp('중계|relay', caseSensitive: false);
    for (final locale in const ['ko', 'en']) {
      for (final MapEntry(:key, :value) in _messagesOf(_readArb(locale)).entries) {
        if (key.startsWith('settings') ||
            key.startsWith('setupRestore') ||
            key.startsWith('shellConn') ||
            key == 'contactsNostrPrivacy' ||
            key == 'shellIntro3') {
          continue;
        }
        expect(value, isNot(matches(relayWord)), reason: '$locale.$key uses relay terminology');
      }
    }
  });

  test('failure_keys.tsv is well-formed and every non-empty key exists with matching placeholder types', () {
    final koArb = _readArb('ko');
    final enArb = _readArb('en');
    final jaArb = _readArb('ja');
    final koMessages = _messagesOf(koArb);
    final enMessages = _messagesOf(enArb);
    final jaMessages = _messagesOf(jaArb);

    final tsvFile = File('${_repoRoot().path}/spec/i18n/failure_keys.tsv');
    expect(tsvFile.existsSync(), isTrue, reason: 'missing spec/i18n/failure_keys.tsv');

    final raw = tsvFile.readAsStringSync();
    expect(raw.contains('\r'), isFalse, reason: 'failure_keys.tsv must use LF line endings');
    expect(raw.endsWith('\n'), isTrue, reason: 'failure_keys.tsv must end with a newline');

    final lines = raw.split('\n')..removeLast();
    expect(lines, isNotEmpty);
    expect(lines.first, '코드\t문맥\t인자\t열쇠');

    final seenPairs = <String>{};
    for (var i = 1; i < lines.length; i++) {
      final lineNumber = i + 1;
      final cols = lines[i].split('\t');
      expect(cols.length, 4, reason: 'line $lineNumber must have 4 tab-separated columns');

      final code = cols[0];
      final context = cols[1];
      final argsSpec = cols[2];
      final arbKey = cols[3];

      expect(code, isNotEmpty, reason: 'line $lineNumber has empty code');
      expect(context, isNotEmpty, reason: 'line $lineNumber has empty context');
      expect(argsSpec, isNotEmpty, reason: 'line $lineNumber has empty args column (use "-" for none)');
      expect(seenPairs.add('$code\t$context'), isTrue, reason: 'duplicate (code, context) on line $lineNumber');

      if (arbKey.isEmpty) {
        expect(argsSpec, '-', reason: 'line $lineNumber with empty key must use "-" for args');
        continue;
      }

      expect(koMessages.containsKey(arbKey), isTrue, reason: 'line $lineNumber: "$arbKey" missing in ko');
      expect(enMessages.containsKey(arbKey), isTrue, reason: 'line $lineNumber: "$arbKey" missing in en');
      expect(jaMessages.containsKey(arbKey), isTrue, reason: 'line $lineNumber: "$arbKey" missing in ja');

      final meta = koArb['@$arbKey'] as Map<String, dynamic>;
      final placeholders = meta['placeholders'] as Map<String, dynamic>?;
      final expectedArgs = placeholders == null || placeholders.isEmpty
          ? '-'
          : placeholders.entries
                .map((e) => '${e.key}:${(e.value as Map<String, dynamic>)['type'] as String}')
                .join(',');
      expect(argsSpec, expectedArgs, reason: 'line $lineNumber: args mismatch for "$arbKey"');
    }
  });

  test('IlchonLocalizations delegate loads ko, en, and ja and renders every placeholder in ko, en, and ja', () async {
    final koArb = _readArb('ko');
    final koMessages = _messagesOf(koArb);
    final allParameterizedKeys = {
      for (final entry in koMessages.entries)
        if (_placeholdersIn(entry.value).isNotEmpty) entry.key,
    };

    for (final code in const ['ko', 'en', 'ja']) {
      final locale = Locale(code);
      expect(IlchonLocalizations.delegate.isSupported(locale), isTrue);

      final l10n = await IlchonLocalizations.delegate.load(locale);
      expect(l10n.localeName, code);
      expect(l10n.shellStorageDamagedTitle, isNotEmpty);
      expect(l10n.uiConfirm, isNotEmpty);

      final rendered = _renderAllParameterized(l10n);
      expect(rendered.keys.toSet(), allParameterizedKeys, reason: 'sample map must cover every parameterized ARB key');

      for (final entry in rendered.entries) {
        final key = entry.key;
        final text = entry.value.text;
        expect(text, isNotEmpty, reason: '$code.$key rendered empty');
        expect(_placeholderPattern.hasMatch(text), isFalse, reason: '$code.$key left an unexpanded placeholder: $text');
        for (final sample in entry.value.expectedSubstrings) {
          expect(text, contains(sample), reason: '$code.$key missing sample "$sample" in "$text"');
        }
      }
    }
  });

  testWidgets('IlchonLocalizations.of(context) loads in widget tree for ko, en, and ja', (tester) async {
    final expectedByLocale = <String, String>{
      'ko': '저장 데이터를 읽을 수 없어요',
      'en': "Stored data can't be read",
      'ja': '保存データを読み込めません',
    };

    for (final entry in expectedByLocale.entries) {
      IlchonLocalizations? resolved;
      await tester.pumpWidget(
        Localizations(
          locale: Locale(entry.key),
          delegates: IlchonLocalizations.localizationsDelegates,
          child: Builder(
            builder: (context) {
              resolved = IlchonLocalizations.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(resolved, isNotNull, reason: 'IlchonLocalizations.of(context) was null for ${entry.key}');
      expect(resolved!.localeName, entry.key);
      expect(resolved!.shellStorageDamagedTitle, entry.value);
    }
  });
}
