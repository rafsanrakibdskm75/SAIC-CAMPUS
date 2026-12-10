import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';

class MessageContactDto {
  const MessageContactDto({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.role,
    required this.uniqueId,
    required this.subtitle,
    required this.unreadCount,
  });

  final String userId;
  final String fullName;
  final String email;
  final String role;
  final String uniqueId;
  final String subtitle;
  final int unreadCount;

  factory MessageContactDto.fromJson(Map<String, dynamic> json) {
    return MessageContactDto(
      userId: (json['userId'] ?? '') as String,
      fullName: (json['fullName'] ?? '') as String,
      email: (json['email'] ?? '') as String,
      role: (json['role'] ?? '') as String,
      uniqueId: (json['uniqueId'] ?? '') as String,
      subtitle: (json['subtitle'] ?? '') as String,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class CampusMessageDto {
  const CampusMessageDto({
    required this.id,
    required this.senderUserId,
    required this.recipientUserId,
    required this.isMine,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String senderUserId;
  final String recipientUserId;
  final bool isMine;
  final String body;
  final String createdAt;

  factory CampusMessageDto.fromJson(Map<String, dynamic> json) {
    return CampusMessageDto(
      id: (json['id'] ?? '') as String,
      senderUserId: (json['senderUserId'] ?? '') as String,
      recipientUserId: (json['recipientUserId'] ?? '') as String,
      isMine: json['isMine'] == true,
      body: (json['body'] ?? '') as String,
      createdAt: (json['createdAt'] ?? '') as String,
    );
  }
}

class MessagesRepository {
  MessagesRepository(this._dio);

  final Dio _dio;

  Future<List<MessageContactDto>> fetchContacts({String query = ''}) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/messages/contacts',
      queryParameters: query.trim().isNotEmpty ? {'q': query.trim()} : null,
    );
    final raw =
        (res.data?['data']?['contacts'] as List<dynamic>?) ?? const <dynamic>[];
    return raw
        .map((e) => MessageContactDto.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<CampusMessageDto>> fetchThread(String peerUserId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/messages/thread/$peerUserId',
    );
    final raw =
        (res.data?['data']?['messages'] as List<dynamic>?) ?? const <dynamic>[];
    return raw
        .map((e) => CampusMessageDto.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<CampusMessageDto> sendMessage({
    required String recipientUserId,
    required String body,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/messages/send',
      data: <String, dynamic>{
        'recipientUserId': recipientUserId,
        'body': body.trim(),
      },
    );
    final data = res.data?['data'] as Map<String, dynamic>;
    return CampusMessageDto.fromJson(data);
  }
}

final messagesRepositoryProvider = Provider<MessagesRepository>((ref) {
  return MessagesRepository(ref.watch(dioProvider));
});
