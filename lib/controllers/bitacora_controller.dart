import 'package:flutter/material.dart';
import '../db/change_log_repository.dart';

enum BitacoraScope { daily, weekly }

class BitacoraController extends ChangeNotifier {
  final ChangeLogRepository _repo;

  bool loading = true;
  BitacoraScope selectedScope = BitacoraScope.daily;
  String periodLabel = '';
  List<Map<String, dynamic>> clientes = [];
  Map<String, int> stats = {
    'created': 0,
    'moved': 0,
    'edited': 0,
    'deleted': 0,
  };

  BitacoraController({ChangeLogRepository? repository})
    : _repo = repository ?? ChangeLogRepository();

  Future<void> loadChanges([BitacoraScope scope = BitacoraScope.daily]) async {
    selectedScope = scope;
    loading = true;
    notifyListeners();

    await _repo.cleanOldLogs();

    if (scope == BitacoraScope.daily) {
      final today = DateTime.now();
      final dateKey = _formatDate(today);
      clientes = await _repo.getDailyLogs(today);
      stats = await _repo.getTodayStats(dateKey);
      periodLabel = dateKey;
    } else {
      final weekRange = await _repo.getWeekRange();
      clientes = await _repo.getWeeklyLogs();
      stats = await _repo.getWeekStats(weekRange['start']!, weekRange['end']!);
      periodLabel = '${weekRange['start']} - ${weekRange['end']}';
    }

    loading = false;
    notifyListeners();
  }

  Future<String> buildShareText() async {
    String? start;
    String? end;

    if (selectedScope == BitacoraScope.weekly) {
      final range = await _repo.getWeekRange();
      start = range['start'];
      end = range['end'];
    }

    return await _repo.generatePlainTextReport(
      clientes,
      weekly: selectedScope == BitacoraScope.weekly,
      start: start,
      end: end,
    );
  }

  Future<List<Map<String, dynamic>>> buildExportRows() async {
    if (selectedScope == BitacoraScope.weekly) {
      final range = await _repo.getWeekRange();
      return await _repo.getWeekChanges(range['start']!, range['end']!);
    }

    final date = periodLabel.isNotEmpty
        ? periodLabel
        : _formatDate(DateTime.now());
    return await _repo.getTodayChanges(date);
  }

  String _formatDate(DateTime date) {
    return date.toIso8601String().substring(0, 10);
  }

  String get title {
    return selectedScope == BitacoraScope.weekly
        ? 'Bitácora semanal'
        : 'Bitácora diaria';
  }

  String get subtitle {
    if (selectedScope == BitacoraScope.weekly && periodLabel.isNotEmpty) {
      return periodLabel;
    }
    return periodLabel.isNotEmpty ? periodLabel : 'Hoy';
  }
}
