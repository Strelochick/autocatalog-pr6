class FormExitGuard {
  static Future<bool> Function()? active;
  static Future<bool> canLeave() async => await active?.call() ?? true;
}
