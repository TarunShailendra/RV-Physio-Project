import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Where uncaught errors go.
///
/// By default they are written to the device log. To send them to a crash
/// reporting service (Sentry, Firebase Crashlytics, ...), initialise that
/// service in main() and point [errorSink] at its "capture exception" call.
/// Nothing else in the app needs to change.
typedef ErrorSink = void Function(Object error, StackTrace? stack, String why);

ErrorSink errorSink = _writeToLog;

void _writeToLog(Object error, StackTrace? stack, String why) {
  developer.log(
    why,
    name: 'rv_physio',
    error: error,
    stackTrace: stack,
    level: 1000, // SEVERE
  );
}

/// Sends [error] to [errorSink]. Never throws: reporting a crash must not
/// cause another one.
void reportError(Object error, StackTrace? stack, {String why = 'error'}) {
  try {
    errorSink(error, stack, why);
  } catch (_) {
    // The sink itself failed; there is nowhere left to report to.
  }
}

/// Routes every uncaught error to [reportError]: errors raised while
/// building, laying out or painting widgets, and errors from async code that
/// nothing awaited. Call once, at the start of main().
void installErrorReporting() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    // Keeps the usual red screen and console output in debug builds.
    previous?.call(details);
    reportError(
      details.exception,
      details.stack,
      why: 'flutter: ${details.context ?? details.library ?? 'framework'}',
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reportError(error, stack, why: 'uncaught async error');
    return true;
  };
}
