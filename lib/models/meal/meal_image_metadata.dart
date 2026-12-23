class MealImageMetadata {
  final String imageId;
  final String userId;

  /// Associates an uploaded image with its owner
  const MealImageMetadata({required this.imageId, required this.userId});

  /// Encodes custom metadata for Firebase Storage
  Map<String, String> toMap() => {'imageId': imageId, 'userId': userId};
}
