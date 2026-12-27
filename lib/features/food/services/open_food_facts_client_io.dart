import 'dart:convert';
import 'dart:io';

import 'open_food_facts_exceptions.dart';

abstract interface class OpenFoodFactsHttpClient {
  Future<String> getProduct(String code);
}

class PlatformOpenFoodFactsHttpClient implements OpenFoodFactsHttpClient {
  @override
  Future<String> getProduct(String code) async {
    final client = HttpClient()
      ..userAgent = 'OR-APP/1.0 (https://github.com/nl07wq/or_app)';
    try {
      final request = await client.getUrl(
        Uri.https('world.openfoodfacts.org', '/api/v3/product/$code', {
          'fields':
              'code,status,product_name,brands,quantity,serving_size,image_url,image_front_url,nutrition_data_per,nutriments',
        }),
      );
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final body = await utf8
          .decodeStream(response)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == HttpStatus.notFound) {
        throw const OpenFoodFactsProductNotFoundException();
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      return body;
    } finally {
      client.close(force: true);
    }
  }
}
