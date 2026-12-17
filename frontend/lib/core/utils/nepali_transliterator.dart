import 'package:indic_transliteration_dart/indic_transliteration_dart.dart';

/// Romanized (phonetic) typing → Devanagari for product names and labels.
class NepaliTransliterator {
  NepaliTransliterator._();

  static bool _ready = false;

  static void _ensureReady() {
    if (_ready) return;
    initializeSchemes();
    _ready = true;
  }

  /// Converts romanized Nepali typing to Devanagari in real time.
  static String fromRoman(String roman) {
    final raw = roman.trim().toLowerCase();
    if (raw.isEmpty) return '';
    if (_hasDevanagari(roman)) return roman.trim();
    final commonWord = _commonRomanWords[raw];
    if (commonWord != null) return commonWord;

    _ensureReady();
    try {
      final dev = transliterate(raw, fromScheme: itrans, toScheme: devanagari);
      if (dev.isNotEmpty && _hasDevanagari(dev)) return dev;
    } catch (_) {
      // fall through
    }
    try {
      final dev = transliterate(raw, fromScheme: hk, toScheme: devanagari);
      if (dev.isNotEmpty && _hasDevanagari(dev)) return dev;
    } catch (_) {
      // fall through
    }
    return _fallbackConvert(raw);
  }

  static const _commonRomanWords = {
    'krishi': 'कृषि',
    'golbheda': 'गोलभेडा',
    'tamatar': 'टमाटर',
    'alu': 'आलु',
    'aloo': 'आलु',
    'pyaj': 'प्याज',
    'pyaaj': 'प्याज',
    'kagati': 'कागती',
  };

  static bool _hasDevanagari(String s) =>
      s.runes.any((r) => r >= 0x0900 && r <= 0x097F);

  static String _fallbackConvert(String input) {
    final buf = StringBuffer();
    var i = 0;
    while (i < input.length) {
      if (input[i] == ' ') {
        buf.write(' ');
        i++;
        continue;
      }
      var matched = false;
      for (var len = 4; len >= 1; len--) {
        if (i + len > input.length) continue;
        final chunk = input.substring(i, i + len);
        final dev = _syllableMap[chunk];
        if (dev != null) {
          buf.write(dev);
          i += len;
          matched = true;
          break;
        }
      }
      if (!matched) {
        buf.write(input[i]);
        i++;
      }
    }
    return buf.toString();
  }

  static const _syllableMap = {
    'ka': 'क',
    'kha': 'ख',
    'ga': 'ग',
    'gha': 'घ',
    'nga': 'ङ',
    'cha': 'च',
    'chha': 'छ',
    'ja': 'ज',
    'jha': 'झ',
    'nya': 'ञ',
    'ta': 'त',
    'tha': 'थ',
    'da': 'द',
    'dha': 'ध',
    'na': 'न',
    'pa': 'प',
    'pha': 'फ',
    'ba': 'ब',
    'bha': 'भ',
    'ma': 'म',
    'ya': 'य',
    'ra': 'र',
    'la': 'ल',
    'va': 'व',
    'wa': 'व',
    'sa': 'स',
    'sha': 'श',
    'ha': 'ह',
    'a': 'अ',
    'aa': 'आ',
    'i': 'इ',
    'ii': 'ई',
    'ee': 'ई',
    'u': 'उ',
    'uu': 'ऊ',
    'oo': 'ऊ',
    'e': 'ए',
    'ai': 'ऐ',
    'o': 'ओ',
    'au': 'औ',
  };
}
