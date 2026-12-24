import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../models/wallet_document.dart';
import '../services/document_storage_service.dart';
import '../services/pin_service.dart';
import '../services/upgrade_service.dart';
import '../widgets/document_card.dart';
import '../widgets/rename_document_dialog.dart';
import '../widgets/storage_quota_card.dart';
import 'add_document_sheet.dart';
import 'document_viewer_screen.dart';
import 'settings_screen.dart';
import 'upgrade_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.storageService,
    required this.pinService,
    required this.upgradeService,
    required this.autoLockEnabled,
    required this.onAutoLockChanged,
    required this.onExternalFlowChanged,
    required this.onLockNow,
    required this.onResetWallet,
  });

  final DocumentStorageService storageService;
  final PinService pinService;
  final UpgradeService upgradeService;
  final bool autoLockEnabled;
  final ValueChanged<bool> onAutoLockChanged;
  final ValueChanged<bool> onExternalFlowChanged;
  final VoidCallback onLockNow;
  final Future<void> Function() onResetWallet;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<WalletDocument> _documents = <WalletDocument>[];
  DocumentCategory? _selectedFilter;
  int _maxFiles = WalletConstants.maxFiles;
  bool _loading = true;

  static const List<DocumentCategory> _quickCategories = <DocumentCategory>[
    DocumentCategory.studentId,
    DocumentCategory.aadhaar,
    DocumentCategory.pan,
    DocumentCategory.drivingLicense,
  ];

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  Future<void> _loadDocuments() async {
    final List<WalletDocument> docs = await widget.storageService.loadDocuments();
    final int maxFiles = await widget.upgradeService.getMaxFiles();
    if (!mounted) {
      return;
    }
    setState(() {
      _documents = docs;
      _maxFiles = maxFiles;
      _loading = false;
    });
  }

  void _openUpgradeScreen() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => UpgradeScreen(
          upgradeService: widget.upgradeService,
          onExternalFlowChanged: widget.onExternalFlowChanged,
          onUpgraded: () {
            _loadDocuments();
          },
        ),
      ),
    );
  }

  int get _totalBytes =>
      _documents.fold<int>(0, (int sum, WalletDocument d) => sum + d.sizeBytes);

  List<WalletDocument> get _filteredDocuments {
    if (_selectedFilter == null) {
      return _documents;
    }
    return _documents
        .where((WalletDocument d) => d.category == _selectedFilter)
        .toList();
  }

  int _countForCategory(DocumentCategory category) {
    return _documents
        .where((WalletDocument d) => d.category == category)
        .length;
  }

  Future<void> _openAddSheet({DocumentCategory? category}) async {
    if (_documents.length >= _maxFiles) {
      if (_maxFiles < WalletConstants.upgradedMaxFiles) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Maximum $_maxFiles files saved hain. ${WalletConstants.upgradedMaxFiles} files unlock karein!',
            ),
            action: SnackBarAction(
              label: 'Unlock 20',
              onPressed: _openUpgradeScreen,
            ),
          ),
        );
      } else {
        _showSnack(
          'Maximum $_maxFiles files saved hain. '
          'Nayi file add karne ke liye pehle koi purani file delete karein.',
        );
      }
      return;
    }

    final WalletDocument? saved = await showModalBottomSheet<WalletDocument>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddDocumentSheet(
        storageService: widget.storageService,
        currentFileCount: _documents.length,
        maxFiles: _maxFiles,
        initialCategory: category,
        onExternalPickerChanged: widget.onExternalFlowChanged,
      ),
    );

    if (saved != null) {
      await _loadDocuments();
      if (!mounted) {
        return;
      }
      _showSnack('"${saved.title}" wallet mein save ho gaya.');
    }
  }

  Future<void> _openViewer(WalletDocument doc) async {
    final String filePath = await widget.storageService.getDocumentPath(doc);
    if (!mounted) {
      return;
    }
    final bool? changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => DocumentViewerScreen(
          document: doc,
          filePath: filePath,
          storageService: widget.storageService,
          onExternalShareChanged: widget.onExternalFlowChanged,
        ),
      ),
    );
    if (changed == true) {
      await _loadDocuments();
    }
  }

  Future<void> _renameDocument(WalletDocument doc) async {
    final String? newName = await showRenameDocumentDialog(
      context,
      currentTitle: doc.title,
    );

    if (newName == null || newName.isEmpty || newName == doc.title) {
      return;
    }

    try {
      await widget.storageService.renameDocument(
        id: doc.id,
        newTitle: newName,
      );
      await _loadDocuments();
      _showSnack('Document rename ho gaya.');
    } on WalletStorageException catch (e) {
      _showSnack(e.message);
    }
  }

  Future<void> _shareDocument(WalletDocument doc) async {
    final bool exists = await widget.storageService.fileExistsForDocument(doc);
    if (!exists) {
      _showSnack('File local storage mein nahi mili.');
      return;
    }
    final String filePath = await widget.storageService.getDocumentPath(doc);

    Rect? origin;
    if (mounted) {
      final RenderObject? ro = context.findRenderObject();
      if (ro is RenderBox) {
        origin = ro.localToGlobal(Offset.zero) & ro.size;
      }
    }

    widget.onExternalFlowChanged(true);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(filePath)],
          subject: doc.title,
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      _showSnack('Document share nahi ho saka.');
    } finally {
      widget.onExternalFlowChanged(false);
    }
  }

  Future<void> _deleteDocument(WalletDocument doc) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Delete Document?'),
        content: Text(
          '"${doc.title}" app storage se permanently delete ho jayega.',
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

    await widget.storageService.deleteDocument(doc.id);
    await _loadDocuments();
    _showSnack('Document delete ho gaya.');
  }

  void _openSettings() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(
          pinService: widget.pinService,
          storageService: widget.storageService,
          upgradeService: widget.upgradeService,
          fileCount: _documents.length,
          maxFiles: _maxFiles,
          totalBytes: _totalBytes,
          autoLockEnabled: widget.autoLockEnabled,
          onAutoLockChanged: widget.onAutoLockChanged,
          onExternalFlowChanged: widget.onExternalFlowChanged,
          onUpgraded: _loadDocuments,
          onAllDocumentsCleared: () {
            _loadDocuments();
            _showSnack('Sabhi documents delete ho gaye.');
          },
          onResetWallet: widget.onResetWallet,
        ),
      ),
    );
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
    final List<WalletDocument> visibleDocs = _filteredDocuments;
    final bool isFull = _documents.length >= _maxFiles;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.wallet_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Text(WalletConstants.appName),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Lock Wallet',
            icon: const Icon(Icons.lock_outline_rounded),
            onPressed: widget.onLockNow,
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadDocuments,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: <Widget>[
            StorageQuotaCard(
              fileCount: _documents.length,
              totalBytes: _totalBytes,
              maxFiles: _maxFiles,
              onUpgradeTap: _openUpgradeScreen,
            ),
            const SizedBox(height: 22),
            const Text(
              'Quick Add Documents',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 2.05,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: _quickCategories.map((DocumentCategory cat) {
                final int count = _countForCategory(cat);
                return _QuickCategoryTile(
                  category: cat,
                  count: count,
                  onTap: () => _openAddSheet(category: cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 22),
            Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    'Saved Documents',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${visibleDocs.length} shown',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: <Widget>[
                  _FilterChipItem(
                    label: 'All',
                    selected: _selectedFilter == null,
                    onTap: () => setState(() => _selectedFilter = null),
                  ),
                  const SizedBox(width: 8),
                  ...DocumentCategory.values.map(
                    (DocumentCategory cat) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _FilterChipItem(
                        label: cat.shortLabel,
                        selected: _selectedFilter == cat,
                        onTap: () => setState(() => _selectedFilter = cat),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (visibleDocs.isEmpty)
              _EmptyDocumentsView(
                filtered: _selectedFilter != null,
                categoryName: _selectedFilter?.label,
                maxFiles: _maxFiles,
                onAddTap: () => _openAddSheet(category: _selectedFilter),
                onClearFilter: () => setState(() => _selectedFilter = null),
              )
            else
              ...visibleDocs.map(
                (WalletDocument doc) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DocumentCard(
                    document: doc,
                    onTap: () => _openViewer(doc),
                    onRename: () => _renameDocument(doc),
                    onShare: () => _shareDocument(doc),
                    onDelete: () => _deleteDocument(doc),
                  ),
                ),
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddSheet(category: _selectedFilter),
        backgroundColor: isFull ? AppTheme.textSecondary : AppTheme.primary,
        foregroundColor: Colors.white,
        icon: Icon(isFull ? Icons.block_rounded : Icons.add_rounded),
        label: Text(
          isFull ? 'Limit Full ($_maxFiles/$_maxFiles)' : 'Add Document',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _QuickCategoryTile extends StatelessWidget {
  const _QuickCategoryTile({
    required this.category,
    required this.count,
    required this.onTap,
  });

  final DocumentCategory category;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: category.softColor,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(category.icon, color: category.color, size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      category.shortLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      count == 0 ? 'Tap to add' : '$count saved',
                      style: TextStyle(
                        color: count == 0
                            ? const Color(0xFF94A3B8)
                            : category.color,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.add_circle_outline_rounded,
                size: 19,
                color: category.color,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  const _FilterChipItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppTheme.primary,
      backgroundColor: Colors.white,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppTheme.textSecondary,
        fontWeight: FontWeight.w600,
        fontSize: 12.5,
      ),
      side: BorderSide(
        color: selected ? AppTheme.primary : AppTheme.border,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _EmptyDocumentsView extends StatelessWidget {
  const _EmptyDocumentsView({
    required this.filtered,
    required this.categoryName,
    required this.maxFiles,
    required this.onAddTap,
    required this.onClearFilter,
  });

  final bool filtered;
  final String? categoryName;
  final int maxFiles;
  final VoidCallback onAddTap;
  final VoidCallback onClearFilter;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.folder_open_rounded,
              color: AppTheme.primary,
              size: 30,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            filtered
                ? 'No $categoryName Saved Yet'
                : 'Your Wallet is Empty',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'ID Card, Aadhaar Card, PAN Card ya Driving License ki Image / PDF save karein.\n(Max $maxFiles files • Max ${WalletConstants.maxFileSizeMb} MB each)',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          if (filtered)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                TextButton(
                  onPressed: onClearFilter,
                  child: const Text('Show All'),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(120, 42),
                  ),
                  onPressed: onAddTap,
                  child: const Text('Add Now'),
                ),
              ],
            )
          else
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(190, 44),
              ),
              onPressed: onAddTap,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Add First Document'),
            ),
        ],
      ),
    );
  }
}
