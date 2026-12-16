class ApiSession {
  static String? token;
  static Map<String, String> get headers => {
    'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };
  static void clear() {
    token = null;
  }
}
