import 'package:flutter/widgets.dart';

/// Reads the layer token the browser kept in `history.state`. The address is never part of the answer.
/// The empty string is the root.
final class IlchonRouteParser extends RouteInformationParser<String> {
  const IlchonRouteParser();

  @override
  Future<String> parseRouteInformation(RouteInformation routeInformation) async {
    final state = routeInformation.state;
    return state is String ? state : '';
  }
}
