import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// {@template clinic_config}
/// Clinic branding and configuration model that allows each clinic to
/// customize the app with their own branding, settings, and features.
///
/// This model is responsible for:
/// - Storing clinic-specific configuration (name, type, branding)
/// - Managing clinic customization (colors, logo, contact info)
/// - Feature management (enable/disable features per clinic)
/// - Persistence (local storage via SharedPreferences)
/// - JSON serialization/deserialization
/// {@endtemplate}
class ClinicConfig {
  /// Creates a new [ClinicConfig] instance.
  ///
  /// All parameters are required for explicit configuration.
  const ClinicConfig({
    required this.clinicId,
    required this.clinicName,
    required this.clinicType, // e.g., 'Dental', 'General', 'Pediatric'
    required this.clinicAddress,
    required this.clinicPhone,
    required this.clinicEmail,
    required this.clinicWebsite,
    required this.logoUrl,
    required this.primaryColor, // Hex color string
    required this.secondaryColor, // Hex color string
    required this.supportEmail,
    required this.supportPhone,
    required this.supportWebsite,
    required this.consentShareBaseUrl,
    required this.consentMessageTemplate,
    required this.aboutMessage,
    required this.helpSupportMessage,
    required this.features, // List of enabled features
    required this.createdAt,
    required this.updatedAt,
  });

  /// Unique clinic identifier, typically the user's UID
  final String clinicId;

  /// Display name of the clinic
  final String clinicName;

  /// Type of clinic (e.g., 'Dental', 'General Practice', 'Pediatric')
  final String clinicType;

  /// Full address of the clinic
  final String clinicAddress;

  /// Primary contact phone number
  final String clinicPhone;

  /// Primary contact email address
  final String clinicEmail;

  /// Clinic website URL
  final String clinicWebsite;

  /// URL to clinic logo image
  final String logoUrl;

  /// Primary brand color in hex format (e.g., '#0F766E')
  final String primaryColor;

  /// Secondary brand color in hex format (e.g., '#3157C9')
  final String secondaryColor;

  /// Support team email address
  final String supportEmail;

  /// Support team phone number
  final String supportPhone;

  /// Support website URL
  final String supportWebsite;

  /// Base URL for sharing consent forms
  final String consentShareBaseUrl;

  /// Template for consent messages with {link} placeholder
  final String consentMessageTemplate;

  /// About message displayed to users
  final String aboutMessage;

  /// Help and support message displayed to users
  final String helpSupportMessage;

  /// List of enabled features for this clinic
  final List<String> features;

  /// Configuration creation timestamp
  final DateTime createdAt;

  /// Last configuration update timestamp
  final DateTime updatedAt;

  /// Check if a feature is enabled for this clinic
  ///
  /// Returns `true` if the [featureName] is in the features list
  bool isFeatureEnabled(String featureName) {
    return features.contains(featureName);
  }

  /// Get primary color as Flutter Color object
  ///
  /// Parses [primaryColor] hex string to Flutter Color.
  /// Returns default clinical teal color (#0F766E) if parsing fails
  Color getPrimaryColor() {
    try {
      return Color(int.parse(primaryColor.replaceFirst('#', '0xff')));
    } catch (_) {
      return const Color(0xFF0F766E); // Default clinical teal
    }
  }

  /// Get secondary color as Flutter Color object
  ///
  /// Parses [secondaryColor] hex string to Flutter Color.
  /// Returns default blue color (#3157C9) if parsing fails
  Color getSecondaryColor() {
    try {
      return Color(int.parse(secondaryColor.replaceFirst('#', '0xff')));
    } catch (_) {
      return const Color(0xFF3157C9); // Default blue
    }
  }

  /// Generate consent share link
  ///
  /// Creates a shareable link for consent forms using [userUid] and [consentId]
  /// Returns a properly formatted URL based on [consentShareBaseUrl]
  String consentShareLink({
    required String userUid,
    required String consentId,
  }) {
    final trimmedBase = consentShareBaseUrl.trim();
    Uri baseUri;
    try {
      baseUri = Uri.parse(trimmedBase.isEmpty
          ? defaultConfig.consentShareBaseUrl
          : trimmedBase);
    } catch (_) {
      baseUri = Uri.parse(defaultConfig.consentShareBaseUrl);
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

  /// Get formatted consent message with link
  ///
  /// Replaces {link} placeholder in [consentMessageTemplate] with actual link
  String consentMessageForLink(String shareLink) {
    return consentMessageTemplate.replaceAll('{link}', shareLink);
  }

  /// Currently active clinic configuration for the app
  static ClinicConfig current = defaultConfig;

  /// Key for storing clinic config in SharedPreferences
  static const String _prefsKey = 'clinic_config_v1';

  /// Creates a [ClinicConfig] from a JSON map
  ///
  /// Uses default values for missing fields to ensure backward compatibility
  factory ClinicConfig.fromJson(Map<String, dynamic> json) {
    return ClinicConfig(
      clinicId: json['clinicId'] as String? ?? defaultConfig.clinicId,
      clinicName: json['clinicName'] as String? ?? defaultConfig.clinicName,
      clinicType: json['clinicType'] as String? ?? defaultConfig.clinicType,
      clinicAddress:
          json['clinicAddress'] as String? ?? defaultConfig.clinicAddress,
      clinicPhone: json['clinicPhone'] as String? ?? defaultConfig.clinicPhone,
      clinicEmail: json['clinicEmail'] as String? ?? defaultConfig.clinicEmail,
      clinicWebsite:
          json['clinicWebsite'] as String? ?? defaultConfig.clinicWebsite,
      logoUrl: json['logoUrl'] as String? ?? defaultConfig.logoUrl,
      primaryColor:
          json['primaryColor'] as String? ?? defaultConfig.primaryColor,
      secondaryColor:
          json['secondaryColor'] as String? ?? defaultConfig.secondaryColor,
      supportEmail:
          json['supportEmail'] as String? ?? defaultConfig.supportEmail,
      supportPhone:
          json['supportPhone'] as String? ?? defaultConfig.supportPhone,
      supportWebsite:
          json['supportWebsite'] as String? ?? defaultConfig.supportWebsite,
      consentShareBaseUrl: json['consentShareBaseUrl'] as String? ??
          defaultConfig.consentShareBaseUrl,
      consentMessageTemplate: json['consentMessageTemplate'] as String? ??
          defaultConfig.consentMessageTemplate,
      aboutMessage:
          json['aboutMessage'] as String? ?? defaultConfig.aboutMessage,
      helpSupportMessage: json['helpSupportMessage'] as String? ??
          defaultConfig.helpSupportMessage,
      features: List<String>.from(
          json['features'] as List? ?? defaultConfig.features),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : defaultConfig.createdAt,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'] as String)
          : defaultConfig.updatedAt,
    );
  }

  /// Converts [ClinicConfig] to a JSON map
  ///
  /// Suitable for Firestore storage or API transmission
  Map<String, dynamic> toJson() {
    return {
      'clinicId': clinicId,
      'clinicName': clinicName,
      'clinicType': clinicType,
      'clinicAddress': clinicAddress,
      'clinicPhone': clinicPhone,
      'clinicEmail': clinicEmail,
      'clinicWebsite': clinicWebsite,
      'logoUrl': logoUrl,
      'primaryColor': primaryColor,
      'secondaryColor': secondaryColor,
      'supportEmail': supportEmail,
      'supportPhone': supportPhone,
      'supportWebsite': supportWebsite,
      'consentShareBaseUrl': consentShareBaseUrl,
      'consentMessageTemplate': consentMessageTemplate,
      'aboutMessage': aboutMessage,
      'helpSupportMessage': helpSupportMessage,
      'features': features,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  /// Load clinic config from local storage into [current]
  ///
  /// Loads from SharedPreferences. Falls back to [defaultConfig] if not found
  /// or if deserialization fails. Should be called on app startup
  static Future<void> loadCurrent() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) {
      current = defaultConfig;
      return;
    }

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      current = ClinicConfig.fromJson(decoded);
    } catch (_) {
      current = defaultConfig;
    }
  }

  /// Save clinic config to local storage
  ///
  /// Persists this instance to SharedPreferences for offline access
  Future<void> saveToPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(toJson()));
  }

  /// Default clinic configuration used as fallback
  ///
  /// Used when no custom configuration is available. Provides sensible
  /// defaults for all clinic settings
  static final ClinicConfig defaultConfig = ClinicConfig(
    clinicId: 'default_clinic',
    clinicName: 'Your Clinic',
    clinicType: 'General',
    clinicAddress: '123 Main St, City, State 12345',
    clinicPhone: '+1 (866) 876-2428',
    clinicEmail: 'info@yourclinic.com',
    clinicWebsite: 'https://yourclinic.com',
    logoUrl: '',
    primaryColor: '#0F766E', // Clinical teal
    secondaryColor: '#3157C9', // Blue
    supportEmail: 'support@yourclinic.com',
    supportPhone: '+1 (866) 876-2428',
    supportWebsite: 'https://yourclinic.com/support',
    consentShareBaseUrl: 'https://yourclinic.app/consent',
    consentMessageTemplate:
        'Please review and sign your clinic consent form: {link}\n\nThis link expires in 7 days.\n\n- Your Clinic',
    aboutMessage:
        'Clinic Buddy helps manage patients, visits, staff availability, clinical notes, and billing from one mobile workspace.',
    helpSupportMessage:
        'For app login, backup, import, sync, or technical help, contact the app provider support team.',
    features: [
      'patient_management',
      'appointment_scheduling',
      'consent_forms',
      'billing',
      'staff_management',
      'medical_records',
    ],
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  /// Available clinic types
  static const List<String> clinicTypes = [
    'Dental',
    'General Practice',
    'Pediatric',
    'Orthopedic',
    'Cardiology',
    'Dermatology',
    'Eye Care',
    'Physical Therapy',
    'Psychology',
    'Other',
  ];

  /// Available features that can be toggled per clinic
  static const List<String> availableFeatures = [
    'patient_management',
    'appointment_scheduling',
    'consent_forms',
    'billing',
    'staff_management',
    'medical_records',
    'prescription_management',
    'treatment_planning',
    'photo_gallery',
    'patient_communication',
  ];
}
