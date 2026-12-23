import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:share_plus/share_plus.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/wallet_document.dart';
import '../services/document_storage_service.dart';
import '../widgets/rename_document_dialog.dart';

class DocumentViewerScreen extends StatefulWidget {
  const DocumentViewerScreen({
    super.key,
    required this.document,
    required this.filePath,
    required this.storageService,
    this.onExternalShareChanged,
  });

  final WalletDocument document;
  final String filePath;
  final DocumentStorageService storageService;
  final ValueChanged<bool>? onExternalShareChanged;

  @override
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  late WalletDocument _document;
  int _currentPage = 0;
  int _totalPages = 0;
  String? _pdfError;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _document = widget.document;
  }

  Future<void> _shareDocument(BuildContext btnContext) async {
    final File file = File(widget.filePath);
    if (!await file.exists()) {
      _showSnack('File local storage mein nahi mili.');
      return;
    }

    Rect? origin;
    if (btnContext.mounted) {
      final RenderObject? ro = btnContext.findRenderObject();
      if (ro is RenderBox) {
        origin = ro.localToGlobal(Offset.zero) & ro.size;
      }
    }

    widget.onExternalShareChanged?.call(true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(widget.filePath)],
          subject: _document.title,
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      _showSnack('Document share nahi ho saka.');
    } finally {
      widget.onExternalShareChanged?.call(false);
    }
  }

  Future<void> _renameDocument() async {
    final String? newName = await showRenameDocumentDialog(
      context,
      currentTitle: _document.title,
    );

    if (newName == null || newName.isEmpty || newName == _document.title) {
      return;
    }

    try {
      final WalletDocument updated = await widget.storageService.renameDocument(
        id: _document.id,
        newTitle: newName,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _document = updated;
        _changed = true;
      });
      _showSnack('Document renamed.');
    } on WalletStorageException catch (e) {
      _showSnack(e.message);
    }
  }

  Future<void> _deleteDocument() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete Document?'),
        content: Text(
          '"${_document.title}" app storage se permanently delete ho jayega.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    await widget.storageService.deleteDocument(_document.id);
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop(true);
  }

  void _showSnack(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final File file = File(widget.filePath);
    final bool exists = file.existsSync();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          Navigator.of(context).pop(_changed);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          title: Text(
            _document.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'Rename',
              icon: const Icon(Icons.edit_rounded),
              onPressed: _renameDocument,
            ),
            Builder(
              builder: (BuildContext btnCtx) => IconButton(
                tooltip: 'Share',
                icon: const Icon(Icons.share_rounded),
                onPressed: () => _shareDocument(btnCtx),
              ),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _deleteDocument,
            ),
          ],
        ),
        body: Column(
          children: <Widget>[
            Expanded(
              child: !exists
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'File local storage mein nahi mili.\nIs entry ko delete karke dubara save karein.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ),
                    )
                  : _document.isPdf
                      ? _buildPdfViewer()
                      : _buildImageViewer(file),
            ),
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFF1E293B),
                  border: Border(
                    top: BorderSide(color: Color(0xFF334155)),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color.fromRGBO(255, 255, 255, 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _document.category.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${_document.fileExtension.toUpperCase()} • ${WalletConstants.formatBytes(_document.sizeBytes)}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12.5,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      WalletConstants.formatDate(_document.createdAt),
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageViewer(File file) {
    return Container(
      color: const Color(0xFF0F172A),
      alignment: Alignment.center,
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 5.0,
        child: Image.file(
          file,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Image preview load nahi ho saka.',
              style: TextStyle(color: Colors.white70),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPdfViewer() {
    if (_pdfError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'PDF open nahi ho saka.\n$_pdfError',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    return Stack(
      children: <Widget>[
        PDFView(
          filePath: widget.filePath,
          enableSwipe: true,
          swipeHorizontal: false,
          autoSpacing: true,
          pageFling: true,
          fitPolicy: FitPolicy.WIDTH,
          onRender: (int? pages) {
            if (!mounted) {
              return;
            }
            setState(() => _totalPages = pages ?? 0);
          },
          onPageChanged: (int? page, int? total) {
            if (!mounted) {
              return;
            }
            setState(() {
              _currentPage = page ?? 0;
              if (total != null) {
                _totalPages = total;
              }
            });
          },
          onError: (dynamic error) {
            if (!mounted) {
              return;
            }
            setState(() => _pdfError = error.toString());
          },
          onPageError: (int? page, dynamic error) {
            if (!mounted) {
              return;
            }
            setState(
              () => _pdfError = 'Page ${page ?? 0} error: $error',
            );
          },
        ),
        if (_totalPages > 0)
          Positioned(
            top: 12,
            right: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: const Color.fromRGBO(15, 23, 42, 0.8),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color.fromRGBO(255, 255, 255, 0.2),
                ),
              ),
              child: Text(
                'Page ${_currentPage + 1} / $_totalPages',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
