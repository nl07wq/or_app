class CoffeePlatform {
  Future<bool> unlock() async => false;
  Future<bool> reactivate() async => false;
  bool play(
    List<int> pattern,
    double gain, {
    int hz = 2000,
    int gap = 100,
    int? confirmationFrom,
  }) => false;
  void stop() {}
  Future<void> keepAwake(bool enabled) async {}
  void dispose() {}
}
