import 'package:flutter_test/flutter_test.dart';
import 'package:habisin_mobile/modules/moderation/moderation_parser.dart';

void main() {
  group('ModerationParser', () {
    test('Menerima response berbentuk list', () {
      final result = ModerationParser.parseList([
        {'id': 1, 'name': 'Budi'},
        {'id': 2, 'name': 'Andi'},
      ]);

      expect(result.length, 2);
      expect(result.first['name'], 'Budi');
    });

    test('Menerima response dengan key results', () {
      final result = ModerationParser.parseList({
        'count': 1,
        'results': [
          {'id': 1, 'name': 'Budi'},
        ],
      });

      expect(result.length, 1);
      expect(result.first['id'], 1);
    });

    test('Menerima list kosong', () {
      expect(ModerationParser.parseList([]), isEmpty);
    });

    test('Menolak response null', () {
      expect(() => ModerationParser.parseList(null), throwsFormatException);
    });

    test('Menolak response tanpa results', () {
      expect(
        () => ModerationParser.parseList({'data': []}),
        throwsFormatException,
      );
    });

    test('Menolak item yang bukan Map', () {
      expect(
        () => ModerationParser.parseList(['invalid']),
        throwsFormatException,
      );
    });
  });
}
