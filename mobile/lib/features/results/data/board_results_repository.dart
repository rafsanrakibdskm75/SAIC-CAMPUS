import 'package:dio/dio.dart';

import '../domain/board_result_models.dart';

abstract interface class BoardResultsRepository {
  Future<List<BoardCurriculumDto>> fetchCurriculums();

  /// Normal DB-backed lookup. Never sends `refresh=1`.
  Future<BoardResultDto> lookupBoardResult({
    required String roll,
    required String curriculum,
    required String regulation,
  });

  /// Explicit user-initiated upstream refresh (`refresh=1`).
  Future<BoardResultDto> refreshBoardResult({
    required String roll,
    required String curriculum,
    required String regulation,
  });
}

class DioBoardResultsRepository implements BoardResultsRepository {
  DioBoardResultsRepository(this._dio);

  final Dio _dio;

  @override
  Future<List<BoardCurriculumDto>> fetchCurriculums() async {
    final res = await _dio.get<Map<String, dynamic>>('/board-results/exams');
    final data = res.data?['data'];
    final rawList = data is Map<String, dynamic>
        ? (data['exams'] as List<dynamic>? ?? const <dynamic>[])
        : const <dynamic>[];
    final parsed = rawList
        .whereType<Map<String, dynamic>>()
        .map(BoardCurriculumDto.fromJson)
        .where((c) => c.id.isNotEmpty)
        .toList();
    return parsed.isNotEmpty
        ? parsed
        : BoardCurriculumCatalog.fallbackCurriculums;
  }

  @override
  Future<BoardResultDto> lookupBoardResult({
    required String roll,
    required String curriculum,
    required String regulation,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/board-results/lookup',
      queryParameters: <String, dynamic>{
        'roll': roll.trim(),
        'curriculum': BoardCurriculumCatalog.normalize(curriculum),
        'regulation': regulation.trim(),
      },
    );
    final data = res.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw const FormatException('Empty board result response.');
    }
    return BoardResultDto.fromJson(data);
  }

  @override
  Future<BoardResultDto> refreshBoardResult({
    required String roll,
    required String curriculum,
    required String regulation,
  }) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/board-results/lookup',
      queryParameters: <String, dynamic>{
        'roll': roll.trim(),
        'curriculum': BoardCurriculumCatalog.normalize(curriculum),
        'regulation': regulation.trim(),
        'refresh': '1',
      },
    );
    final data = res.data?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw const FormatException('Empty board result refresh response.');
    }
    return BoardResultDto.fromJson(data);
  }
}
