import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/serialization/bounded_json.dart';

void main() {
  test('ignores braces and escapes inside strings', () {
    expect(BoundedJson.decode(r'{"markdown":"{[\"nested\"]}"}'),
        {'markdown': '{["nested"]}'});
  });
  test('rejects excessive nesting before JSON decode', () {
    final raw = '${List.filled(30, '[').join()}0${List.filled(30, ']').join()}';
    expect(() => BoundedJson.decode(raw), throwsFormatException);
  });
  test('checks UTF8 and node limits', () {
    expect(
        () => BoundedJson.decode('"عع"', maxBytes: 4), throwsFormatException);
    expect(() => BoundedJson.decode('[0,1,2]', maxNodes: 3),
        throwsFormatException);
  });
  test('rejects unsafe integer and forbidden key', () {
    expect(() => BoundedJson.decode('{"x":9007199254740992}'),
        throwsFormatException);
    expect(() => BoundedJson.decode('{"__proto__":{}}'), throwsFormatException);
  });
}
