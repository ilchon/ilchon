import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:web/web.dart' as web;

// Facade calls run synchronously inside wasm, so they run here instead of on the UI thread.
const _workerSource = r'''
const closed = '{"ok":false,"code":"closed","retry":false,"detail":"closed"}';
const engines = new Map();
let mdk;
let serial = 0;

async function handle(msg) {
  switch (msg.t) {
    case 'init': {
      const [mod, resp] = await Promise.all([import(msg.moduleUrl), fetch(msg.wasmUrl)]);
      if (!resp.ok) {
        return { ok: false, kind: 'asset', err: 'MDK wasm could not be loaded (HTTP ' + resp.status + ')' };
      }
      const copy = resp.clone();
      const wasmMod = await WebAssembly.compileStreaming(resp)
        .catch(() => copy.arrayBuffer().then((b) => WebAssembly.compile(b)));
      await mod.default({ module_or_path: wasmMod });
      mdk = mod;
      return { ok: true };
    }
    case 'create':
      engines.set(++serial, new mdk.Facade());
      return { ok: true, handle: serial };
    case 'call': {
      const facade = engines.get(msg.handle);
      if (!facade) return { ok: true, out: closed };
      const out = facade.call(msg.method, msg.input);
      if (msg.method === 'close' && JSON.parse(out)?.ok === true) {
        engines.delete(msg.handle);
        facade.free();
      }
      return { ok: true, out };
    }
  }
  throw new Error('unknown request ' + msg.t);
}

onmessage = async ({ data }) => {
  let reply;
  try {
    reply = await handle(data);
  } catch (e) {
    reply = { ok: false, err: String(e?.message ?? e) };
  }
  postMessage({ id: data.id, ...reply });
};
''';

@JS('WebAssembly.compileStreaming')
external JSPromise<JSObject> _compileStreaming(web.Response response);

extension type _FacadeModule(JSObject _) implements JSObject {
  @JS('default')
  external JSPromise<JSObject> initialize(JSObject options);

  @JS('Facade')
  external JSFunction get constructor;
}

extension type _Facade(JSObject _) implements JSObject {
  external JSString call(JSString method, JSString input);
  external void free();
}

extension type _Reply(JSObject _) implements JSObject {
  external int get id;
  external bool get ok;
  external String? get err;
  external int get handle;
  external String get out;
}

/// Loads the local release assets and creates a fresh wasm facade for every host engine.
///
/// The wasm runs in a dedicated module worker when the browser allows one, and on the
/// page thread otherwise. Asset failures fail [prepare] in both cases.
final class WebFacadeFactory implements FacadeFactory {
  WebFacadeFactory({required this.module, required this.wasm});

  final Uri module;
  final Uri wasm;
  Future<FacadeFactory>? _ready;
  late final _sessions = _MainThreadFacades(module, wasm);

  /// BrowserSession uses the page's vault and transport callbacks.
  Future<JSObject> loadModule() => _sessions.loadModule();
  FacadeFactory? _engines;

  /// Whether a prepared factory runs the facade in a worker instead of on the page thread.
  bool get usesWorker => _engines is _FacadeWorker;

  /// Starts downloading, compiling and, in a worker, instantiating the wasm after the shell's profile gate.
  Future<void> prepare() async {
    _engines = await (_ready ??= _start());
  }

  Future<FacadeFactory> _start() async {
    if (await _FacadeWorker.start(module, wasm) case final worker?) return worker;
    final mainThread = _MainThreadFacades(module, wasm);
    await mainThread.prepare();
    return mainThread;
  }

  @override
  Future<FacadeEngine> create() async {
    await prepare();
    return _engines!.create();
  }
}

/// Raised when the browser cannot run the worker script at all.
final class _WorkerUnavailable implements Exception {
  const _WorkerUnavailable();
}

final class _FacadeWorker implements FacadeFactory {
  _FacadeWorker._(this._worker) {
    _worker
      ..onmessage = ((web.MessageEvent event) {
        final reply = _Reply(event.data! as JSObject);
        _pending.remove(reply.id)?.complete(reply);
      }).toJS
      ..onerror = ((web.Event _) => _fail(
        _started ? StateError('MDK worker stopped') : const _WorkerUnavailable(),
      )).toJS
      ..onmessageerror = ((web.MessageEvent _) => _fail(StateError('MDK worker reply could not be read'))).toJS;
  }

  final web.Worker _worker;
  final _pending = <int, Completer<_Reply>>{};
  var _serial = 0;
  var _started = false;
  Object? _failure;

  /// Returns null when the environment cannot run the worker; asset failures throw.
  static Future<_FacadeWorker?> start(Uri module, Uri wasm) async {
    final blob = web.Blob([_workerSource.toJS].toJS, web.BlobPropertyBag(type: 'text/javascript'));
    final url = web.URL.createObjectURL(blob);
    final _FacadeWorker worker;
    try {
      worker = _FacadeWorker._(web.Worker(url.toJS, web.WorkerOptions(type: 'module')));
    } catch (_) {
      web.URL.revokeObjectURL(url);
      return null;
    }
    try {
      await worker._send({'t': 'init', 'moduleUrl': module.toString(), 'wasmUrl': wasm.toString()});
      worker._started = true;
      return worker;
    } on _WorkerUnavailable {
      worker._worker.terminate();
      return null;
    } catch (_) {
      worker._worker.terminate();
      rethrow;
    } finally {
      web.URL.revokeObjectURL(url);
    }
  }

  Future<_Reply> _send(Map<String, Object> message) async {
    if (_failure case final failure?) throw failure;
    final id = ++_serial;
    final reply = _pending[id] = Completer<_Reply>();
    _worker.postMessage({...message, 'id': id}.jsify());
    final result = await reply.future;
    if (!result.ok) throw StateError(result.err ?? 'MDK worker request failed');
    return result;
  }

  void _fail(Object error) {
    _failure ??= error;
    _worker.terminate();
    final waiting = _pending.values.toList();
    _pending.clear();
    for (final reply in waiting) {
      reply.completeError(error);
    }
  }

  @override
  Future<FacadeEngine> create() async => _WorkerFacadeEngine(this, (await _send({'t': 'create'})).handle);
}

final class _WorkerFacadeEngine implements FacadeEngine {
  _WorkerFacadeEngine(this._worker, this._handle);

  final _FacadeWorker _worker;
  final int _handle;

  // The worker answers closed handles with the closed output and frees the facade on a successful close.
  @override
  Future<String> call(String method, String inputJson) async =>
      (await _worker._send({'t': 'call', 'handle': _handle, 'method': method, 'input': inputJson})).out;
}

final class _MainThreadFacades implements FacadeFactory {
  _MainThreadFacades(this._module, this._wasm);

  final Uri _module;
  final Uri _wasm;
  Future<JSObject>? _compiled;
  Future<_FacadeModule>? _initialized;

  Future<void> prepare() async {
    await (_compiled ??= _compile());
  }

  Future<JSObject> _compile() async {
    final response = await web.window.fetch(_wasm.toString().toJS).toDart;
    if (!response.ok) throw StateError('MDK wasm could not be loaded (HTTP ${response.status})');
    return _compileStreaming(response).toDart;
  }

  Future<_FacadeModule> _initialize() async {
    final binary = await (_compiled ??= _compile());
    final js = _FacadeModule(await importModule(_module.toString().toJS).toDart);
    final options = JSObject()..setProperty('module_or_path'.toJS, binary);
    await js.initialize(options).toDart;
    return js;
  }

  /// Initializes the compiled wasm and returns the existing wasm-bindgen module exports.
  Future<JSObject> loadModule() async => _initialized ??= _initialize();

  @override
  Future<FacadeEngine> create() async {
    final js = await (_initialized ??= _initialize());
    return _WebFacadeEngine(js.constructor.callAsConstructor<_Facade>());
  }
}

final class _WebFacadeEngine implements FacadeEngine {
  _WebFacadeEngine(this._facade);

  _Facade? _facade;

  @override
  Future<String> call(String method, String inputJson) async {
    final facade = _facade;
    if (facade == null) return '{"ok":false,"code":"closed","retry":false,"detail":"closed"}';
    final output = facade.call(method.toJS, inputJson.toJS).toDart;
    // wasm-bindgen owns a separate native allocation for each facade instance.
    if (method == 'close' && FacadeBoundary.parseOutput(method, output).ok) {
      _facade = null;
      facade.free();
    }
    return output;
  }
}
