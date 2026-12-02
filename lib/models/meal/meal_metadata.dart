import 'package:cloud_firestore/cloud_firestore.dart';

enum MealCreationMethod {
  ai,
  manual,
  copied,
}

/// Records meal provenance with AI generation duration in milliseconds when available
typedef MealMetadata = ({
  MealCreationMethod methodOfCreation,
  int? duration,
  String? model,
  int? attempt,
  String? copiedFromMealId,
  DateTime? lastEditedAt,
});

MealMetadata createMealMetadata(
  MealCreationMethod methodOfCreation, {
  String? copiedFromMealId,
}) => (
  methodOfCreation: methodOfCreation,
  duration: null,
  model: null,
  attempt: null,
  copiedFromMealId: copiedFromMealId,
  lastEditedAt: null,
);

MealMetadata parseMealMetadata(Map<String, dynamic> meal) {
  final metadata = meal['metadata'] as Map<String, dynamic>;

  return (
    methodOfCreation: MealCreationMethod.values.byName(
      metadata['methodOfCreation'] as String,
    ),
    duration: metadata['duration'] as int?,
    model: metadata['model'] as String?,
    attempt: metadata['attempt'] as int?,
    copiedFromMealId: metadata['copiedFromMealId'] as String?,
    lastEditedAt: (metadata['lastEditedAt'] as Timestamp?)?.toDate(),
  );
}

extension MealMetadataSerialization on MealMetadata {
  Map<String, dynamic> toMap({bool forJson = false}) => {
    'methodOfCreation': methodOfCreation.name,
    if (duration != null) 'duration': duration,
    if (model != null) 'model': model,
    if (attempt != null) 'attempt': attempt,
    if (copiedFromMealId != null) 'copiedFromMealId': copiedFromMealId,
    if (lastEditedAt case final editedAt?) 'lastEditedAt': forJson ? editedAt.toIso8601String() : Timestamp.fromDate(editedAt),
  };
}
