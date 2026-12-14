import 'dart:async';
import 'dart:js_interop';

import 'package:ilchon_features/ilchon_features.dart';
import 'package:web/web.dart' as web;

/// Browser implementation of [BackupFileTransfer] using Blob downloads and `<input type="file">`.
final class WebBackupFileTransfer implements BackupFileTransfer {
  const WebBackupFileTransfer();

  @override
  Future<bool> saveTextFile(String filename, String contents) async {
    final body = web.document.body;
    if (body == null) return false;
    final blob = web.Blob(<JSAny>[contents.toJS].toJS, web.BlobPropertyBag(type: 'application/json;charset=utf-8'));
    final url = web.URL.createObjectURL(blob);
    try {
      final anchor = web.HTMLAnchorElement()
        ..href = url
        ..download = filename
        ..style.display = 'none';
      body.appendChild(anchor);
      anchor.click();
      anchor.remove();
      // Keep the object URL alive briefly so Safari/WebKit finishes initiating the download.
      Timer(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
      return true;
    } catch (_) {
      web.URL.revokeObjectURL(url);
      return false;
    }
  }

  @override
  Future<String?> pickTextFile() {
    final body = web.document.body;
    if (body == null) return Future.value(null);
    final input = web.HTMLInputElement()
      ..type = 'file'
      ..accept = '.json,application/json'
      ..style.display = 'none';
    body.appendChild(input);

    final completer = Completer<String?>();
    late final JSFunction onCancel;
    late final JSFunction onChange;
    late final JSFunction onFocus;

    void finish(String? value) {
      if (completer.isCompleted) return;
      input.removeEventListener('cancel', onCancel);
      input.removeEventListener('change', onChange);
      web.window.removeEventListener('focus', onFocus);
      input.remove();
      completer.complete(value);
    }

    onCancel = ((web.Event _) => finish(null)).toJS;
    onChange = ((web.Event _) async {
      final files = input.files;
      if (files == null || files.length == 0) {
        finish(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        finish(null);
        return;
      }
      try {
        final text = (await file.text().toDart).toDart;
        finish(text);
      } catch (_) {
        finish(null);
      }
    }).toJS;
    // Fallback for browsers where dismissing the file picker does not emit `cancel`.
    onFocus = ((web.Event _) {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        if (completer.isCompleted) return;
        final files = input.files;
        if (files == null || files.length == 0) finish(null);
      });
    }).toJS;

    input.addEventListener('cancel', onCancel);
    input.addEventListener('change', onChange);
    web.window.addEventListener('focus', onFocus);
    input.click();
    return completer.future;
  }
}
