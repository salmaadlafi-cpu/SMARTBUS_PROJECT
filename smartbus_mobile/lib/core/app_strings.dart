class AppStrings {
  const AppStrings(this.code);

  final String code;

  static const supported = {
    'fr': 'Francais',
    'ary': 'Darija',
    'zgh': 'Tamazight',
  };

  String get live => switch (code) {
        'ary' => 'L bus daba',
        'zgh' => 'ⵜⴰⵎⵙⵙⵓⴷⵜ',
        _ => 'Temps reel',
      };

  String get favorites => switch (code) {
        'ary' => 'Lmowaqif lmfdlin',
        'zgh' => 'ⵉⵎⵓⴽⴰⵏ ⵉⵎⴰⴷⵉⵢⵏ',
        _ => 'Favoris',
      };

  String get community => switch (code) {
        'ary' => 'Ljamaa',
        'zgh' => 'ⵜⴰⵎⵙⵎⵓⵏⵜ',
        _ => 'Communaute',
      };
}
