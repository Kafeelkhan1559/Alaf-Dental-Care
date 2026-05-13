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

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    return AppConfig(
      appName: json['appName'] as String? ?? defaultConfig.appName,
      clinicName: json['clinicName'] as String? ?? defaultConfig.clinicName,
      supportEmail:
          json['supportEmail'] as String? ?? defaultConfig.supportEmail,
      supportPhone:
          json['supportPhone'] as String? ?? defaultConfig.supportPhone,
      supportEmailSubject: json['supportEmailSubject'] as String? ??
          defaultConfig.supportEmailSubject,
      consentShareBaseUrl: json['consentShareBaseUrl'] as String? ??
          defaultConfig.consentShareBaseUrl,
      backupMethodChannel: json['backupMethodChannel'] as String? ??
          defaultConfig.backupMethodChannel,
      backupFilePrefix:
          json['backupFilePrefix'] as String? ?? defaultConfig.backupFilePrefix,
      backupDirectoryName: json['backupDirectoryName'] as String? ??
          defaultConfig.backupDirectoryName,
      aboutMessage:
          json['aboutMessage'] as String? ?? defaultConfig.aboutMessage,
      helpSupportMessage: json['helpSupportMessage'] as String? ??
          defaultConfig.helpSupportMessage,
      consentMessageTemplate: json['consentMessageTemplate'] as String? ??
          defaultConfig.consentMessageTemplate,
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
    appName: 'Dental Clinic Assistant',
    clinicName: 'Your Dental Clinic',
    supportEmail: 'support@dentalclinic.app',
    supportPhone: '+000000000000',
    supportEmailSubject: 'Dental Clinic support request',
    consentShareBaseUrl: 'https://dentalclinic.app/consent',
    backupMethodChannel: 'com.dentalclinic/backup',
    backupFilePrefix: 'dental-clinic-backup',
    backupDirectoryName: 'Dental Clinic Backup',
    aboutMessage:
        'Dental Clinic Assistant helps manage patients, visits, staff availability, clinical notes, and billing drafts from one mobile workspace.',
    helpSupportMessage:
        'Need help with account access, backup/import, or patient data? Contact clinic support using the options below.',
    consentMessageTemplate:
        'Please review and sign your dental consent form: {link}\n\nThis link expires in 7 days.\n\n- Dental Clinic Assistant',
    clinicLogoPath: '',
  );

  static const List<String> defaultConsentConditions = [
    'I confirm that the information provided is accurate.',
    'I consent to dental examination, diagnosis, and treatment planning.',
    'I understand treatment benefits, risks, alternatives, and estimated costs.',
    'I consent to prescriptions, X-rays, photos, and records needed for care.',
    'I agree to clinic privacy, billing, and appointment policies.',
  ];
}
