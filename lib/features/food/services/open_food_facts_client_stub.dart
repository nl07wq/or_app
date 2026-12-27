abstract interface class OpenFoodFactsHttpClient {
  Future<String> getProduct(String code);
}

class PlatformOpenFoodFactsHttpClient implements OpenFoodFactsHttpClient {
  @override
  Future<String> getProduct(String code) => Future.error(
    UnsupportedError(
      'Open Food Facts lookup is not available on this platform.',
    ),
  );
}
