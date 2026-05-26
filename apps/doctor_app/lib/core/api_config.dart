import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiConfig {
  const ApiConfig._();

  static String getBaseUrl() {
    return dotenv.env['API_BASE_URL'] ?? 'http://127.0.0.1:8000';
  }
}
