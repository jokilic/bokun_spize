import '../../util/analytics.dart';
import '../../util/typedefs.dart';

class GenerateAIMealRequest {
  final String mealId;
  final String languageCode;
  final String? imageBase64;
  final String? imageBlurHash;

  /// Describes a meal with an optional WebP attachment
  const GenerateAIMealRequest({
    required this.mealId,
    required this.languageCode,
    this.imageBase64,
    this.imageBlurHash,
  });

  /// Includes null image fields for text-only requests
  Map<String, String?> toMap() => {
    'mealId': mealId,
    'languageCode': languageCode,
    'imageBase64': imageBase64,
    'imageContentType': imageBase64 == null ? null : 'image/webp',
    'imageBlurHash': imageBlurHash,
  };
}

typedef GenerateAIMealResponse = ({bool pending, MealSaveFailure? failure, AIMealGenerationMetrics? metrics});

/// Decodes the callable result and leaves malformed responses available for error reporting
GenerateAIMealResponse? parseAIMealResponse(Object? data) {
  if (data is! Map || data['success'] is! bool) {
    return null;
  }

  if (data['success'] == false) {
    final failure = switch (data['failureReason']) {
      'image_upload' => MealSaveFailure.imageUpload,
      'persistence' => MealSaveFailure.persistence,
      'validation' => MealSaveFailure.validation,
      _ => MealSaveFailure.generation,
    };
    return (pending: false, failure: failure, metrics: null);
  }

  final metrics = switch (data['metrics']) {
    {
      'model': final String model,
      'durationMs': final int durationMs,
      'backendDurationMs': final int backendDurationMs,
      'foodCount': final int foodCount,
    } =>
      (
        model: model,
        durationMs: durationMs,
        backendDurationMs: backendDurationMs,
        foodCount: foodCount,
      ),
    _ => null,
  };

  return (pending: data['pending'] == true, failure: null, metrics: metrics);
}
