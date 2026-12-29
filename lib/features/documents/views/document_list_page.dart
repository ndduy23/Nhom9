import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../auth/cubit/auth_cubit.dart';
import '../cubit/document_cubit.dart';
import '../models/document_model.dart';
import 'document_detail_page.dart';
import 'pdf_reader_page.dart';

class DocumentListPage extends StatefulWidget {
  const DocumentListPage({super.key});

  @override
  State<DocumentListPage> createState() => _DocumentListPageState();
}

class _DocumentListPageState extends State<DocumentListPage> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  int _selectedNavIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadDocuments() {
    final authState = context.read<AuthCubit>().state;
    if (authState is Authenticated) {
      context.read<DocumentCubit>().fetchDocuments(
        authState.user.id,
        searchQuery: _searchController.text,
      );
    }
  }

  void _onSearchChanged(String query) {
    final authState = context.read<AuthCubit>().state;
    if (authState is Authenticated) {
      context.read<DocumentCubit>().searchDocuments(authState.user.id, query);
    }
  }

  void _showDocumentDialog({DocumentItem? document}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _DocumentFormDialog(document: document),
    );
  }

  void _openDetail(DocumentItem document) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DocumentDetailPage(
          document: document,
          onEdit: () => _showDocumentDialog(document: document),
          onDelete: () => _confirmDelete(document),
        ),
      ),
    );
  }

  void _openReader(DocumentItem document) {
    if (document.pdfUrl == null || document.pdfUrl!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tài liệu này chưa có file PDF để đọc!')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PdfReaderPage(
          title: document.title,
          pdfUrl: document.pdfUrl!,
          initialIsRead: document.isRead,
          onToggleReadStatus: () async {
            await context.read<DocumentCubit>().toggleReadStatus(document);
          },
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(DocumentItem document) async {
    final colorScheme = Theme.of(context).colorScheme;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa tài liệu'),
        content: Text(
          'Bạn có chắc chắn muốn xóa tài liệu "${document.title}"? Hành động này không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await context.read<DocumentCubit>().deleteDocument(document.id);
      return true;
    }
    return false;
  }

  Future<void> _toggleReadWithUndo(DocumentItem document) async {
    final cubit = context.read<DocumentCubit>();
    final nextRead = !document.isRead;
    await cubit.toggleReadStatus(document);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          nextRead
              ? 'Đã đánh dấu "${document.title}" là Đã đọc'
              : 'Đã chuyển "${document.title}" về Chưa đọc',
        ),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () {
            cubit.toggleReadStatus(document.copyWith(isRead: nextRead));
          },
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất'),
        content: const Text('Bạn có chắc muốn đăng xuất khỏi tài khoản?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      context.read<AuthCubit>().signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthCubit>().state;
    final userEmail = (authState is Authenticated)
        ? authState.user.email ?? 'Người dùng'
        : 'Người dùng';
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isMobile = screenWidth < 600;
    final isExtendedRail = screenWidth >= 1000;

    final bodyContent = _selectedNavIndex == 0
        ? _buildDocumentsBody()
        : _buildAccountBody(userEmail);

    return Scaffold(
      appBar: AppBar(
        title: _isSearching && _selectedNavIndex == 0
            ? TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: _onSearchChanged,
                decoration: const InputDecoration(
                  hintText: 'Tìm kiếm theo tên tài liệu hoặc tác giả...',
                  border: InputBorder.none,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedNavIndex == 0 ? 'Thư Viện Tài Liệu' : 'Tài Khoản',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    userEmail,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
        actions: [
          if (_selectedNavIndex == 0)
            IconButton(
              icon: Icon(_isSearching ? Icons.close : Icons.search),
              tooltip: _isSearching ? 'Đóng tìm kiếm' : 'Tìm kiếm',
              onPressed: () {
                setState(() {
                  if (_isSearching) {
                    _isSearching = false;
                    _searchController.clear();
                    _loadDocuments();
                  } else {
                    _isSearching = true;
                  }
                });
              },
            ),
          if (!_isSearching) ...[
            if (_selectedNavIndex == 0)
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Tải lại',
                onPressed: _loadDocuments,
              ),
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Đăng xuất',
              onPressed: _signOut,
            ),
          ],
        ],
      ),
      body: isMobile
          ? bodyContent
          : Row(
              children: [
                NavigationRail(
                  selectedIndex: _selectedNavIndex,
                  extended: isExtendedRail,
                  onDestinationSelected: (index) {
                    setState(() {
                      _selectedNavIndex = index;
                      if (index != 0) _isSearching = false;
                    });
                  },
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.folder_copy_outlined),
                      selectedIcon: Icon(Icons.folder_copy),
                      label: Text('Thư viện'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.person_outline),
                      selectedIcon: Icon(Icons.person),
                      label: Text('Tài khoản'),
                    ),
                  ],
                ),
                const VerticalDivider(thickness: 1, width: 1),
                Expanded(child: bodyContent),
              ],
            ),
      bottomNavigationBar: isMobile
          ? NavigationBar(
              selectedIndex: _selectedNavIndex,
              onDestinationSelected: (index) {
                setState(() {
                  _selectedNavIndex = index;
                  if (index != 0) _isSearching = false;
                });
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.folder_copy_outlined),
                  selectedIcon: Icon(Icons.folder_copy),
                  label: 'Thư viện',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Tài khoản',
                ),
              ],
            )
          : null,
      floatingActionButton: _selectedNavIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => _showDocumentDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Thêm Tài Liệu'),
            )
          : null,
    );
  }

  Widget _buildFilterBar(DocumentLoaded state) {
    final cubit = context.read<DocumentCubit>();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Row(
        children: [
          ChoiceChip(
            label: Text('Tất cả (${state.documents.length})'),
            selected: state.filter == ReadStatusFilter.all,
            onSelected: (_) => cubit.setFilter(ReadStatusFilter.all),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            avatar: Icon(
              Icons.check_circle,
              size: 16,
              color: state.filter == ReadStatusFilter.read
                  ? Theme.of(context).colorScheme.onSecondaryContainer
                  : Colors.green,
            ),
            label: Text('Đã đọc (${state.readCount})'),
            selected: state.filter == ReadStatusFilter.read,
            onSelected: (_) => cubit.setFilter(ReadStatusFilter.read),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            avatar: Icon(
              Icons.radio_button_unchecked,
              size: 16,
              color: state.filter == ReadStatusFilter.unread
                  ? Theme.of(context).colorScheme.onSecondaryContainer
                  : Colors.orange,
            ),
            label: Text('Chưa đọc (${state.unreadCount})'),
            selected: state.filter == ReadStatusFilter.unread,
            onSelected: (_) => cubit.setFilter(ReadStatusFilter.unread),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentsBody() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return BlocConsumer<DocumentCubit, DocumentState>(
      listener: (context, state) {
        if (state is DocumentError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.message),
              backgroundColor: colorScheme.error,
            ),
          );
        }
      },
      builder: (context, state) {
        if (state is DocumentLoading) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  'Đang tải danh sách tài liệu...',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          );
        }

        if (state is DocumentError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.cloud_off_outlined,
                      size: 64,
                      color: colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Không thể tải dữ liệu',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      state.message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(140, 48),
                      ),
                      onPressed: _loadDocuments,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (state is DocumentLoaded) {
          final documents = state.filteredDocuments;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildFilterBar(state),
              Expanded(
                child: documents.isEmpty
                    ? RefreshIndicator(
                        onRefresh: () async => _loadDocuments(),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 100),
                            Center(
                              child: Column(
                                children: [
                                  Icon(
                                    _searchController.text.isNotEmpty
                                        ? Icons.search_off
                                        : Icons.description_outlined,
                                    size: 64,
                                    color: Colors.grey,
                                  ),
                                  const SizedBox(height: 12),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                    ),
                                    child: Text(
                                      _emptyStateMessage(state),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (_searchController.text.isEmpty &&
                                      state.filter == ReadStatusFilter.all)
                                    const Text(
                                      'Bấm nút "Thêm Tài Liệu" bên dưới để tải lên tài liệu kèm file PDF!',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 13,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () async => _loadDocuments(),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            if (width < 600) {
                              return ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  8,
                                  12,
                                  80,
                                ),
                                itemCount: documents.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) =>
                                    _buildDocumentListCard(
                                      documents[index],
                                      index,
                                    ),
                              );
                            }

                            final crossAxisCount = width >= 1200
                                ? 5
                                : width >= 900
                                ? 4
                                : 3;

                            return GridView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                80,
                              ),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: crossAxisCount,
                                    crossAxisSpacing: 14,
                                    mainAxisSpacing: 14,
                                    childAspectRatio: 0.65,
                                  ),
                              itemCount: documents.length,
                              itemBuilder: (context, index) =>
                                  _buildDocumentGridCard(
                                    documents[index],
                                    index,
                                  ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  String _emptyStateMessage(DocumentLoaded state) {
    if (_searchController.text.isNotEmpty) {
      return 'Không tìm thấy tài liệu phù hợp với từ khóa "${_searchController.text}"';
    }
    switch (state.filter) {
      case ReadStatusFilter.read:
        return 'Chưa có tài liệu nào được đánh dấu đã đọc.';
      case ReadStatusFilter.unread:
        return 'Tuyệt vời! Bạn đã đọc hết tất cả tài liệu.';
      case ReadStatusFilter.all:
        return 'Thư viện của bạn chưa có tài liệu nào.';
    }
  }

  Widget _buildAccountBody(String userEmail) {
    final docState = context.watch<DocumentCubit>().state;
    final totalDocs = docState is DocumentLoaded
        ? docState.documents.length
        : 0;
    final readDocs = docState is DocumentLoaded ? docState.readCount : 0;
    final unreadDocs = docState is DocumentLoaded ? docState.unreadCount : 0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          margin: const EdgeInsets.all(20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircleAvatar(
                  radius: 36,
                  child: Icon(Icons.person, size: 36),
                ),
                const SizedBox(height: 16),
                Text(
                  userEmail,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _statTile(
                        label: 'Tổng tài liệu',
                        value: '$totalDocs',
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _statTile(
                        label: 'Đã đọc',
                        value: '$readDocs',
                        color: Colors.green,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _statTile(
                        label: 'Chưa đọc',
                        value: '$unreadDocs',
                        color: Colors.orange,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _signOut,
                    icon: const Icon(Icons.logout),
                    label: const Text('Đăng xuất'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statTile({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: Colors.black54),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildReadStatusChip(DocumentItem document) {
    final isRead = document.isRead;
    return InkWell(
      onTap: () => _toggleReadWithUndo(document),
      borderRadius: BorderRadius.circular(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(
          widthFactor: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isRead ? Colors.green.shade50 : Colors.orange.shade50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isRead ? Colors.green.shade300 : Colors.orange.shade300,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isRead ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 15,
                  color: isRead
                      ? Colors.green.shade700
                      : Colors.orange.shade800,
                ),
                const SizedBox(width: 4),
                Text(
                  isRead ? 'Đã đọc' : 'Chưa đọc',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isRead
                        ? Colors.green.shade800
                        : Colors.orange.shade900,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDocumentListCard(DocumentItem document, int index) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(document),
        child: Padding(
          padding: const EdgeInsets.all(10.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Ảnh bìa tài liệu
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 60,
                  height: 85,
                  child:
                      document.coverUrl != null && document.coverUrl!.isNotEmpty
                      ? Image.network(
                          document.coverUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (ctx, err, stack) =>
                              _defaultCover(index),
                        )
                      : _defaultCover(index),
                ),
              ),
              const SizedBox(width: 12),
              // Thông tin tài liệu
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tác giả: ${document.author.isNotEmpty ? document.author : "Chưa rõ"}',
                      style: TextStyle(color: Colors.grey[600], fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _buildReadStatusChip(document),
                        if (document.pdfUrl != null &&
                            document.pdfUrl!.isNotEmpty)
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                            ),
                            onPressed: () => _openReader(document),
                            icon: const Icon(Icons.article_outlined, size: 16),
                            label: const Text(
                              'Đọc tài liệu',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              // Hành động Sửa / Xóa tách khoảng tránh chạm nhầm
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.edit_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    tooltip: 'Sửa tài liệu',
                    onPressed: () => _showDocumentDialog(document: document),
                  ),
                  const SizedBox(height: 12),
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    tooltip: 'Xóa tài liệu',
                    onPressed: () => _confirmDelete(document),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDocumentGridCard(DocumentItem document, int index) {
    final hasPdf = document.pdfUrl != null && document.pdfUrl!.isNotEmpty;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _openDetail(document),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  (document.coverUrl != null && document.coverUrl!.isNotEmpty)
                      ? Image.network(
                          document.coverUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _defaultCover(index),
                        )
                      : _defaultCover(index),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: InkWell(
                      onTap: () => _toggleReadWithUndo(document),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: document.isRead
                              ? Colors.green.shade700.withValues(alpha: 0.9)
                              : Colors.orange.shade800.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              document.isRead
                                  ? Icons.check_circle
                                  : Icons.schedule,
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              document.isRead ? 'Đã đọc' : 'Chưa đọc',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (hasPdf)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.picture_as_pdf,
                              size: 12,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'PDF',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          InkWell(
            onTap: () => _openDetail(document),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    document.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    document.author.isNotEmpty
                        ? document.author
                        : 'Chưa rõ tác giả',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(
                    document.isRead
                        ? Icons.check_circle
                        : Icons.check_circle_outline,
                    size: 18,
                    color: document.isRead ? Colors.green : Colors.orange,
                  ),
                  tooltip: document.isRead
                      ? 'Đánh dấu chưa đọc'
                      : 'Đánh dấu đã đọc',
                  onPressed: () => _toggleReadWithUndo(document),
                ),
                IconButton(
                  icon: Icon(
                    Icons.article_outlined,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  tooltip: 'Đọc tài liệu',
                  onPressed: () => _openReader(document),
                ),
                IconButton(
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                  tooltip: 'Sửa',
                  onPressed: () => _showDocumentDialog(document: document),
                ),
                const Spacer(),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  tooltip: 'Xóa',
                  onPressed: () => _confirmDelete(document),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _defaultCover(int index) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Container(
      color: primaryColor.withValues(alpha: 0.08),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.description_outlined, color: primaryColor, size: 28),
            Text(
              '#${index + 1}',
              style: TextStyle(
                color: primaryColor,
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog Thêm / Sửa Tài Liệu (Bắt buộc kèm theo file PDF khi thêm mới)
class _DocumentFormDialog extends StatefulWidget {
  final DocumentItem? document;
  const _DocumentFormDialog({this.document});

  @override
  State<_DocumentFormDialog> createState() => _DocumentFormDialogState();
}

class _DocumentFormDialogState extends State<_DocumentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _authorController;
  late bool _isRead;

  Uint8List? _selectedCoverBytes;
  String? _selectedCoverName;
  String? _existingCoverUrl;

  Uint8List? _selectedPdfBytes;
  String? _selectedPdfName;
  String? _existingPdfUrl;
  String? _pdfError;

  bool _isUploading = false;
  String _uploadStatus = '';

  bool get _hasUnsavedChanges {
    final initialTitle = widget.document?.title ?? '';
    final initialAuthor = widget.document?.author ?? '';
    final initialIsRead = widget.document?.isRead ?? false;
    return _titleController.text.trim() != initialTitle ||
        _authorController.text.trim() != initialAuthor ||
        _isRead != initialIsRead ||
        _selectedCoverBytes != null ||
        _selectedPdfBytes != null;
  }

  Future<void> _handleCancel() async {
    if (_isUploading) return;
    if (!_hasUnsavedChanges) {
      Navigator.pop(context);
      return;
    }

    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bỏ thay đổi chưa lưu?'),
        content: const Text(
          'Thông tin bạn vừa nhập chưa được lưu. Bạn có muốn thoát và hủy bỏ thay đổi này không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tiếp tục sửa'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bỏ thay đổi'),
          ),
        ],
      ),
    );

    if (discard == true && mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.document?.title ?? '',
    );
    _authorController = TextEditingController(
      text: widget.document?.author ?? '',
    );
    _isRead = widget.document?.isRead ?? false;
    _existingCoverUrl = widget.document?.coverUrl;
    _existingPdfUrl = widget.document?.pdfUrl;
    _selectedPdfName = widget.document?.pdfName;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _pickCoverImage() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );

    if (pickedFile != null) {
      final bytes = await pickedFile.readAsBytes();
      setState(() {
        _selectedCoverBytes = bytes;
        _selectedCoverName = pickedFile.name;
      });
    }
  }

  Future<void> _pickPdfFile() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (files.isNotEmpty) {
      final file = files.first;
      final bytes = await file.xFile.readAsBytes();
      setState(() {
        _selectedPdfBytes = bytes;
        _selectedPdfName = file.name;
        _pdfError = null;
      });
    }
  }

  Future<void> _onSave() async {
    final isEditing = widget.document != null;
    final isFormValid = _formKey.currentState?.validate() ?? false;
    final hasPdfError = !isEditing && _selectedPdfBytes == null;

    setState(() {
      _pdfError = hasPdfError
          ? 'Vui lòng đính kèm file PDF cho tài liệu'
          : null;
    });

    if (!isFormValid || hasPdfError) {
      return;
    }

    final title = _titleController.text.trim();
    final author = _authorController.text.trim();

    setState(() {
      _isUploading = true;
      _uploadStatus = 'Đang xử lý...';
    });

    final authState = context.read<AuthCubit>().state;
    if (authState is! Authenticated) return;
    final userId = authState.user.id;
    final documentCubit = context.read<DocumentCubit>();

    String? coverUrl = _existingCoverUrl;
    String? pdfUrl = _existingPdfUrl;
    String? pdfName = _selectedPdfName;

    if (_selectedCoverBytes != null && _selectedCoverName != null) {
      setState(() => _uploadStatus = 'Đang tải lên ảnh bìa...');
      coverUrl = await documentCubit.uploadCoverImage(
        fileBytes: _selectedCoverBytes!,
        fileName: _selectedCoverName!,
        userId: userId,
      );
    }

    if (_selectedPdfBytes != null && _selectedPdfName != null) {
      setState(() => _uploadStatus = 'Đang tải lên file PDF...');
      pdfUrl = await documentCubit.uploadPdfFile(
        fileBytes: _selectedPdfBytes!,
        fileName: _selectedPdfName!,
        userId: userId,
      );
    }

    if (isEditing) {
      await documentCubit.updateDocument(
        id: widget.document!.id,
        title: title,
        author: author,
        isRead: _isRead,
        coverUrl: coverUrl,
        pdfUrl: pdfUrl,
        pdfName: pdfName,
      );
    } else {
      if (pdfUrl == null) {
        setState(() => _isUploading = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Tải file PDF lên thất bại. Vui lòng thử lại!'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      await documentCubit.addDocument(
        title: title,
        author: author,
        isRead: _isRead,
        userId: userId,
        pdfUrl: pdfUrl,
        pdfName: pdfName ?? 'document.pdf',
        coverUrl: coverUrl,
      );
    }

    if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.document != null;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleCancel();
        }
      },
      child: AlertDialog(
        title: Text(
          isEditing ? 'Sửa thông tin tài liệu' : 'Thêm tài liệu mới (Kèm PDF)',
        ),
        content: SingleChildScrollView(
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _titleController,
                  enabled: !_isUploading,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Tên tài liệu (*)',
                    helperText: 'Bắt buộc, tối thiểu 2 ký tự',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) {
                      return 'Vui lòng nhập tên tài liệu';
                    }
                    if (text.length < 2) {
                      return 'Tên tài liệu cần ít nhất 2 ký tự';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _authorController,
                  enabled: !_isUploading,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Tác giả (*)',
                    helperText: 'Bắt buộc, tối thiểu 2 ký tự',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.isEmpty) {
                      return 'Vui lòng nhập tên tác giả';
                    }
                    if (text.length < 2) {
                      return 'Tên tác giả cần ít nhất 2 ký tự';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  'File PDF Tài liệu (*):',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: _isUploading ? null : _pickPdfFile,
                  borderRadius: BorderRadius.circular(8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _selectedPdfName != null
                            ? Colors.red.shade50
                            : colorScheme.surfaceContainerHighest.withValues(
                                alpha: 0.45,
                              ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _pdfError != null
                              ? colorScheme.error
                              : _selectedPdfName != null
                              ? Colors.red.shade300
                              : colorScheme.outline,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.picture_as_pdf,
                            color: _selectedPdfName != null
                                ? Colors.red
                                : colorScheme.onSurfaceVariant,
                            size: 24,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedPdfName ??
                                  'Bấm để chọn file .pdf từ máy...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: _selectedPdfName != null
                                    ? Colors.red.shade900
                                    : colorScheme.onSurfaceVariant,
                                fontWeight: _selectedPdfName != null
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          Icon(
                            _selectedPdfName != null
                                ? Icons.check_circle
                                : Icons.upload_file,
                            color: _selectedPdfName != null
                                ? Colors.green
                                : colorScheme.onSurfaceVariant,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _pdfError ?? 'Chỉ chọn tệp định dạng .pdf',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _pdfError != null
                        ? colorScheme.error
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                // Tiết lộ dần (Progressive Disclosure): thu gọn các trường nâng cao
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 8, bottom: 4),
                  initiallyExpanded: isEditing,
                  title: Text(
                    'Tùy chọn nâng cao (Ảnh bìa, Trạng thái đọc)',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  children: [
                    Center(
                      child: GestureDetector(
                        onTap: _isUploading ? null : _pickCoverImage,
                        child: Container(
                          width: 90,
                          height: 120,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colorScheme.outlineVariant,
                              width: 1.5,
                            ),
                          ),
                          child: _selectedCoverBytes != null
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.memory(
                                    _selectedCoverBytes!,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : (_existingCoverUrl != null &&
                                    _existingCoverUrl!.isNotEmpty)
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(
                                    _existingCoverUrl!,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.add_photo_alternate_outlined,
                                      size: 32,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Ảnh bìa',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Trạng thái đã đọc'),
                      subtitle: Text(
                        _isRead
                            ? 'Đã đọc xong tài liệu này'
                            : 'Chưa đọc tài liệu này',
                      ),
                      value: _isRead,
                      onChanged: _isUploading
                          ? null
                          : (value) {
                              setState(() => _isRead = value);
                            },
                    ),
                  ],
                ),
                if (_isUploading) ...[
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _uploadStatus,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _isUploading ? null : _handleCancel,
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _isUploading ? null : _onSave,
            child: _isUploading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(isEditing ? 'Lưu' : 'Thêm Tài Liệu'),
          ),
        ],
      ),
    );
  }
}
