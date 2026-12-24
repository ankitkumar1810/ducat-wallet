import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../services/upgrade_service.dart';

class UpgradeScreen extends StatefulWidget {
  const UpgradeScreen({
    super.key,
    required this.upgradeService,
    required this.onExternalFlowChanged,
    required this.onUpgraded,
  });

  final UpgradeService upgradeService;
  final ValueChanged<bool> onExternalFlowChanged;
  final VoidCallback onUpgraded;

  @override
  State<UpgradeScreen> createState() => _UpgradeScreenState();
}

class _UpgradeScreenState extends State<UpgradeScreen> {
  final TextEditingController _codeController = TextEditingController();

  String _requestId = '';
  bool _isUpgraded = false;
  bool _loading = true;
  bool _verifying = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    final String id = await widget.upgradeService.getRequestId();
    final bool upgraded = await widget.upgradeService.isUpgraded();
    if (!mounted) {
      return;
    }
    setState(() {
      _requestId = id;
      _isUpgraded = upgraded;
      _loading = false;
    });
  }

  String _buildEmailBody() {
    return 'Namaste,\n\n'
        'I have subscribed to the @SrimadGita YouTube channel.\n'
        'Please send my unique unlock code for 20 file uploads in Ducat Wallet.\n\n'
        'My Request ID: $_requestId';
  }

  Future<void> _openYoutubeChannel() async {
    final Uri uri = Uri.parse(WalletConstants.youtubeChannelUrl);
    widget.onExternalFlowChanged(true);
    try {
      final bool launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        _showSnack('YouTube channel open nahi ho saka. Link copy kar diya gaya hai.');
        await Clipboard.setData(
          const ClipboardData(text: WalletConstants.youtubeChannelUrl),
        );
      }
    } catch (_) {
      if (mounted) {
        await Clipboard.setData(
          const ClipboardData(text: WalletConstants.youtubeChannelUrl),
        );
        _showSnack('YouTube open nahi ho saka. Channel link copy kar diya hai.');
      }
    } finally {
      widget.onExternalFlowChanged(false);
    }
  }

  Future<void> _openVerificationEmail() async {
    final String subject = Uri.encodeComponent(
      'Ducat Wallet 20-File Upgrade - $_requestId',
    );
    final String body = Uri.encodeComponent(_buildEmailBody());
    final Uri mailUri = Uri.parse(
      'mailto:${WalletConstants.verificationEmail}?subject=$subject&body=$body',
    );

    widget.onExternalFlowChanged(true);
    try {
      final bool launched = await launchUrl(
        mailUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        await _copyEmailDetails();
      }
    } catch (_) {
      if (mounted) {
        await _copyEmailDetails();
      }
    } finally {
      widget.onExternalFlowChanged(false);
    }
  }

  Future<void> _copyEmailDetails() async {
    final String text = 'To: ${WalletConstants.verificationEmail}\n'
        'Subject: Ducat Wallet 20-File Upgrade - $_requestId\n\n'
        '${_buildEmailBody()}';
    await Clipboard.setData(ClipboardData(text: text));
    _showSnack('Email app nahi mila. Email aur Request ID copy kar diye gaye hain.');
  }

  Future<void> _copyRequestId() async {
    if (_requestId.isEmpty) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: _requestId));
    _showSnack('Request ID "$_requestId" copy ho gaya.');
  }

  Future<void> _submitUnlockCode() async {
    final String code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _errorText = 'Kripya apna unique unlock code daalein (e.g. RK-XXXX-XXXX).';
      });
      return;
    }

    setState(() {
      _verifying = true;
      _errorText = null;
    });

    final bool ok = await widget.upgradeService.verifyAndUnlock(code);
    if (!mounted) {
      return;
    }

    if (ok) {
      FocusScope.of(context).unfocus();
      setState(() {
        _isUpgraded = true;
        _verifying = false;
        _errorText = null;
      });
      widget.onUpgraded();
      _showSnack('Badhai ho! 20 file uploads unlock ho gaye hain.');
    } else {
      setState(() {
        _verifying = false;
        _errorText =
            'Invalid code. Kripya apni Request ID ($_requestId) ke liye sahi code daalein.';
      });
    }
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Unlock 20 File Uploads'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: <Widget>[
                _StatusBannerCard(isUpgraded: _isUpgraded),
                const SizedBox(height: 18),
                if (_isUpgraded)
                  _UnlockedDetailsCard(requestId: _requestId)
                else ...<Widget>[
                  _StepCard(
                    stepNumber: '1',
                    title: 'Subscribe to Bhagavad Gita',
                    description:
                        'Neeche button dabakar @SrimadGita YouTube channel open karein aur Subscribe karein.',
                    accentColor: const Color(0xFFDC2626),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ElevatedButton.icon(
                          onPressed: _openYoutubeChannel,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFDC2626),
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.play_circle_fill_rounded),
                          label: const Text('Subscribe to Bhagavad Gita'),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFFECACA),
                            ),
                          ),
                          child: const Text(
                            'Verify your subscription to unlock ${WalletConstants.upgradedMaxFiles} file uploads after subscribing to the Bhagavad Gita channel. (No personal document required.)',
                            style: TextStyle(
                              color: Color(0xFF7F1D1D),
                              fontSize: 12.2,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _StepCard(
                    stepNumber: '2',
                    title: 'Verify Subscription via Email',
                    description:
                        'Apni unique Request ID email se bhejein. Verify hone ke baad aapko reply mein aapka unique unlock code milega.',
                    accentColor: AppTheme.primary,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.fingerprint_rounded,
                                color: AppTheme.primary,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    const Text(
                                      'Your Unique Request ID',
                                      style: TextStyle(
                                        color: AppTheme.textSecondary,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _requestId,
                                      style: const TextStyle(
                                        color: AppTheme.primary,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Copy Request ID',
                                onPressed: _copyRequestId,
                                icon: const Icon(
                                  Icons.copy_rounded,
                                  color: AppTheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _openVerificationEmail,
                          icon: const Icon(Icons.mark_email_read_rounded),
                          label: const Text('Verify Subscription'),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Email: ${WalletConstants.verificationEmail} (Gmail / Email app pre-filled message ke saath khulega)',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _StepCard(
                    stepNumber: '3',
                    title: 'Enter Unique Unlock Code',
                    description:
                        'Reply mein mila hua unlock code yahan daalein. Ye code sirf aapki Request ID ke liye kaam karega.',
                    accentColor: AppTheme.accent,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        TextField(
                          controller: _codeController,
                          textCapitalization: TextCapitalization.characters,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                            hintText: 'RK-XXXX-XXXX',
                            prefixIcon: Icon(Icons.vpn_key_rounded),
                          ),
                          onChanged: (_) {
                            if (_errorText != null) {
                              setState(() => _errorText = null);
                            }
                          },
                          onSubmitted: (_) => _submitUnlockCode(),
                        ),
                        if (_errorText != null) ...<Widget>[
                          const SizedBox(height: 8),
                          Text(
                            _errorText!,
                            style: const TextStyle(
                              color: AppTheme.danger,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _verifying ? null : _submitUnlockCode,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.accent,
                            foregroundColor: Colors.white,
                          ),
                          icon: _verifying
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.lock_open_rounded),
                          label: const Text('Unlock 20 Files'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                const Center(
                  child: Text(
                    WalletConstants.developerCredit,
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _StatusBannerCard extends StatelessWidget {
  const _StatusBannerCard({required this.isUpgraded});

  final bool isUpgraded;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isUpgraded
              ? const <Color>[AppTheme.accent, Color(0xFF0F766E)]
              : const <Color>[AppTheme.primary, AppTheme.primaryLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color.fromRGBO(255, 255, 255, 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isUpgraded
                  ? Icons.verified_rounded
                  : Icons.workspace_premium_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  isUpgraded
                      ? '20 File Uploads Active!'
                      : 'Free Plan: 10 → 20 Files',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isUpgraded
                      ? 'Dhanyavaad! Aapka wallet ab 20 documents store kar sakta hai.'
                      : '100% free & offline — koi login ya payment nahi.',
                  style: const TextStyle(
                    color: Color.fromRGBO(255, 255, 255, 0.88),
                    fontSize: 12.5,
                    height: 1.35,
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

class _UnlockedDetailsCard extends StatelessWidget {
  const _UnlockedDetailsCard({required this.requestId});

  final String requestId;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: <Widget>[
          const Icon(
            Icons.check_circle_rounded,
            color: AppTheme.accent,
            size: 52,
          ),
          const SizedBox(height: 12),
          const Text(
            'Subscription Verified',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Aap ab apne Ducat Wallet mein total ${WalletConstants.upgradedMaxFiles} images ya PDF files offline save kar sakte hain.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Request ID: $requestId',
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.stepNumber,
    required this.title,
    required this.description,
    required this.accentColor,
    required this.child,
  });

  final String stepNumber;
  final String title;
  final String description;
  final Color accentColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    stepNumber,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
