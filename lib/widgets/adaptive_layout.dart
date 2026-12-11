/// Shared viewport and content breakpoints.
abstract final class AdaptiveLayout {
  static const mobile = 600.0;
  static const desktop = 1100.0;
  static const maxContent = 1440.0;
  static int columns(double width) => width >= 1000
      ? 3
      : width >= 560
      ? 2
      : 1;
}
