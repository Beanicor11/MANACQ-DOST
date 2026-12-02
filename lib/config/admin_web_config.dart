abstract final class AdminWebConfig {
  static const String adminPortalUrl = String.fromEnvironment(
    'ADMIN_WEB_URL',
    defaultValue: 'http://localhost:8080/admin/dashboard.html',
  );
}
