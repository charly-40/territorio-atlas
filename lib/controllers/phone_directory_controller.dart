import 'dart:io';

import 'package:flutter/material.dart';

import '../services/phone_directory_service.dart';

class PhoneDirectoryController extends ChangeNotifier {
  final PhoneDirectoryService _service;

  PhoneDirectoryController({PhoneDirectoryService? service})
    : _service = service ?? PhoneDirectoryService();

  bool loading = true;
  bool exporting = false;
  String query = '';
  List<PhoneDirectoryEntry> entries = [];

  List<PhoneDirectoryEntry> get visibleEntries {
    return _service.searchEntries(entries, query);
  }

  Future<void> load() async {
    loading = true;
    notifyListeners();

    entries = await _service.getDirectoryEntries();
    loading = false;
    notifyListeners();
  }

  Future<PhoneDirectoryEditResult> saveClient(
    PhoneDirectoryEditInput input,
  ) async {
    final result = await _service.updateDirectoryClient(input);
    entries = await _service.getDirectoryEntries();
    notifyListeners();
    return result;
  }

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  Future<File> export(PhoneDirectoryExportFormat format) async {
    exporting = true;
    notifyListeners();

    try {
      return await _service.exportDirectory(format);
    } finally {
      exporting = false;
      notifyListeners();
    }
  }
}
