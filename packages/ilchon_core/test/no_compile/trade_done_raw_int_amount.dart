// expect: argument_type_not_assignable
import 'package:ilchon_core/ilchon_core.dart';

final outcome = validateMarkDone(isActiveContact: true, myOffer: null, currency: Currency.krw, tradedAmount: 10000);
