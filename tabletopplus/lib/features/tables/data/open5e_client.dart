import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../models/compendium_entry.dart';

final open5eClientProvider = Provider<Open5eClient>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return Open5eClient(client);
});

/// An external, openly licensed Open5e search result.
class Open5eEntry {
  const Open5eEntry({
    required this.kind,
    required this.key,
    required this.title,
    required this.summary,
    required this.details,
    required this.source,
  });

  final CompendiumKind kind;
  final String key;
  final String title;
  final String summary;
  final String details;
  final String source;

  String get pinBody {
    final content = [
      if (summary.isNotEmpty) summary,
      if (details.isNotEmpty) details,
      'Source: Open5e / $source',
    ].join('\n\n');
    return content.length > 1900 ? '${content.substring(0, 1897)}...' : content;
  }

  static String _plain(dynamic value) {
    if (value == null) return '';
    if (value is Map) {
      return _plain(value['name'] ?? value['value'] ?? value['desc']);
    }
    if (value is List) {
      return value.take(6).map(_plain).where((part) => part.isNotEmpty).join(', ');
    }
    final raw = value.toString();
    return raw
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _namedDetails(dynamic values) {
    if (values is! List) return '';
    final lines = <String>[];
    for (final item in values.take(10)) {
      if (item is Map) {
        final name = _plain(item['name']);
        final text = _plain(item['desc'] ?? item['description'] ?? item['text']);
        if (name.isNotEmpty || text.isNotEmpty) {
          lines.add(name.isEmpty ? text : '$name: $text');
        }
      } else {
        final text = _plain(item);
        if (text.isNotEmpty) lines.add(text);
      }
    }
    return lines.join('\n');
  }

  static Open5eEntry fromJson(CompendiumKind kind, Map<String, dynamic> json) {
    final title = _plain(json['name']);
    final source = _plain(
      (json['document'] is Map)
          ? (json['document'] as Map)['display_name'] ??
              (json['document'] as Map)['name']
          : null,
    );
    final summaryParts = <String>[];
    switch (kind) {
      case CompendiumKind.creature:
        final cr = _plain(json['challenge_rating']);
        final ac = _plain(json['armor_class']);
        final hp = _plain(json['hit_points']);
        final type = _plain(json['type']);
        if (type.isNotEmpty) summaryParts.add(type);
        if (cr.isNotEmpty) summaryParts.add('CR $cr');
        if (ac.isNotEmpty) summaryParts.add('AC $ac');
        if (hp.isNotEmpty) summaryParts.add('HP $hp');
      case CompendiumKind.spell:
        final level = _plain(json['level']);
        final school = _plain(json['school']);
        final time = _plain(json['casting_time']);
        if (level.isNotEmpty) summaryParts.add('Level $level');
        if (school.isNotEmpty) summaryParts.add(school);
        if (time.isNotEmpty) summaryParts.add('Cast: $time');
      case CompendiumKind.item:
        final category = _plain(json['category']);
        final rarity = _plain(json['rarity']);
        final cost = _plain(json['cost']);
        if (category.isNotEmpty) summaryParts.add(category);
        if (rarity.isNotEmpty) summaryParts.add(rarity);
        if (cost.isNotEmpty) summaryParts.add('Cost: $cost');
    }

    final detailParts = <String>[];
    final description = _plain(
      json['desc'] ?? json['description'] ?? json['text'],
    );
    if (description.isNotEmpty) detailParts.add(description);

    switch (kind) {
      case CompendiumKind.creature:
        for (final (label, field) in [
          ('Traits', 'special_abilities'),
          ('Traits', 'traits'),
          ('Actions', 'actions'),
          ('Reactions', 'reactions'),
          ('Legendary actions', 'legendary_actions'),
        ]) {
          final details = _namedDetails(json[field]);
          if (details.isNotEmpty) detailParts.add('$label:\n$details');
        }
      case CompendiumKind.spell:
        for (final (label, field) in [
          ('Range', 'range'),
          ('Duration', 'duration'),
          ('Components', 'components'),
          ('Higher levels', 'higher_level'),
        ]) {
          final text = _plain(json[field]);
          if (text.isNotEmpty) detailParts.add('$label: $text');
        }
      case CompendiumKind.item:
        for (final (label, field) in [
          ('Properties', 'properties'),
          ('Damage', 'damage'),
          ('Weight', 'weight'),
        ]) {
          final text = _plain(json[field]);
          if (text.isNotEmpty) detailParts.add('$label: $text');
        }
    }

    return Open5eEntry(
      kind: kind,
      key: _plain(json['key']),
      title: title.isNotEmpty ? title : 'Unnamed ${kind.label}',
      summary: summaryParts.join(' • '),
      details: detailParts.join('\n\n'),
      source: source.isEmpty ? 'Open5e' : source,
    );
  }
}

/// Open5e v2: https://api.open5e.com/v2/{creatures|spells|items}/.
/// Requires no account or API key.
class Open5eClient {
  const Open5eClient(this._client);
  final http.Client _client;

  Future<List<Open5eEntry>> search(
    CompendiumKind kind, {
    String query = '',
  }) async {
    final term = query.trim();
    final url = Uri.https(
      'api.open5e.com',
      '/v2/${kind.endpoint}/',
      {
        'limit': '24',
        if (term.isNotEmpty) 'name__icontains': term,
      },
    );
    final response = await _client.get(
      url,
      headers: const {'Accept': 'application/json'},
    ).timeout(const Duration(seconds: 14));

    if (response.statusCode != 200) {
      throw StateError('Open5e request failed (HTTP ${response.statusCode}).');
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (json is! Map<String, dynamic> || json['results'] is! List) {
      throw const FormatException('Open5e returned an unexpected response.');
    }
    final results = json['results'] as List;
    return [
      for (final item in results)
        if (item is Map)
          Open5eEntry.fromJson(kind, Map<String, dynamic>.from(item)),
    ];
  }
}
