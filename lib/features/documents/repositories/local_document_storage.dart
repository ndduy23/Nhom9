import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/document_model.dart';

class LocalDocumentStorage {
  static const String _docsPrefix = 'cached_documents_';
  static const String _readOverridesPrefix = 'read_status_overrides_';
  static const String _filterKey = 'document_read_filter';

  Future<void> saveDocuments(
    String userId,
    List<DocumentItem> documents,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      documents.map((doc) => doc.toJson(includeId: true)).toList(),
    );
    await prefs.setString('$_docsPrefix$userId', encoded);
  }

  Future<List<DocumentItem>> loadDocuments(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_docsPrefix$userId');
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(DocumentItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveFilterName(String filterName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_filterKey, filterName);
  }

  Future<String?> loadFilterName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_filterKey);
  }

  Future<void> clearDocuments(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_docsPrefix$userId');
  }

  Future<void> saveReadStatusOverride(
    String userId,
    dynamic docId,
    bool isRead,
  ) async {
    final overrides = await loadReadStatusOverrides(userId);
    overrides[docId.toString()] = isRead;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_readOverridesPrefix$userId',
      jsonEncode(overrides),
    );
  }

  Future<void> removeReadStatusOverride(String userId, dynamic docId) async {
    final overrides = await loadReadStatusOverrides(userId);
    if (overrides.remove(docId.toString()) != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        '$_readOverridesPrefix$userId',
        jsonEncode(overrides),
      );
    }
  }

  Future<Map<String, bool>> loadReadStatusOverrides(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_readOverridesPrefix$userId');
    if (raw == null || raw.isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((key, value) => MapEntry(key, value == true));
    } catch (_) {
      return {};
    }
  }
}
