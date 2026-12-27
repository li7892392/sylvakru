import 'package:flutter_test/flutter_test.dart';
import 'package:sylvakru/base/utils/url_log.dart';

void main() {
  group('url log redaction', () {
    test('redacts apiKey from URLs', () {
      final redacted = redactUrlForLog(
        'http://server/api/online/cover?platform=wy&id=123&apiKey=local-test-key-not-secret',
      );

      expect(redacted, contains('platform=wy'));
      expect(redacted, contains('apiKey=***'));
      expect(redacted, isNot(contains('local-test-key-not-secret')));
      expect(redacted, isNot(contains('SECRET')));
    });

    test('redacts credentials from arbitrary log text', () {
      expect(
        redactLogText('[query]{apiKey: local-test-key-not-secret, id: 123}'),
        contains('apiKey=***'),
      );
      expect(
        redactLogText('http://server/rest/stream?apiKey=local-test-key-not-secret'),
        isNot(contains('local-test-key-not-secret')),
      );
    });
  });
}
