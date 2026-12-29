import 'package:equatable/equatable.dart';

class DocumentItem extends Equatable {
  final dynamic id;
  final String title;
  final String author;
  final bool isRead;
  final String? coverUrl;
  final String? pdfUrl;
  final String? pdfName;
  final String? userId;
  final DateTime? createdAt;

  const DocumentItem({
    required this.id,
    required this.title,
    required this.author,
    this.isRead = false,
    this.coverUrl,
    this.pdfUrl,
    this.pdfName,
    this.userId,
    this.createdAt,
  });

  factory DocumentItem.fromJson(Map<String, dynamic> json) {
    return DocumentItem(
      id: json['id'],
      title: json['title']?.toString() ?? '',
      author: json['author']?.toString() ?? '',
      isRead: json['is_read'] == true,
      coverUrl: json['cover_url']?.toString(),
      pdfUrl: json['pdf_url']?.toString(),
      pdfName: json['pdf_name']?.toString(),
      userId: json['user_id']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson({bool includeId = false}) {
    final data = <String, dynamic>{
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
    if (includeId && id != null) {
      data['id'] = id;
    }
    if (userId != null) {
      data['user_id'] = userId;
    }
    if (createdAt != null) {
      data['created_at'] = createdAt!.toIso8601String();
    }
    return data;
  }

  DocumentItem copyWith({
    dynamic id,
    String? title,
    String? author,
    bool? isRead,
    String? coverUrl,
    String? pdfUrl,
    String? pdfName,
    String? userId,
    DateTime? createdAt,
  }) {
    return DocumentItem(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      isRead: isRead ?? this.isRead,
      coverUrl: coverUrl ?? this.coverUrl,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      pdfName: pdfName ?? this.pdfName,
      userId: userId ?? this.userId,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    title,
    author,
    isRead,
    coverUrl,
    pdfUrl,
    pdfName,
    userId,
    createdAt,
  ];
}
