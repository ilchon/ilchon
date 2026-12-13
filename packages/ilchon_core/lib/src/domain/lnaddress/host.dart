/// Whether [host] is a public name a lightning address or a pay callback may ask.
///
/// Checked as written, not through the platform URL parser: an upper-case letter, a trailing dot, a port,
/// or a last label the URL standard would read as an IPv4 number (`0x` and hex digits) never matches.
/// `localhost` and a name that exists only on a private network are refused too.
bool isPublicHost(String host) {
  if (host.isEmpty || host.length > _maxHostLength || host == 'localhost') return false;
  if (!_domain.hasMatch(host)) return false;
  for (final suffix in _privateSuffixes) {
    if (host.endsWith(suffix)) return false;
  }
  final last = host.substring(host.lastIndexOf('.') + 1);
  return !_hexNumberLabel.hasMatch(last);
}

/// The longest host the DNS can name.
const int _maxHostLength = 253;

/// The same suffixes a relay host refuses, plus `.localhost`.
const List<String> _privateSuffixes = ['.local', '.internal', '.lan', '.home.arpa', '.onion', '.localhost'];

/// Labels of the address domain: at least one dot, and a last label that contains a letter.
final RegExp _domain = RegExp(r'^(?:[a-z0-9-]{1,63}\.)+(?=[a-z0-9-]*[a-z])[a-z0-9-]{2,63}$');

/// A last label the URL standard reads as an IPv4 number even though it contains a letter.
final RegExp _hexNumberLabel = RegExp(r'^0x[0-9a-f]*$');
