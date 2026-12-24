import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/theme.dart';

class StorageQuotaCard extends StatelessWidget {
  const StorageQuotaCard({
    super.key,
    required this.fileCount,
    required this.totalBytes,
    this.maxFiles = WalletConstants.maxFiles,
    this.onUpgradeTap,
  });

  final int fileCount;
  final int totalBytes;
  final int maxFiles;
  final VoidCallback? onUpgradeTap;

  @override
  Widget build(BuildContext context) {
    final double ratio = (fileCount / maxFiles).clamp(0.0, 1.0);
    final int remaining = (maxFiles - fileCount).clamp(0, maxFiles);
    final bool isFull = fileCount >= maxFiles;
    final bool isUpgraded = maxFiles >= WalletConstants.upgradedMaxFiles;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[AppTheme.primary, AppTheme.primaryLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color.fromRGBO(30, 58, 138, 0.24),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color.fromRGBO(255, 255, 255, 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Local Private Vault',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '100% offline • Stored inside app',
                      style: TextStyle(
                        color: Color.fromRGBO(255, 255, 255, 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isFull
                      ? const Color.fromRGBO(239, 68, 68, 0.9)
                      : const Color.fromRGBO(13, 148, 136, 0.9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isFull ? 'FULL' : '$remaining Left',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                '$fileCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 4),
                child: Text(
                  '/ $maxFiles files',
                  style: const TextStyle(
                    color: Color.fromRGBO(255, 255, 255, 0.85),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    WalletConstants.formatBytes(totalBytes),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text(
                    'Max ${WalletConstants.maxFileSizeMb} MB / file',
                    style: TextStyle(
                      color: Color.fromRGBO(255, 255, 255, 0.78),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: const Color.fromRGBO(255, 255, 255, 0.22),
              valueColor: AlwaysStoppedAnimation<Color>(
                isFull ? const Color(0xFFFCA5A5) : const Color(0xFF5EEAD4),
              ),
            ),
          ),
          if (!isUpgraded && onUpgradeTap != null) ...<Widget>[
            const SizedBox(height: 14),
            Material(
              color: const Color.fromRGBO(255, 255, 255, 0.14),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onUpgradeTap,
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.play_circle_fill_rounded,
                        color: Color(0xFFFECACA),
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Unlock ${WalletConstants.upgradedMaxFiles} files free — Subscribe @SrimadGita',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: Colors.white,
                        size: 13,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
