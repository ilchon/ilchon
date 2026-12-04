/// The build profiles supported by the web app.
enum BuildKind {
  deploy,
  test,
  dev;

  /// Reads an `ILCHON_BUILD` value, defaulting to [deploy].
  static BuildKind parse(String? value) => switch (value) {
    'test' => test,
    'dev' => dev,
    _ => deploy,
  };
}
