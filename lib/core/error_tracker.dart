import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// Immutable sanitized error record stored in the client ring buffer.
class ErrorRecord {
  final DateTime timestamp;
  final String source;
  final String correlationId;
  final String message;
  final String? stackTrace;
  final String environment;
  final String release;
  final Map<String, dynamic> context;

  const ErrorRecord({
    required this.timestamp,
    required this.source,
    required this.correlationId,
    required this.message,
    required this.environment,
    required this.release,
    this.stackTrace,
    this.context = const {},
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toUtc().toIso8601String(),
        'source': source,
        'correlation_id': correlationId,
        'message': message,
        'stack_trace': stackTrace,
        'environment': environment,
        'release': release,
        'context': context,
      };
}

/// Lightweight, privacy-safe client error tracker and correlation ID generator.
///
/// Captures Flutter framework errors, unhandled async platform errors, and
/// critical API/payment/auth failures with PII/secret redaction and bounded
/// memory usage. Does not require external paid credentials to operate, while
/// exposing [onReport] for future external sink (e.g., Sentry) attachment.
class ErrorTracker {
  ErrorTracker._();

  static final ErrorTracker instance = ErrorTracker._();

  static const int maxBufferedRecords = 50;
  static const String releaseVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.17',
  );
  static String get environment => kReleaseMode ? 'production' : 'development';

  static final RegExp _sensitiveKeyPattern = RegExp(
    r'(pass(word)?|pwd|secret|token|authorization|cookie|otp|pin|cvv|card|signature|api[_-]?key|private[_-]?key|recovery[_-]?code|totp)',
    caseSensitive: false,
  );

  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );

  static final RegExp _jwtPattern = RegExp(
    r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b',
  );

  static final RegExp _secretAssignPattern = RegExp(
    r'(password|token|secret|otp|signature|authorization)\s*[:=]\s*([^\s,&"]+)',
    caseSensitive: false,
  );

  final Queue<ErrorRecord> _buffer = Queue<ErrorRecord>();
  final Random _random = Random();
  bool _handlersInstalled = false;

  /// Optional external reporter hook (e.g., Sentry / custom collector).
  void Function(ErrorRecord record)? onReport;

  List<ErrorRecord> get recentErrors => List<ErrorRecord>.unmodifiable(_buffer);

  void clearBuffer() => _buffer.clear();

  /// Generates a short unique request/error correlation ID (`X-Request-Id`).
  String generateCorrelationId() {
    final ts = DateTime.now().toUtc().millisecondsSinceEpoch.toRadixString(36);
    final randA = _random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final randB = _random.nextInt(0xFFFF).toRadixString(16).padLeft(4, '0');
    return 'lc-$ts-$randA$randB';
  }

  /// Scrubs sensitive keys and inline credential patterns before logging.
  static dynamic redactSensitive(dynamic value, {int depth = 0}) {
    if (depth > 5) return '[MAX_DEPTH]';
    if (value == null) return null;
    if (value is Map) {
      final cleaned = <String, dynamic>{};
      value.forEach((rawKey, rawVal) {
        final key = rawKey.toString();
        if (_sensitiveKeyPattern.hasMatch(key)) {
          cleaned[key] = '[REDACTED]';
        } else {
          cleaned[key] = redactSensitive(rawVal, depth: depth + 1);
        }
      });
      return cleaned;
    }
    if (value is Iterable) {
      return value
          .take(25)
          .map((item) => redactSensitive(item, depth: depth + 1))
          .toList();
    }
    if (value is String) {
      return redactString(value);
    }
    return value;
  }

  static String redactString(String input) {
    var out = input.replaceAll(_bearerPattern, 'Bearer [REDACTED]');
    out = out.replaceAll(_jwtPattern, '[REDACTED_JWT]');
    out = out.replaceAllMapped(
      _secretAssignPattern,
      (m) => '${m.group(1)}=[REDACTED]',
    );
    if (out.length > 600) {
      out = '${out.substring(0, 600)}…';
    }
    return out;
  }

  /// Installs global Flutter + PlatformDispatcher error hooks once.
  void installGlobalHandlers() {
    if (_handlersInstalled) return;
    _handlersInstalled = true;

    final previousFlutterHandler = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      captureError(
        details.exception,
        details.stack,
        source: 'flutter_framework',
        context: {
          if (details.library != null) 'library': details.library,
          if (details.context != null)
            'widget_context': details.context.toString(),
        },
      );
      if (previousFlutterHandler != null) {
        previousFlutterHandler(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      captureError(
        error,
        stack,
        source: 'platform_async',
      );
      return true;
    };
  }

  /// Captures an error into the sanitized buffer and forwards to [onReport].
  ErrorRecord captureError(
    Object error,
    StackTrace? stack, {
    String source = 'app',
    String? correlationId,
    Map<String, dynamic>? context,
  }) {
    final sanitizedContext = context == null
        ? const <String, dynamic>{}
        : Map<String, dynamic>.from(redactSensitive(context) as Map);

    final stackStr = stack == null ? null : _trimStack(stack.toString());
    final record = ErrorRecord(
      timestamp: DateTime.now().toUtc(),
      source: source,
      correlationId: (correlationId != null && correlationId.isNotEmpty)
          ? correlationId
          : generateCorrelationId(),
      message: redactString(error.toString()),
      stackTrace: stackStr,
      environment: environment,
      release: releaseVersion,
      context: sanitizedContext,
    );

    _buffer.addLast(record);
    while (_buffer.length > maxBufferedRecords) {
      _buffer.removeFirst();
    }

    if (kDebugMode) {
      debugPrint(
        '[ErrorTracker][$source][${record.correlationId}] ${record.message}',
      );
    }

    try {
      onReport?.call(record);
    } catch (_) {}

    return record;
  }

  static String _trimStack(String raw) {
    final lines = raw.split('\n').take(12).join('\n');
    return redactString(lines);
  }
}
