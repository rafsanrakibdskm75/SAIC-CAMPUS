class AppNotificationDto {
  const AppNotificationDto({
    required this.id,
    required this.category,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.deepLinkRoute,
    this.readAtUtc,
  });

  final String id;
  final String category;
  final String type;
  final String title;
  final String body;
  final String? deepLinkRoute;
  final DateTime? readAtUtc;
  final DateTime createdAt;

  bool get isRead => readAtUtc != null;

  factory AppNotificationDto.fromJson(Map<String, dynamic> json) {
    final rawReadAt = (json['readAtUtc'] ?? json['read_at']) as String?;
    final isReadFlag = json['is_read'] == true || json['is_read'] == 1;
    final parsedReadAt = rawReadAt != null
        ? DateTime.tryParse(rawReadAt)
        : (isReadFlag ? DateTime.now().toUtc() : null);
    return AppNotificationDto(
      id: json['id'] as String? ?? '',
      category: json['category'] as String? ?? 'SYSTEM',
      type: json['type'] as String? ?? 'GENERAL',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      deepLinkRoute:
          (json['deepLinkRoute'] ?? json['deep_link_route']) as String?,
      readAtUtc: parsedReadAt,
      createdAt:
          DateTime.tryParse(
            (json['createdAt'] ?? json['created_at']) as String? ?? '',
          ) ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'category': category,
    'type': type,
    'title': title,
    'body': body,
    'deepLinkRoute': deepLinkRoute,
    'readAtUtc': readAtUtc?.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
  };

  AppNotificationDto copyWith({DateTime? readAtUtc}) {
    return AppNotificationDto(
      id: id,
      category: category,
      type: type,
      title: title,
      body: body,
      deepLinkRoute: deepLinkRoute,
      readAtUtc: readAtUtc ?? this.readAtUtc,
      createdAt: createdAt,
    );
  }
}

class NotificationListResponseDto {
  const NotificationListResponseDto({
    required this.items,
    required this.unreadCount,
    required this.total,
    this.isFromCache = false,
  });

  final List<AppNotificationDto> items;
  final int unreadCount;
  final int total;
  final bool isFromCache;

  factory NotificationListResponseDto.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const <dynamic>[];
    return NotificationListResponseDto(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(AppNotificationDto.fromJson)
          .toList(),
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class NotificationPreferenceDto {
  const NotificationPreferenceDto({
    required this.category,
    required this.inAppEnabled,
    required this.pushEnabled,
    this.emailEnabled = false,
    this.smsEnabled = false,
  });

  final String category;
  final bool inAppEnabled;
  final bool pushEnabled;
  final bool emailEnabled;
  final bool smsEnabled;

  factory NotificationPreferenceDto.fromJson(Map<String, dynamic> json) {
    bool parseBool(Object? raw, bool fallback) {
      if (raw is bool) return raw;
      if (raw is num) return raw != 0;
      return fallback;
    }

    return NotificationPreferenceDto(
      category: json['category'] as String? ?? 'SYSTEM',
      inAppEnabled: parseBool(
        json['inAppEnabled'] ?? json['in_app_enabled'],
        true,
      ),
      pushEnabled: parseBool(
        json['pushEnabled'] ?? json['push_enabled'],
        true,
      ),
      emailEnabled: parseBool(
        json['emailEnabled'] ?? json['email_enabled'],
        false,
      ),
      smsEnabled: parseBool(
        json['smsEnabled'] ?? json['sms_enabled'],
        false,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'category': category,
    'inAppEnabled': inAppEnabled,
    'pushEnabled': pushEnabled,
    'emailEnabled': emailEnabled,
    'smsEnabled': smsEnabled,
  };

  NotificationPreferenceDto copyWith({
    bool? inAppEnabled,
    bool? pushEnabled,
    bool? emailEnabled,
    bool? smsEnabled,
  }) {
    return NotificationPreferenceDto(
      category: category,
      inAppEnabled: inAppEnabled ?? this.inAppEnabled,
      pushEnabled: pushEnabled ?? this.pushEnabled,
      emailEnabled: emailEnabled ?? this.emailEnabled,
      smsEnabled: smsEnabled ?? this.smsEnabled,
    );
  }
}

/// Validates notification deep-link destinations against role-scoped app routes.
bool isAllowedNotificationRoute(String? route, {required bool isTeacher}) {
  if (route == null || route.isEmpty) return false;
  if (!route.startsWith('/') || route.contains('://') || route.contains('..')) {
    return false;
  }
  const studentRoutes = <String>{
    '/student',
    '/student/attendance',
    '/student/assignments',
    '/student/results',
    '/student/exams',
    '/student/teachers',
    '/student/routine',
    '/student/materials',
    '/student/notices',
    '/student/notifications',
    '/student/profile',
    '/student/messages',
    '/student/fees',
    '/student/library',
    '/student/transport',
    '/student/requests',
  };
  const teacherRoutes = <String>{
    '/teacher',
    '/teacher/classes',
    '/teacher/routine',
    '/teacher/exams',
    '/teacher/materials',
    '/teacher/assignments',
    '/teacher/notifications',
    '/teacher/profile',
  };
  return isTeacher
      ? teacherRoutes.contains(route)
      : studentRoutes.contains(route);
}
