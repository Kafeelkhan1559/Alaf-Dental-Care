import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  const AppConfig({
    required this.appName,
    required this.clinicName,
    required this.supportEmail,
    required this.supportPhone,
    required this.supportEmailSubject,
    required this.consentShareBaseUrl,
    required this.backupMethodChannel,
    required this.backupFilePrefix,
    required this.backupDirectoryName,
    required this.aboutMessage,
    required this.helpSupportMessage,
    required this.consentMessageTemplate,
    required this.clinicLogoPath,
  });

  final String appName;
  final String clinicName;
  final String supportEmail;
  final String supportPhone;
  final String supportEmailSubject;
  final String consentShareBaseUrl;
  final String backupMethodChannel;
  final String backupFilePrefix;
  final String backupDirectoryName;
  final String aboutMessage;
  final String helpSupportMessage;
  final String consentMessageTemplate;
  final String clinicLogoPath;

  AppConfig copyWith({
    String? appName,
    String? clinicName,
    String? supportEmail,
    String? supportPhone,
    String? supportEmailSubject,
    String? consentShareBaseUrl,
    String? backupMethodChannel,
    String? backupFilePrefix,
    String? backupDirectoryName,
    String? aboutMessage,
    String? helpSupportMessage,
    String? consentMessageTemplate,
    String? clinicLogoPath,
  }) {
    return AppConfig(
      appName: appName ?? this.appName,
      clinicName: clinicName ?? this.clinicName,
      supportEmail: supportEmail ?? this.supportEmail,
      supportPhone: supportPhone ?? this.supportPhone,
      supportEmailSubject: supportEmailSubject ?? this.supportEmailSubject,
      consentShareBaseUrl: consentShareBaseUrl ?? this.consentShareBaseUrl,
      backupMethodChannel: backupMethodChannel ?? this.backupMethodChannel,
      backupFilePrefix: backupFilePrefix ?? this.backupFilePrefix,
      backupDirectoryName: backupDirectoryName ?? this.backupDirectoryName,
      aboutMessage: aboutMessage ?? this.aboutMessage,
      helpSupportMessage: helpSupportMessage ?? this.helpSupportMessage,
      consentMessageTemplate:
          consentMessageTemplate ?? this.consentMessageTemplate,
      clinicLogoPath: clinicLogoPath ?? this.clinicLogoPath,
    );
  }

  String consentMessageForLink(String shareLink) {
    return consentMessageTemplate.replaceAll('{link}', shareLink);
  }

  String consentShareLink({
    required String userUid,
    required String consentId,
  }) {
    final trimmedBase = consentShareBaseUrl.trim();
    final fallbackBase = Uri.parse(defaultConfig.consentShareBaseUrl);

    Uri baseUri;
    try {
      baseUri = Uri.parse(trimmedBase.isEmpty
          ? defaultConfig.consentShareBaseUrl
          : trimmedBase);
    } catch (_) {
      baseUri = fallbackBase;
    }

    final pathSegments = [
      ...baseUri.pathSegments.where((segment) => segment.isNotEmpty),
      userUid,
      consentId,
    ];

    return baseUri
        .replace(
          pathSegments: pathSegments,
          queryParameters: const {},
          fragment: '',
        )
        .toString();
  }

  static AppConfig current = defaultConfig;

  static const String _prefsKey = 'clinic_app_config';

  static String _migrateLegacyDefault(
    String? value,
    String legacyValue,
    String defaultValue,
  ) {
    if (value == null || value == legacyValue) return defaultValue;
    return value;
  }

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    return AppConfig(
      appName: _migrateLegacyDefault(
        _migrateLegacyDefault(
          json['appName'] as String?,
          'Clinic Assistant',
          defaultConfig.appName,
        ),
        'Dental Clinic Assistant',
        defaultConfig.appName,
      ),
      clinicName: _migrateLegacyDefault(
        json['clinicName'] as String?,
        'Your Dental Clinic',
        defaultConfig.clinicName,
      ),
      supportEmail: _migrateLegacyDefault(
        _migrateLegacyDefault(
          json['supportEmail'] as String?,
          'kafeelquraishy@gmail.com',
          defaultConfig.supportEmail,
        ),
        'support@dentalclinic.app',
        defaultConfig.supportEmail,
      ),
      supportPhone: _migrateLegacyDefault(
        _migrateLegacyDefault(
          json['supportPhone'] as String?,
          '8668762428',
          defaultConfig.supportPhone,
        ),
        '+000000000000',
        defaultConfig.supportPhone,
      ),
      supportEmailSubject: _migrateLegacyDefault(
        json['supportEmailSubject'] as String?,
        'Dental Clinic support request',
        defaultConfig.supportEmailSubject,
      ),
      consentShareBaseUrl: _migrateLegacyDefault(
        json['consentShareBaseUrl'] as String?,
        'https://dentalclinic.app/consent',
        defaultConfig.consentShareBaseUrl,
      ),
      backupMethodChannel: _migrateLegacyDefault(
        json['backupMethodChannel'] as String?,
        'com.dentalclinic/backup',
        defaultConfig.backupMethodChannel,
      ),
      backupFilePrefix: _migrateLegacyDefault(
        json['backupFilePrefix'] as String?,
        'dental-clinic-backup',
        defaultConfig.backupFilePrefix,
      ),
      backupDirectoryName: _migrateLegacyDefault(
        json['backupDirectoryName'] as String?,
        'Dental Clinic Backup',
        defaultConfig.backupDirectoryName,
      ),
      aboutMessage: _migrateLegacyDefault(
        json['aboutMessage'] as String?,
        'Dental Clinic Assistant helps manage patients, visits, staff availability, clinical notes, and billing drafts from one mobile workspace.',
        defaultConfig.aboutMessage,
      ),
      helpSupportMessage: json['helpSupportMessage'] as String? ??
          defaultConfig.helpSupportMessage,
      consentMessageTemplate: _migrateLegacyDefault(
        json['consentMessageTemplate'] as String?,
        'Please review and sign your dental consent form: {link}\n\nThis link expires in 7 days.\n\n- Dental Clinic Assistant',
        defaultConfig.consentMessageTemplate,
      ),
      clinicLogoPath:
          json['clinicLogoPath'] as String? ?? defaultConfig.clinicLogoPath,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'appName': appName,
      'clinicName': clinicName,
      'supportEmail': supportEmail,
      'supportPhone': supportPhone,
      'supportEmailSubject': supportEmailSubject,
      'consentShareBaseUrl': consentShareBaseUrl,
      'backupMethodChannel': backupMethodChannel,
      'backupFilePrefix': backupFilePrefix,
      'backupDirectoryName': backupDirectoryName,
      'aboutMessage': aboutMessage,
      'helpSupportMessage': helpSupportMessage,
      'consentMessageTemplate': consentMessageTemplate,
      'clinicLogoPath': clinicLogoPath,
    };
  }

  static Future<void> loadCurrent() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      current = defaultConfig;
      return;
    }

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      current = AppConfig.fromJson(decoded);
    } catch (_) {
      current = defaultConfig;
    }
  }

  Future<void> saveToPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(toJson()));
  }

  static const AppConfig defaultConfig = AppConfig(
    appName: 'Clinic Buddy',
    clinicName: 'Your Clinic',
    supportEmail: 'frontdesk@yourclinic.com',
    supportPhone: '+91 9876543210',
    supportEmailSubject: 'Clinic Buddy contact request',
    consentShareBaseUrl: 'https://yourclinic.app/consent',
    backupMethodChannel: 'com.alafdental/backup',
    backupFilePrefix: 'clinic-backup',
    backupDirectoryName: 'Clinic Backup',
    aboutMessage:
        'Clinic Buddy helps manage patients, visits, staff availability, clinical notes, and billing from one mobile workspace.',
    helpSupportMessage:
        'For app login, backup, import, sync, or technical help, contact the app provider support team.',
    consentMessageTemplate:
        'Please review and sign your clinic consent form: {link}\n\nThis link expires in 7 days.\n\n- Clinic Buddy',
    clinicLogoPath: '',
  );

  static const List<String> defaultConsentConditions = [
    'I confirm that the information provided is accurate.',
    'I consent to clinical examination, diagnosis, and treatment planning.',
    'I understand treatment benefits, risks, alternatives, and estimated costs.',
    'I consent to prescriptions, investigations, photos, and records needed for care.',
    'I agree to clinic privacy, billing, and appointment policies.',
  ];
}
