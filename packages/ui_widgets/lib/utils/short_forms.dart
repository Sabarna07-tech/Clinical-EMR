class ShortForms {
  static const Map<String, String> _dictionary = {
    'od': 'once daily',
    'bd': 'twice daily',
    'bid': 'twice daily',
    'tds': 'three times daily',
    'tid': 'three times daily',
    'qid': 'four times daily',
    'sos': 'if necessary',
    'hs': 'at bedtime',
    'bbf': 'before breakfast',
    'abf': 'after breakfast',
    'pc': 'after meals',
    'ac': 'before meals',
  };

  static String expand(String input) {
    if (input.isEmpty) return input;

    String result = input.toLowerCase();

    _dictionary.forEach((key, value) {
      // Replace only whole words that match the short forms
      result = result.replaceAll(RegExp(r'\b' + key + r'\b'), value);
    });

    return result;
  }
}
