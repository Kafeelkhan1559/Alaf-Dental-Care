import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_config.dart';
import '../models/clinic_config.dart';

/// {@template clinic_service}
/// Service for managing clinic configuration and multi-clinic operations
/// across the Clinic Buddy application.
///
/// Provides methods for:
/// - Loading clinic configuration from Firestore
/// - Saving clinic settings
/// - Initializing new clinic configurations
/// - Managing features per clinic
/// - Verifying user ownership of clinics
/// {@endtemplate}
class ClinicService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static const String _appConfigDocumentId = 'app_config';

  /// Get the current authenticated user's UID
  ///
  /// Returns null if no user is currently authenticated
  static String? get currentUserUid => _auth.currentUser?.uid;

  /// Load clinic configuration for a user from Firestore
  ///
  /// Retrieves the clinic configuration for the specified [userId].
  /// Falls back to [ClinicConfig.defaultConfig] if not found or on error.
  ///
  /// Parameters:
  ///   - [userId]: Optional user UID. Uses current user if not provided
  ///
  /// Returns the clinic configuration or default if not found
  static Future<ClinicConfig> loadClinicConfig({
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) {
      return ClinicConfig.defaultConfig;
    }

    try {
      final doc = await _firestore
          .collection('users')
          .doc(uid)
          .collection('clinic_config')
          .doc('config')
          .get();

      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        return ClinicConfig.fromJson(data);
      }
    } catch (e) {
      debugPrint('Error loading clinic config: $e');
    }

    return ClinicConfig.defaultConfig;
  }

  /// Load the active app configuration for a clinic.
  ///
  /// Firestore is the source of truth when available. Local preferences are
  /// still used as an offline fallback so existing installations continue to
  /// work without forcing setup again.
  static Future<AppConfig> loadAppConfig({
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) {
      return AppConfig.current;
    }

    try {
      final doc = await _firestore
          .collection('users')
          .doc(uid)
          .collection('clinic_config')
          .doc(_appConfigDocumentId)
          .get();

      if (doc.exists) {
        final config = AppConfig.fromJson(doc.data() as Map<String, dynamic>);
        AppConfig.current = config;
        await config.saveToPreferences();
        return config;
      }
    } catch (e) {
      debugPrint('Error loading app config: $e');
    }

    return AppConfig.current;
  }

  /// Save clinic branding and app settings for the authenticated clinic.
  static Future<void> saveAppConfig({
    required AppConfig config,
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) throw Exception('User not authenticated');

    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('clinic_config')
          .doc(_appConfigDocumentId)
          .set(config.toJson());

      await config.saveToPreferences();
      AppConfig.current = config;
    } catch (e) {
      debugPrint('Error saving app config: $e');
      rethrow;
    }
  }

  /// Save clinic configuration to Firestore
  ///
  /// Persists the clinic configuration to Firestore and local storage.
  /// Updates both remote (Firestore) and local (SharedPreferences) data.
  ///
  /// Parameters:
  ///   - [config]: The clinic configuration to save
  ///   - [userId]: Optional user UID. Uses current user if not provided
  ///
  /// Throws [Exception] if user is not authenticated
  static Future<void> saveClinicConfig({
    required ClinicConfig config,
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) throw Exception('User not authenticated');

    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('clinic_config')
          .doc('config')
          .set(config.toJson());

      // Also save to local preferences
      await config.saveToPreferences();
      ClinicConfig.current = config;
    } catch (e) {
      debugPrint('Error saving clinic config: $e');
      rethrow;
    }
  }

  /// Create a clinic configuration on first setup
  ///
  /// Initializes a new clinic configuration with the provided information.
  /// Uses default values for optional fields not provided.
  ///
  /// Parameters:
  ///   - [clinicName]: Display name of the clinic (required)
  ///   - [clinicType]: Type of clinic, e.g., 'Dental', 'General'
  ///   - [clinicAddress]: Full clinic address
  ///   - [clinicPhone]: Contact phone number
  ///   - [clinicEmail]: Contact email address
  ///   - [userId]: Optional user UID. Uses current user if not provided
  ///
  /// Throws [Exception] if user is not authenticated
  static Future<void> setupClinicConfig({
    required String clinicName,
    required String clinicType,
    required String clinicAddress,
    required String clinicPhone,
    required String clinicEmail,
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) throw Exception('User not authenticated');

    final config = ClinicConfig(
      clinicId: uid,
      clinicName: clinicName,
      clinicType: clinicType,
      clinicAddress: clinicAddress,
      clinicPhone: clinicPhone,
      clinicEmail: clinicEmail,
      clinicWebsite: ClinicConfig.defaultConfig.clinicWebsite,
      logoUrl: '',
      primaryColor: ClinicConfig.defaultConfig.primaryColor,
      secondaryColor: ClinicConfig.defaultConfig.secondaryColor,
      supportEmail: clinicEmail,
      supportPhone: clinicPhone,
      supportWebsite: ClinicConfig.defaultConfig.supportWebsite,
      consentShareBaseUrl: ClinicConfig.defaultConfig.consentShareBaseUrl,
      consentMessageTemplate: ClinicConfig.defaultConfig.consentMessageTemplate,
      aboutMessage: ClinicConfig.defaultConfig.aboutMessage,
      helpSupportMessage: ClinicConfig.defaultConfig.helpSupportMessage,
      features: ClinicConfig.defaultConfig.features,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await saveClinicConfig(config: config, userId: uid);
  }

  /// Update a specific clinic setting
  ///
  /// Updates a single field in the clinic configuration and updates the
  /// 'updatedAt' timestamp automatically.
  ///
  /// Parameters:
  ///   - [key]: The setting key to update (must match ClinicConfig field)
  ///   - [value]: The new value for the setting
  ///   - [userId]: Optional user UID. Uses current user if not provided
  ///
  /// Throws [Exception] if user is not authenticated
  static Future<void> updateClinicSetting({
    required String key,
    required dynamic value,
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) throw Exception('User not authenticated');

    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('clinic_config')
          .doc('config')
          .update({
        key: value,
        'updatedAt': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Error updating clinic setting: $e');
      rethrow;
    }
  }

  /// Toggle a feature enabled/disabled for the clinic
  ///
  /// Adds or removes a feature from the clinic's enabled features list.
  ///
  /// Parameters:
  ///   - [featureName]: The feature to toggle (from ClinicConfig.availableFeatures)
  ///   - [userId]: Optional user UID. Uses current user if not provided
  ///
  /// Throws [Exception] if user is not authenticated
  static Future<void> toggleFeature({
    required String featureName,
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) throw Exception('User not authenticated');

    try {
      final config = await loadClinicConfig(userId: uid);
      final features = List<String>.from(config.features);

      if (features.contains(featureName)) {
        features.remove(featureName);
      } else {
        features.add(featureName);
      }

      await updateClinicSetting(
        key: 'features',
        value: features,
        userId: uid,
      );
    } catch (e) {
      debugPrint('Error toggling feature: $e');
      rethrow;
    }
  }

  /// Delete clinic configuration from Firestore
  ///
  /// Removes the clinic configuration document. Useful for cleanup
  /// or when resetting a clinic.
  ///
  /// Parameters:
  ///   - [userId]: Optional user UID. Uses current user if not provided
  ///
  /// Throws [Exception] if user is not authenticated
  static Future<void> deleteClinicConfig({
    String? userId,
  }) async {
    final uid = userId ?? currentUserUid;
    if (uid == null) throw Exception('User not authenticated');

    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('clinic_config')
          .doc('config')
          .delete();
    } catch (e) {
      debugPrint('Error deleting clinic config: $e');
      rethrow;
    }
  }

  /// Get all available clinic types
  ///
  /// Returns list of predefined clinic types that can be selected
  static List<String> getClinicTypes() => ClinicConfig.clinicTypes;

  /// Get all available features that can be toggled per clinic
  ///
  /// Returns list of features that can be enabled/disabled per clinic
  static List<String> getAvailableFeatures() => ClinicConfig.availableFeatures;

  /// Verify that a user owns the specified clinic
  ///
  /// Checks if the user's clinic configuration matches the clinic being verified.
  ///
  /// Parameters:
  ///   - [userId]: The user ID to verify
  ///   - [clinicId]: Optional clinic ID. Uses userId if not provided
  ///
  /// Returns true if user owns the clinic, false otherwise
  static Future<bool> userOwnsClinic({
    required String userId,
    String? clinicId,
  }) async {
    try {
      final clinicIdToCheck = clinicId ?? userId;
      final doc = await _firestore
          .collection('users')
          .doc(userId)
          .collection('clinic_config')
          .doc('config')
          .get();

      if (!doc.exists) return false;
      final data = doc.data() as Map<String, dynamic>;
      return (data['clinicId'] ?? userId) == clinicIdToCheck;
    } catch (_) {
      return false;
    }
  }
}
