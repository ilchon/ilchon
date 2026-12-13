/// Test fixtures for exercising a messaging network through its public ports.
library;

import 'src/application/ports/net_types.dart'
    show PeerPayloadToken, RoomOpTicket, issueTestPeerPayloadToken, issueTestRoomOpTicket;

/// Issues a room operation ticket for an external port test.
RoomOpTicket mintRoomOpTicketForTest() => issueTestRoomOpTicket();

/// Issues a publication token for an external port test.
PeerPayloadToken mintPeerPayloadTokenForTest() => issueTestPeerPayloadToken();
