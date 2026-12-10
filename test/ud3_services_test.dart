import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:marvel_heroes/data/favorites_database.dart';
import 'package:marvel_heroes/data/hero_api_service.dart';
import 'package:marvel_heroes/data/peer_service.dart';
import 'package:marvel_heroes/model/hero_item.dart';
import 'package:marvel_heroes/state/motion_picker.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  group('A1 · HeroApiService.fetchCatalog', () {
    test('envía GET HTTPS con cabeceras y decodifica UTF-8 a HeroItem', () async {
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.scheme, 'https');
        expect(request.url.path, '/rest/v1/hero_extras');
        expect(
          request.url.queryParameters['select'],
          'hero_id,nombre,imagen_url,team,extra_info,estadisticas',
        );
        expect(request.headers['apikey'], 'pub_key_test');
        expect(request.headers['Authorization'], 'Bearer pub_key_test');

        final payload = jsonEncode([
          {
            'hero_id': 'iron_man',
            'nombre': 'Iron Man',
            'imagen_url': 'https://example.com/iron_man.webp',
            'team': 'Vengadores',
            'extra_info': 'Armadura tecnológica con reactores.',
            'estadisticas': {'poder': 88, 'inteligencia': 98},
          },
          {
            'hero_id': 'capitan_america',
            'nombre': 'Capitán América',
            'imagen_url': 'https://example.com/cap.webp',
            'team': 'Vengadores',
            'extra_info': 'Escudo de vibranium.',
            'estadisticas': {'poder': 80, 'inteligencia': 85},
          },
        ]);
        return http.Response.bytes(utf8.encode(payload), 200);
      });

      final service = HeroApiService(
        client: client,
        projectUrl: 'https://demo.supabase.co',
        publishableKey: 'pub_key_test',
      );
      final items = await service.fetchCatalog();

      expect(items, hasLength(2));
      expect(items.first.id, 'iron_man');
      expect(items.first.power, 88);
      expect(items.first.intelligence, 98);
      expect(items.last.name, 'Capitán América');
    });

    test('lanza error cuando el estado HTTP no es 200', () async {
      final client = MockClient((_) async => http.Response('Unauthorized', 401));
      final service = HeroApiService(
        client: client,
        projectUrl: 'https://demo.supabase.co',
        publishableKey: 'bad_key',
      );

      expect(service.fetchCatalog(), throwsException);
    });
  });

  group('A2 · FavoritesDatabase (Drift)', () {
    late FavoritesDatabase db;

    setUp(() {
      db = FavoritesDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('guarda, lee y elimina selectivamente favoritos', () async {
      const ironMan = HeroItem(
        'iron_man',
        'Iron Man',
        88,
        98,
        'Genio',
        imageUrl: 'https://example.com/iron_man.webp',
      );
      const gamora = HeroItem(
        'gamora',
        'Gamora',
        85,
        82,
        'Guardianes',
        imageUrl: 'https://example.com/gamora.webp',
      );

      await db.saveFavorite(ironMan);
      await db.saveFavorite(gamora);

      var saved = await db.readFavorites();
      expect(saved.map((h) => h.id), containsAll(['iron_man', 'gamora']));
      final readIronMan = saved.firstWhere((h) => h.id == 'iron_man');
      expect(readIronMan.name, 'Iron Man');
      expect(readIronMan.power, 88);
      expect(readIronMan.intelligence, 98);
      expect(readIronMan.imageUrl, 'https://example.com/iron_man.webp');

      await db.removeFavorite('iron_man');
      saved = await db.readFavorites();
      expect(saved.map((h) => h.id), ['gamora']);
    });
  });

  group('A2 · MotionPicker', () {
    test('detecta sacudida sobre umbral, respeta intervalo y cancela al parar',
        () async {
      final controller = StreamController<UserAccelerometerEvent>();
      final picker = MotionPicker(
        events: controller.stream,
        threshold: 12.0,
        minInterval: const Duration(milliseconds: 500),
      );
      const catalog = [
        HeroItem('thor', 'Thor', 95, 75, 'Dios del trueno'),
      ];
      final picked = <HeroItem>[];
      Object? receivedError;

      picker.start(
        () => catalog,
        picked.add,
        (err) => receivedError = err,
      );

      // Por debajo del umbral
      controller.add(UserAccelerometerEvent(1, 2, 3, DateTime.now()));
      await Future<void>.delayed(Duration.zero);
      expect(picked, isEmpty);

      // Por encima del umbral
      controller.add(UserAccelerometerEvent(10, 10, 0, DateTime.now()));
      await Future<void>.delayed(Duration.zero);
      expect(picked, hasLength(1));
      expect(picked.first.id, 'thor');

      // Dentro del intervalo mínimo: ignorado
      controller.add(UserAccelerometerEvent(15, 0, 0, DateTime.now()));
      await Future<void>.delayed(Duration.zero);
      expect(picked, hasLength(1));

      await picker.stop();
      expect(controller.hasListener, isFalse);
      expect(receivedError, isNull);
      await controller.close();
    });

    test('propaga error del stream a onError', () async {
      final controller = StreamController<UserAccelerometerEvent>();
      final picker = MotionPicker(events: controller.stream);
      Object? receivedError;

      picker.start(() => const [], (_) {}, (err) => receivedError = err);
      controller.addError(StateError('Sin sensor'));
      await Future<void>.delayed(Duration.zero);

      expect(receivedError, isStateError);
      await controller.close();
    });
  });

  group('A3 · PeerService', () {
    test('envía hero_id por HTTP local y recibe confirmación del receptor',
        () async {
      final receiver = PeerService();
      final sender = PeerService();
      String? receivedId;

      await receiver.start((id) => receivedId = id);
      try {
        final confirmation = await sender.send('127.0.0.1', 'thor');
        expect(receivedId, 'thor');
        expect(confirmation, contains('thor'));
      } finally {
        await sender.close();
        await receiver.close();
      }
    });

    test('falla cuando no hay receptor escuchando', () async {
      final sender = PeerService();
      try {
        await expectLater(
          sender.send('127.0.0.1', 'thor'),
          throwsException,
        );
      } finally {
        await sender.close();
      }
    });
  });
}
