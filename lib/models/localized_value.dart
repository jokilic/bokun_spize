/// Holds the two translations supported by the app
class LocalizedValue<T> {
  final T en;
  final T hr;

  /// Requires both languages for newly created content
  const LocalizedValue({required this.en, required this.hr});

  /// Reads both language fields using the same decoder
  factory LocalizedValue.fromMap(Map<Object?, Object?> data, T Function(Object?) decode) => LocalizedValue(
    en: decode(data['en']),
    hr: decode(data['hr']),
  );

  /// Uses English for unsupported locales
  T forLanguage(String languageCode) => languageCode == 'hr' ? hr : en;

  /// Encodes each translation for Firebase
  Map<String, Object?> toMap(Object? Function(T) encode) => {
    'en': encode(en),
    'hr': encode(hr),
  };
}

typedef LocalizedText = LocalizedValue<String>;

/// Reads a translated field while leaving plain strings to the caller
LocalizedText? parseLocalizedText(Object? value) => switch (value) {
  {'en': final String en, 'hr': final String hr} => LocalizedText(en: en, hr: hr),
  _ => null,
};

extension LocalizedTextSerialization on LocalizedText {
  /// Stores both translations without converting their contents
  Map<String, String> toTextMap() => {'en': en, 'hr': hr};
}
