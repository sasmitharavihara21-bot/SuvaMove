import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';

void main() {
  test('User-facing failure messages are kind and free of technical jargon', () {
    const unauth = UnauthorizedFailure();
    const server = ServerFailure();
    final dio500 = ErrorMapper.map(
      DioException(
        requestOptions: RequestOptions(),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(),
          statusCode: 503,
        ),
      ),
    );

    for (final msg in [unauth.message, server.message, dio500.message]) {
      expect(msg.toLowerCase(), isNot(contains('authorized')));
      expect(msg.toLowerCase(), isNot(contains('server error')));
      expect(msg.toLowerCase(), isNot(contains('error 503')));
      expect(msg.toLowerCase(), isNot(contains('authentication')));
    }
  });
}
