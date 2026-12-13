import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:web/web.dart' as web;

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

/// Loads the local release assets and creates a fresh wasm facade for every host engine.
final class WebFacadeFactory implements FacadeFactory {
  WebFacadeFactory({required this.module, required this.wasm});

  final Uri module;
  final Uri wasm;
  Future<JSObject>? _compiled;
  Future<_FacadeModule>? _initialized;

  /// Starts downloading and compiling the wasm after the shell's profile gate.
  Future<void> prepare() async {
    await (_compiled ??= _compile());
  }

  Future<JSObject> _compile() async {
    final response = await web.window.fetch(wasm.toString().toJS).toDart;
    if (!response.ok) throw StateError('MDK wasm could not be loaded (HTTP ${response.status})');
    return _compileStreaming(response).toDart;
  }

  Future<_FacadeModule> _initialize() async {
    final binary = await (_compiled ??= _compile());
    final js = _FacadeModule(await importModule(module.toString().toJS).toDart);
    final options = JSObject()..setProperty('module_or_path'.toJS, binary);
    await js.initialize(options).toDart;
    return js;
  }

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
