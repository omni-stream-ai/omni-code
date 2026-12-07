import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/src/screens/direct_connection_scanner.dart';

void main() {
  test('recognizes distinct targets without counting duplicate codes twice',
      () {
    expect(
        directScanCandidates(
            ['http://studio/', 'http://studio', 'not an address']),
        {'http://studio'});
    expect(directScanCandidates(['http://studio', 'http://laptop']),
        {'http://studio', 'http://laptop'});
  });
  test('accepts plain HTTP(S) Bridge origins', () {
    expect(directAddressFromCode('http://192.168.1.8:8787'),
        'http://192.168.1.8:8787');
    expect(directAddressFromCode('https://bridge.example/'),
        'https://bridge.example');
    expect(directAddressFromCode('http://[::1]:8787'), 'http://[::1]:8787');
  });

  test('does not import credentials, routes, fragments or invalid ports', () {
    for (final value in [
      null,
      '',
      'https://user:pass@host',
      'https://host/?token=x',
      'https://host/#token',
      'http://host/private',
      'file:///etc',
      'http://host:0',
      'http://host:65536',
      'https://host%40name',
      r'https://host\foo'
    ]) {
      expect(directAddressFromCode(value), isNull, reason: value);
    }
  });
}
