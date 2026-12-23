final class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    this.organizationId,
    this.profilePic,
    this.isActive,
    this.isOnline,
    this.roleName,
    this.permissions = const {},
  });

  final String id;
  final String email;
  final String fullName;
  final String? organizationId;
  final String? profilePic;
  final bool? isActive;
  final bool? isOnline;
  final String? roleName;

  /// role.permissions[].name
  final Set<String> permissions;

  bool _any(List<String> names) =>
      permissions.contains('super_admin') || names.any(permissions.contains);

  bool get canViewChats => _any(const [
    'view_all_chats',
    'view_assigned_chats',
    'view_unassigned_chats',
  ]);
  bool get canManageChats =>
      _any(const ['manage_all_chats', 'manage_assigned_chats']);
  bool get canManageAllChats => _any(const ['manage_all_chats']);

  /// Không có thì chỉ xem được hội thoại của mình hoặc chưa ai giữ.
  bool get canViewAllChats => _any(const ['view_all_chats']);
}

/// Đồng nghiệp có thể nhận hội thoại.
final class Teammate {
  const Teammate({
    required this.id,
    required this.email,
    this.fullName,
    this.isOnline = false,
  });

  final String id;
  final String email;
  final String? fullName;
  final bool isOnline;

  /// Tên để hiển thị.
  String get label => fullName ?? email;
}
