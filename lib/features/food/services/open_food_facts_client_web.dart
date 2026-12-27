import 'dart:js_interop';

import 'open_food_facts_exceptions.dart';

abstract interface class OpenFoodFactsHttpClient {
  Future<String> getProduct(String code);
}

class PlatformOpenFoodFactsHttpClient implements OpenFoodFactsHttpClient {
  @override
  Future<String> getProduct(String code) async {
    final uri = Uri.https('world.openfoodfacts.org', '/api/v3/product/$code', {
      'fields':
          'code,status,product_name,brands,quantity,serving_size,image_url,image_front_url,nutrition_data_per,nutriments',
    });
    // Browsers reserve the User-Agent header; fetch sends the browser's native
    // User-Agent and does not attempt to spoof it from application code.
    final response = await _fetch(
      uri.toString().toJS,
    ).toDart.timeout(const Duration(seconds: 15));
    if (response.status.toDartInt == 404) {
      throw const OpenFoodFactsProductNotFoundException();
    }
    if (!response.ok.toDart) {
      throw StateError('HTTP ${response.status.toDartInt}');
    }
    return (await response.text().toDart.timeout(
      const Duration(seconds: 20),
    )).toDart;
  }
}

@JS('fetch')
external JSPromise<_FetchResponse> _fetch(JSString url);

@JS()
extension type _FetchResponse._(JSObject _) implements JSObject {
  external JSBoolean get ok;
  external JSNumber get status;
  external JSPromise<JSString> text();
}
