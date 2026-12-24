import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/wallet_document.dart';
import '../services/document_storage_service.dart';

class AddDocumentSheet extends StatefulWidget {
  const AddDocumentSheet({
    super.key,
    required this.storageService,
    required this.currentFileCount,
    this.maxFiles = WalletConstants.maxFiles,
    this.initialCategory,
    this.onExternalPickerChanged,
  });

  final DocumentStorageService storageService;
  final int currentFileCount;
  final int maxFiles;
  final DocumentCategory? initialCategory;

  /// Called with `true` before opening camera/gallery/file picker and `false`
  /// afterwards so the app does not auto-lock while choosing a document.
  final ValueChanged<bool>? onExternalPickerChanged;

  @override
  State<AddDocumentSheet> createState() => _AddDocumentSheetState();
}

class _AddDocumentSheetState extends State<AddDocumentSheet> {
  final ImagePicker _imagePicker = ImagePicker();
  late DocumentCategory _selectedCategory;
  late final TextEditingController _titleController;
  bool _titleEditedByUser = false;

  String? _pickedPath;
  String? _pickedName;
  int? _pickedSizeBytes;
  String? _validationError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory ?? DocumentCategory.studentId;
    _titleController = TextEditingController(text: _selectedCategory.label);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _selectCategory(DocumentCategory category) {
    setState(() {
      _selectedCategory = category;
      if (!_titleEditedByUser) {
        _titleController.text = category.label;
      }
    });
  }

  Future<void> _pickFromCamera() async {
    widget.onExternalPickerChanged?.call(true);
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
      );
      if (image != null) {
        await _applyPickedFile(
          path: image.path,
          name: image.name.isNotEmpty ? image.name : p.basename(image.path),
        );
      }
    } catch (_) {
      _setError('Camera open nahi ho saka. Camera permission check karein.');
    } finally {
      widget.onExternalPickerChanged?.call(false);
    }
  }

  Future<void> _pickFromGallery() async {
    widget.onExternalPickerChanged?.call(true);
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
      );
      if (image != null) {
        await _applyPickedFile(
          path: image.path,
          name: image.name.isNotEmpty ? image.name : p.basename(image.path),
        );
      }
    } catch (_) {
      _setError('Gallery open nahi ho saki. Photos permission check karein.');
    } finally {
      widget.onExternalPickerChanged?.call(false);
    }
  }

  Future<void> _pickPdfOrFile() async {
    widget.onExternalPickerChanged?.call(true);
    try {
      final FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: WalletConstants.allowedExtensions,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) {
        return;
      }
      final PlatformFile file = result.files.first;
      if (file.path == null || file.path!.isEmpty) {
        _setError('Is file ka local path nahi mila. Device storage se choose karein.');
        return;
      }
      await _applyPickedFile(
        path: file.path!,
        name: file.name.isNotEmpty ? file.name : p.basename(file.path!),
      );
    } catch (_) {
      _setError('File picker open nahi ho saka. Dubara try karein.');
    } finally {
      widget.onExternalPickerChanged?.call(false);
    }
  }

  Future<void> _applyPickedFile({
    required String path,
    required String name,
  }) async {
    final File file = File(path);
    if (!await file.exists()) {
      _setError('Selected file read nahi ho saki.');
      return;
    }

    final int sizeBytes = await file.length();
    String ext = p.extension(name).toLowerCase().replaceFirst('.', '');
    if (ext.isEmpty) {
      ext = p.extension(path).toLowerCase().replaceFirst('.', '');
    }

    String? error;
    if (!WalletConstants.isAllowedExtension(ext)) {
      error = 'Sirf Image (JPG, PNG, WEBP, HEIC) ya PDF file allowed hai.';
    } else if (sizeBytes <= 0) {
      error = 'Selected file empty hai.';
    } else if (sizeBytes > WalletConstants.maxFileSizeBytes) {
      error =
          'File ${WalletConstants.formatBytes(sizeBytes)} ki hai. Maximum ${WalletConstants.maxFileSizeMb} MB allowed hai.';
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _pickedPath = path;
      _pickedName = name;
      _pickedSizeBytes = sizeBytes;
      _validationError = error;
    });
  }

  void _setError(String msg) {
    if (!mounted) {
      return;
    }
    setState(() => _validationError = msg);
  }

  Future<void> _save() async {
    if (widget.currentFileCount >= widget.maxFiles) {
      _setError(
        'Maximum ${widget.maxFiles} files limit poori ho gayi hai.',
      );
      return;
    }
    if (_pickedPath == null || _pickedName == null) {
      _setError('Pehle Image ya PDF file select karein.');
      return;
    }
    if (_validationError != null) {
      return;
    }

    setState(() => _saving = true);
    try {
      final WalletDocument saved = await widget.storageService.saveDocument(
        sourcePath: _pickedPath!,
        originalFileName: _pickedName!,
        title: _titleController.text,
        category: _selectedCategory,
        maxFiles: widget.maxFiles,
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(saved);
    } on WalletStorageException catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _validationError = e.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _validationError = 'Document save nahi ho saka. Dubara try karein.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bool canSave = !_saving &&
        _pickedPath != null &&
        _validationError == null &&
        widget.currentFileCount < widget.maxFiles;

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Add Document',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDBEAFE),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${widget.currentFileCount}/${widget.maxFiles} • Max ${WalletConstants.maxFileSizeMb} MB',
                      style: const TextStyle(
                        color: AppTheme.primary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Document Type',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: DocumentCategory.values.map((DocumentCategory cat) {
                  final bool selected = cat == _selectedCategory;
                  return ChoiceChip(
                    label: Text(cat.label),
                    avatar: Icon(
                      cat.icon,
                      size: 16,
                      color: selected ? Colors.white : cat.color,
                    ),
                    selected: selected,
                    selectedColor: AppTheme.primary,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AppTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                    side: BorderSide(
                      color: selected ? AppTheme.primary : AppTheme.border,
                    ),
                    onSelected: (_) => _selectCategory(cat),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Document Title',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _titleController,
                textCapitalization: TextCapitalization.words,
                maxLength: 50,
                decoration: const InputDecoration(
                  hintText: 'e.g. Student ID Card, Aadhaar Front',
                  counterText: '',
                  prefixIcon: Icon(Icons.label_outline_rounded),
                ),
                onChanged: (_) => _titleEditedByUser = true,
              ),
              const SizedBox(height: 16),
              const Text(
                'Choose Image or PDF',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _SourceTile(
                      icon: Icons.camera_alt_rounded,
                      label: 'Camera',
                      color: AppTheme.primary,
                      onTap: _pickFromCamera,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SourceTile(
                      icon: Icons.photo_library_rounded,
                      label: 'Gallery',
                      color: AppTheme.accent,
                      onTap: _pickFromGallery,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SourceTile(
                      icon: Icons.picture_as_pdf_rounded,
                      label: 'PDF / File',
                      color: const Color(0xFF7C3AED),
                      onTap: _pickPdfOrFile,
                    ),
                  ),
                ],
              ),
              if (_pickedName != null) ...<Widget>[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _validationError != null
                          ? AppTheme.danger
                          : AppTheme.accent,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        WalletConstants.isPdfExtension(
                          p.extension(_pickedName!),
                        )
                            ? Icons.picture_as_pdf_rounded
                            : Icons.image_rounded,
                        color: _validationError != null
                            ? AppTheme.danger
                            : AppTheme.accent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _pickedName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                              ),
                            ),
                            if (_pickedSizeBytes != null)
                              Text(
                                WalletConstants.formatBytes(_pickedSizeBytes!),
                                style: TextStyle(
                                  color: _validationError != null
                                      ? AppTheme.danger
                                      : AppTheme.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Icon(
                        _validationError != null
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_rounded,
                        color: _validationError != null
                            ? AppTheme.danger
                            : AppTheme.accent,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ],
              if (_validationError != null) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppTheme.danger,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _validationError!,
                          style: const TextStyle(
                            color: AppTheme.danger,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: canSave ? _save : null,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save to Wallet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.border),
          ),
          child: Column(
            children: <Widget>[
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 6),
              Text(
                label,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
