import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';

final eventJson = <String, Object?>{
  'id': 'a' * 64,
  'pubkey': 'b' * 64,
  'sig': 'c' * 128,
  'created_at': 100,
  'kind': 445,
  'tags': [
    ['h', 'group'],
  ],
  'content': 'example',
};

final event = NostrEvent.fromJson(eventJson);
