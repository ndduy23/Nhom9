import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../cubit/document_cubit.dart';
import '../models/document_model.dart';
import 'pdf_reader_page.dart';

class DocumentDetailPage extends StatelessWidget {
  final DocumentItem document;
  final VoidCallback? onEdit;
  final Future<bool> Function()? onDelete;

  const DocumentDetailPage({
    super.key,
    required this.document,
    this.onEdit,
    this.onDelete,
  });

  Future<void> _toggleWithUndo(
    BuildContext context,
    DocumentItem currentDoc,
  ) async {
    final cubit = context.read<DocumentCubit>();
    final nextRead = !currentDoc.isRead;
    await cubit.toggleReadStatus(currentDoc);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          nextRead
              ? 'Đã đánh dấu "${currentDoc.title}" là Đã đọc'
              : 'Đã chuyển "${currentDoc.title}" về Chưa đọc',
        ),
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () {
            cubit.toggleReadStatus(currentDoc.copyWith(isRead: nextRead));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return BlocBuilder<DocumentCubit, DocumentState>(
      builder: (context, state) {
        DocumentItem currentDoc = document;
        if (state is DocumentLoaded) {
          for (final item in state.documents) {
            if (item.id == document.id) {
              currentDoc = item;
              break;
            }
          }
        }

        final hasPdf =
            currentDoc.pdfUrl != null && currentDoc.pdfUrl!.isNotEmpty;
        final isWide = MediaQuery.sizeOf(context).width >= 700;

        final coverWidget = ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: isWide ? 220 : 160,
            height: isWide ? 300 : 220,
            child:
                currentDoc.coverUrl != null && currentDoc.coverUrl!.isNotEmpty
                ? Image.network(
                    currentDoc.coverUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _defaultCover(context),
                  )
                : _defaultCover(context),
          ),
        );

        final infoWidget = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              currentDoc.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tác giả: ${currentDoc.author.isNotEmpty ? currentDoc.author : "Chưa rõ"}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (currentDoc.pdfName != null && currentDoc.pdfName!.isNotEmpty)
              Row(
                children: [
                  Icon(
                    Icons.picture_as_pdf_outlined,
                    size: 18,
                    color: colorScheme.error,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Tệp đính kèm: ${currentDoc.pdfName}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            Card(
              child: SwitchListTile(
                title: Text(
                  'Trạng thái đã đọc',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  currentDoc.isRead
                      ? 'Đã đọc — Bạn đã hoàn thành tài liệu này'
                      : 'Chưa đọc — Tài liệu chưa được đọc xong',
                ),
                secondary: Icon(
                  currentDoc.isRead
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  color: currentDoc.isRead
                      ? colorScheme.primary
                      : colorScheme.tertiary,
                ),
                value: currentDoc.isRead,
                onChanged: (_) => _toggleWithUndo(context, currentDoc),
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: hasPdf
                      ? () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PdfReaderPage(
                                title: currentDoc.title,
                                pdfUrl: currentDoc.pdfUrl!,
                                initialIsRead: currentDoc.isRead,
                                onToggleReadStatus: () async {
                                  await context
                                      .read<DocumentCubit>()
                                      .toggleReadStatus(currentDoc);
                                },
                              ),
                            ),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.article_outlined),
                  label: const Text('Mở đọc PDF'),
                ),
                if (onEdit != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Chỉnh sửa'),
                  ),
              ],
            ),
            if (!hasPdf) ...[
              const SizedBox(height: 8),
              Text(
                'Tài liệu chưa có tệp PDF đính kèm nên nút Mở đọc PDF đang tạm khóa.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (onDelete != null) ...[
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.error,
                  side: BorderSide(color: colorScheme.error),
                  minimumSize: const Size(0, 48),
                ),
                onPressed: () async {
                  final deleted = await onDelete!.call();
                  if (deleted && context.mounted) {
                    Navigator.pop(context);
                  }
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Xóa tài liệu'),
              ),
            ],
          ],
        );

        return Scaffold(
          appBar: AppBar(title: const Text('Chi Tiết Tài Liệu')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          coverWidget,
                          const SizedBox(width: 28),
                          Expanded(child: infoWidget),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(child: coverWidget),
                          const SizedBox(height: 20),
                          infoWidget,
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _defaultCover(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return Container(
      color: primaryColor.withValues(alpha: 0.08),
      child: Center(
        child: Icon(Icons.description_outlined, color: primaryColor, size: 56),
      ),
    );
  }
}
