import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/constants.dart';
import 'core/theme.dart';
import 'screens/home_screen.dart';
import 'screens/pin_screen.dart';
import 'services/document_storage_service.dart';
import 'services/pin_service.dart';
import 'services/upgrade_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const DucatWalletApp());
}

class DucatWalletApp extends StatefulWidget {
  const DucatWalletApp({super.key});

  @override
  State<DucatWalletApp> createState() => _DucatWalletAppState();
}

enum _AuthState {
  loading,
  needsSetup,
  locked,
  unlocked,
}

class _DucatWalletAppState extends State<DucatWalletApp>
    with WidgetsBindingObserver {
  final PinService _pinService = PinService();
  final DocumentStorageService _storageService = DocumentStorageService();
  final UpgradeService _upgradeService = UpgradeService();

  _AuthState _authState = _AuthState.loading;
  bool _autoLockEnabled = true;

  /// Suppresses auto-lock while camera, gallery, file picker, or share sheet
  /// temporarily sends the app to the background.
  bool _inExternalFlow = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final bool hasPin = await _pinService.hasPin();
    final bool autoLock = await _pinService.isAutoLockEnabled();
    if (!mounted) {
      return;
    }
    setState(() {
      _autoLockEnabled = autoLock;
      _authState = hasPin ? _AuthState.locked : _AuthState.needsSetup;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        _autoLockEnabled &&
        !_inExternalFlow &&
        _authState == _AuthState.unlocked) {
      setState(() {
        _authState = _AuthState.locked;
      });
    }
  }

  Future<void> _handleAutoLockChanged(bool enabled) async {
    setState(() => _autoLockEnabled = enabled);
    await _pinService.setAutoLockEnabled(enabled);
  }

  void _handleExternalFlowChanged(bool active) {
    _inExternalFlow = active;
  }

  void _handleUnlocked() {
    setState(() => _authState = _AuthState.unlocked);
  }

  void _handleLockNow() {
    setState(() => _authState = _AuthState.locked);
  }

  Future<void> _handleResetWallet() async {
    await _storageService.deleteAllDocuments();
    await _pinService.clearPinData();
    if (!mounted) {
      return;
    }
    setState(() => _authState = _AuthState.needsSetup);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: WalletConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      home: _buildCurrentScreen(),
    );
  }

  Widget _buildCurrentScreen() {
    switch (_authState) {
      case _AuthState.loading:
        return const Scaffold(
          backgroundColor: AppTheme.primary,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.wallet_rounded, color: Colors.white, size: 58),
                SizedBox(height: 14),
                Text(
                  WalletConstants.appName,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                SizedBox(height: 20),
                CircularProgressIndicator(color: Colors.white),
              ],
            ),
          ),
        );

      case _AuthState.needsSetup:
        return PinScreen(
          key: const ValueKey<String>('pin-setup'),
          mode: PinScreenMode.setup,
          pinService: _pinService,
          onSuccess: _handleUnlocked,
        );

      case _AuthState.locked:
        return PinScreen(
          key: const ValueKey<String>('pin-unlock'),
          mode: PinScreenMode.unlock,
          pinService: _pinService,
          onSuccess: _handleUnlocked,
          onResetWallet: _handleResetWallet,
        );

      case _AuthState.unlocked:
        return HomeScreen(
          storageService: _storageService,
          pinService: _pinService,
          upgradeService: _upgradeService,
          autoLockEnabled: _autoLockEnabled,
          onAutoLockChanged: _handleAutoLockChanged,
          onExternalFlowChanged: _handleExternalFlowChanged,
          onLockNow: _handleLockNow,
          onResetWallet: _handleResetWallet,
        );
    }
  }
}
