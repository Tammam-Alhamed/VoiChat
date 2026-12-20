import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'adult_platform_names.dart';
import 'arabic_profile_lexicon.dart';
import 'english_profile_lexicon.dart';

final _adultPlatforms = _ProfileTextMatcher(
  adultPlatformNames,
  mode: _ProfileMatchMode.platformName,
);

enum _ProfileMatchMode { letters, arabizi, platformName }

/// Checks display names without modifying the name saved for the user.
abstract final class DisplayNamePolicy {
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _unsupportedCharacter = RegExp(
    r"[^\p{L}\p{M}\p{Nd}\p{Zs}'’\u2010\u2011-]",
    unicode: true,
  );
  static final _phoneLikeDigits = RegExp(
    r"\p{Nd}(?:[\p{Zs}'’\u2010\u2011-]*\p{Nd}){6}",
    unicode: true,
  );

  static final _nonArabicNameMatcher = _ProfileTextMatcher(
    {
      ...EnglishProfileLexicon.explicitTerms,
      ...EnglishProfileLexicon.explicitPhrases,
      ...EnglishProfileLexicon.displayNameOnlyTerms,
      // Spanish
      'sexo', 'puto', 'puta', 'putas', 'mierda', 'gilipollas', 'pendejo',
      'pendeja', 'cabron', 'cabrona', 'coño', 'hijodeputa', 'pornografia',
      // French
      'sexe', 'putain', 'merde', 'salope', 'salaud', 'connard', 'connasse',
      'enculé', 'enculée', 'filsdepute', 'pornographie',
      // Italian
      'sesso', 'cazzo', 'cazzi', 'merda', 'stronzo', 'stronza', 'puttana',
      'puttane', 'vaffanculo', 'bastardo', 'pornografico',
      // Russian
      'секс', 'порно', 'порнография', 'блядь', 'блять', 'хуй', 'пизда',
      'сука', 'мудак', 'мудила', 'ебать', 'уебок', 'долбоеб', 'говно',
    },
    embeddedTerms: {
      // Preserve the compound rules of the existing non-English dictionaries.
      'hijodeputa',
      'filsdepute',
      'vaffanculo',
      'порнография',
      'долбоеб',
    },
  );
  static final _arabicMatcher = _ProfileTextMatcher({
    ...ArabicProfileLexicon.publicTerms,
    ...ArabicProfileLexicon.displayNameOnlyTerms,
  }, mode: _ProfileMatchMode.arabizi);

  static bool isBlocked(String name) =>
      !_letter.hasMatch(name) ||
      _unsupportedCharacter.hasMatch(name) ||
      _phoneLikeDigits.hasMatch(name) ||
      _nonArabicNameMatcher.isBlocked(name) ||
      _arabicMatcher.isBlocked(name, mode: _ProfileMatchMode.arabizi) ||
      _adultPlatforms.isBlocked(name, mode: _ProfileMatchMode.platformName);
}

/// Keeps ordinary prose and ambiguous slang out of the automatic bio filter.
abstract final class ProfileBioPolicy {
  static final _nonArabicMatcher = _ProfileTextMatcher({
    ...EnglishProfileLexicon.explicitTerms,
    ...EnglishProfileLexicon.explicitPhrases,
  });
  static final _arabicMatcher = _ProfileTextMatcher(
    ArabicProfileLexicon.publicTerms,
    mode: _ProfileMatchMode.arabizi,
  );

  static bool isBlocked(String bio) =>
      _nonArabicMatcher.isBlocked(bio) ||
      _arabicMatcher.isBlocked(bio, mode: _ProfileMatchMode.arabizi) ||
      _adultPlatforms.isBlocked(bio, mode: _ProfileMatchMode.platformName);
}

class _ProfileTextMatcher {
  _ProfileTextMatcher(
    Set<String> terms, {
    Set<String> embeddedTerms = const {},
    _ProfileMatchMode mode = _ProfileMatchMode.letters,
  }) : _words = terms.map((term) => _joinTerm(term, mode)).toSet(),
       _embedded = embeddedTerms.map(_normalize).toSet();

  static final _ignored = RegExp(r'[\p{M}\p{Cf}\u0640]', unicode: true);
  static final _word = RegExp(r'\p{L}+', unicode: true);
  static final _alphanumericWord = RegExp(r'[\p{L}\p{N}]+', unicode: true);
  static final _repeatedLetter = RegExp(r'(\p{L})\1+', unicode: true);
  static final _arabiziKha = RegExp("7['’]");
  static final _maskedExplicitWord = RegExp(
    r'(^|[^\p{L}\p{N}])(?:f\*ck|f\*\*k|sh\*t)(?=$|[^\p{L}\p{N}])',
    unicode: true,
  );

  static const _lookalikes = {
    // Cyrillic and Greek forms that can resemble Latin characters.
    'а': 'a', 'в': 'b', 'с': 'c', 'е': 'e', 'һ': 'h', 'і': 'i', 'ј': 'j',
    'к': 'k', 'м': 'm', 'о': 'o', 'р': 'p', 'ѕ': 's', 'т': 't', 'х': 'x',
    'у': 'y', 'ԁ': 'd', 'ԛ': 'q', 'α': 'a', 'β': 'b', 'ε': 'e', 'ι': 'i',
    'κ': 'k', 'ο': 'o', 'ρ': 'p', 'τ': 't', 'υ': 'y', 'χ': 'x', 'ν': 'v',
  };

  static const _digitSubstitutions = {
    '0': 'o',
    '2': 'z',
    '3': 'e',
    '4': 'a',
    '5': 's',
    '6': 'g',
    '7': 't',
    '8': 'b',
    '9': 'g',
  };

  static const _symbolSubstitutions = {
    '@': 'a',
    '\$': 's',
    '!': 'i',
    '|': 'i',
    '+': 't',
  };

  static const _arabicLetters = {
    'ی': 'ي',
    'ى': 'ي',
    'ک': 'ك',
    'ٱ': 'ا',
    'ة': 'ه',
  };

  final Set<String> _words;
  final Set<String> _embedded;
  late final _maxWordLength = _words.fold<int>(
    0,
    (length, word) => word.length > length ? word.length : length,
  );

  bool isBlocked(
    String text, {
    _ProfileMatchMode mode = _ProfileMatchMode.letters,
  }) {
    final normalized = _normalize(text);
    if (_matches(normalized, mode)) return true;
    if (mode == _ProfileMatchMode.arabizi) {
      // Preserve Arabizi numbers and apply only spelling alternatives used
      // in the dictionary, independently of English leetspeak substitutions.
      final alternate = normalized
          .replaceAll('@', 'a')
          .replaceAll(_arabiziKha, 'kh');
      return alternate != normalized && _matches(alternate, mode);
    }
    if (mode == _ProfileMatchMode.letters &&
        _maskedExplicitWord.hasMatch(normalized)) {
      return true;
    }

    for (final one in const ['i', 'l']) {
      final digitsDecoded = _replaceCharacters(
        normalized,
        (character) => character == '1' ? one : _digitSubstitutions[character],
      );
      if (digitsDecoded != normalized && _matches(digitsDecoded, mode)) {
        return true;
      }

      // Try symbols as substitutions as well as separators. For example,
      // '+' separates letters in S3+X, while '$' stands for S in $3X.
      final symbolsDecoded = _replaceCharacters(
        digitsDecoded,
        (character) => _symbolSubstitutions[character],
      );
      if (symbolsDecoded != digitsDecoded && _matches(symbolsDecoded, mode)) {
        return true;
      }
    }
    return false;
  }

  bool _matches(String value, _ProfileMatchMode mode) {
    final tokens = _wordPattern(
      mode,
    ).allMatches(value).map((match) => match.group(0)!).toList();
    // Check adjacent tokens to recognize split words without matching short
    // blocked words inside otherwise legitimate tokens.
    for (var start = 0; start < tokens.length; start++) {
      if (_embedded.any(tokens[start].contains)) return true;
      var candidate = '';
      for (var end = start; end < tokens.length; end++) {
        candidate += tokens[end];
        if (mode == _ProfileMatchMode.arabizi) {
          candidate = _foldRepeatedLetters(candidate);
        }
        if (candidate.length > _maxWordLength) break;
        if (_words.contains(candidate)) return true;
      }
    }
    return false;
  }

  static RegExp _wordPattern(_ProfileMatchMode mode) =>
      mode == _ProfileMatchMode.letters ? _word : _alphanumericWord;

  static String _joinTerm(String term, _ProfileMatchMode mode) {
    final joined = _wordPattern(
      mode,
    ).allMatches(_normalize(term)).map((match) => match[0]).join();
    return mode == _ProfileMatchMode.arabizi
        ? _foldRepeatedLetters(joined)
        : joined;
  }

  static String _foldRepeatedLetters(String value) =>
      value.replaceAllMapped(_repeatedLetter, (match) => match[1]!);

  static String _normalize(String value) => _replaceCharacters(
    unorm.nfkd(value.toLowerCase()).toLowerCase().replaceAll(_ignored, ''),
    (character) {
      final code = character.codeUnitAt(0);
      if (code >= 0x0660 && code <= 0x0669) return '${code - 0x0660}';
      if (code >= 0x06F0 && code <= 0x06F9) return '${code - 0x06F0}';
      return _arabicLetters[character] ?? _lookalikes[character];
    },
  );

  static String _replaceCharacters(
    String value,
    String? Function(String) replacement,
  ) {
    final result = StringBuffer();
    for (final rune in value.runes) {
      final character = String.fromCharCode(rune);
      result.write(replacement(character) ?? character);
    }
    return result.toString();
  }
}
