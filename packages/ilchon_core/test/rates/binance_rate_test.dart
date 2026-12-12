@Tags(['web'])
library;

import 'package:ilchon_core/src/application/codecs/rates_codec.dart';
import 'package:test/test.dart';

void main() {
  group('Binance ticker', () {
    const accepted = {
      'BTCUSDT response with a decimal string': (r'{"symbol":"BTCUSDT","price":"65000.25000000"}', 65000.25),
      'numeric price': (r'{"symbol":"BTCUSDT","price":65000.25}', 65000.25),
    };
    for (final entry in accepted.entries) {
      test('reads ${entry.key}', () {
        final (body, price) = entry.value;
        expect(parseRate(RateSource.binance, body), price);
      });
    }

    const rejected = {
      'zero number': r'{"price":0}',
      'zero string': r'{"price":"0"}',
      'negative number': r'{"price":-1}',
      'negative string': r'{"price":"-1"}',
      'non-finite number': r'{"price":1e999}',
      'empty string': r'{"price":""}',
      'hexadecimal string': r'{"price":"0x10"}',
      'exponent string': r'{"price":"1e3"}',
      'string with surrounding spaces': r'{"price":" 12 "}',
      'empty body': '',
      'non-JSON body': '<html>busy</html>',
      'missing price': r'{"symbol":"BTCUSDT"}',
      'array of tickers': r'[{"symbol":"BTCUSDT","price":"65000.25000000"}]',
    };
    for (final entry in rejected.entries) {
      test('rejects ${entry.key}', () {
        expect(parseRate(RateSource.binance, entry.value), isNull);
      });
    }
  });
}
