import '../shared/instant.dart';
import 'log_policy.dart';
import 'scrub.dart';

/// Default number of support-log lines retained in memory.
const int supportLogDefaultCapacity = 1000;

/// Default interval between repeated interval events.
const Duration supportLogIntervalWindow = Duration(minutes: 10);

/// Maximum number of same-text lines retained per session.
const int supportLogSameTextMax = 50;

final class _Entry {
  _Entry(this.base, this.fold, this.count);

  final String base;
  final String fold;
  int count;

  String render() => count > 1 ? '$base (x$count)' : base;
}

/// An in-memory support-log ring buffer with explicit caller-supplied timestamps.
final class SupportLogBuffer {
  /// Creates a log buffer, retaining at most [capacity] lines.
  SupportLogBuffer({int capacity = supportLogDefaultCapacity, List<String> initialLines = const []})
    : _capacity = capacity < 1 ? 1 : capacity {
    final start = initialLines.length > _capacity ? initialLines.length - _capacity : 0;
    for (final line in initialLines.skip(start)) {
      _entries.add(_Entry(line, '', 1));
    }
  }

  final int _capacity;
  final List<_Entry> _entries = [];
  final Map<String, int> _sameText = {};
  final Map<String, int> _lastInterval = {};
  final Set<String> _once = {};
  int _suppressed = 0;

  /// The number of retained entries.
  int get size => _entries.length;

  /// The number of repeated entries omitted after the per-text limit.
  int get suppressed => _suppressed;

  /// Adds a line that is retained on every distinct occurrence and folds adjacent repeats.
  void addEvery(SupportLogSource source, String text, Instant now, {String? detail}) {
    final renderedText = detail == null ? text : '$text${scrubSupportText(detail)}';
    final fold = '${source.name}\u0000$renderedText';
    final previous = _entries.isEmpty ? null : _entries.last;
    if (previous != null && previous.fold == fold) {
      previous.count++;
      return;
    }

    final count = (_sameText[fold] ?? 0) + 1;
    _sameText[fold] = count;
    if (count > supportLogSameTextMax) {
      _suppressed++;
      return;
    }
    _push(_Entry('${_iso(now)}  ${source.name}  $renderedText', fold, 1));
  }

  /// Adds a line at most once per [window] for its source and [key].
  void addInterval(
    SupportLogSource source,
    String text,
    Instant now, {
    Duration window = supportLogIntervalWindow,
    String? key,
  }) {
    final identity = '${source.name}\u0000${key ?? text}';
    final previous = _lastInterval[identity];
    if (previous != null && now.epochMs - previous < window.inMilliseconds) return;
    _lastInterval[identity] = now.epochMs;
    _push(_Entry('${_iso(now)}  ${source.name}  $text', '', 1));
  }

  /// Adds a line only once per session for its source and text.
  void addOncePerSession(SupportLogSource source, String text, Instant now) {
    final identity = '${source.name}\u0000$text';
    if (!_once.add(identity)) return;
    _push(_Entry('${_iso(now)}  ${source.name}  $text', '', 1));
  }

  /// Adds a page-start marker with numeric values preserved only as non-sensitive version text.
  void addMarker(String text, Instant now) {
    final safeText = scrubSupportText(text, scrubDigits: false);
    _push(_Entry('${_iso(now)}  --- $safeText', '', 1));
  }

  /// Adds an event only when its type appears in the strict support-event allow-list.
  void addAllowedEvent(AllowedSupportEvent event, Instant now, {String detail = ''}) {
    final descriptor = formatAllowedSupportEvent(event, detail: detail);
    if (descriptor == null) return;
    switch (descriptor.kind) {
      case SupportLogRetentionKind.every:
        addEvery(descriptor.source, descriptor.text, now);
      case SupportLogRetentionKind.interval:
        addInterval(descriptor.source, descriptor.text, now, key: descriptor.intervalKey);
      case SupportLogRetentionKind.session:
        addOncePerSession(descriptor.source, descriptor.text, now);
    }
  }

  /// Drops the older half of retained lines, for storage quota recovery.
  void dropOlderHalf() {
    _entries.removeRange(0, _entries.length ~/ 2);
  }

  /// Removes all retained lines and session deduplication state.
  void clear() {
    _entries.clear();
    _sameText.clear();
    _lastInterval.clear();
    _once.clear();
    _suppressed = 0;
  }

  /// Returns the currently retained lines, including repeat-fold annotations.
  List<String> lines() => List<String>.unmodifiable(_entries.map((entry) => entry.render()));

  /// Builds a support-log dump with redacted header fields.
  String dump(Map<String, String> header) {
    String field(String key, {bool scrubDigits = true}) =>
        scrubSupportText(header[key] ?? 'unknown', scrubDigits: scrubDigits);
    final rendered = lines();
    return [
      'ilchon support log',
      'app: ${field('app', scrubDigits: false)}',
      'time: ${field('time', scrubDigits: false)}',
      'browser: ${field('browser', scrubDigits: false)}',
      'installed: ${field('installed')}   lang: ${field('lang')}   online: ${field('online')}   storage persisted: ${field('storage persisted')}',
      'lock: ${field('lock')}',
      'boot: ${field('boot')}',
      'relays: ${field('relays')}',
      'log: ${rendered.length} lines, $_suppressed suppressed, redaction on',
      '---',
      ...rendered,
    ].join('\n');
  }

  void _push(_Entry entry) {
    _entries.add(entry);
    if (_entries.length > _capacity) _entries.removeAt(0);
  }
}

String _iso(Instant instant) {
  final value = DateTime.fromMillisecondsSinceEpoch(instant.epochMs, isUtc: true).toIso8601String();
  return value.endsWith('.000Z') ? '${value.substring(0, value.length - 5)}Z' : value;
}
