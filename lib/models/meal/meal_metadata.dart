import 'package:cloud_firestore/cloud_firestore.dart';

enum MealCreationMethod {
  ai,
  manual,
  copied,
}

/// Records meal provenance with AI generation duration in milliseconds when available
typedef MealMetadata = ({
  MealCreationMethod methodOfCreation,
  int? durationMilliseconds,
  String? model,
  DateTime? lastEditedAt,
});

/// Creates provenance for a meal before any generation or edits
MealMetadata createMealMetadata(MealCreationMethod methodOfCreation) => (
  methodOfCreation: methodOfCreation,
  durationMilliseconds: null,
  model: null,
  lastEditedAt: null,
);

/// Parses the stored meal provenance
MealMetadata parseMealMetadata(Map<String, dynamic> meal) {
  final metadata = meal['metadata'] as Map<String, dynamic>;

  return (
    methodOfCreation: MealCreationMethod.values.byName(
      metadata['methodOfCreation'] as String,
    ),
    durationMilliseconds: metadata['durationMilliseconds'] as int?,
    model: metadata['model'] as String?,
    lastEditedAt: (metadata['lastEditedAt'] as Timestamp?)?.toDate(),
  );
}

extension MealMetadataSerialization on MealMetadata {
  /// Serializes meal provenance for Firestore or JSON
  Map<String, dynamic> toMap({bool forJson = false}) => {
    'methodOfCreation': methodOfCreation.name,
    if (durationMilliseconds != null) 'durationMilliseconds': durationMilliseconds,
    if (model != null) 'model': model,
    if (lastEditedAt case final editedAt?) 'lastEditedAt': forJson ? editedAt.toIso8601String() : Timestamp.fromDate(editedAt),
  };
}
