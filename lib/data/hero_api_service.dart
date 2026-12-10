import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import '../model/hero_item.dart';

class HeroApiService {
  HeroApiService({http.Client? client, String? projectUrl, String? publishableKey})
      : _client = client ?? http.Client(),
        projectUrl = projectUrl ?? const String.fromEnvironment('SUPABASE_URL'),
        publishableKey = publishableKey ??
            const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  final http.Client _client;
  final String projectUrl;
  final String publishableKey;

  Future<List<HeroItem>> fetchCatalog() async {
    if (projectUrl.isEmpty || publishableKey.isEmpty) {
      throw StateError(
        'Faltan SUPABASE_URL o SUPABASE_PUBLISHABLE_KEY. '
        'Ejecuta con --dart-define-from-file=config/conexion_api_UD3.json.',
      );
    }

    final baseUri = Uri.parse(projectUrl);
    final uri = baseUri.replace(
      path: '${baseUri.path.endsWith('/') ? baseUri.path.substring(0, baseUri.path.length - 1) : baseUri.path}/rest/v1/hero_extras',
      queryParameters: const {
        'select': 'hero_id,nombre,imagen_url,team,extra_info,estadisticas',
      },
    );

    final response = await _client.get(
      uri,
      headers: {
        'apikey': publishableKey,
        'Authorization': 'Bearer $publishableKey',
        'Accept': 'application/json',
      },
    ).timeout(const Duration(seconds: 15));

    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Error HTTP ${response.statusCode} al consultar el catálogo',
        uri: uri,
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List) {
      throw const FormatException('Se esperaba una lista JSON de héroes');
    }

    return decoded
        .map((row) => HeroItem.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  void close() => _client.close();
}
