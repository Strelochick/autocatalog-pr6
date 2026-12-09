class UnloadGuard {
  UnloadGuard(bool Function() dirty);
  void dispose() {}
}
