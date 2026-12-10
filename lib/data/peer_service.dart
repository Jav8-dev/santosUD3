import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Receptor simple, preparado por el docente; activo solo al abrir la pantalla.
class PeerService {
  HttpServer? _server;
  final http.Client _client = http.Client();

  Future<String> start(void Function(String) onHero) async {
    _server = await HttpServer.bind(InternetAddress.anyIPv4, 8765);
    _server!.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      try {
        if (request.method != 'POST' || request.uri.path != '/hero') {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'ok': false}));
        } else {
          final body = jsonDecode(await utf8.decoder.bind(request).join());
          final id = body is Map ? body['hero_id'] : null;
          if (id is! String || !RegExp(r'^[a-z_]+$').hasMatch(id)) {
            request.response.statusCode = HttpStatus.badRequest;
            request.response.write(jsonEncode({'ok': false}));
          } else {
            onHero(id);
            request.response.write(jsonEncode({'ok': true, 'hero_id': id}));
          }
        }
      } catch (_) {
        request.response.statusCode = HttpStatus.badRequest;
        request.response.write(jsonEncode({'ok': false}));
      } finally {
        await request.response.close();
      }
    });
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final addresses = interfaces.expand((item) => item.addresses)
        .where((address) => !address.isLoopback).map((address) => address.address);
    return addresses.isEmpty ? 'IP no detectada; consultar Wi-Fi' : addresses.join(' / ');
  }

  Future<String> send(String ip, String heroId) async {
    final host = ip.trim();
    if (host.isEmpty) {
      throw ArgumentError('Introduce la IPv4 del receptor');
    }
    final uri = Uri.http('$host:8765', '/hero');
    final response = await _client
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'hero_id': heroId}),
        )
        .timeout(const Duration(seconds: 5));

    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Error HTTP ${response.statusCode} del receptor',
        uri: uri,
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic> ||
        decoded['ok'] != true ||
        decoded['hero_id'] != heroId) {
      throw const FormatException('Respuesta inválida del receptor');
    }

    return 'Confirmado por $host: ${decoded['hero_id']}';
  }

  Future<void> close() async {
    await _server?.close(force: true);
    _client.close();
  }
}
