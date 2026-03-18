class ApiConfig {
  const ApiConfig._();

  // Active localtunnel URL for backend API access.
  static const String tunnelUrl =
      'https://b38e-2a09-bac6-d867-16b4-00-243-9a.ngrok-free.app';

  static String getBaseUrl() {
    return tunnelUrl;
  }
}
