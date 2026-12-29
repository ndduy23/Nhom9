import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:url_launcher/url_launcher.dart';

class PdfReaderPage extends StatefulWidget {
  final String title;
  final String pdfUrl;
  final bool initialIsRead;
  final Future<void> Function()? onToggleReadStatus;

  const PdfReaderPage({
    super.key,
    required this.title,
    required this.pdfUrl,
    this.initialIsRead = false,
    this.onToggleReadStatus,
  });

  @override
  State<PdfReaderPage> createState() => _PdfReaderPageState();
}

class _PdfReaderPageState extends State<PdfReaderPage> {
  late final PdfViewerController _pdfViewerController;
  final TextEditingController _searchController = TextEditingController();
  PdfTextSearchResult? _searchResult;

  Uint8List? _pdfBytes;
  bool _isLoading = true;
  String? _errorMessage;
  late bool _isRead;

  int _currentPage = 1;
  int _totalPages = 0;
  bool _isSearching = false;
  double _scaleFactor = 1.0;
  final Set<int> _bookmarks = {};

  @override
  void initState() {
    super.initState();
    _isRead = widget.initialIsRead;
    _pdfViewerController = PdfViewerController();
    _loadPdfData();
  }

  @override
  void dispose() {
    _searchResult?.dispose();
    _searchController.dispose();
    _pdfViewerController.dispose();
    super.dispose();
  }

  Future<void> _loadPdfData() async {
    try {
      final response = await http.get(Uri.parse(widget.pdfUrl));
      if (response.statusCode == 200) {
        if (mounted) {
          setState(() {
            _pdfBytes = response.bodyBytes;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _errorMessage =
                'Không thể tải file (Mã lỗi: ${response.statusCode})';
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleToggleReadStatus() async {
    if (widget.onToggleReadStatus == null) return;
    setState(() => _isRead = !_isRead);
    await widget.onToggleReadStatus!.call();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isRead
                ? 'Đã đánh dấu tài liệu là Đã đọc'
                : 'Đã chuyển tài liệu về Chưa đọc',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openInExternalBrowser() async {
    final uri = Uri.parse(widget.pdfUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _startSearch(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _clearSearch();
      return;
    }
    _searchResult?.dispose();
    final result = _pdfViewerController.searchText(trimmed);
    result.addListener(() {
      if (mounted) {
        setState(() {});
      }
    });
    setState(() {
      _searchResult = result;
    });
  }

  void _clearSearch() {
    _searchResult?.clear();
    _searchResult?.dispose();
    setState(() {
      _searchResult = null;
      _searchController.clear();
    });
  }

  void _toggleBookmark() {
    if (_totalPages == 0) return;
    setState(() {
      if (_bookmarks.contains(_currentPage)) {
        _bookmarks.remove(_currentPage);
      } else {
        _bookmarks.add(_currentPage);
      }
    });
  }

  void _showBookmarksSheet() {
    final sorted = _bookmarks.toList()..sort();
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Trang đã đánh dấu',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            if (sorted.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Text(
                  'Chưa có trang nào được đánh dấu.',
                  style: TextStyle(color: Colors.grey),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: sorted.length,
                  itemBuilder: (_, index) {
                    final page = sorted[index];
                    return ListTile(
                      leading: const Icon(Icons.bookmark, color: Colors.amber),
                      title: Text('Trang $page'),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        onPressed: () {
                          setState(() => _bookmarks.remove(page));
                          Navigator.pop(ctx);
                          if (_bookmarks.isNotEmpty) _showBookmarksSheet();
                        },
                      ),
                      onTap: () {
                        _pdfViewerController.jumpToPage(page);
                        Navigator.pop(ctx);
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showJumpToPageDialog() async {
    if (_totalPages <= 0) return;
    final controller = TextEditingController(text: _currentPage.toString());
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chuyển đến trang'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Số trang (1 - $_totalPages)',
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (val) => Navigator.pop(ctx, int.tryParse(val)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(controller.text)),
            child: const Text('Đi tới'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (page != null && page >= 1 && page <= _totalPages) {
      _pdfViewerController.jumpToPage(page);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBookmarked = _bookmarks.contains(_currentPage);

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onSubmitted: _startSearch,
                decoration: const InputDecoration(
                  hintText: 'Tìm từ khóa trong tài liệu...',
                  border: InputBorder.none,
                ),
              )
            : Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
        actions: [
          if (_isSearching) ...[
            if (_searchResult != null && _searchResult!.hasResult)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    '${_searchResult!.currentInstanceIndex}/${_searchResult!.totalInstanceCount}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_up),
              tooltip: 'Kết quả trước',
              onPressed: () => _searchResult?.previousInstance(),
            ),
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_down),
              tooltip: 'Kết quả tiếp',
              onPressed: () => _searchResult?.nextInstance(),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Đóng tìm kiếm',
              onPressed: () {
                _clearSearch();
                setState(() => _isSearching = false);
              },
            ),
          ] else ...[
            if (widget.onToggleReadStatus != null)
              IconButton(
                icon: Icon(
                  _isRead ? Icons.check_circle : Icons.check_circle_outline,
                  color: _isRead ? Colors.green : null,
                ),
                tooltip: _isRead ? 'Đã đọc (bấm để bỏ)' : 'Đánh dấu đã đọc',
                onPressed: _handleToggleReadStatus,
              ),
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: 'Tìm trong PDF',
              onPressed: () => setState(() => _isSearching = true),
            ),
            IconButton(
              icon: Icon(
                isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: isBookmarked ? Colors.amber : null,
              ),
              tooltip: isBookmarked ? 'Bỏ đánh dấu trang' : 'Đánh dấu trang',
              onPressed: _toggleBookmark,
            ),
            IconButton(
              icon: const Icon(Icons.bookmarks_outlined),
              tooltip: 'Danh sách đánh dấu',
              onPressed: _showBookmarksSheet,
            ),
            IconButton(
              icon: const Icon(Icons.zoom_in),
              tooltip: 'Phóng to',
              onPressed: () {
                if (_scaleFactor < 1.0) {
                  setState(() {
                    _scaleFactor = (_scaleFactor + 0.15).clamp(0.5, 1.0);
                  });
                } else {
                  _pdfViewerController.zoomLevel =
                      _pdfViewerController.zoomLevel + 0.25;
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.zoom_out),
              tooltip: 'Thu nhỏ',
              onPressed: () {
                if (_pdfViewerController.zoomLevel > 1.0) {
                  _pdfViewerController.zoomLevel =
                      (_pdfViewerController.zoomLevel - 0.25).clamp(1.0, 3.0);
                } else if (_scaleFactor > 0.5) {
                  setState(() {
                    _scaleFactor = (_scaleFactor - 0.15).clamp(0.5, 1.0);
                  });
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.open_in_browser),
              tooltip: 'Mở bằng trình duyệt',
              onPressed: _openInExternalBrowser,
            ),
          ],
        ],
      ),
      body: Stack(
        children: [
          if (_pdfBytes != null)
            LayoutBuilder(
              builder: (context, constraints) {
                return Center(
                  child: SizedBox(
                    width: constraints.maxWidth * _scaleFactor,
                    height: constraints.maxHeight,
                    child: SfPdfViewer.memory(
                      _pdfBytes!,
                      controller: _pdfViewerController,
                      onDocumentLoaded: (PdfDocumentLoadedDetails details) {
                        setState(() {
                          _totalPages = details.document.pages.count;
                          _currentPage = _pdfViewerController.pageNumber;
                        });
                      },
                      onPageChanged: (PdfPageChangedDetails details) {
                        setState(() {
                          _currentPage = details.newPageNumber;
                        });
                      },
                      onDocumentLoadFailed:
                          (PdfDocumentLoadFailedDetails details) {
                            setState(() {
                              _errorMessage = details.description;
                            });
                          },
                    ),
                  ),
                );
              },
            ),
          if (_isLoading)
            Container(
              color: Colors.white.withValues(alpha: 0.85),
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text(
                      'Đang tải nội dung tài liệu...',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_errorMessage != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 54,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Không thể hiển thị PDF trực tiếp',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey[700]),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _openInExternalBrowser,
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Mở bằng trình duyệt bên ngoài'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _totalPages > 0
          ? SafeArea(
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  border: Border(top: BorderSide(color: Colors.grey.shade300)),
                ),
                child: Row(
                  children: [
                    InkWell(
                      onTap: _showJumpToPageDialog,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          'Trang $_currentPage / $_totalPages',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    if (_totalPages > 1)
                      Expanded(
                        child: Slider(
                          value: _currentPage.clamp(1, _totalPages).toDouble(),
                          min: 1,
                          max: _totalPages.toDouble(),
                          divisions: _totalPages - 1,
                          label: '$_currentPage',
                          onChanged: (value) {
                            _pdfViewerController.jumpToPage(value.round());
                          },
                        ),
                      ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
