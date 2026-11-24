import 'package:crickbex/core/api/json.dart';
import 'package:crickbex/features/players/player_models.dart';
import 'package:crickbex/features/players/player_search_rank.dart';
import 'package:flutter_test/flutter_test.dart';

CountryPlayer _p(String key, String name, [JsonMap extra = const {}]) =>
    CountryPlayer.fromJson({
      '_id': key,
      'playerKey': key,
      'name': name,
      'country': 'India',
      ...extra,
    })!;

JsonMap _rank(String odi) => {
  'iccRanking': {
    'batting': {'t20': '', 'odi': odi, 'test': ''},
    'bowling': {'t20': '', 'odi': '', 'test': ''},
    'all': {'t20': '', 'odi': '', 'test': ''},
  },
};

/// The six "kohli" rows in the order the server returned them on device.
List<CountryPlayer> _deviceKohlis() => [
  _p('asmita_kohli', 'Asmita Kohli', {'country': 'Germany'}),
  _p('abir_kohli', 'Abir Kohli'),
  _p('aryaveer_kohli', 'Aryaveer Kohli'),
  _p('parth_kohli', 'Parth Kohli'),
  _p('aseem_kohli', 'Aseem Kohli'),
  _p('virat_kohli', 'Virat Kohli', _rank('1')),
];

List<String> _names(List<CountryPlayer> l) => [for (final p in l) p.name];

void main() {
  test('name tiers: exact full name, exact surname, the rest', () {
    expect(nameMatchTier('Virat Kohli', 'virat kohli'), 0);
    expect(nameMatchTier('Virat Kohli', '  VIRAT   kohli '), 0);
    expect(nameMatchTier('Virat Kohli', 'kohli'), 1);
    expect(nameMatchTier('Virat Kohli', 'virat'), 2);
    expect(nameMatchTier('Kohlinder Singh', 'kohli'), 2);
    expect(nameMatchTier('Kohli', 'kohli'), 0);
  });

  test('"kohli" on device data: Virat Kohli (ICC #1 ODI) comes first', () {
    final out = rankPlayersForQuery(_deviceKohlis(), 'kohli');
    expect(out.first.name, 'Virat Kohli');
    expect(out.first.rankBadge, '#1 ODI');
    // The unranked rest is alphabetical (no trending / career data).
    expect(_names(out).skip(1), [
      'Abir Kohli',
      'Aryaveer Kohli',
      'Aseem Kohli',
      'Asmita Kohli',
      'Parth Kohli',
    ]);
  });

  test('order of keys: name tier > ICC rank > trending > matches > A–Z', () {
    final list = [
      _p('a', 'Abir Kohli'),
      _p('b', 'Bilal Kohli', {
        'battingStats': [
          {
            'name': 'T20',
            'stats': {'matches': 12},
          },
          {
            'name': 'ODI',
            'stats': {'matches': 3},
          },
        ],
      }),
      _p('c', 'Chirag Kohli', {'isTopPlayer': true}),
      _p('d', 'Dev Kohli', _rank('40')),
      _p('e', 'Esha Kohli', _rank('7')),
      _p('f', 'Kohlinder Singh', _rank('2')),
      _p('g', 'Gaurav Kohli'),
    ];
    final out = rankPlayersForQuery(list, 'kohli', trendingKeys: {'g'});
    expect(_names(out), [
      'Esha Kohli', // surname, best rank
      'Dev Kohli', // surname, ranked
      'Chirag Kohli', // surname, trending (isTopPlayer)
      'Gaurav Kohli', // surname, trending (trending list)
      'Bilal Kohli', // surname, 15 career matches
      'Abir Kohli', // surname, alphabetical
      'Kohlinder Singh', // not an exact surname, even though ranked #2
    ]);
    expect(
      rankPlayersForQuery(list, 'gaurav kohli').first.name,
      'Gaurav Kohli',
    );
  });

  test('career matches: top-level count or per-format sum', () {
    expect(careerMatches({'matches': 250}), 250);
    expect(
      careerMatches({
        'battingStats': [
          {
            'stats': {'matches': 100},
          },
          {
            'stats': {'matches': 20},
          },
        ],
      }),
      120,
    );
    expect(careerMatches(const {}), isNull);
  });

  test('merge: a server row without rank keeps the loaded list rank', () {
    final server = CountryPlayer.fromJson({
      '_id': 's1',
      'key': 'virat_kohli',
      'name': 'Virat Kohli',
      'country': 'India',
    })!;
    final local = _p('virat_kohli', 'Virat Kohli', {..._rank('1'), 'role': 0});
    final merged = mergePlayerResults([server, _p('x', 'Abir Kohli'), local]);
    expect(merged.length, 2);
    expect(merged.first.id, 's1');
    expect(merged.first.rankBadge, '#1 ODI');
    expect(bestIccRank(merged.first.raw), 1);
  });
}
