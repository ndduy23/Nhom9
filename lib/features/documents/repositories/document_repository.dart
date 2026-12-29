import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/supabase_config.dart';
import '../models/document_model.dart';

class DocumentRepository {
  static const String _tableName = 'books';
  static const String _coverBucket = 'book-covers';
  static const String _pdfBucket = 'book-pdfs';

  final SupabaseClient _client;

  DocumentRepository({SupabaseClient? client})
    : _client = client ?? SupabaseConfig.client;

  Future<List<DocumentItem>> getDocuments(
    String userId, {
    String searchQuery = '',
  }) async {
    var query = _client.from(_tableName).select().eq('user_id', userId);

    if (searchQuery.trim().isNotEmpty) {
      final term = searchQuery.trim();
      query = query.or('title.ilike.%$term%,author.ilike.%$term%');
    }

    final response = await query.order('id', ascending: true);
    return (response as List)
        .map((json) => DocumentItem.fromJson(json))
        .toList();
  }

  // Upload ảnh bìa tài liệu
  Future<String?> uploadCoverImage({
    required Uint8List fileBytes,
    required String fileName,
    required String userId,
  }) async {
    final fileExt = fileName.split('.').last.toLowerCase();
    final filePath =
        '$userId/${DateTime.now().millisecondsSinceEpoch}.$fileExt';

    await _client.storage
        .from(_coverBucket)
        .uploadBinary(
          filePath,
          fileBytes,
          fileOptions: FileOptions(contentType: 'image/$fileExt', upsert: true),
        );

    return _client.storage.from(_coverBucket).getPublicUrl(filePath);
  }

  // Upload file PDF tài liệu
  Future<String> uploadPdfFile({
    required Uint8List fileBytes,
    required String fileName,
    required String userId,
  }) async {
    final cleanFileName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final filePath =
        '$userId/${DateTime.now().millisecondsSinceEpoch}_$cleanFileName';

    await _client.storage
        .from(_pdfBucket)
        .uploadBinary(
          filePath,
          fileBytes,
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: true,
          ),
        );

    return _client.storage.from(_pdfBucket).getPublicUrl(filePath);
  }

  bool _isMissingIsReadColumn(PostgrestException e) {
    return e.code == 'PGRST204' && e.message.contains('is_read');
  }

  Future<DocumentItem> addDocument({
    required String title,
    required String author,
    required String userId,
    required String pdfUrl,
    required String pdfName,
    bool isRead = false,
    String? coverUrl,
  }) async {
    final Map<String, dynamic> data = {
      'title': title,
      'author': author,
      'is_read': isRead,
      'user_id': userId,
      'pdf_url': pdfUrl,
      'pdf_name': pdfName,
    };
    if (coverUrl != null && coverUrl.isNotEmpty) {
      data['cover_url'] = coverUrl;
    }

    try {
      final response = await _client
          .from(_tableName)
          .insert(data)
          .select()
          .single();
      return DocumentItem.fromJson(response);
    } on PostgrestException catch (e) {
      if (!_isMissingIsReadColumn(e)) rethrow;
      data.remove('is_read');
      final response = await _client
          .from(_tableName)
          .insert(data)
          .select()
          .single();
      return DocumentItem.fromJson(response).copyWith(isRead: isRead);
    }
  }

  Future<bool> updateDocument({
    required dynamic id,
    required String title,
    required String author,
    required bool isRead,
    String? coverUrl,
    String? pdfUrl,
    String? pdfName,
  }) async {
    final Map<String, dynamic> data = {
      'title': title,
      'author': author,
      'is_read': isRead,
    };
    if (coverUrl != null) {
      data['cover_url'] = coverUrl;
    }
    if (pdfUrl != null) {
      data['pdf_url'] = pdfUrl;
    }
    if (pdfName != null) {
      data['pdf_name'] = pdfName;
    }

    try {
      await _client.from(_tableName).update(data).eq('id', id);
      return true;
    } on PostgrestException catch (e) {
      if (!_isMissingIsReadColumn(e)) rethrow;
      data.remove('is_read');
      await _client.from(_tableName).update(data).eq('id', id);
      return false;
    }
  }

  Future<bool> updateReadStatus({
    required dynamic id,
    required bool isRead,
  }) async {
    try {
      await _client.from(_tableName).update({'is_read': isRead}).eq('id', id);
      return true;
    } on PostgrestException catch (e) {
      if (!_isMissingIsReadColumn(e)) rethrow;
      return false;
    }
  }

  Future<void> deleteDocument(dynamic id) async {
    await _client.from(_tableName).delete().eq('id', id);
  }
}
