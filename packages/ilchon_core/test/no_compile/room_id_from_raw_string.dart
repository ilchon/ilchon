// expect: argument_type_not_assignable
import 'package:ilchon_core/ilchon_core.dart';

final next = bindChannelRoom(
  const ChannelState.empty(),
  room: 'room1',
  roomSentAtS: 1700000000,
  now: const Instant(1700000000000),
  boundBy: ChannelBoundBy.tag,
);
