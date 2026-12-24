import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/constants.dart';
import '../models/wallet_document.dart';

class WalletStorageException implements Exception {
  const WalletStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DocumentStorageService {
  DocumentStorageService();

  Directory? _walletDir;
  Directory? _filesDir;
  File? _indexFile;

  Future<void> _ensureInitialized() async {
    if (_walletDir != null && _filesDir != null && _indexFile != null) {
      if (!await _filesDir!.exists()) {
        await _filesDir!.create(recursive: true);
      }
      return;
    }

    final Directory appDocsDir = await getApplicationDocumentsDirectory();
    final Directory walletDir = Directory(
      p.join(appDocsDir.path, WalletConstants.walletFolderName),
    );
    final Directory filesDir = Directory(
      p.join(walletDir.path, WalletConstants.filesSubfolderName),
    );

    if (!await filesDir.exists()) {
      await filesDir.create(recursive: true);
    }

    _walletDir = walletDir;
    _filesDir = filesDir;
    _indexFile = File(p.join(walletDir.path, WalletConstants.indexFileName));
  }

  Future<String> getDocumentPath(WalletDocument doc) async {
    await _ensureInitialized();
    return p.join(_filesDir!.path, doc.storedFileName);
  }

  Future<List<WalletDocument>> loadDocuments() async {
    await _ensureInitialized();
    if (!await _indexFile!.exists()) {
      return <WalletDocument>[];
    }

    try {
      final String raw = await _indexFile!.readAsString();
      if (raw.trim().isEmpty) {
        return <WalletDocument>[];
      }
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) {
        return <WalletDocument>[];
      }
      final List<WalletDocument> docs = decoded
          .whereType<Map<String, dynamic>>()
          .map(WalletDocument.fromJson)
          .where((WalletDocument d) => d.id.isNotEmpty && d.storedFileName.isNotEmpty)
          .toList();

      docs.sort(
        (WalletDocument a, WalletDocument b) =>
            b.createdAt.compareTo(a.createdAt),
      );
      return docs;
    } catch (_) {
      return <WalletDocument>[];
    }
  }

  Future<bool> fileExistsForDocument(WalletDocument doc) async {
    final String filePath = await getDocumentPath(doc);
    return File(filePath).exists();
  }

  Future<WalletDocument> saveDocument({
    required String sourcePath,
    required String originalFileName,
    required String title,
    required DocumentCategory category,
    int maxFiles = WalletConstants.maxFiles,
  }) async {
    await _ensureInitialized();

    final List<WalletDocument> existing = await loadDocuments();
    if (existing.length >= maxFiles) {
      throw WalletStorageException(
        'Maximum limit reached ($maxFiles files). '
        'Pehle koi purani file delete karein.',
      );
    }

    final File sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw const WalletStorageException(
        'Selected file nahi mili. Kripya dubara select karein.',
      );
    }

    final int sourceSize = await sourceFile.length();
    if (sourceSize <= 0) {
      throw const WalletStorageException(
        'Selected file empty hai. Kripya valid image ya PDF file select karein.',
      );
    }

    if (sourceSize > WalletConstants.maxFileSizeBytes) {
      throw WalletStorageException(
        'File size ${WalletConstants.formatBytes(sourceSize)} hai, '
        'jo ${WalletConstants.maxFileSizeMb} MB limit se zyada hai. '
        'Kripya chhoti file select karein.',
      );
    }

    String ext = p
        .extension(originalFileName)
        .toLowerCase()
        .replaceFirst('.', '');
    if (ext.isEmpty) {
      ext = p.extension(sourcePath).toLowerCase().replaceFirst('.', '');
    }
    if (!WalletConstants.isAllowedExtension(ext)) {
      throw const WalletStorageException(
        'Sirf Image (JPG, PNG, WEBP, HEIC) ya PDF file allowed hai.',
      );
    }

    final String id = _generateDocumentId();
    final String storedFileName = '$id.$ext';
    final File destFile = File(p.join(_filesDir!.path, storedFileName));

    try {
      await sourceFile.copy(destFile.path);
      final int copiedSize = await destFile.length();
      if (copiedSize > WalletConstants.maxFileSizeBytes) {
        await destFile.delete();
        throw const WalletStorageException(
          'File ${WalletConstants.maxFileSizeMb} MB limit se badi hai.',
        );
      }

      final String cleanTitle = title.trim().isEmpty
          ? category.label
          : title.trim();

      final WalletDocument newDoc = WalletDocument(
        id: id,
        title: cleanTitle,
        category: category,
        storedFileName: storedFileName,
        originalFileName: originalFileName,
        fileExtension: ext,
        sizeBytes: copiedSize,
        createdAt: DateTime.now(),
      );

      final List<WalletDocument> updated = <WalletDocument>[
        newDoc,
        ...existing,
      ];
      await _writeIndexAtomically(updated);
      return newDoc;
    } on WalletStorageException {
      rethrow;
    } catch (_) {
      if (await destFile.exists()) {
        try {
          await destFile.delete();
        } catch (_) {}
      }
      throw const WalletStorageException(
        'File save karte waqt problem aayi. Kripya dubara try karein.',
      );
    }
  }

  Future<WalletDocument> renameDocument({
    required String id,
    required String newTitle,
    DocumentCategory? newCategory,
  }) async {
    final String cleanTitle = newTitle.trim();
    if (cleanTitle.isEmpty) {
      throw const WalletStorageException('Document name empty nahi ho sakta.');
    }

    final List<WalletDocument> docs = await loadDocuments();
    final int idx = docs.indexWhere((WalletDocument d) => d.id == id);
    if (idx == -1) {
      throw const WalletStorageException('Document nahi mila.');
    }

    final WalletDocument updatedDoc = docs[idx].copyWith(
      title: cleanTitle,
      category: newCategory,
    );
    docs[idx] = updatedDoc;
    await _writeIndexAtomically(docs);
    return updatedDoc;
  }

  Future<void> deleteDocument(String id) async {
    await _ensureInitialized();
    final List<WalletDocument> docs = await loadDocuments();
    final int idx = docs.indexWhere((WalletDocument d) => d.id == id);
    if (idx == -1) {
      return;
    }

    final WalletDocument target = docs.removeAt(idx);
    await _writeIndexAtomically(docs);

    final File storedFile = File(p.join(_filesDir!.path, target.storedFileName));
    if (await storedFile.exists()) {
      await storedFile.delete();
    }
  }

  Future<void> deleteAllDocuments() async {
    await _ensureInitialized();
    if (await _walletDir!.exists()) {
      await _walletDir!.delete(recursive: true);
    }
    await _filesDir!.create(recursive: true);
  }

  Future<void> _writeIndexAtomically(List<WalletDocument> docs) async {
    await _ensureInitialized();
    final File tmpFile = File('${_indexFile!.path}.tmp');
    final String encoded = jsonEncode(
      docs.map((WalletDocument d) => d.toJson()).toList(),
    );
    await tmpFile.writeAsString(encoded, flush: true);
    await tmpFile.rename(_indexFile!.path);
  }

  String _generateDocumentId() {
    final Random random = Random.secure();
    final String randHex = List<int>.generate(4, (_) => random.nextInt(256))
        .map((int b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return 'doc_${DateTime.now().millisecondsSinceEpoch}_$randHex';
  }
}
