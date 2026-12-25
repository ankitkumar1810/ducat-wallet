import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../services/document_storage_service.dart';
import '../services/pin_service.dart';
import '../services/upgrade_service.dart';
import 'pin_screen.dart';
import 'upgrade_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.pinService,
    required this.storageService,
    required this.upgradeService,
    required this.fileCount,
    required this.maxFiles,
    required this.totalBytes,
    required this.autoLockEnabled,
    required this.onAutoLockChanged,
    required this.onExternalFlowChanged,
    required this.onUpgraded,
    required this.onAllDocumentsCleared,
    required this.onResetWallet,
  });

  final PinService pinService;
  final DocumentStorageService storageService;
  final UpgradeService upgradeService;
  final int fileCount;
  final int maxFiles;
  final int totalBytes;
  final bool autoLockEnabled;
  final ValueChanged<bool> onAutoLockChanged;
  final ValueChanged<bool> onExternalFlowChanged;
  final VoidCallback onUpgraded;
  final VoidCallback onAllDocumentsCleared;
  final Future<void> Function() onResetWallet;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _autoLock;
  late int _maxFiles;

  @override
  void initState() {
    super.initState();
    _autoLock = widget.autoLockEnabled;
    _maxFiles = widget.maxFiles;
  }

  void _openUpgradeScreen() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => UpgradeScreen(
          upgradeService: widget.upgradeService,
          onExternalFlowChanged: widget.onExternalFlowChanged,
          onUpgraded: () {
            setState(() => _maxFiles = WalletConstants.upgradedMaxFiles);
            widget.onUpgraded();
          },
        ),
      ),
    );
  }

  Future<void> _changePin() async {
    final bool? changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PinScreen(
          mode: PinScreenMode.change,
          pinService: widget.pinService,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    if (changed == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('6-digit PIN successfully update ho gaya.')),
      );
    }
  }

  Future<void> _clearAllDocuments() async {
    if (widget.fileCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Koi document saved nahi hai.')),
      );
      return;
    }

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Clear All Documents?'),
        content: Text(
          'Sabhi ${widget.fileCount} saved documents app storage se permanently delete ho jayenge. Aapka PIN safe rahega.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    await widget.storageService.deleteAllDocuments();
    widget.onAllDocumentsCleared();
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _resetWallet() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Reset Full Wallet?'),
        content: const Text(
          'Isse aapka 6-digit PIN aur saare saved documents permanently delete ho jayenge. App dubara fresh setup mode mein khulegi.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Reset Wallet'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    if (!mounted) {
      return;
    }
    Navigator.of(context).pop();
    await widget.onResetWallet();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          const _SectionTitle(title: 'Security'),
          _SettingsCard(
            children: <Widget>[
              ListTile(
                leading: const Icon(
                  Icons.pin_rounded,
                  color: AppTheme.primary,
                ),
                title: const Text(
                  'Change 6-Digit PIN',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Purana PIN verify karke naya PIN set karein'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _changePin,
              ),
              const Divider(height: 1, indent: 56),
              SwitchListTile(
                secondary: const Icon(
                  Icons.lock_clock_rounded,
                  color: AppTheme.accent,
                ),
                title: const Text(
                  'Auto-Lock on Background',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('App band hone par dubara PIN maangega'),
                value: _autoLock,
                activeThumbColor: AppTheme.primary,
                onChanged: (bool value) {
                  setState(() => _autoLock = value);
                  widget.onAutoLockChanged(value);
                },
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _SectionTitle(title: 'Local Storage (Free Plan)'),
          _SettingsCard(
            children: <Widget>[
              ListTile(
                leading: const Icon(
                  Icons.folder_copy_rounded,
                  color: AppTheme.primary,
                ),
                title: const Text(
                  'Files Stored',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: Text(
                  '${widget.fileCount} / $_maxFiles',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: Icon(
                  _maxFiles >= WalletConstants.upgradedMaxFiles
                      ? Icons.verified_rounded
                      : Icons.workspace_premium_rounded,
                  color: _maxFiles >= WalletConstants.upgradedMaxFiles
                      ? AppTheme.accent
                      : const Color(0xFFDC2626),
                ),
                title: Text(
                  _maxFiles >= WalletConstants.upgradedMaxFiles
                      ? '20 File Uploads Unlocked'
                      : 'Unlock 20 File Uploads (Free)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _maxFiles >= WalletConstants.upgradedMaxFiles
                      ? 'Subscription verified for @SrimadGita'
                      : 'Subscribe @SrimadGita & verify with unique code',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _openUpgradeScreen,
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(
                  Icons.storage_rounded,
                  color: AppTheme.accent,
                ),
                title: const Text(
                  'Space Used Inside App',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: Text(
                  WalletConstants.formatBytes(widget.totalBytes),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const Divider(height: 1, indent: 56),
              const ListTile(
                leading: Icon(
                  Icons.upload_file_rounded,
                  color: AppTheme.textSecondary,
                ),
                title: Text(
                  'Max File Size',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: Text(
                  '${WalletConstants.maxFileSizeMb} MB / file',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _SectionTitle(title: 'Privacy & Data'),
          _SettingsCard(
            children: <Widget>[
              const ListTile(
                leading: Icon(
                  Icons.cloud_off_rounded,
                  color: AppTheme.accent,
                ),
                title: Text(
                  '100% Offline & Free',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Koi cloud server, subscription, ya paid database use nahi hota. '
                  'Aapke documents sirf aapke phone par app ke private folder mein store rehte hain.',
                ),
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(
                  Icons.delete_sweep_rounded,
                  color: AppTheme.warning,
                ),
                title: const Text(
                  'Clear All Documents',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('PIN rakhte hue sabhi files delete karein'),
                onTap: _clearAllDocuments,
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const Icon(
                  Icons.restart_alt_rounded,
                  color: AppTheme.danger,
                ),
                title: const Text(
                  'Reset Full Wallet',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.danger,
                  ),
                ),
                subtitle: const Text('PIN aur sabhi saved documents delete karein'),
                onTap: _resetWallet,
              ),
            ],
          ),
          const SizedBox(height: 22),
          const Center(
            child: Column(
              children: <Widget>[
                Text(
                  '${WalletConstants.appName} v${WalletConstants.appVersion} • Android & iOS',
                  style: TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  WalletConstants.developerCredit,
                  style: TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: AppTheme.textSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(children: children),
      ),
    );
  }
}
