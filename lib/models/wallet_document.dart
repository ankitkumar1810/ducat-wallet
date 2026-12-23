import 'package:flutter/material.dart';

enum DocumentCategory {
  studentId,
  aadhaar,
  pan,
  drivingLicense,
  other;

  String get label {
    switch (this) {
      case DocumentCategory.studentId:
        return 'ID Card';
      case DocumentCategory.aadhaar:
        return 'Aadhaar Card';
      case DocumentCategory.pan:
        return 'PAN Card';
      case DocumentCategory.drivingLicense:
        return 'Driving License';
      case DocumentCategory.other:
        return 'Other';
    }
  }

  String get shortLabel {
    switch (this) {
      case DocumentCategory.studentId:
        return 'ID Card';
      case DocumentCategory.aadhaar:
        return 'Aadhaar';
      case DocumentCategory.pan:
        return 'PAN Card';
      case DocumentCategory.drivingLicense:
        return 'Driving Lic.';
      case DocumentCategory.other:
        return 'Other';
    }
  }

  IconData get icon {
    switch (this) {
      case DocumentCategory.studentId:
        return Icons.badge_rounded;
      case DocumentCategory.aadhaar:
        return Icons.fingerprint_rounded;
      case DocumentCategory.pan:
        return Icons.credit_card_rounded;
      case DocumentCategory.drivingLicense:
        return Icons.directions_car_rounded;
      case DocumentCategory.other:
        return Icons.description_rounded;
    }
  }

  Color get color {
    switch (this) {
      case DocumentCategory.studentId:
        return const Color(0xFF1D4ED8);
      case DocumentCategory.aadhaar:
        return const Color(0xFF0F766E);
      case DocumentCategory.pan:
        return const Color(0xFF7C3AED);
      case DocumentCategory.drivingLicense:
        return const Color(0xFFB45309);
      case DocumentCategory.other:
        return const Color(0xFF475569);
    }
  }

  Color get softColor {
    switch (this) {
      case DocumentCategory.studentId:
        return const Color(0xFFDBEAFE);
      case DocumentCategory.aadhaar:
        return const Color(0xFFCCFBF1);
      case DocumentCategory.pan:
        return const Color(0xFFEDE9FE);
      case DocumentCategory.drivingLicense:
        return const Color(0xFFFEF3C7);
      case DocumentCategory.other:
        return const Color(0xFFE2E8F0);
    }
  }

  static DocumentCategory fromName(String? value) {
    for (final DocumentCategory cat in DocumentCategory.values) {
      if (cat.name == value) {
        return cat;
      }
    }
    return DocumentCategory.other;
  }
}

class WalletDocument {
  const WalletDocument({
    required this.id,
    required this.title,
    required this.category,
    required this.storedFileName,
    required this.originalFileName,
    required this.fileExtension,
    required this.sizeBytes,
    required this.createdAt,
  });

  final String id;
  final String title;
  final DocumentCategory category;

  /// Only the filename (e.g. `doc_1234.pdf`) is persisted so that iOS sandbox
  /// container UUID changes across app updates never break stored documents.
  final String storedFileName;

  final String originalFileName;
  final String fileExtension;
  final int sizeBytes;
  final DateTime createdAt;

  bool get isPdf => fileExtension.toLowerCase() == 'pdf';

  WalletDocument copyWith({
    String? title,
    DocumentCategory? category,
  }) {
    return WalletDocument(
      id: id,
      title: title ?? this.title,
      category: category ?? this.category,
      storedFileName: storedFileName,
      originalFileName: originalFileName,
      fileExtension: fileExtension,
      sizeBytes: sizeBytes,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'category': category.name,
      'storedFileName': storedFileName,
      'originalFileName': originalFileName,
      'fileExtension': fileExtension,
      'sizeBytes': sizeBytes,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory WalletDocument.fromJson(Map<String, dynamic> json) {
    return WalletDocument(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Document',
      category: DocumentCategory.fromName(json['category'] as String?),
      storedFileName: json['storedFileName'] as String? ?? '',
      originalFileName: json['originalFileName'] as String? ?? '',
      fileExtension: (json['fileExtension'] as String? ?? '').toLowerCase(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
