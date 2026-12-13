/// Links that leave for another app.
library;

/// Matches a leading URI scheme after optional whitespace (ECMAScript `\s` to match JS).
final _scheme = RegExp(r'^\s*([a-zA-Z][a-zA-Z0-9+.-]*):');

/// Schemes that stay inside the browser instead of handing off to another app.
const _inBrowserSchemes = {'http', 'https', 'blob', 'data', 'about', 'javascript'};

/// Whether following [href] hands the person to another app: it has a scheme, and the scheme is none of
/// `http`, `https`, `blob`, `data`, `about` and `javascript`. False for null, empty, in-page and
/// relative links.
bool handsOffHref(String? href) {
  if (href == null || href.isEmpty) return false;
  final match = _scheme.firstMatch(href);
  if (match == null) return false;
  return !_inBrowserSchemes.contains(match.group(1)!.toLowerCase());
}
