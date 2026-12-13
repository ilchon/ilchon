library;

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';

/// Fixed prices for the dev build, so the request sheet can turn an amount into satoshis. There is none for yen.
const ReferenceRates demoRates = ReferenceRates({Currency.krw: 100000000, Currency.usd: 70000});
