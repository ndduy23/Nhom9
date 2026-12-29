import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import 'package:flutter_application_1/features/auth/cubit/auth_cubit.dart';
import 'package:flutter_application_1/features/auth/repositories/auth_repository.dart';
import 'package:flutter_application_1/features/auth/views/auth_page.dart';
import 'package:flutter_application_1/features/documents/cubit/document_cubit.dart';
import 'package:flutter_application_1/features/documents/models/document_model.dart';
import 'package:flutter_application_1/features/documents/repositories/document_repository.dart';
import 'package:flutter_application_1/features/documents/repositories/local_document_storage.dart';
import 'package:flutter_application_1/features/documents/views/document_list_page.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.fakeUser});

  final supabase.User? fakeUser;

  @override
  supabase.User? get currentUser => fakeUser;

  @override
  Stream<supabase.AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<supabase.AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    return supabase.AuthResponse(user: fakeUser);
  }

  @override
  Future<supabase.AuthResponse> signUp({
    required String email,
    required String password,
  }) async {
    return supabase.AuthResponse(user: fakeUser);
  }

  @override
  Future<void> signOut() async {}
}

class FakeDocumentRepository implements DocumentRepository {
  FakeDocumentRepository({
    List<DocumentItem>? initialDocs,
    this.shouldThrowOnFetch = false,
  }) : _docs = List.of(initialDocs ?? []);

  final List<DocumentItem> _docs;
  bool shouldThrowOnFetch;

  @override
  Future<List<DocumentItem>> getDocuments(
    String userId, {
    String searchQuery = '',
  }) async {
    if (shouldThrowOnFetch) {
      throw Exception('Mất kết nối mạng');
    }
    if (searchQuery.trim().isEmpty) {
      return List.of(_docs);
    }
    final q = searchQuery.trim().toLowerCase();
    return _docs
        .where(
          (doc) =>
              doc.title.toLowerCase().contains(q) ||
              doc.author.toLowerCase().contains(q),
        )
        .toList();
  }

  @override
  Future<DocumentItem> addDocument({
    required String title,
    required String author,
    required String userId,
    required String pdfUrl,
    required String pdfName,
    bool isRead = false,
    String? coverUrl,
  }) async {
    final doc = DocumentItem(
      id: _docs.length + 1,
      title: title,
      author: author,
      isRead: isRead,
      userId: userId,
      pdfUrl: pdfUrl,
      pdfName: pdfName,
      coverUrl: coverUrl,
    );
    _docs.add(doc);
    return doc;
  }

  @override
  Future<bool> updateDocument({
    required dynamic id,
    required String title,
    required String author,
    required bool isRead,
    String? coverUrl,
    String? pdfUrl,
    String? pdfName,
  }) async {
    final index = _docs.indexWhere((doc) => doc.id == id);
    if (index != -1) {
      _docs[index] = _docs[index].copyWith(
        title: title,
        author: author,
        isRead: isRead,
        coverUrl: coverUrl,
        pdfUrl: pdfUrl,
        pdfName: pdfName,
      );
    }
    return true;
  }

  @override
  Future<bool> updateReadStatus({
    required dynamic id,
    required bool isRead,
  }) async {
    final index = _docs.indexWhere((doc) => doc.id == id);
    if (index != -1) {
      _docs[index] = _docs[index].copyWith(isRead: isRead);
    }
    return true;
  }

  @override
  Future<void> deleteDocument(dynamic id) async {
    _docs.removeWhere((doc) => doc.id == id);
  }

  @override
  Future<String?> uploadCoverImage({
    required Uint8List fileBytes,
    required String fileName,
    required String userId,
  }) async {
    return 'https://example.com/cover.png';
  }

  @override
  Future<String> uploadPdfFile({
    required Uint8List fileBytes,
    required String fileName,
    required String userId,
  }) async {
    return 'https://example.com/sample.pdf';
  }
}

supabase.User _createTestUser() {
  return const supabase.User(
    id: 'user-1',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    email: 'reader@library.vn',
    createdAt: '2026-01-01T00:00:00Z',
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Unit Tests - DocumentItem & LocalDocumentStorage', () {
    test('DocumentItem parses JSON and defaults isRead to false', () {
      final doc = DocumentItem.fromJson({
        'id': 1,
        'title': 'Kiến trúc phần mềm',
        'author': 'Robert C. Martin',
      });

      expect(doc.id, 1);
      expect(doc.title, 'Kiến trúc phần mềm');
      expect(doc.author, 'Robert C. Martin');
      expect(doc.isRead, isFalse);

      final updated = doc.copyWith(isRead: true);
      expect(updated.isRead, isTrue);
      expect(updated.toJson(includeId: true)['is_read'], isTrue);
    });

    test(
      'LocalDocumentStorage persists documents and filter across restarts',
      () async {
        final storage = LocalDocumentStorage();
        const sampleDocs = [
          DocumentItem(
            id: 10,
            title: 'Giáo trình Flutter',
            author: 'Nguyễn Văn A',
            isRead: true,
          ),
          DocumentItem(
            id: 11,
            title: 'Cấu trúc dữ liệu',
            author: 'Trần Thị B',
            isRead: false,
          ),
        ];

        await storage.saveDocuments('user-1', sampleDocs);
        await storage.saveFilterName(ReadStatusFilter.read.name);

        final reloadedStorage = LocalDocumentStorage();
        final loadedDocs = await reloadedStorage.loadDocuments('user-1');
        final loadedFilter = await reloadedStorage.loadFilterName();

        expect(loadedDocs.length, 2);
        expect(loadedDocs.first.title, 'Giáo trình Flutter');
        expect(loadedDocs.first.isRead, isTrue);
        expect(loadedDocs.last.isRead, isFalse);
        expect(loadedFilter, 'read');
      },
    );
  });

  group('Unit Tests - DocumentCubit', () {
    test('filters documents by read status and toggles isRead', () async {
      final repo = FakeDocumentRepository(
        initialDocs: const [
          DocumentItem(
            id: 1,
            title: 'Tài liệu A',
            author: 'Tác giả 1',
            isRead: true,
          ),
          DocumentItem(
            id: 2,
            title: 'Tài liệu B',
            author: 'Tác giả 2',
            isRead: false,
          ),
        ],
      );
      final cubit = DocumentCubit(repo);

      await cubit.fetchDocuments('user-1');
      expect(cubit.state, isA<DocumentLoaded>());
      var loaded = cubit.state as DocumentLoaded;
      expect(loaded.readCount, 1);
      expect(loaded.unreadCount, 1);

      await cubit.setFilter(ReadStatusFilter.unread);
      loaded = cubit.state as DocumentLoaded;
      expect(loaded.filteredDocuments.length, 1);
      expect(loaded.filteredDocuments.first.id, 2);

      await cubit.toggleReadStatus(loaded.filteredDocuments.first);
      loaded = cubit.state as DocumentLoaded;
      expect(loaded.readCount, 2);
      expect(loaded.unreadCount, 0);
      expect(loaded.filteredDocuments, isEmpty);

      await cubit.close();
    });

    test('falls back to local cache when fetching fails offline', () async {
      final storage = LocalDocumentStorage();
      await storage.saveDocuments('user-1', const [
        DocumentItem(
          id: 99,
          title: 'Tài liệu lưu cục bộ',
          author: 'Tác giả Offline',
          isRead: true,
        ),
      ]);

      final repo = FakeDocumentRepository(shouldThrowOnFetch: true);
      final cubit = DocumentCubit(repo, localStorage: storage);

      await cubit.fetchDocuments('user-1');

      expect(cubit.state, isA<DocumentLoaded>());
      final loaded = cubit.state as DocumentLoaded;
      expect(loaded.isFromCache, isTrue);
      expect(loaded.documents.length, 1);
      expect(loaded.documents.first.title, 'Tài liệu lưu cục bộ');

      await cubit.close();
    });
  });

  group('Widget Tests - Validation & Navigation', () {
    testWidgets('AuthPage shows clear validation errors for invalid input', (
      tester,
    ) async {
      final authCubit = AuthCubit(FakeAuthRepository());

      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: authCubit,
          child: const MaterialApp(home: AuthPage()),
        ),
      );

      await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng Nhập'));
      await tester.pumpAndSettle();

      expect(find.text('Vui lòng nhập email'), findsOneWidget);
      expect(find.text('Vui lòng nhập mật khẩu'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'khong-hop-le');
      await tester.enterText(find.byType(TextFormField).last, '123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Đăng Nhập'));
      await tester.pumpAndSettle();

      expect(find.text('Email không đúng định dạng'), findsOneWidget);
      expect(find.text('Mật khẩu cần tối thiểu 6 ký tự'), findsOneWidget);

      await authCubit.close();
    });

    testWidgets(
      'DocumentListPage filters, navigates to detail, and validates add form',
      (tester) async {
        final authCubit = AuthCubit(
          FakeAuthRepository(fakeUser: _createTestUser()),
        );
        final docRepo = FakeDocumentRepository(
          initialDocs: const [
            DocumentItem(
              id: 1,
              title: 'Lập trình Dart cơ bản',
              author: 'Nguyễn Minh',
              isRead: true,
              pdfUrl: 'https://example.com/dart.pdf',
              pdfName: 'dart.pdf',
            ),
            DocumentItem(
              id: 2,
              title: 'Thiết kế hệ thống',
              author: 'Lê Hoàng',
              isRead: false,
              pdfUrl: 'https://example.com/system.pdf',
              pdfName: 'system.pdf',
            ),
          ],
        );
        final docCubit = DocumentCubit(docRepo);

        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthCubit>.value(value: authCubit),
              BlocProvider<DocumentCubit>.value(value: docCubit),
            ],
            child: const MaterialApp(home: DocumentListPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Lập trình Dart cơ bản'), findsOneWidget);
        expect(find.text('Thiết kế hệ thống'), findsOneWidget);

        // Lọc theo trạng thái Đã đọc
        await tester.tap(find.text('Đã đọc (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Lập trình Dart cơ bản'), findsOneWidget);
        expect(find.text('Thiết kế hệ thống'), findsNothing);

        // Điều hướng sang màn hình Chi Tiết Tài Liệu
        await tester.tap(find.text('Lập trình Dart cơ bản'));
        await tester.pumpAndSettle();
        expect(find.text('Chi Tiết Tài Liệu'), findsOneWidget);
        expect(find.text('Mở đọc PDF'), findsOneWidget);

        // Quay lại màn hình chính và kiểm tra xác thực form Thêm Tài Liệu
        await tester.pageBack();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Thêm Tài Liệu'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Thêm Tài Liệu'));
        await tester.pumpAndSettle();

        expect(find.text('Vui lòng nhập tên tài liệu'), findsOneWidget);
        expect(find.text('Vui lòng nhập tên tác giả'), findsOneWidget);
        expect(
          find.text('Vui lòng đính kèm file PDF cho tài liệu'),
          findsOneWidget,
        );

        await docCubit.close();
        await authCubit.close();
      },
    );

    testWidgets(
      'DocumentListPage shows friendly error state and recovers on retry',
      (tester) async {
        final authCubit = AuthCubit(
          FakeAuthRepository(fakeUser: _createTestUser()),
        );
        final docRepo = FakeDocumentRepository(
          initialDocs: const [
            DocumentItem(
              id: 5,
              title: 'Tài liệu sau khi thử lại',
              author: 'Phạm An',
              isRead: false,
            ),
          ],
          shouldThrowOnFetch: true,
        );
        final docCubit = DocumentCubit(docRepo);

        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthCubit>.value(value: authCubit),
              BlocProvider<DocumentCubit>.value(value: docCubit),
            ],
            child: const MaterialApp(home: DocumentListPage()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Không thể tải dữ liệu'), findsOneWidget);
        expect(find.text('Thử lại'), findsOneWidget);

        // Mạng khôi phục -> bấm Thử lại để tải lại dữ liệu
        docRepo.shouldThrowOnFetch = false;
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();

        expect(find.text('Tài liệu sau khi thử lại'), findsOneWidget);

        await docCubit.close();
        await authCubit.close();
      },
    );

    testWidgets(
      'Small phone screen (360x640) supports undo read toggle and PopScope unsaved guard',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final authCubit = AuthCubit(
          FakeAuthRepository(fakeUser: _createTestUser()),
        );
        final docRepo = FakeDocumentRepository(
          initialDocs: const [
            DocumentItem(
              id: 7,
              title: 'Kỹ thuật phần mềm',
              author: 'Nguyễn Bình',
              isRead: false,
            ),
          ],
        );
        final docCubit = DocumentCubit(docRepo);

        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider<AuthCubit>.value(value: authCubit),
              BlocProvider<DocumentCubit>.value(value: docCubit),
            ],
            child: const MaterialApp(home: DocumentListPage()),
          ),
        );
        await tester.pumpAndSettle();

        // Khổ nhỏ dùng NavigationBar thay vì NavigationRail
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(NavigationRail), findsNothing);

        // Chuyển trạng thái đọc kèm Hoàn tác (Khoan dung)
        await tester.tap(find.text('Chưa đọc'));
        await tester.pumpAndSettle();
        expect(find.text('Hoàn tác'), findsOneWidget);

        await tester.tap(find.text('Hoàn tác'));
        await tester.pumpAndSettle();
        expect(find.text('Chưa đọc'), findsOneWidget);

        // Kiểm tra helperText, Tiết lộ dần và PopScope bảo vệ thay đổi chưa lưu
        await tester.tap(find.text('Thêm Tài Liệu'));
        await tester.pumpAndSettle();

        expect(find.text('Bắt buộc, tối thiểu 2 ký tự'), findsNWidgets(2));
        expect(
          find.text('Tùy chọn nâng cao (Ảnh bìa, Trạng thái đọc)'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byType(TextFormField).first,
          'Bản nháp chưa lưu',
        );
        await tester.tap(find.widgetWithText(TextButton, 'Hủy'));
        await tester.pumpAndSettle();

        expect(find.text('Bỏ thay đổi chưa lưu?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Bỏ thay đổi'));
        await tester.pumpAndSettle();
        expect(find.text('Thêm tài liệu mới (Kèm PDF)'), findsNothing);

        await docCubit.close();
        await authCubit.close();
      },
    );
  });
}
