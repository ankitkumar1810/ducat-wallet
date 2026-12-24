import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../services/pin_service.dart';

enum PinScreenMode {
  setup,
  unlock,
  change,
}

class PinScreen extends StatefulWidget {
  const PinScreen({
    super.key,
    required this.mode,
    required this.pinService,
    this.onSuccess,
    this.onResetWallet,
  });

  final PinScreenMode mode;
  final PinService pinService;
  final VoidCallback? onSuccess;
  final Future<void> Function()? onResetWallet;

  @override
  State<PinScreen> createState() => _PinScreenState();
}

enum _PinStep {
  verifyCurrent,
  enterNew,
  confirmNew,
  unlock,
}

class _PinScreenState extends State<PinScreen>
    with SingleTickerProviderStateMixin {
  late _PinStep _step;
  String _input = '';
  String _firstNewPin = '';
  String? _errorText;
  bool _busy = false;
  int _lockoutSeconds = 0;
  Timer? _lockoutTimer;

  late final AnimationController _shakeController;

  @override
  void initState() {
    super.initState();
    switch (widget.mode) {
      case PinScreenMode.setup:
        _step = _PinStep.enterNew;
        break;
      case PinScreenMode.unlock:
        _step = _PinStep.unlock;
        break;
      case PinScreenMode.change:
        _step = _PinStep.verifyCurrent;
        break;
    }

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    if (widget.mode == PinScreenMode.unlock ||
        widget.mode == PinScreenMode.change) {
      _checkExistingLockout();
    }
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _checkExistingLockout() async {
    final int left = await widget.pinService.getLockoutSecondsRemaining();
    if (!mounted || left <= 0) {
      return;
    }
    _startLockoutCountdown(left);
  }

  void _startLockoutCountdown(int seconds) {
    _lockoutTimer?.cancel();
    setState(() {
      _lockoutSeconds = seconds;
      _errorText = 'Bahut galat attempts. $seconds sec wait karein.';
    });

    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (Timer t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_lockoutSeconds <= 1) {
        t.cancel();
        setState(() {
          _lockoutSeconds = 0;
          _errorText = null;
        });
      } else {
        setState(() {
          _lockoutSeconds -= 1;
          _errorText = 'Bahut galat attempts. $_lockoutSeconds sec wait karein.';
        });
      }
    });
  }

  String get _title {
    switch (_step) {
      case _PinStep.verifyCurrent:
        return 'Enter Current PIN';
      case _PinStep.enterNew:
        return widget.mode == PinScreenMode.change
            ? 'Set New 6-Digit PIN'
            : 'Create Your 6-Digit PIN';
      case _PinStep.confirmNew:
        return 'Confirm 6-Digit PIN';
      case _PinStep.unlock:
        return 'Unlock ${WalletConstants.appName}';
    }
  }

  String get _subtitle {
    switch (_step) {
      case _PinStep.verifyCurrent:
        return 'Apna purana 6-digit PIN enter karein';
      case _PinStep.enterNew:
        return 'Student documents protect karne ke liye 6-digit PIN banayein';
      case _PinStep.confirmNew:
        return 'Same 6-digit PIN dubara enter karein';
      case _PinStep.unlock:
        return 'Apne saved documents dekhne ke liye PIN dalein';
    }
  }

  void _onDigitPressed(String digit) {
    if (_busy || _lockoutSeconds > 0) {
      return;
    }
    if (_input.length >= WalletConstants.pinLength) {
      return;
    }

    HapticFeedback.lightImpact();
    setState(() {
      _input += digit;
      _errorText = null;
    });

    if (_input.length == WalletConstants.pinLength) {
      _handleCompletedPin(_input);
    }
  }

  void _onBackspace() {
    if (_busy || _input.isEmpty) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _input = _input.substring(0, _input.length - 1);
      _errorText = null;
    });
  }

  Future<void> _handleCompletedPin(String pin) async {
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (!mounted) {
      return;
    }

    switch (_step) {
      case _PinStep.unlock:
      case _PinStep.verifyCurrent:
        final PinVerificationResult result =
            await widget.pinService.verifyPin(pin);
        if (!mounted) {
          return;
        }
        if (result.success) {
          if (_step == _PinStep.verifyCurrent) {
            setState(() {
              _step = _PinStep.enterNew;
              _input = '';
              _busy = false;
            });
          } else {
            setState(() => _busy = false);
            widget.onSuccess?.call();
          }
        } else if (result.isLockedOut) {
          _triggerShake();
          setState(() {
            _input = '';
            _busy = false;
          });
          _startLockoutCountdown(result.lockoutSecondsLeft);
        } else {
          _triggerShake();
          setState(() {
            _input = '';
            _busy = false;
            _errorText =
                'Galat PIN. ${result.remainingAttempts} attempts bache hain.';
          });
        }
        break;

      case _PinStep.enterNew:
        setState(() {
          _firstNewPin = pin;
          _input = '';
          _step = _PinStep.confirmNew;
          _busy = false;
        });
        break;

      case _PinStep.confirmNew:
        if (pin != _firstNewPin) {
          _triggerShake();
          setState(() {
            _input = '';
            _firstNewPin = '';
            _step = _PinStep.enterNew;
            _busy = false;
            _errorText = 'PIN match nahi hua. Dubara 6-digit PIN set karein.';
          });
          return;
        }
        try {
          await widget.pinService.setPin(pin);
          if (!mounted) {
            return;
          }
          setState(() => _busy = false);
          if (widget.mode == PinScreenMode.change) {
            Navigator.of(context).pop(true);
          } else {
            widget.onSuccess?.call();
          }
        } catch (_) {
          _triggerShake();
          setState(() {
            _input = '';
            _busy = false;
            _errorText = 'PIN save karne mein error aaya. Dubara try karein.';
          });
        }
        break;
    }
  }

  void _triggerShake() {
    HapticFeedback.heavyImpact();
    _shakeController.forward(from: 0);
  }

  Future<void> _confirmResetWallet() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Reset Ducat Wallet?'),
        content: const Text(
          'Ye app 100% offline hai, isliye bhula hua PIN server se recover nahi ho sakta.\n\n'
          'Wallet reset karne par aapke sabhi saved documents aur purana PIN delete ho jayenge, '
          'aur aap naya 6-digit PIN bana payenge.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
            child: const Text('Reset & Delete Data'),
          ),
        ],
      ),
    );

    if (confirmed == true && widget.onResetWallet != null) {
      await widget.onResetWallet!.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canGoBack = widget.mode == PinScreenMode.change;

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      appBar: canGoBack
          ? AppBar(
              title: const Text('Change PIN'),
            )
          : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 20,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Column(
                        children: <Widget>[
                          SizedBox(height: canGoBack ? 12 : 28),
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: <Color>[
                                  AppTheme.primary,
                                  AppTheme.primaryLight,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(22),
                              boxShadow: const <BoxShadow>[
                                BoxShadow(
                                  color: Color.fromRGBO(30, 58, 138, 0.25),
                                  blurRadius: 18,
                                  offset: Offset(0, 8),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.lock_rounded,
                              color: Colors.white,
                              size: 34,
                            ),
                          ),
                          const SizedBox(height: 22),
                          Text(
                            _title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _subtitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 13.5,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 30),
                          AnimatedBuilder(
                            animation: _shakeController,
                            builder: (BuildContext context, Widget? child) {
                              final double dx = math.sin(
                                    _shakeController.value * math.pi * 6,
                                  ) *
                                  10 *
                                  (1 - _shakeController.value);
                              return Transform.translate(
                                offset: Offset(dx, 0),
                                child: child,
                              );
                            },
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List<Widget>.generate(
                                WalletConstants.pinLength,
                                (int index) {
                                  final bool filled = index < _input.length;
                                  final bool hasError = _errorText != null;
                                  return AnimatedContainer(
                                    duration: const Duration(milliseconds: 140),
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                    ),
                                    width: filled ? 18 : 16,
                                    height: filled ? 18 : 16,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: filled
                                          ? (hasError
                                              ? AppTheme.danger
                                              : AppTheme.primary)
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: hasError
                                            ? AppTheme.danger
                                            : (filled
                                                ? AppTheme.primary
                                                : const Color(0xFF94A3B8)),
                                        width: 2,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            height: 24,
                            child: _errorText != null
                                ? Text(
                                    _errorText!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppTheme.danger,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                      Column(
                        children: <Widget>[
                          _buildKeypadRow(<String>['1', '2', '3']),
                          const SizedBox(height: 14),
                          _buildKeypadRow(<String>['4', '5', '6']),
                          const SizedBox(height: 14),
                          _buildKeypadRow(<String>['7', '8', '9']),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: <Widget>[
                              const SizedBox(width: 74, height: 74),
                              _KeypadButton(
                                label: '0',
                                onTap: () => _onDigitPressed('0'),
                              ),
                              SizedBox(
                                width: 74,
                                height: 74,
                                child: Material(
                                  color: Colors.transparent,
                                  shape: const CircleBorder(),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: _onBackspace,
                                    child: const Center(
                                      child: Icon(
                                        Icons.backspace_outlined,
                                        color: AppTheme.textPrimary,
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (widget.mode == PinScreenMode.unlock &&
                              widget.onResetWallet != null) ...<Widget>[
                            const SizedBox(height: 14),
                            TextButton(
                              onPressed: _confirmResetWallet,
                              child: const Text(
                                'Forgot PIN? Reset Wallet',
                                style: TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                          ] else
                            const SizedBox(height: 16),
                          const Text(
                            WalletConstants.developerCredit,
                            style: TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildKeypadRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map(
            (String d) => _KeypadButton(
              label: d,
              onTap: () => _onDigitPressed(d),
            ),
          )
          .toList(),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 74,
      height: 74,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(
          side: BorderSide(color: AppTheme.border),
        ),
        elevation: 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 26,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
