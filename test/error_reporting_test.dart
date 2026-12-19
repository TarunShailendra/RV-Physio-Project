import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telerehab_app/core/errors/error_reporting.dart';

/// Uncaught errors used to go only to the console, so a crash on a patient's
/// phone was never seen. They now pass through one sink a crash service can
/// be attached to.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<(Object, String)> reported;
  late ErrorSink originalSink;
  late FlutterExceptionHandler? originalFlutterHandler;
  late bool Function(Object, StackTrace)? originalPlatformHandler;

  setUp(() {
    reported = [];
    originalSink = errorSink;
    originalFlutterHandler = FlutterError.onError;
    originalPlatformHandler =
        PlatformDispatcher.instance.onError;
    errorSink = (error, stack, why) => reported.add((error, why));
  });

  tearDown(() {
    errorSink = originalSink;
    FlutterError.onError = originalFlutterHandler;
    PlatformDispatcher.instance.onError =
        originalPlatformHandler;
  });

  test('framework errors reach the sink', () {
    FlutterError.onError = (_) {}; // keep the test output quiet
    installErrorReporting();

    FlutterError.onError!(
      FlutterErrorDetails(exception: StateError('layout broke')),
    );

    expect(reported.single.$1, isA<StateError>());
  });

  test('unawaited async errors reach the sink', () {
    installErrorReporting();

    final handled = PlatformDispatcher.instance.onError!(
      StateError('nobody awaited this'),
      StackTrace.current,
    );

    expect(handled, isTrue);
    expect(reported.single.$2, 'uncaught async error');
  });

  test('a failing sink does not throw', () {
    errorSink = (_, _, _) => throw StateError('sink down');
    expect(() => reportError(StateError('x'), null), returnsNormally);
  });
}
