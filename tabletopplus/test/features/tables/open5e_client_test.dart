import 'dart:convert';

import 'package:csc322_starter_app/features/tables/data/open5e_client.dart';
import 'package:csc322_starter_app/features/tables/models/compendium_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Open5e creature search uses REST v2 and parses useful fields', () async {
    final client = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.host, 'api.open5e.com');
      expect(request.url.path, '/v2/creatures/');
      expect(request.url.queryParameters['name__icontains'], 'goblin');
      return http.Response(
        jsonEncode({
          'results': [
            {
              'name': 'Goblin',
              'key': 'goblin',
              'type': 'humanoid',
              'challenge_rating': '1/4',
              'armor_class': 15,
              'hit_points': 7,
              'desc': '<p>A sneaky creature.</p>',
              'document': {'name': 'SRD'},
            },
          ],
        }),
        200,
      );
    });
    addTearDown(client.close);

    final items = await Open5eClient(client).search(
      CompendiumKind.creature,
      query: 'goblin',
    );
    expect(items, hasLength(1));
    expect(items.single.title, 'Goblin');
    expect(items.single.summary, contains('CR 1/4'));
    expect(items.single.pinBody, contains('A sneaky creature.'));
    expect(items.single.pinBody, contains('Source: Open5e / SRD'));
  });

  test('Open5e searches spells and items at their separate endpoints', () async {
    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      return http.Response(jsonEncode({'results': <Map<String, dynamic>>[]}), 200);
    });
    addTearDown(client.close);
    final api = Open5eClient(client);
    await api.search(CompendiumKind.spell, query: 'magic');
    await api.search(CompendiumKind.item, query: 'rope');
    expect(paths, ['/v2/spells/', '/v2/items/']);
  });

  test('Open5e reports server failures rather than silently losing results', () async {
    final client = MockClient((_) async => http.Response('Unavailable', 503));
    addTearDown(client.close);
    await expectLater(
      Open5eClient(client).search(CompendiumKind.item),
      throwsA(isA<StateError>()),
    );
  });
}
