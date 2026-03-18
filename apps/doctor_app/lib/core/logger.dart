import 'package:logger/logger.dart';

class AppLogger {
  static const String _prefix = '💡 [EMR_APP]';

  static final Logger _logger = Logger(
    printer: _PrefixedPrettyPrinter(
      prefix: _prefix,
      delegate: PrettyPrinter(
        methodCount: 0,
        errorMethodCount: 0,
        lineLength: 120,
        colors: true,
        printEmojis: true,
      ),
    ),
  );

  static void i(String message) => _logger.i(message);

  static void e(String message, [Object? error, StackTrace? stackTrace]) {
    _logger.e(message, error: error, stackTrace: stackTrace);
  }
}

class _PrefixedPrettyPrinter extends LogPrinter {
  _PrefixedPrettyPrinter({required this.prefix, required this.delegate});

  final String prefix;
  final LogPrinter delegate;

  @override
  List<String> log(LogEvent event) {
    return delegate.log(event).map((line) => '$prefix $line').toList();
  }
}
