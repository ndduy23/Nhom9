import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/document_model.dart';
import '../repositories/document_repository.dart';
import '../repositories/local_document_storage.dart';

enum ReadStatusFilter { all, read, unread }

// States
abstract class DocumentState extends Equatable {
  const DocumentState();
  @override
  List<Object?> get props => [];
}

class DocumentInitial extends DocumentState {}

class DocumentLoading extends DocumentState {}

class DocumentLoaded extends DocumentState {
  final List<DocumentItem> documents;
  final String searchQuery;
  final ReadStatusFilter filter;
  final bool isFromCache;

  const DocumentLoaded(
    this.documents, {
    this.searchQuery = '',
    this.filter = ReadStatusFilter.all,
    this.isFromCache = false,
  });

  List<DocumentItem> get filteredDocuments {
    switch (filter) {
      case ReadStatusFilter.read:
        return documents.where((doc) => doc.isRead).toList();
      case ReadStatusFilter.unread:
        return documents.where((doc) => !doc.isRead).toList();
      case ReadStatusFilter.all:
        return documents;
    }
  }

  int get readCount => documents.where((doc) => doc.isRead).length;
  int get unreadCount => documents.where((doc) => !doc.isRead).length;

  @override
  List<Object?> get props => [documents, searchQuery, filter, isFromCache];
}

class DocumentError extends DocumentState {
  final String message;
  const DocumentError(this.message);

  @override
  List<Object?> get props => [message];
}

// Cubit
class DocumentCubit extends Cubit<DocumentState> {
  final DocumentRepository _documentRepository;
  final LocalDocumentStorage _localStorage;
  String _currentUserId = '';
  String _currentSearchQuery = '';
  ReadStatusFilter _currentFilter = ReadStatusFilter.all;

  DocumentCubit(this._documentRepository, {LocalDocumentStorage? localStorage})
    : _localStorage = localStorage ?? LocalDocumentStorage(),
      super(DocumentInitial());

  Future<void> _restoreSavedFilter() async {
    final saved = await _localStorage.loadFilterName();
    if (saved != null) {
      for (final value in ReadStatusFilter.values) {
        if (value.name == saved) {
          _currentFilter = value;
          break;
        }
      }
    }
  }

  Future<void> _persistIfUnfiltered(List<DocumentItem> documents) async {
    if (_currentUserId.isNotEmpty && _currentSearchQuery.trim().isEmpty) {
      await _localStorage.saveDocuments(_currentUserId, documents);
    }
  }

  Future<List<DocumentItem>> _applyReadOverrides(
    String userId,
    List<DocumentItem> documents,
  ) async {
    final overrides = await _localStorage.loadReadStatusOverrides(userId);
    if (overrides.isEmpty) return documents;
    return documents.map((doc) {
      final override = overrides[doc.id.toString()];
      return override != null ? doc.copyWith(isRead: override) : doc;
    }).toList();
  }

  Future<void> fetchDocuments(String userId, {String searchQuery = ''}) async {
    _currentUserId = userId;
    _currentSearchQuery = searchQuery;

    if (state is DocumentInitial) {
      await _restoreSavedFilter();
    }

    List<DocumentItem> cachedDocs = [];
    if (searchQuery.trim().isEmpty) {
      cachedDocs = await _localStorage.loadDocuments(userId);
    }

    if (cachedDocs.isNotEmpty) {
      emit(
        DocumentLoaded(
          cachedDocs,
          searchQuery: searchQuery,
          filter: _currentFilter,
          isFromCache: true,
        ),
      );
    } else {
      emit(DocumentLoading());
    }

    try {
      final remoteDocs = await _documentRepository.getDocuments(
        userId,
        searchQuery: searchQuery,
      );
      final documents = await _applyReadOverrides(userId, remoteDocs);
      await _persistIfUnfiltered(documents);
      emit(
        DocumentLoaded(
          documents,
          searchQuery: searchQuery,
          filter: _currentFilter,
        ),
      );
    } catch (e) {
      if (cachedDocs.isNotEmpty) {
        emit(
          DocumentLoaded(
            cachedDocs,
            searchQuery: searchQuery,
            filter: _currentFilter,
            isFromCache: true,
          ),
        );
      } else {
        emit(
          const DocumentError(
            'Không thể tải danh sách tài liệu. Vui lòng kiểm tra kết nối mạng và bấm Thử lại.',
          ),
        );
      }
    }
  }

  Future<void> searchDocuments(String userId, String query) async {
    _currentUserId = userId;
    _currentSearchQuery = query;
    try {
      final remoteDocs = await _documentRepository.getDocuments(
        userId,
        searchQuery: query,
      );
      final documents = await _applyReadOverrides(userId, remoteDocs);
      emit(
        DocumentLoaded(documents, searchQuery: query, filter: _currentFilter),
      );
    } catch (_) {
      emit(
        const DocumentError(
          'Không thể tìm kiếm tài liệu lúc này. Vui lòng kiểm tra mạng và thử lại.',
        ),
      );
    }
  }

  Future<void> setFilter(ReadStatusFilter filter) async {
    _currentFilter = filter;
    await _localStorage.saveFilterName(filter.name);
    if (state is DocumentLoaded) {
      final currentLoaded = state as DocumentLoaded;
      emit(
        DocumentLoaded(
          currentLoaded.documents,
          searchQuery: currentLoaded.searchQuery,
          filter: filter,
          isFromCache: currentLoaded.isFromCache,
        ),
      );
    }
  }

  Future<String?> uploadCoverImage({
    required Uint8List fileBytes,
    required String fileName,
    required String userId,
  }) async {
    try {
      return await _documentRepository.uploadCoverImage(
        fileBytes: fileBytes,
        fileName: fileName,
        userId: userId,
      );
    } catch (_) {
      emit(
        const DocumentError(
          'Không thể tải ảnh bìa lên. Vui lòng kiểm tra kết nối mạng và chọn lại ảnh.',
        ),
      );
      return null;
    }
  }

  Future<String?> uploadPdfFile({
    required Uint8List fileBytes,
    required String fileName,
    required String userId,
  }) async {
    try {
      return await _documentRepository.uploadPdfFile(
        fileBytes: fileBytes,
        fileName: fileName,
        userId: userId,
      );
    } catch (_) {
      emit(
        const DocumentError(
          'Không thể tải tệp PDF lên. Vui lòng kiểm tra dung lượng tệp, mạng và thử lại.',
        ),
      );
      return null;
    }
  }

  Future<void> addDocument({
    required String title,
    required String author,
    required String userId,
    required String pdfUrl,
    required String pdfName,
    bool isRead = false,
    String? coverUrl,
  }) async {
    _currentUserId = userId;
    try {
      final newDoc = await _documentRepository.addDocument(
        title: title,
        author: author,
        userId: userId,
        pdfUrl: pdfUrl,
        pdfName: pdfName,
        isRead: isRead,
        coverUrl: coverUrl,
      );
      if (state is DocumentLoaded) {
        final currentLoaded = state as DocumentLoaded;
        final updatedList = [...currentLoaded.documents, newDoc];
        await _persistIfUnfiltered(updatedList);
        emit(
          DocumentLoaded(
            updatedList,
            searchQuery: _currentSearchQuery,
            filter: _currentFilter,
          ),
        );
      } else {
        final updatedList = [newDoc];
        await _persistIfUnfiltered(updatedList);
        emit(
          DocumentLoaded(
            updatedList,
            searchQuery: _currentSearchQuery,
            filter: _currentFilter,
          ),
        );
      }
    } catch (_) {
      emit(
        const DocumentError(
          'Không thể thêm tài liệu mới. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
      );
    }
  }

  Future<void> updateDocument({
    required dynamic id,
    required String title,
    required String author,
    required bool isRead,
    String? coverUrl,
    String? pdfUrl,
    String? pdfName,
  }) async {
    try {
      final syncedRemote = await _documentRepository.updateDocument(
        id: id,
        title: title,
        author: author,
        isRead: isRead,
        coverUrl: coverUrl,
        pdfUrl: pdfUrl,
        pdfName: pdfName,
      );
      if (_currentUserId.isNotEmpty) {
        if (syncedRemote) {
          await _localStorage.removeReadStatusOverride(_currentUserId, id);
        } else {
          await _localStorage.saveReadStatusOverride(
            _currentUserId,
            id,
            isRead,
          );
        }
      }
      if (state is DocumentLoaded) {
        final currentLoaded = state as DocumentLoaded;
        final updatedList = currentLoaded.documents.map((doc) {
          if (doc.id == id) {
            return doc.copyWith(
              title: title,
              author: author,
              isRead: isRead,
              coverUrl: coverUrl ?? doc.coverUrl,
              pdfUrl: pdfUrl ?? doc.pdfUrl,
              pdfName: pdfName ?? doc.pdfName,
            );
          }
          return doc;
        }).toList();
        await _persistIfUnfiltered(updatedList);
        emit(
          DocumentLoaded(
            updatedList,
            searchQuery: _currentSearchQuery,
            filter: _currentFilter,
          ),
        );
      }
    } catch (_) {
      emit(
        const DocumentError(
          'Không thể lưu thay đổi tài liệu. Vui lòng kiểm tra kết nối mạng và thử lại.',
        ),
      );
    }
  }

  Future<void> toggleReadStatus(DocumentItem document) async {
    final nextReadStatus = !document.isRead;
    final previousState = state;
    List<DocumentItem>? optimisticList;
    if (previousState is DocumentLoaded) {
      optimisticList = previousState.documents.map((doc) {
        if (doc.id == document.id) {
          return doc.copyWith(isRead: nextReadStatus);
        }
        return doc;
      }).toList();
      emit(
        DocumentLoaded(
          optimisticList,
          searchQuery: _currentSearchQuery,
          filter: _currentFilter,
        ),
      );
    }

    try {
      final syncedRemote = await _documentRepository.updateReadStatus(
        id: document.id,
        isRead: nextReadStatus,
      );
      if (_currentUserId.isNotEmpty) {
        if (syncedRemote) {
          await _localStorage.removeReadStatusOverride(
            _currentUserId,
            document.id,
          );
        } else {
          await _localStorage.saveReadStatusOverride(
            _currentUserId,
            document.id,
            nextReadStatus,
          );
        }
      }
      if (optimisticList != null) {
        await _persistIfUnfiltered(optimisticList);
      }
    } catch (_) {
      if (previousState is DocumentLoaded) {
        emit(previousState);
      }
      emit(
        const DocumentError(
          'Không thể cập nhật trạng thái đọc. Vui lòng kiểm tra mạng và thử lại.',
        ),
      );
    }
  }

  Future<void> deleteDocument(dynamic id) async {
    try {
      await _documentRepository.deleteDocument(id);
      if (state is DocumentLoaded) {
        final currentLoaded = state as DocumentLoaded;
        final updatedList = currentLoaded.documents
            .where((doc) => doc.id != id)
            .toList();
        await _persistIfUnfiltered(updatedList);
        emit(
          DocumentLoaded(
            updatedList,
            searchQuery: _currentSearchQuery,
            filter: _currentFilter,
          ),
        );
      }
    } catch (_) {
      emit(
        const DocumentError(
          'Không thể xóa tài liệu lúc này. Vui lòng kiểm tra mạng và thử lại.',
        ),
      );
    }
  }
}
