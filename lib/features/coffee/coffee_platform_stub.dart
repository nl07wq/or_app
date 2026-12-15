class CoffeePlatform {
  Future<bool> unlock() async => false;
  bool play(List<int> pattern, double gain) => false;
  void stop() {}
  Future<void> keepAwake(bool enabled) async {}
  void dispose() {}
}
