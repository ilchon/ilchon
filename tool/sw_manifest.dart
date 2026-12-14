/// Fills a service worker's list of files to keep, and the version name of that list, from the
/// `precache_manifest.json` that `flutter build web --web-content-hash` writes.
///
///   `dart run tool/sw_manifest.dart --manifest build/web/precache_manifest.json --out build/web/sw.js --headers build/web/_headers`
///
/// The `--out` file is a worker that already holds these two marker lines, once each:
///
/// ```js
/// // sw-manifest begin
/// // sw-manifest end
/// ```
///
/// Whatever stands between them is replaced, in place, by one constant:
///
/// ```js
/// const SW_MANIFEST = {
///   "version": "<16 hex digits>",
///   "install": [{ "url": "main.dart.0123abcd.js", "urlHashed": true }],
///   "mdk": [{ "url": "ilchon_mdk_wasm.4567cdef.wasm", "urlHashed": true }],
///   "fonts": ["fonts/fallback/notosanskr/v37/example.woff2"]
/// };
/// ```
///
/// - `install` is what the worker keeps while installing. `mdk` holds the MDK files (`ilchon_mdk_wasm*.wasm`
///   and `.js`). `fonts` holds the files from `--fallback-fonts`. The worker keeps these two lists only
///   as their files are fetched.
/// - `url` is relative to the worker's folder and percent-encoded, ready to fetch.
/// - `version` depends only on the address and content hash of the listed files, so the same build always
///   gets the same name. The worker names its cache `ilchon-<version>`.
/// - Only the app's own public files are listed: files at the top of the build folder that have an extension,
///   files under `assets/`, `canvaskit/` and `icons/`, the boot logo and the MDK files. The worker script itself, addresses
///   of other origins, addresses with a query or fragment and every other path are left out, one
///   `sw-manifest skipped` line each.
/// - User data lives only in browser storage, never in the build folder, so every build output file in these places is treated as public; there is no filtering by name.
/// - If `--headers` is given, append the immutable cache rules for the content-hashed files to the copied Pages headers.
///
/// Exit codes: 0 written, 1 a file is missing or cannot be used (the `--out` file stays as it was), 64 wrong usage.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

const String _beginMarker = '// sw-manifest begin';
const String _endMarker = '// sw-manifest end';
const Set<String> _publicFolders = {'assets', 'canvaskit', 'icons'};
const Set<String> _uncachedFiles = {'404.html', 'flutter_service_worker.js', 'precache_manifest.json', 'sw.js'};
const String _generatedHeaders = '# Content-hashed assets';
final _fallbackFontName = RegExp(r'^fonts/fallback/[a-z0-9]+/v[0-9]+/[A-Za-z0-9_-][A-Za-z0-9_.-]*\.woff2$');
const _supportedOptions = {'--manifest', '--out', '--headers', '--fallback-fonts'};
const String _usage =
    'usage: dart run tool/sw_manifest.dart --manifest <precache_manifest.json> --out <sw.js> '
    '[--headers <_headers>] [--fallback-fonts <directory>]';

typedef _Entry = ({String path, String hash, bool urlHashed});

List<_Entry> _readManifest(String text) {
  final json = jsonDecode(text);
  if (json case {'version': 1, 'entries': final List<Object?> entries}) {
    return [
      for (final entry in entries)
        if (entry case {'url': final String url, 'hash': final String hash, 'urlHashed': final bool urlHashed})
          (path: url, hash: hash, urlHashed: urlHashed)
        else
          throw FormatException('entry without url, hash and urlHashed: ${jsonEncode(entry)}'),
    ];
  }
  throw const FormatException('expected "version": 1 and a list of "entries"');
}

bool _isMdk(String path) {
  final name = path.split('/').last;
  return name.startsWith('ilchon_mdk_wasm') && (name.endsWith('.wasm') || name.endsWith('.js'));
}

bool _isAppFile(String path) {
  if (path == 'brand/ilchon-mark.svg') return true;
  // A scheme, a backslash (browsers read it as a slash), a query, a fragment or a control character
  // (browsers drop some) makes the address something other than a file of this build.
  // Pages interprets a literal asterisk as a wildcard in the generated headers.
  if (path.contains(RegExp(r'[:\\?#*\x00-\x1f\x7f]'))) return false;
  final segments = path.split('/');
  // Empty segments cover "/path" and "//host/path"; leading dots cover "." and "..".
  if (segments.any((s) => s.isEmpty || s.startsWith('.') || s.trim() != s)) return false;
  if (_isMdk(path) && (segments.length == 1 || (segments.length == 2 && segments.first == 'mdk'))) return true;
  if (segments.length > 1) return _publicFolders.contains(segments.first);
  // Top-level files without an extension are host settings such as `_headers`, which are not served.
  return path.contains('.') && !_uncachedFiles.contains(path);
}

List<_Entry> _readFallbackFonts(Directory fonts) {
  if (!fonts.existsSync()) throw FormatException('no fallback fonts directory ${fonts.path}');
  final entries = <_Entry>[];
  for (final file in fonts.listSync(recursive: true, followLinks: false).whereType<File>()) {
    final relative = p.split(p.relative(file.path, from: fonts.path));
    final path = p.posix.joinAll(['fonts', 'fallback', ...relative]);
    if (_fallbackFontName.hasMatch(path)) {
      entries.add((path: path, hash: sha256.convert(file.readAsBytesSync()).toString(), urlHashed: false));
    }
  }
  if (entries.isEmpty) throw FormatException('no WOFF2 fallback fonts in ${fonts.path}');
  return entries..sort((a, b) => a.path.compareTo(b.path));
}

String _declaration(List<_Entry> kept, List<_Entry> fonts) {
  List<Map<String, Object>> list({required bool mdk}) => [
    for (final entry in kept)
      if (_isMdk(entry.path) == mdk) {'url': Uri.encodeFull(entry.path), 'urlHashed': entry.urlHashed},
  ];
  final files = jsonEncode([
    for (final entry in [...kept, ...fonts]) [entry.path, entry.hash],
  ]);
  final value = {
    'version': sha256.convert(utf8.encode(files)).toString().substring(0, 16),
    'install': list(mdk: false),
    'mdk': list(mdk: true),
    'fonts': [for (final entry in fonts) entry.path],
  };
  return 'const SW_MANIFEST = ${const JsonEncoder.withIndent('  ').convert(value)};';
}

String _fillHeaders(String headers, List<_Entry> kept) {
  final base = headers.split('\n$_generatedHeaders\n').first.trimRight();
  final immutable = kept.where((entry) => entry.urlHashed);
  // Pages applies rules in order and combines repeated headers unless the previous value is detached.
  final lines = [
    base,
    '',
    _generatedHeaders,
    for (final entry in immutable) ...[
      '/${Uri.encodeFull(entry.path)}',
      '  ! Cache-Control',
      '  Cache-Control: public, max-age=31536000, immutable',
      '',
    ],
  ];
  final ruleCount = lines.expand((line) => line.split('\n')).where((line) => line.startsWith('/')).length;
  if (ruleCount > 100) throw const FormatException('Cloudflare Pages supports at most 100 header rules');
  return lines.join('\n');
}

/// [worker] with the lines between the two markers replaced by [declaration].
String _fill(String worker, String declaration) {
  final lines = worker.split('\n');
  List<int> find(String marker) => [
    for (var i = 0; i < lines.length; i++)
      if (lines[i].trim() == marker) i,
  ];
  final begins = find(_beginMarker);
  final ends = find(_endMarker);
  if (begins.length != 1 || ends.length != 1 || begins.single > ends.single) {
    throw const FormatException('expected the line "$_beginMarker" and then the line "$_endMarker", once each');
  }
  lines.replaceRange(begins.single + 1, ends.single, declaration.split('\n'));
  return lines.join('\n');
}

void _fail(String reason, [int code = 1]) {
  stderr.writeln('ERROR ${reason.replaceAll('\n', ' ')}');
  exitCode = code;
}

void main(List<String> args) {
  final options = <String, String>{for (var i = 0; i + 1 < args.length; i += 2) args[i]: args[i + 1]};
  final manifestPath = options['--manifest'];
  final outPath = options['--out'];
  final headersPath = options['--headers'];
  final fontsPath = options['--fallback-fonts'];
  if (manifestPath == null ||
      outPath == null ||
      args.length != 2 * options.length ||
      !options.keys.every(_supportedOptions.contains)) {
    return _fail(_usage, 64);
  }

  final manifest = File(manifestPath);
  if (!manifest.existsSync()) return _fail('sw-manifest missing: no file $manifestPath');
  final out = File(outPath);
  if (!out.existsSync()) return _fail('sw-manifest no worker to fill: no file $outPath');
  final headers = headersPath == null ? null : File(headersPath);
  if (headers != null && !headers.existsSync()) return _fail('sw-manifest no headers to fill: no file $headersPath');

  final List<_Entry> entries;
  try {
    entries = _readManifest(manifest.readAsStringSync());
  } on FormatException catch (e) {
    return _fail('sw-manifest cannot use $manifestPath: ${e.message}');
  }
  final kept = [
    for (final entry in entries)
      if (_isAppFile(entry.path)) entry,
  ]..sort((a, b) => a.path.compareTo(b.path));

  final List<_Entry> fonts;
  try {
    fonts = fontsPath == null ? [] : _readFallbackFonts(Directory(fontsPath));
    final worker = _fill(out.readAsStringSync(), _declaration(kept, fonts));
    if (headers != null) headers.writeAsStringSync(_fillHeaders(headers.readAsStringSync(), kept));
    out.writeAsStringSync(worker);
  } on FormatException catch (e) {
    return _fail('sw-manifest cannot fill $outPath: ${e.message}');
  }
  for (final entry in entries) {
    if (!_isAppFile(entry.path) && (fontsPath == null || !_fallbackFontName.hasMatch(entry.path))) {
      stdout.writeln('sw-manifest skipped ${jsonEncode(entry.path)}');
    }
  }
  final mdk = kept.where((entry) => _isMdk(entry.path)).length;
  stdout.writeln('sw-manifest wrote $outPath: ${kept.length - mdk} install, $mdk mdk, ${fonts.length} fallback fonts');
}
