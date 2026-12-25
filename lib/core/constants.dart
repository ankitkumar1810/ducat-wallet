class WalletConstants {
  WalletConstants._();

  static const String appName = 'My Wallet';
  static const String appVersion = '1.2.0';
  static const String appTagline = 'Student Document Vault';
  static const String developerCredit = 'Developed by Ankit';

  /// Strict free local storage limits.
  static const int maxFiles = 10;
  static const int upgradedMaxFiles = 20;
  static const int maxFileSizeBytes = 50 * 1024 * 1024; // 50 MB exact
  static const int maxFileSizeMb = 50;

  /// YouTube subscription upgrade details.
  static const String youtubeChannelName = 'Bhagavad Gita (@SrimadGita)';
  static const String youtubeChannelUrl =
      'https://www.youtube.com/@SrimadGita/videos';
  static const String verificationEmail = 'krishnavani.geeta@gmail.com';

  /// Security settings.
  static const int pinLength = 6;
  static const int maxPinAttempts = 5;
  static const int lockoutSeconds = 30;

  /// Allowed image and PDF extensions (lowercase, without dot).
  static const List<String> imageExtensions = <String>[
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
  ];

  static const List<String> pdfExtensions = <String>['pdf'];

  static const List<String> allowedExtensions = <String>[
    ...imageExtensions,
    ...pdfExtensions,
  ];

  /// Local folder & index filenames inside the app's private documents dir.
  static const String walletFolderName = 'ducat_wallet';
  static const String filesSubfolderName = 'files';
  static const String indexFileName = 'wallet_index.json';

  static String formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    final double kb = bytes / 1024;
    if (kb < 1024) {
      return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
    }
    final double mb = kb / 1024;
    return '${mb.toStringAsFixed(mb < 10 ? 2 : 1)} MB';
  }

  static String formatDate(DateTime date) {
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final String day = date.day.toString().padLeft(2, '0');
    final String month = months[date.month - 1];
    return '$day $month ${date.year}';
  }

  static bool isPdfExtension(String ext) {
    return ext.toLowerCase().replaceFirst('.', '') == 'pdf';
  }

  static bool isImageExtension(String ext) {
    return imageExtensions.contains(ext.toLowerCase().replaceFirst('.', ''));
  }

  static bool isAllowedExtension(String ext) {
    return allowedExtensions.contains(ext.toLowerCase().replaceFirst('.', ''));
  }
}
