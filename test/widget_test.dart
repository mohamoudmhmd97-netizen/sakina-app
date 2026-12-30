import 'package:flutter_test/flutter_test.dart';
import 'package:sakina_app/core/utils/phone_utils.dart';
import 'package:sakina_app/features/community/services/user_identity_service.dart';
import 'package:sakina_app/features/hadith/data/hadith_model.dart';
import 'package:sakina_app/features/hadith/services/hadith_repository.dart';
import 'package:sakina_app/features/mosques/data/mosque_model.dart';
import 'package:sakina_app/features/quran/data/models/quran_ayah_model.dart';

void main() {
  group('QuranAyah SQLite mapping', () {
    test('maps a database row into a verse model', () {
      final ayah = QuranAyah.fromMap({
        'id': 7,
        'surah_number': 2,
        'ayah_number': 255,
        'text': 'اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ',
        'translation': 'Allah—there is no deity except Him',
      });

      expect(ayah.id, 7);
      expect(ayah.surahNumber, 2);
      expect(ayah.ayahNumber, 255);
      expect(ayah.text, contains('اللَّهُ'));
    });
  });

  group('Hadith & GoodStory JSON mapping', () {
    test('parses a hadith with action tip', () {
      final h = Hadith.fromJson({
        'id': 1,
        'category': 'النية والإخلاص',
        'text': 'إنما الأعمال بالنيات',
        'narrator': 'عمر بن الخطاب رضي الله عنه',
        'source': 'متفق عليه',
        'grade': 'متفق عليه',
        'action_tip': 'جدّد نيتك اليوم',
      });
      expect(h.grade, 'متفق عليه');
      expect(h.actionTip, isNotEmpty);
      expect(HadithRepository.instance.categoriesFrom([h]), contains('الكل'));
    });

    test('parses a good story model', () {
      final s = GoodStory.fromJson({
        'id': 1,
        'title': 'الثلاثة الذين أووا إلى الغار',
        'tag': 'الإخلاص والفرج',
        'source': 'متفق عليه',
        'summary': 'قصة...',
        'lesson': 'العبرة...',
        'action_tip': 'خطوة اليوم...',
      });
      expect(s.title, contains('الغار'));
    });
  });

  group('Mosque formatting', () {
    test('formats meters and kilometers cleanly', () {
      const near = Mosque(
        name: 'مسجد النور',
        latitude: 30.0,
        longitude: 31.2,
        distanceMeters: 420,
      );
      const far = Mosque(
        name: 'مسجد الفتح',
        latitude: 30.02,
        longitude: 31.21,
        distanceMeters: 1650,
      );
      expect(near.formattedDistance, '420 م');
      expect(far.formattedDistance, '1.6 كم');
    });
  });

  group('PhoneUtils', () {
    test('normalizes local Egyptian mobile numbers', () {
      expect(PhoneUtils.normalizePhone('01012345678'), '+201012345678');
      expect(PhoneUtils.isValidPhone('01012345678'), isTrue);
    });
  });

  group('UserIdentityService', () {
    test('normalizes and validates @handles', () {
      expect(UserIdentityService.normalizeHandle('@Ahmed_99'), 'ahmed_99');
      expect(UserIdentityService.isValidHandle('@Ahmed_99'), isTrue);
      expect(UserIdentityService.isValidHandle('ab'), isFalse);
    });

    test('detects handle, email, and phone queries', () {
      expect(UserIdentityService.detectQueryType('@ali_12'), IdentityQueryType.handle);
      expect(UserIdentityService.detectQueryType('user@example.com'), IdentityQueryType.email);
      expect(UserIdentityService.detectQueryType('01012345678'), IdentityQueryType.phone);
    });
  });
}
