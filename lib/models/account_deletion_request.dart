class AccountDeletionRequest {
  final String expectedUid;

  /// Identifies the account confirmed during reauthentication
  const AccountDeletionRequest({required this.expectedUid});

  /// Encodes the account deletion callable payload
  Map<String, String> toMap() => {'expectedUid': expectedUid};
}
