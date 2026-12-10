import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Checks display names without modifying the name saved for the user.
abstract final class DisplayNamePolicy {
  static const _blockedWords = {
    // Arabic
    'فحش', 'اباحي', 'اباحية', 'سكس', 'بورنو', 'عاهرة', 'عاهره', 'شرموطة',
    'شرموطه', 'قحبة', 'قحبه', 'خول', 'منيوك', 'زبالة', 'كسامك', 'كسمك',
    // English
    'sex', 'sexy', 'porn', 'porno', 'pornography', 'fuck', 'fucking', 'fucker',
    'motherfucker', 'shit', 'bullshit', 'asshole', 'bitch', 'whore', 'slut',
    'bastard', 'rapist', 'sexfuck', 'sexchat', 'sexvideo',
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
  };

  // Require boundaries for short words so names such as Essex and Pornchai
  // pass. These longer terms have distinct, offensive meanings in compounds.
  static const _blockedInsideWords = {
    'motherfucker',
    'fucking',
    'asshole',
    'pornography',
    'sexchat',
    'sexvideo',
    'hijodeputa',
    'filsdepute',
    'vaffanculo',
    'порнография',
    'долбоеб',
    'كسامك',
    'كسمك',
  };

  static final _ignored = RegExp(r'[\p{M}\p{Cf}\u0640]', unicode: true);
  static final _word = RegExp(r'\p{L}+', unicode: true);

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

  static const _arabicLetters = {'ی': 'ي', 'ى': 'ي', 'ک': 'ك'};

  static final _words = _blockedWords.map(_normalize).toSet();
  static final _embedded = _blockedInsideWords.map(_normalize).toSet();
  static final _maxWordLength = _words.fold<int>(
    0,
    (length, word) => word.length > length ? word.length : length,
  );

  static bool isBlocked(String name) {
    final normalized = _normalize(name);
    if (_matches(normalized)) return true;

    for (final one in const ['i', 'l']) {
      final digitsDecoded = _replaceCharacters(
        normalized,
        (character) => character == '1' ? one : _digitSubstitutions[character],
      );
      if (digitsDecoded != normalized && _matches(digitsDecoded)) return true;

      // Try symbols as substitutions as well as separators. For example,
      // '+' separates letters in S3+X, while '$' stands for S in $3X.
      final symbolsDecoded = _replaceCharacters(
        digitsDecoded,
        (character) => _symbolSubstitutions[character],
      );
      if (symbolsDecoded != digitsDecoded && _matches(symbolsDecoded)) {
        return true;
      }
    }
    return false;
  }

  static bool _matches(String value) {
    final tokens = _word
        .allMatches(value)
        .map((match) => match.group(0)!)
        .toList();
    // Check adjacent tokens to recognize split words without matching short
    // blocked words inside otherwise legitimate tokens.
    for (var start = 0; start < tokens.length; start++) {
      if (_embedded.any(tokens[start].contains)) return true;
      var candidate = '';
      for (var end = start; end < tokens.length; end++) {
        candidate += tokens[end];
        if (candidate.length > _maxWordLength) break;
        if (_words.contains(candidate)) return true;
      }
    }
    return false;
  }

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
