import 'package:cloud_firestore/cloud_firestore.dart';

class AIMealWeeklyUsage {
  final List<DateTime> completed;

  /// Tracks successful attempts for the current account
  const AIMealWeeklyUsage({required this.completed});

  /// Treats a missing server document as zero attempts
  factory AIMealWeeklyUsage.fromMap(Map<String, dynamic>? data) => AIMealWeeklyUsage(
    completed: (data?['done'] as List<Object?>? ?? const []).whereType<Timestamp>().map((timestamp) => timestamp.toDate()).toList(),
  );
}
