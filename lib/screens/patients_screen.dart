import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/dental_logo.dart';
import '../models/app_config.dart';
import '../models/patient.dart';
import '../models/consent_form.dart';
import 'clinic_settings_screen.dart';
import 'consent_forms_screen.dart';

const String _userProfilePhotoPathKey = 'user_profile_photo_path';
const String _notificationPrefsKeyVisitReminders =
    'user_notification_visitReminders';
const String _notificationPrefsKeyStaffAlerts = 'user_notification_staffAlerts';
const String _notificationPrefsKeyBillingAlerts =
    'user_notification_billingAlerts';
MethodChannel get _backupMethodChannel =>
    MethodChannel(AppConfig.current.backupMethodChannel);

// ─── Model ────────────────────────────────────────────────────────────────────
// ─── Scheduling Helpers ──────────────────────────────────────────────────────

const List<int> _defaultAvailableWeekdays = [
  DateTime.monday,
  DateTime.tuesday,
  DateTime.wednesday,
  DateTime.thursday,
  DateTime.friday,
  DateTime.saturday,
  DateTime.sunday,
];

const int _defaultAvailabilityStartMinutes = 9 * 60;
const int _defaultAvailabilityEndMinutes = 18 * 60;
const int _staffAvailabilityEarliestMinutes = 0;
const int _staffAvailabilityLatestMinutes = 24 * 60;
const int _staffAvailabilityStepMinutes = 15;
const int _clinicSlotDurationMinutes = 60;

const List<String> _defaultConsentConditions =
    AppConfig.defaultConsentConditions;

class _ClinicDoctors {
  static const List<String> fallbackNames = [
    'Sarah Wilson',
    'James Chen',
    'Elena Rossi',
  ];

  static const List<String> fallbackSpecialties = [
    'General Physician',
    'Pediatrician',
    'Dermatologist',
  ];
}

final List<TimeOfDay> _clinicSlots = List.generate(9, (index) {
  final minutesFromOpening = index * _clinicSlotDurationMinutes;
  return TimeOfDay(
    hour: 9 + minutesFromOpening ~/ 60,
    minute: minutesFromOpening % 60,
  );
});

List<TimeOfDay> _appointmentSlotsForDoctor(
  StaffMember? doctor,
  DateTime date,
) {
  if (doctor == null) return _clinicSlots;

  final slots = <TimeOfDay>[];
  for (var minutes = doctor.availableStartMinutes;
      minutes + _clinicSlotDurationMinutes <= doctor.availableEndMinutes;
      minutes += _clinicSlotDurationMinutes) {
    final slot = TimeOfDay(
      hour: minutes ~/ 60,
      minute: minutes % 60,
    );
    if (doctor.isAvailableFor(date, slot)) {
      slots.add(slot);
    }
  }

  return slots;
}

DateTime? _parseVisitDateTime(Patient patient) {
  return patient.visitDateTime;
}

DateTime _dateOnly(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

String _dateKey(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

DateTime _combineDateAndTime(DateTime date, TimeOfDay time) {
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

bool _isFutureSlot(DateTime date, TimeOfDay slot) {
  return _combineDateAndTime(date, slot).isAfter(DateTime.now());
}

String _formatVisitDateTime(BuildContext context, DateTime dateTime) {
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatMediumDate(dateTime)}, ${TimeOfDay.fromDateTime(dateTime).format(context)}';
}

String _formatCurrency(int amount) => 'INR $amount';

String _formatBillingDate(BuildContext context, String isoDate) {
  final parsed = DateTime.tryParse(isoDate);
  if (parsed == null) return isoDate;
  return _formatVisitDateTime(context, parsed);
}

String _generateVisitId(String patientId, DateTime visitAt) {
  return '${patientId}_${visitAt.millisecondsSinceEpoch}_${DateTime.now().millisecondsSinceEpoch}';
}

BillingRecord? _billingRecordForVisit(Patient patient, DateTime visitAt) {
  final visitAtIso = visitAt.toIso8601String();

  if (patient.nextVisitId.isNotEmpty) {
    for (final record in patient.billingRecords) {
      if (record.id == patient.nextVisitId) {
        return record;
      }
    }
  }

  for (final record in patient.billingRecords) {
    if (record.visitAt == visitAtIso) {
      return record;
    }
  }

  return null;
}

bool _doesBillingRecordApplyToVisit(
  Patient patient,
  BillingRecord record,
  DateTime visitAt,
) {
  final visitAtIso = visitAt.toIso8601String();
  if (patient.nextVisitId.isNotEmpty && record.id == patient.nextVisitId) {
    return true;
  }

  return record.visitAt == visitAtIso;
}

Future<Uint8List> _buildPatientConsultFormPdf(
  BuildContext context,
  Patient patient,
) async {
  final document = pw.Document();
  final generatedOn = MaterialLocalizations.of(context).formatFullDate(
    DateTime.now(),
  );
  final nextVisit = _parseVisitDateTime(patient);
  final visitLabel = nextVisit == null
      ? 'Not scheduled'
      : _formatVisitDateTime(context, nextVisit);
  final treatments = patient.treatments.isEmpty
      ? 'Not recorded'
      : patient.treatments.join(', ');
  final toothSummary = patient.toothRecords.isEmpty
      ? 'Not recorded'
      : patient.toothRecords
          .map((record) =>
              '${record.toothNumber}: ${record.status}${record.treatment.isEmpty ? '' : ' (${record.treatment})'}')
          .join(', ');
  final prescriptionSummary = patient.prescriptions.isEmpty
      ? 'Not recorded'
      : patient.prescriptions
          .map((item) =>
              '${item.medicine}${item.dose.isEmpty ? '' : ' - ${item.dose}'}')
          .join(', ');
  final consentSummary = patient.consentForms.isEmpty
      ? 'Not recorded'
      : patient.consentForms.join(', ');
  final consentSignature = patient.consentSignature.trim().isEmpty
      ? patient.name
      : patient.consentSignature;

  pw.Widget infoRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 7),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 120,
            child: pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.grey700,
              ),
            ),
          ),
          pw.Expanded(
            child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }

  pw.Widget checkLine(String text, bool checked) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: 10,
            height: 10,
            margin: const pw.EdgeInsets.only(top: 1, right: 8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey700, width: 1),
            ),
            child: checked
                ? pw.Container(
                    width: 6,
                    height: 6,
                    margin: const pw.EdgeInsets.all(1.5),
                    color: PdfColors.grey700,
                  )
                : null,
          ),
          pw.Expanded(
            child: pw.Text(text, style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }

  document.addPage(
    pw.MultiPage(
      pageTheme: const pw.PageTheme(
        margin: pw.EdgeInsets.all(32),
      ),
      build: (_) => [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  AppConfig.current.appName,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Patient Consultation & Consent Form',
                  style: const pw.TextStyle(
                    fontSize: 12,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                patient.patientId,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 20),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            border: pw.Border.all(color: PdfColors.grey300),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Patient Details',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              infoRow('Name', patient.name),
              infoRow('Age / Gender', '${patient.age} / ${patient.gender}'),
              infoRow('Mobile', patient.phone),
              infoRow(
                'Doctor',
                patient.assignedDoctor.isEmpty
                    ? 'Not assigned'
                    : patient.assignedDoctor,
              ),
              infoRow('Visit', visitLabel),
              infoRow('Treatments', treatments),
              infoRow('Tooth Map', toothSummary),
              infoRow('Prescription', prescriptionSummary),
              infoRow(
                'Estimate',
                patient.estimateNotes.isEmpty
                    ? 'Not recorded'
                    : patient.estimateNotes,
              ),
              infoRow('Consent Forms', consentSummary),
              infoRow('Consent Signature', consentSignature),
              infoRow(
                'Current Medications',
                patient.currentMedications.isEmpty
                    ? 'Not recorded'
                    : patient.currentMedications,
              ),
              infoRow(
                'Social History',
                patient.socialHistory.isEmpty
                    ? 'Not recorded'
                    : patient.socialHistory,
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 18),
        pw.Text(
          'Consent & Terms',
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        ..._defaultConsentConditions.map((condition) {
          final agreed = patient.consentForms.contains(condition);
          return checkLine(condition, agreed);
        }),
        pw.SizedBox(height: 24),
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(height: 1, color: PdfColors.grey600),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    'Patient Signature',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 24),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(height: 1, color: PdfColors.grey600),
                  pw.SizedBox(height: 6),
                  pw.Text('Date', style: const pw.TextStyle(fontSize: 9)),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Row(
          children: [
            pw.Expanded(
              child: pw.Text(
                patient.name,
                style:
                    pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.SizedBox(width: 24),
            pw.Expanded(
              child: pw.Text(
                generatedOn,
                style: const pw.TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 28),
        pw.Divider(color: PdfColors.grey300),
        pw.Text(
          'Generated from ${AppConfig.current.appName.toUpperCase()} on $generatedOn',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ],
    ),
  );

  return document.save();
}

class _ScheduleVisitRequest {
  const _ScheduleVisitRequest({
    this.patient,
    this.doctorName,
    this.date,
    this.slot,
    this.cancel = false,
  });

  final Patient? patient;
  final String? doctorName;
  final DateTime? date;
  final TimeOfDay? slot;
  final bool cancel;
}

// ─── Screen ───────────────────────────────────────────────────────────────────

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({super.key});

  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  static const String _patientsStorageKey = 'patients_records_v1';
  static const String _staffStorageKey = 'staff_records_v1';

  int _currentTab = 0;
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';

  bool _isLoadingPatients = true;

  final List<Patient> _patients = [];
  final List<StaffMember> _staff = [];
  List<Patient> _scheduledPatients = const [];
  List<String> _scheduleDoctorNames = _ClinicDoctors.fallbackNames;
  List<String> _scheduleDoctorSpecialties = _ClinicDoctors.fallbackSpecialties;
  Map<String, StaffMember> _scheduleDoctorAvailability = const {};

  List<Patient> get _filtered {
    if (_searchQuery.isEmpty) return _patients;
    final q = _searchQuery.toLowerCase();
    return _patients.where((p) {
      return p.searchableText.contains(q) || p.phone.contains(q);
    }).toList();
  }

  void _rebuildPatientDerivedData() {
    final scheduled = <({Patient patient, DateTime visitAt})>[];

    for (final patient in _patients) {
      final visitAt = patient.visitDateTime;
      if (visitAt != null) {
        scheduled.add((patient: patient, visitAt: visitAt));
      }
    }

    scheduled.sort((a, b) => a.visitAt.compareTo(b.visitAt));
    _scheduledPatients = List.unmodifiable(
      scheduled.map((entry) => entry.patient),
    );
  }

  void _rebuildStaffDerivedData() {
    final doctors = _staff.where((member) => member.isDoctor).toList();
    doctors.sort((a, b) => a.name.compareTo(b.name));

    if (doctors.isEmpty) {
      _scheduleDoctorNames = _ClinicDoctors.fallbackNames;
      _scheduleDoctorSpecialties = _ClinicDoctors.fallbackSpecialties;
      _scheduleDoctorAvailability = const {};
      return;
    }

    _scheduleDoctorNames =
        List.unmodifiable(doctors.map((doctor) => doctor.name));
    _scheduleDoctorSpecialties = List.unmodifiable(
      doctors.map(
        (doctor) => doctor.specialization.isEmpty
            ? 'General Dentist'
            : doctor.specialization,
      ),
    );
    _scheduleDoctorAvailability = Map.unmodifiable({
      for (final doctor in doctors) doctor.name: doctor,
    });
  }

  @override
  void initState() {
    super.initState();
    _loadPatients();
    _loadStaff();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _handleSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (!mounted || value == _searchQuery) return;
      setState(() => _searchQuery = value);
    });
  }

  Future<void> _loadPatients() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final snapshot = await _patientsCollection(user.uid).get();
      final patients = snapshot.docs.map((doc) {
        return Patient.fromJson({
          ...doc.data(),
          'id': doc.id,
        });
      }).toList()
        ..sort((a, b) => b.id.compareTo(a.id));

      if (!mounted) return;

      if (patients.isNotEmpty) {
        setState(() {
          _patients
            ..clear()
            ..addAll(patients);
          _rebuildPatientDerivedData();
          _isLoadingPatients = false;
        });
        await _savePatientsToLocalCache();
        return;
      }

      final localPatients = await _loadPatientsFromLocalCache();
      if (localPatients.isEmpty) {
        setState(() => _isLoadingPatients = false);
        return;
      }

      setState(() {
        _patients
          ..clear()
          ..addAll(localPatients);
        _rebuildPatientDerivedData();
        _isLoadingPatients = false;
      });
      await _savePatients();
    } catch (_) {
      final localPatients = await _loadPatientsFromLocalCache();
      if (!mounted) {
        setState(() => _isLoadingPatients = false);
        return;
      }

      setState(() {
        _patients
          ..clear()
          ..addAll(localPatients);
        _rebuildPatientDerivedData();
        _isLoadingPatients = false;
      });
    }
  }

  Future<void> _savePatients() async {
    await _savePatientsToLocalCache();

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final batch = FirebaseFirestore.instance.batch();
    final collection = _patientsCollection(user.uid);

    for (final patient in _patients) {
      batch.set(collection.doc(patient.id), patient.toJson());
    }

    await batch.commit();
  }

  Future<void> _savePatientWithFallbackMessage(Patient patient) async {
    try {
      await _savePatientsToLocalCache();

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      await _patientsCollection(user.uid).doc(patient.id).set(patient.toJson());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Saved on this device. Server sync needs network access and Firestore permissions.',
          ),
        ),
      );
    }
  }

  CollectionReference<Map<String, dynamic>> _patientsCollection(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('patients');
  }

  Future<List<Patient>> _loadPatientsFromLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final rawPatients = prefs.getString(_patientsStorageKey);
    if (rawPatients == null || rawPatients.isEmpty) return [];

    try {
      final decoded = jsonDecode(rawPatients) as List<dynamic>;
      return decoded
          .map((item) => Patient.fromJson(item as Map<String, dynamic>))
          .where((patient) => patient.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePatientsToLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      _patients.map((patient) => patient.toJson()).toList(),
    );
    await prefs.setString(_patientsStorageKey, encoded);
  }

  Future<void> _loadStaff() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final snapshot = await _staffCollection(user.uid).get();
      final staff = snapshot.docs.map((doc) {
        return StaffMember.fromJson({
          ...doc.data(),
          'id': doc.id,
        });
      }).toList()
        ..sort((a, b) => a.name.compareTo(b.name));

      if (!mounted) return;

      if (staff.isNotEmpty) {
        setState(() {
          _staff
            ..clear()
            ..addAll(staff);
          _rebuildStaffDerivedData();
        });
        await _saveStaffToLocalCache();
        return;
      }

      final localStaff = await _loadStaffFromLocalCache();
      if (localStaff.isEmpty) {
        return;
      }

      setState(() {
        _staff
          ..clear()
          ..addAll(localStaff);
        _rebuildStaffDerivedData();
      });
      await _saveStaff();
    } catch (_) {
      final localStaff = await _loadStaffFromLocalCache();
      if (!mounted) {
        return;
      }

      setState(() {
        _staff
          ..clear()
          ..addAll(localStaff);
        _rebuildStaffDerivedData();
      });
    }
  }

  Future<void> _saveStaff() async {
    await _saveStaffToLocalCache();

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final batch = FirebaseFirestore.instance.batch();
    final collection = _staffCollection(user.uid);

    for (final member in _staff) {
      batch.set(collection.doc(member.id), member.toJson());
    }

    await batch.commit();
  }

  Future<void> _saveStaffMemberWithFallbackMessage(StaffMember member) async {
    try {
      await _saveStaffToLocalCache();

      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      await _staffCollection(user.uid).doc(member.id).set(member.toJson());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Staff saved on this device. Server sync needs network access and Firestore permissions.',
          ),
        ),
      );
    }
  }

  CollectionReference<Map<String, dynamic>> _staffCollection(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('staff');
  }

  Future<List<StaffMember>> _loadStaffFromLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final rawStaff = prefs.getString(_staffStorageKey);
    if (rawStaff == null || rawStaff.isEmpty) return [];

    try {
      final decoded = jsonDecode(rawStaff) as List<dynamic>;
      return decoded
          .map((item) => StaffMember.fromJson(item as Map<String, dynamic>))
          .where((member) => member.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveStaffToLocalCache() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      _staff.map((member) => member.toJson()).toList(),
    );
    await prefs.setString(_staffStorageKey, encoded);
  }

  Future<void> _backupAppDataToLocalDevice() async {
    final user = FirebaseAuth.instance.currentUser;
    final now = DateTime.now();
    final timestamp = now
        .toIso8601String()
        .replaceAll(RegExp(r'[:.]'), '-')
        .replaceFirst(RegExp(r'-\d{3,6}$'), '');
    final fileName = '${AppConfig.current.backupFilePrefix}-$timestamp.json';
    final backup = <String, dynamic>{
      'app': AppConfig.current.appName,
      'schemaVersion': 1,
      'createdAt': now.toIso8601String(),
      'user': {
        'uid': user?.uid,
        'email': user?.email,
        'displayName': user?.displayName,
      },
      'patients': _patients.map((patient) => patient.toJson()).toList(),
      'staff': _staff.map((member) => member.toJson()).toList(),
    };

    try {
      final path =
          await _backupMethodChannel.invokeMethod<String>('saveBackup', {
        'fileName': fileName,
        'content': const JsonEncoder.withIndent('  ').convert(backup),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            path == null || path.isEmpty
                ? 'Backup saved to Downloads.'
                : 'Backup saved to $path.',
          ),
        ),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not create backup.')),
      );
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Local backup is available on Android builds.'),
        ),
      );
    }
  }

  Future<List<String>> _listLocalBackups() async {
    try {
      final rawBackups = await _backupMethodChannel.invokeMethod<List<dynamic>>(
        'listBackups',
      );
      return rawBackups?.whereType<String>().toList() ?? [];
    } on PlatformException {
      return [];
    } on MissingPluginException {
      return [];
    }
  }

  Future<String> _loadBackupFromLocalDevice(String fileName) async {
    try {
      final content = await _backupMethodChannel.invokeMethod<String>(
        'loadBackup',
        {'fileName': fileName},
      );

      if (content == null || content.isEmpty) {
        throw PlatformException(
          code: 'EMPTY_BACKUP',
          message: 'Selected backup was empty or could not be loaded.',
        );
      }
      return content;
    } on PlatformException {
      rethrow;
    } on MissingPluginException {
      throw PlatformException(
        code: 'NO_PLATFORM_SUPPORT',
        message: 'Local backup import is available on Android builds.',
      );
    }
  }

  Future<String?> _showBackupImportSheet() async {
    final backups = await _listLocalBackups();
    if (!mounted) return null;
    return showModalBottomSheet<String?>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ActionSheetFrame(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            const Gap(20),
            Text(
              'Import App Data',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 20),
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const Gap(8),
            Text(
              backups.isEmpty
                  ? 'No local backup files were found in Downloads/${AppConfig.current.backupDirectoryName}.'
                  : 'Choose a backup file to restore your local patients and staff records.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 13),
                color: AppTheme.textSecondary,
                height: 1.5,
              ),
            ),
            const Gap(16),
            if (backups.isEmpty)
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              )
            else
              ...backups.map(
                (fileName) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context, fileName),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        fileName,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 14),
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
            const Gap(12),
          ],
        ),
      ),
    );
  }

  Future<void> _importAppDataFromLocalDevice() async {
    try {
      final fileName = await _showBackupImportSheet();
      if (fileName == null) return;

      final content = await _loadBackupFromLocalDevice(fileName);
      final backup = jsonDecode(content) as Map<String, dynamic>;
      final patientsData = (backup['patients'] as List<dynamic>?) ?? [];
      final staffData = (backup['staff'] as List<dynamic>?) ?? [];

      final importedPatients = patientsData
          .whereType<Map<String, dynamic>>()
          .map((item) => Patient.fromJson(item))
          .where((patient) => patient.id.isNotEmpty)
          .toList();

      final importedStaff = staffData
          .whereType<Map<String, dynamic>>()
          .map((item) => StaffMember.fromJson(item))
          .where((member) => member.id.isNotEmpty)
          .toList();

      setState(() {
        _patients
          ..clear()
          ..addAll(importedPatients);
        _staff
          ..clear()
          ..addAll(importedStaff);
        _rebuildPatientDerivedData();
        _rebuildStaffDerivedData();
      });

      await _savePatients();
      await _saveStaff();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup imported successfully.')),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Could not import backup.')),
      );
    } on FormatException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Backup file was invalid or unsupported.')),
      );
    }
  }

  Widget _buildBody() {
    switch (_currentTab) {
      case 1:
        return _ScheduleTab(
          patients: _patients,
          scheduledPatients: _scheduledPatients,
          doctorNames: _scheduleDoctorNames,
          doctorSpecialties: _scheduleDoctorSpecialties,
          doctorAvailability: _scheduleDoctorAvailability,
          onScheduleVisit: _openScheduleVisitSheet,
          onMarkVisitPaid: _markVisitPaid,
        );
      case 2:
        return _ClinicalTab(
          patients: _patients,
          onOpenPatient: _openPatientDetail,
          onScheduleFollowUp: (patient) => _openScheduleVisitSheet(
            _ScheduleVisitRequest(patient: patient),
          ),
          onOpenStaff: _openStaffScreen,
        );
      case 3:
        return _BillingTab(
          patients: _patients,
          onOpenPatient: _openEditPatientSheet,
          onMarkInvoicePaid: _markInvoicePaid,
        );
      case 4:
        return _MeTab(
          onLogout: _handleLogout,
          onBackupData: _backupAppDataToLocalDevice,
          onImportData: _importAppDataFromLocalDevice,
        );
      default:
        return _PatientsTab(
          searchController: _searchController,
          searchQuery: _searchQuery,
          onSearchChanged: _handleSearchChanged,
          filtered: _filtered,
          isLoadingPatients: _isLoadingPatients,
          onAddPatient: _openAddPatientSheet,
          onCallPatient: _callPatient,
          onOpenPatient: _openPatientDetail,
          onOpenConsultForm: _openPatientConsultForm,
          onScheduleFollowUp: (patient) => _openScheduleVisitSheet(
            _ScheduleVisitRequest(patient: patient),
          ),
        );
    }
  }

  Future<void> _openAddPatientSheet() async {
    final patient = await showModalBottomSheet<Patient>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddPatientSheet(
        nextPatientNumber: _patients.length + 1,
      ),
    );

    if (patient == null || !mounted) return;

    setState(() {
      _patients.insert(0, patient);
      _rebuildPatientDerivedData();
      _searchQuery = '';
      _searchDebounce?.cancel();
      _searchController.clear();
    });
    await _savePatientWithFallbackMessage(patient);

    // Create consent form and send SMS after patient is saved
    if (patient.phone.isNotEmpty) {
      await _createAndSendConsentForm(patient);
    }
  }

  Future<void> _createAndSendConsentForm(Patient patient) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // Use a default template for new patients
      final defaultTemplate = ConsentTemplate(
        id: 'template-general',
        title: 'General Dental Treatment Consent',
        treatmentType: 'General Dental Care',
        content:
            '''I hereby consent to undergo dental treatment as recommended by the dentist.

I understand that:
1. Dental treatment may include examination, cleaning, fillings, or other procedures
2. The dentist will recommend the most appropriate treatment for my dental health
3. I have the right to ask questions and understand all procedures
4. I can withdraw consent at any time

I have been given the opportunity to discuss my treatment options and choose to proceed.''',
        sections: [
          'I understand the recommended treatment plan.',
          'I consent to necessary dental procedures.',
          'I will follow post-treatment care instructions.',
        ],
      );

      final now = DateTime.now();
      final formId = FirebaseFirestore.instance.collection('_').doc().id;
      final shareLink = AppConfig.current.consentShareLink(
        userUid: user.uid,
        consentId: formId,
      );

      final form = ConsentForm(
        id: formId,
        patientId: patient.id,
        patientName: patient.name,
        patientPhone: patient.phone,
        patientAge: patient.age,
        templateId: defaultTemplate.id,
        treatmentType: defaultTemplate.treatmentType,
        title: defaultTemplate.title,
        content: defaultTemplate.content,
        sections: defaultTemplate.sections,
        shareLink: shareLink,
        createdBy: user.uid,
        createdAt: now,
        status: 'pending',
        expiresAt: now.add(const Duration(days: 7)),
      );

      // Save consent form to Firestore
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('consent_forms')
          .doc(formId)
          .set(form.toJson());

      // Send SMS or WhatsApp with consent form link
      final sent = await _sendConsentFormSMS(patient.phone, shareLink);

      if (mounted) {
        if (sent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  'Consent form created. WhatsApp/SMS is ready for ${patient.name}.'),
              backgroundColor: AppTheme.success,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  'Consent form created, but messaging could not be launched. Please share the link manually.'),
              backgroundColor: AppTheme.warning,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error creating consent form: $e'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Future<bool> _sendConsentFormSMS(String phoneNumber, String shareLink) async {
    final message = AppConfig.current.consentMessageForLink(shareLink);

    // Clean and normalize phone numbers for WhatsApp.
    final cleaned = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final whatsappNumber = _normalizeWhatsAppNumber(cleaned);

    final whatsappUri = Uri.parse(
      'whatsapp://send?phone=$whatsappNumber&text=${Uri.encodeComponent(message)}',
    );

    final whatsappFallbackUri = Uri.parse(
      'https://wa.me/$whatsappNumber?text=${Uri.encodeComponent(message)}',
    );

    final smsNumber = cleaned.startsWith('+') ? cleaned : cleaned;
    final smsUri = Uri(
      scheme: 'sms',
      path: smsNumber,
      queryParameters: {'body': message},
    );

    try {
      if (await canLaunchUrl(whatsappUri)) {
        await launchUrl(whatsappUri, mode: LaunchMode.externalApplication);
        return true;
      }

      if (await canLaunchUrl(whatsappFallbackUri)) {
        await launchUrl(whatsappFallbackUri,
            mode: LaunchMode.externalApplication);
        return true;
      }

      if (await canLaunchUrl(smsUri)) {
        await launchUrl(smsUri, mode: LaunchMode.externalApplication);
        return true;
      }
    } catch (e) {
      debugPrint('Failed to send consent form via WhatsApp/SMS: $e');
    }

    return false;
  }

  String _normalizeWhatsAppNumber(String cleanedNumber) {
    if (cleanedNumber.startsWith('+')) {
      return cleanedNumber.substring(1);
    }

    if (cleanedNumber.length == 10) {
      // Assume local Indian mobile number if no country code is present.
      return '91$cleanedNumber';
    }

    return cleanedNumber;
  }

  Future<Patient?> _openScheduleVisitSheet([
    _ScheduleVisitRequest request = const _ScheduleVisitRequest(),
  ]) async {
    if (request.cancel && request.patient != null) {
      // Cancel the visit and remove it from the schedule.
      final patient = request.patient!;
      final updatedPatient = patient.copyWith(
        nextVisit: 'Not scheduled',
        assignedDoctor: '',
        nextVisitAmount: 0,
        clearNextVisitAt: true,
        clearNextVisitId: true,
      );
      await _savePatientWithFallbackMessage(updatedPatient);
      setState(() {
        final index = _patients.indexWhere((item) => item.id == patient.id);
        if (index != -1) {
          _patients[index] = updatedPatient;
          _rebuildPatientDerivedData();
        }
      });
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Visit cancelled successfully.')),
      );
      return updatedPatient;
    }

    if (_patients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Add a patient before scheduling a visit.')),
      );
      return null;
    }

    final result = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScheduleVisitSheet(
        patients: _patients,
        scheduledPatients: _scheduledPatients,
        doctorNames: _scheduleDoctorNames,
        doctorAvailability: _scheduleDoctorAvailability,
        initialPatient: request.patient,
        initialDoctorName: request.doctorName,
        initialDate: request.date,
        initialSlot: request.slot,
        onMarkVisitPaid: _markVisitPaid,
        onCompleteVisit: _completeVisit,
      ),
    );

    if (result == null || !mounted) return null;

    if (result is _ScheduleVisitRequest) {
      // Handle cancel
      if (result.cancel && result.patient != null) {
        final patient = result.patient!;
        // Remove the billing record for the canceled visit
        final updatedBillingRecords = patient.billingRecords
            .where((record) => record.visitAt != patient.nextVisitAt)
            .toList();
        final updatedPatient = patient.copyWith(
          nextVisit: 'Not scheduled',
          assignedDoctor: '',
          nextVisitAmount: 0,
          clearNextVisitAt: true,
          clearNextVisitId: true,
          billingRecords: updatedBillingRecords,
        );
        await _savePatientWithFallbackMessage(updatedPatient);
        if (!mounted) return null;
        setState(() {
          final index = _patients.indexWhere((item) => item.id == patient.id);
          if (index != -1) {
            _patients[index] = updatedPatient;
            _rebuildPatientDerivedData();
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Visit cancelled successfully.')),
        );
        return updatedPatient;
      }
      return null;
    }

    final updatedPatient = result as Patient;

    setState(() {
      final index =
          _patients.indexWhere((item) => item.id == updatedPatient.id);
      if (index != -1) {
        _patients[index] = updatedPatient;
        _rebuildPatientDerivedData();
      }
    });
    await _savePatientWithFallbackMessage(updatedPatient);
    return updatedPatient;
  }

  Future<void> _markVisitPaid(Patient patient) async {
    final visitAt = _parseVisitDateTime(patient);
    if (visitAt == null) return;

    final amount = patient.nextVisitAmount;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Add a session amount before marking paid.')),
      );
      return;
    }

    final existingRecord = _billingRecordForVisit(patient, visitAt);
    final recordId = patient.nextVisitId.isNotEmpty
        ? patient.nextVisitId
        : existingRecord?.id ?? _generateVisitId(patient.id, visitAt);

    if (existingRecord != null) {
      if (existingRecord.isPaid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This session is already paid.')),
        );
        return;
      }

      final updatedRecord = existingRecord.copyWith(
        paidAt: DateTime.now().toIso8601String(),
      );
      final updatedPatient = patient.copyWith(
        nextVisitId: patient.nextVisitId.isNotEmpty
            ? patient.nextVisitId
            : updatedRecord.id,
        billingRecords: List.unmodifiable(
          patient.billingRecords.map((record) {
            return record.id == recordId ? updatedRecord : record;
          }).toList(),
        ),
      );

      setState(() {
        final index = _patients.indexWhere((item) => item.id == patient.id);
        if (index != -1) {
          _patients[index] = updatedPatient;
          _rebuildPatientDerivedData();
        }
      });
      await _savePatientWithFallbackMessage(updatedPatient);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Payment recorded for ${patient.name} and invoice marked paid.',
          ),
        ),
      );
      return;
    }

    final record = BillingRecord(
      id: recordId,
      patientId: patient.patientId,
      patientName: patient.name,
      visitAt: visitAt.toIso8601String(),
      paidAt: DateTime.now().toIso8601String(),
      doctorName: patient.assignedDoctor,
      amount: amount,
      completedAt: '',
    );
    final updatedPatient = patient.copyWith(
      nextVisitId:
          patient.nextVisitId.isNotEmpty ? patient.nextVisitId : record.id,
      billingRecords: List.unmodifiable([
        ...patient.billingRecords,
        record,
      ]),
    );

    setState(() {
      final index = _patients.indexWhere((item) => item.id == patient.id);
      if (index != -1) {
        _patients[index] = updatedPatient;
        _rebuildPatientDerivedData();
      }
    });
    await _savePatientWithFallbackMessage(updatedPatient);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Payment recorded for scheduled visit. Invoice has been added.',
        ),
      ),
    );
  }

  Future<void> _completeVisit(Patient patient) async {
    final visitAt = _parseVisitDateTime(patient);
    if (visitAt == null) return;

    final amount = patient.nextVisitAmount;
    final recordId = patient.nextVisitId.isNotEmpty
        ? patient.nextVisitId
        : _generateVisitId(patient.id, visitAt);
    final existing =
        patient.billingRecords.any((record) => record.id == recordId);

    final updatedBillingRecords = (amount <= 0 || existing)
        ? patient.billingRecords
        : List<BillingRecord>.unmodifiable([
            ...patient.billingRecords,
            BillingRecord(
              id: recordId,
              patientId: patient.patientId,
              patientName: patient.name,
              visitAt: visitAt.toIso8601String(),
              paidAt: '',
              doctorName: patient.assignedDoctor,
              amount: amount,
              completedAt: DateTime.now().toIso8601String(),
            ),
          ]);

    final updatedPatient = patient.copyWith(
      clearNextVisitAt: true,
      clearNextVisitId: true,
      nextVisitAmount: 0,
      billingRecords: updatedBillingRecords,
    );

    setState(() {
      final index = _patients.indexWhere((item) => item.id == patient.id);
      if (index != -1) {
        _patients[index] = updatedPatient;
        _rebuildPatientDerivedData();
      }
    });
    await _savePatientWithFallbackMessage(updatedPatient);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(amount > 0
            ? 'Visit completed. Unpaid invoice created for ${_formatCurrency(amount)}.'
            : 'Visit completed and removed from schedule.'),
      ),
    );
  }

  Future<void> _markInvoicePaid(Patient patient, BillingRecord record) async {
    final updatedRecord = record.copyWith(
      paidAt: DateTime.now().toIso8601String(),
    );

    final updatedPatient = patient.copyWith(
      billingRecords: List.unmodifiable(
        patient.billingRecords.map((existing) {
          return existing.id == record.id ? updatedRecord : existing;
        }).toList(),
      ),
    );

    setState(() {
      final index = _patients.indexWhere((item) => item.id == patient.id);
      if (index != -1) {
        _patients[index] = updatedPatient;
        _rebuildPatientDerivedData();
      }
    });
    await _savePatientWithFallbackMessage(updatedPatient);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Invoice for ${patient.name} marked as paid.',
        ),
      ),
    );
  }

  Future<void> _openPatientConsultForm(Patient patient) async {
    try {
      final pdfBytes = await _buildPatientConsultFormPdf(context, patient);
      await Printing.layoutPdf(
        name: '${patient.patientId}-consult-form.pdf',
        onLayout: (_) async => pdfBytes,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open consult form PDF.')),
      );
    }
  }

  Future<void> _openPatientDetail(Patient patient) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _PatientDetailScreen(
          patient: patient,
          onEdit: _openEditPatientSheet,
          onSave: _savePatientCaseUpdate,
          onCall: _callPatient,
          onOpenConsultForm: _openPatientConsultForm,
          onScheduleFollowUp: (selectedPatient) => _openScheduleVisitSheet(
            _ScheduleVisitRequest(patient: selectedPatient),
          ),
        ),
      ),
    );
  }

  Future<Patient> _savePatientCaseUpdate(Patient updatedPatient) async {
    setState(() {
      final index =
          _patients.indexWhere((item) => item.id == updatedPatient.id);
      if (index != -1) {
        _patients[index] = updatedPatient;
        _rebuildPatientDerivedData();
      }
    });
    await _savePatientWithFallbackMessage(updatedPatient);
    return updatedPatient;
  }

  Future<void> _openStaffScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _StaffScreen(
          staff: _staff,
          onSaveStaff: _saveStaffMember,
          onDeleteStaff: _deleteStaffMember,
        ),
      ),
    );
  }

  Future<void> _saveStaffMember(StaffMember member) async {
    setState(() {
      final index = _staff.indexWhere((item) => item.id == member.id);
      if (index == -1) {
        _staff.add(member);
      } else {
        _staff[index] = member;
      }
      _staff.sort((a, b) => a.name.compareTo(b.name));
      _rebuildStaffDerivedData();
    });
    await _saveStaffMemberWithFallbackMessage(member);
  }

  Future<void> _deleteStaffMember(StaffMember member) async {
    setState(() {
      _staff.removeWhere((item) => item.id == member.id);
      _rebuildStaffDerivedData();
    });

    await _saveStaffToLocalCache();

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await _staffCollection(user.uid).doc(member.id).delete();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Staff removed on this device. Server sync needs network access and Firestore permissions.',
          ),
        ),
      );
    }
  }

  Future<Patient?> _openEditPatientSheet(Patient patient) async {
    final updatedPatient = await showModalBottomSheet<Patient>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddPatientSheet(
        nextPatientNumber: _patients.length + 1,
        patient: patient,
      ),
    );

    if (updatedPatient == null || !mounted) return null;

    setState(() {
      final index = _patients.indexWhere((item) => item.id == patient.id);
      if (index != -1) {
        _patients[index] = updatedPatient;
        _rebuildPatientDerivedData();
      }
    });
    await _savePatientWithFallbackMessage(updatedPatient);
    return updatedPatient;
  }

  Future<void> _callPatient(Patient patient) async {
    final phoneNumber = patient.phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (phoneNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No phone number available.')),
      );
      return;
    }

    final uri = Uri(scheme: 'tel', path: phoneNumber);

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return;
    } catch (_) {
      // Show the same user-facing fallback below.
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Unable to open dial pad for ${patient.phone}.'),
      ),
    );
  }

  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Sign Out',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
        content: Text(
          'Are you sure you want to sign out of ${AppConfig.current.appName}?',
          style: GoogleFonts.plusJakartaSans(
              fontSize: 14, color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel',
                style:
                    GoogleFonts.plusJakartaSans(color: AppTheme.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Sign Out',
                style: GoogleFonts.plusJakartaSans(
                    color: AppTheme.error, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sign out failed. Please try again.',
              style: GoogleFonts.plusJakartaSans(
                color: Colors.white,
              ),
            ),
            backgroundColor: AppTheme.error,
          ),
        );
        return;
      }

      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(child: _buildBody()),
      bottomNavigationBar: _BottomNav(
        currentIndex: _currentTab,
        onTap: (i) {
          if (i == _currentTab) return;
          setState(() => _currentTab = i);
        },
      ),
    );
  }
}

// ─── Patients Tab ─────────────────────────────────────────────────────────────

class _PatientsTab extends StatelessWidget {
  const _PatientsTab({
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.filtered,
    required this.isLoadingPatients,
    required this.onAddPatient,
    required this.onCallPatient,
    required this.onOpenPatient,
    required this.onOpenConsultForm,
    required this.onScheduleFollowUp,
  });

  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final List<Patient> filtered;
  final bool isLoadingPatients;
  final VoidCallback onAddPatient;
  final ValueChanged<Patient> onCallPatient;
  final ValueChanged<Patient> onOpenPatient;
  final ValueChanged<Patient> onOpenConsultForm;
  final ValueChanged<Patient> onScheduleFollowUp;

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
          child: Row(
            children: [
              DentalLogo(
                size: 38,
                compact: true,
                imagePath: AppConfig.current.clinicLogoPath,
              ),
              const Gap(10),
              Text(
                'Patients',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 20),
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              const Spacer(),
              Material(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: onAddPatient,
                  borderRadius: BorderRadius.circular(12),
                  child: const SizedBox(
                    width: 40,
                    height: 40,
                    child:
                        Icon(Icons.add_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: 300.ms),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.divider),
                  ),
                  child: TextField(
                    controller: searchController,
                    onChanged: onSearchChanged,
                    style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Search by name, ID or mobile...',
                      hintStyle: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 13),
                          color: AppTheme.textMuted),
                      prefixIcon: Icon(Icons.search_rounded,
                          size: 18, color: AppTheme.textMuted),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ).animate(delay: 60.ms).fadeIn(duration: 300.ms),
        const Gap(16),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'ALL RECORDS (${filtered.length})',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 11),
                fontWeight: FontWeight.w600,
                color: AppTheme.textMuted,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ).animate(delay: 100.ms).fadeIn(duration: 300.ms),
        const Gap(12),
        Expanded(
          child: isLoadingPatients
              ? const _PatientsLoadingView()
              : filtered.isEmpty
                  ? Center(
                      child: Text(
                        searchQuery.isEmpty
                            ? 'No patient records yet. Tap + to add one.'
                            : 'No patients found.',
                        style: GoogleFonts.plusJakartaSans(
                            color: AppTheme.textMuted,
                            fontSize: Responsive.fontSize(context, 14)),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Gap(12),
                      itemBuilder: (context, index) {
                        return _PatientCard(
                          patient: filtered[index],
                          index: index,
                          onCall: () => onCallPatient(filtered[index]),
                          onOpen: () => onOpenPatient(filtered[index]),
                          onOpenConsultForm: () =>
                              onOpenConsultForm(filtered[index]),
                          onScheduleFollowUp: () =>
                              onScheduleFollowUp(filtered[index]),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

// ─── Schedule Tab ────────────────────────────────────────────────────────────

class _ScheduleTab extends StatefulWidget {
  const _ScheduleTab({
    required this.patients,
    required this.scheduledPatients,
    required this.doctorNames,
    required this.doctorSpecialties,
    required this.doctorAvailability,
    required this.onScheduleVisit,
    required this.onMarkVisitPaid,
  });

  final List<Patient> patients;
  final List<Patient> scheduledPatients;
  final List<String> doctorNames;
  final List<String> doctorSpecialties;
  final Map<String, StaffMember> doctorAvailability;
  final ValueChanged<_ScheduleVisitRequest> onScheduleVisit;
  final ValueChanged<Patient> onMarkVisitPaid;

  @override
  State<_ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<_ScheduleTab> {
  static const String _selectedDoctorsKey = 'schedule_selected_doctors';

  List<String> _selectedDoctors = [];
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _loadSelectedDoctors();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  Future<void> _loadSelectedDoctors() async {
    final prefs = await SharedPreferences.getInstance();
    final selected = prefs.getStringList(_selectedDoctorsKey) ?? [];
    setState(() => _selectedDoctors = selected);
  }

  Future<void> _saveSelectedDoctors() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_selectedDoctorsKey, _selectedDoctors);
  }

  @override
  void didUpdateWidget(covariant _ScheduleTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Update selected doctors if doctor names changed
    _selectedDoctors
        .removeWhere((doctor) => !widget.doctorNames.contains(doctor));
    if (_selectedDoctors.isEmpty && widget.doctorNames.isNotEmpty) {
      _selectedDoctors = List.from(widget.doctorNames); // Default to all
    }
  }

  List<DateTime> get _visibleDays {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);

    if (_dateKey(_selectedDate) == _dateKey(todayDate)) {
      return List.generate(7, (index) {
        final date = todayDate.add(Duration(days: index));
        return DateTime(date.year, date.month, date.day);
      });
    }

    final weekStart = _selectedDate.subtract(
      Duration(days: _selectedDate.weekday - DateTime.monday),
    );

    return List.generate(7, (index) {
      final date = weekStart.add(Duration(days: index));
      return DateTime(date.year, date.month, date.day);
    });
  }

  List<Patient> _selectedDayVisits(String selectedDateKey) {
    return widget.scheduledPatients.where((patient) {
      if (_selectedDoctors.isNotEmpty &&
          !_selectedDoctors.contains(patient.assignedDoctor)) {
        return false;
      }
      final visitAt = _parseVisitDateTime(patient);
      return visitAt != null && _dateKey(visitAt) == selectedDateKey;
    }).toList();
  }

  Map<String, Patient> _patientsBySlot(List<Patient> selectedDayVisits) {
    return {
      for (final patient in selectedDayVisits)
        if (_parseVisitDateTime(patient) case final visitAt?)
          _slotKey(TimeOfDay.fromDateTime(visitAt)): patient,
    };
  }

  Set<String> _visitDateKeys() {
    return {
      for (final patient in widget.scheduledPatients)
        if (_parseVisitDateTime(patient) case final visitAt?) _dateKey(visitAt),
    };
  }

  String _slotKey(TimeOfDay slot) => '${slot.hour}:${slot.minute}';

  Patient? _patientForSlot(
    TimeOfDay slot,
    Map<String, Patient> patientsBySlot,
  ) {
    return patientsBySlot[_slotKey(slot)];
  }

  int _openSlotCount(
    List<TimeOfDay> availableDoctorSlots,
    Map<String, Patient> patientsBySlot,
  ) {
    var count = 0;
    for (final slot in availableDoctorSlots) {
      if (_patientForSlot(slot, patientsBySlot) == null) count++;
    }
    return count;
  }

  List<TimeOfDay> get _availableDoctorSlots {
    if (_selectedDoctors.isEmpty) {
      // When no doctors selected, show all doctors' slots
      final allSlots = <TimeOfDay>{}; // Use Set to avoid duplicates
      for (final doctorName in widget.doctorNames) {
        final doctor = widget.doctorAvailability[doctorName];
        if (doctor != null) {
          final doctorSlots = _appointmentSlotsForDoctor(doctor, _selectedDate)
              .where((slot) => _isFutureSlot(_selectedDate, slot));
          allSlots.addAll(doctorSlots);
        }
      }
      return allSlots.toList()
        ..sort((a, b) {
          final aMinutes = a.hour * 60 + a.minute;
          final bMinutes = b.hour * 60 + b.minute;
          return aMinutes.compareTo(bMinutes);
        });
    }

    // Show slots for selected doctors
    final allSlots = <TimeOfDay>{};
    for (final doctorName in _selectedDoctors) {
      final doctor = widget.doctorAvailability[doctorName];
      if (doctor != null) {
        final doctorSlots = _appointmentSlotsForDoctor(doctor, _selectedDate)
            .where((slot) => _isFutureSlot(_selectedDate, slot));
        allSlots.addAll(doctorSlots);
      }
    }
    return allSlots.toList()
      ..sort((a, b) {
        final aMinutes = a.hour * 60 + a.minute;
        final bMinutes = b.hour * 60 + b.minute;
        return aMinutes.compareTo(bMinutes);
      });
  }

  String _weekdayLabel(DateTime date) {
    const labels = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    return labels[date.weekday - 1];
  }

  Future<void> _pickScheduleDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(today) ? today : _selectedDate,
      firstDate: today,
      lastDate: DateTime(now.year + 2),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate == null || !mounted) return;

    setState(() {
      _selectedDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
      );
    });
  }

  Future<void> _openScheduleSearch() async {
    if (widget.scheduledPatients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No scheduled visits to search yet.')),
      );
      return;
    }

    final request = await showModalBottomSheet<_ScheduleVisitRequest>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScheduleSearchSheet(
        scheduledPatients: widget.scheduledPatients,
      ),
    );

    if (request == null || !mounted) return;
    widget.onScheduleVisit(request);
  }

  Future<void> _openScheduleFilterSheet() async {
    final filter = await showModalBottomSheet<_ScheduleFilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScheduleFilterSheet(
        doctorNames: widget.doctorNames,
        initialDoctors: _selectedDoctors,
        initialDate: _selectedDate,
      ),
    );

    if (filter == null || !mounted) return;

    setState(() {
      _selectedDoctors = filter.doctorNames;
      _selectedDate = _dateOnly(filter.date);
    });
    await _saveSelectedDoctors();
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final selectedDateKey = _dateKey(_selectedDate);
    final visibleDays = _visibleDays;
    final daysWithVisits = _visitDateKeys();
    final selectedDayVisits = _selectedDayVisits(selectedDateKey);
    final patientsBySlot = _patientsBySlot(selectedDayVisits);
    final availableDoctorSlots = _availableDoctorSlots;
    final openSlots = _openSlotCount(availableDoctorSlots, patientsBySlot);

    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppTheme.textPrimary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.bolt_rounded,
                        color: Colors.white, size: 20),
                  ),
                  const Gap(10),
                  Text(
                    'Schedule',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _openScheduleSearch,
                    icon: Icon(Icons.search_rounded,
                        size: 24, color: AppTheme.textSecondary),
                    tooltip: 'Search visits',
                  ),
                  IconButton(
                    onPressed: _openScheduleFilterSheet,
                    icon: Icon(Icons.filter_list_rounded,
                        size: 24, color: AppTheme.textSecondary),
                    tooltip: 'Filter schedule',
                  ),
                ],
              ).animate().fadeIn(duration: 300.ms),
              const Gap(28),
              Material(
                color: AppTheme.primaryLight,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: _pickScheduleDate,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.primaryBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_month_rounded,
                            size: 18, color: AppTheme.primary),
                        const Gap(10),
                        Expanded(
                          child: Text(
                            MaterialLocalizations.of(context)
                                .formatMediumDate(_selectedDate),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          'Change',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: Responsive.fontSize(context, 12),
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Gap(14),
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: visibleDays.length,
                  separatorBuilder: (_, __) => const Gap(12),
                  itemBuilder: (context, index) {
                    final date = visibleDays[index];
                    final dateKey = _dateKey(date);
                    final selected = dateKey == selectedDateKey;
                    return _ScheduleDayChip(
                      weekday: _weekdayLabel(date),
                      day: date.day.toString(),
                      selected: selected,
                      hasVisits: daysWithVisits.contains(dateKey),
                      onTap: () => setState(() => _selectedDate = date),
                    );
                  },
                ),
              ),
              const Gap(30),
              Row(
                children: [
                  Icon(Icons.calendar_today_rounded,
                      size: 16, color: AppTheme.primary),
                  const Gap(8),
                  Text(
                    'Available Slots',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 16),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryLight,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '$openSlots OPEN',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const Gap(16),
              if (availableDoctorSlots.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.primaryBorder),
                  ),
                  child: Text(
                    _selectedDoctors.isEmpty
                        ? 'Select doctors to view available slots.'
                        : 'The selected doctors have no remaining available slots on the selected day.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                    ),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: availableDoctorSlots.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.65,
                  ),
                  itemBuilder: (context, index) {
                    final slot = availableDoctorSlots[index];
                    final patient = _patientForSlot(slot, patientsBySlot);
                    return _ScheduleSlotCard(
                      slot: slot,
                      patient: patient,
                      blocked: false,
                      onMarkPaid: null,
                      // ── Tapping a booked slot opens Edit Visit ──
                      onSlotTap: () => widget.onScheduleVisit(
                        _ScheduleVisitRequest(
                          patient: patient,
                          doctorName: patient!.assignedDoctor,
                          date: _selectedDate,
                          slot: slot,
                        ),
                      ),
                      onBook: patient != null
                          ? null
                          : () => widget.onScheduleVisit(
                                _ScheduleVisitRequest(
                                  doctorName: _selectedDoctors.isNotEmpty
                                      ? _selectedDoctors.first
                                      : null,
                                  date: _selectedDate,
                                  slot: slot,
                                ),
                              ),
                      onScheduleVisit: widget.onScheduleVisit,
                      selectedDoctor: patient != null
                          ? patient.assignedDoctor
                          : (_selectedDoctors.isNotEmpty
                              ? _selectedDoctors.first
                              : null),
                      selectedDate: _selectedDate,
                    );
                  },
                ),
              if (_selectedDoctors.isNotEmpty)
                _BookingLinkCard(doctorName: _selectedDoctors.first),
            ],
          ),
        ),
        Positioned(
          right: hPad,
          bottom: 24,
          child: FloatingActionButton(
            onPressed: () => widget.onScheduleVisit(
              _ScheduleVisitRequest(
                doctorName:
                    _selectedDoctors.isNotEmpty ? _selectedDoctors.first : null,
                date: _selectedDate,
              ),
            ),
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            elevation: 8,
            child: const Icon(Icons.add_rounded, size: 28),
          ),
        ),
      ],
    );
  }
}

class _ScheduleFilterResult {
  const _ScheduleFilterResult({
    required this.doctorNames,
    required this.date,
  });

  final List<String> doctorNames;
  final DateTime date;
}

class _ScheduleFilterSheet extends StatefulWidget {
  const _ScheduleFilterSheet({
    required this.doctorNames,
    required this.initialDoctors,
    required this.initialDate,
  });

  final List<String> doctorNames;
  final List<String> initialDoctors;
  final DateTime initialDate;

  @override
  State<_ScheduleFilterSheet> createState() => _ScheduleFilterSheetState();
}

class _ScheduleFilterSheetState extends State<_ScheduleFilterSheet> {
  List<String> _selectedDoctors = [];
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _selectedDoctors = List.from(widget.initialDoctors);
    _date = widget.initialDate;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
      lastDate: DateTime(now.year + 2),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate == null || !mounted) return;
    setState(() => _date = _dateOnly(pickedDate));
  }

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Text(
            'Filter Schedule',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: const Text('All doctors'),
                selected: _selectedDoctors.isEmpty,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedDoctors.clear();
                    } else {
                      _selectedDoctors = List.from(widget.doctorNames);
                    }
                  });
                },
                selectedColor: AppTheme.primaryLight,
                side: BorderSide(
                  color: _selectedDoctors.isEmpty
                      ? AppTheme.primaryBorder
                      : AppTheme.divider,
                ),
              ),
              ...widget.doctorNames.map((doctor) {
                final selected = _selectedDoctors.contains(doctor);
                return FilterChip(
                  label: Text(doctor),
                  selected: selected,
                  onSelected: (value) {
                    setState(() {
                      if (value) {
                        _selectedDoctors.add(doctor);
                      } else {
                        _selectedDoctors.remove(doctor);
                      }
                      if (_selectedDoctors.length ==
                          widget.doctorNames.length) {
                        _selectedDoctors.clear(); // Equivalent to all
                      }
                    });
                  },
                  selectedColor: AppTheme.primaryLight,
                  side: BorderSide(
                    color: selected ? AppTheme.primaryBorder : AppTheme.divider,
                  ),
                );
              }),
            ],
          ),
          const Gap(16),
          InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Date',
                prefixIcon: Icon(Icons.calendar_today_rounded),
              ),
              child: Text(
                MaterialLocalizations.of(context).formatMediumDate(_date),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 14),
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ),
          const Gap(20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(
                context,
                _ScheduleFilterResult(
                  doctorNames: _selectedDoctors,
                  date: _date,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Apply Filter',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 15),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleSearchSheet extends StatefulWidget {
  const _ScheduleSearchSheet({required this.scheduledPatients});

  final List<Patient> scheduledPatients;

  @override
  State<_ScheduleSearchSheet> createState() => _ScheduleSearchSheetState();
}

class _ScheduleSearchSheetState extends State<_ScheduleSearchSheet> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Patient> get _results {
    if (_query.trim().isEmpty) return widget.scheduledPatients;
    final query = _query.toLowerCase().trim();
    return widget.scheduledPatients.where((patient) {
      return patient.searchableText.contains(query) ||
          patient.phone.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;

    return _ActionSheetFrame(
      maxHeightFactor: 0.82,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Text(
            'Search Visits',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(14),
          TextField(
            controller: _controller,
            autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              hintText: 'Patient, doctor, ID, or phone',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const Gap(14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'No matching visits.',
                        style: GoogleFonts.plusJakartaSans(
                          color: AppTheme.textMuted,
                          fontSize: Responsive.fontSize(context, 14),
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: results.length,
                    separatorBuilder: (_, __) => const Gap(10),
                    itemBuilder: (context, index) {
                      final patient = results[index];
                      final visitAt = _parseVisitDateTime(patient);
                      return Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => Navigator.pop(
                            context,
                            _ScheduleVisitRequest(
                              patient: patient,
                              doctorName: patient.assignedDoctor,
                              date: visitAt == null ? null : _dateOnly(visitAt),
                              slot: visitAt == null
                                  ? null
                                  : TimeOfDay.fromDateTime(visitAt),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.divider),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.event_available_rounded,
                                    color: AppTheme.primary),
                                const Gap(12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        patient.name,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize:
                                              Responsive.fontSize(context, 14),
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                      const Gap(2),
                                      Text(
                                        '${patient.assignedDoctor} | ${patient.nextVisit}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize:
                                              Responsive.fontSize(context, 12),
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded,
                                    color: AppTheme.textMuted),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleDayChip extends StatelessWidget {
  const _ScheduleDayChip({
    required this.weekday,
    required this.day,
    required this.selected,
    required this.hasVisits,
    required this.onTap,
  });

  final String weekday;
  final String day;
  final bool selected;
  final bool hasVisits;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.primary : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 58,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppTheme.primary : AppTheme.divider,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.22),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Text(
                weekday,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white70 : AppTheme.textSecondary,
                ),
              ),
              const Gap(6),
              Text(
                day,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppTheme.textPrimary,
                ),
              ),
              const Gap(2),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: hasVisits
                      ? selected
                          ? Colors.white
                          : AppTheme.accent
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Schedule Slot Card ───────────────────────────────────────────────────────
// CHANGED: removed onProfile, added onSlotTap.
// Tapping a booked slot now opens Schedule Visit directly.
// Only "Mark Paid" button remains for booked slots.

class _ScheduleSlotCard extends StatelessWidget {
  const _ScheduleSlotCard({
    required this.slot,
    required this.patient,
    required this.blocked,
    required this.onSlotTap,
    required this.onBook,
    required this.onMarkPaid,
    required this.onScheduleVisit,
    required this.selectedDoctor,
    required this.selectedDate,
  });

  final TimeOfDay slot;
  final Patient? patient;
  final bool blocked;
  final VoidCallback? onSlotTap;
  final VoidCallback? onBook;
  final VoidCallback? onMarkPaid;
  final ValueChanged<_ScheduleVisitRequest> onScheduleVisit;
  final String? selectedDoctor;
  final DateTime selectedDate;

  @override
  Widget build(BuildContext context) {
    final isBooked = patient != null;
    final visitAt = patient == null ? null : _parseVisitDateTime(patient!);
    final isPaid = patient?.billingRecords.any((record) {
          return visitAt != null &&
              _doesBillingRecordApplyToVisit(patient!, record, visitAt) &&
              record.isPaid;
        }) ??
        false;

    return GestureDetector(
      onTap: isBooked ? onSlotTap : null,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: blocked ? const Color(0xFFF6F7FB) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isBooked ? AppTheme.primaryBorder : AppTheme.divider,
            width: isBooked ? 1.4 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: blocked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.access_time_rounded,
                      size: 14, color: AppTheme.textMuted),
                  const Spacer(),
                  Text(
                    'Maintenance / Blocked',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10,
                      fontStyle: FontStyle.italic,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const Spacer(),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.access_time_rounded,
                          size: 14, color: AppTheme.textSecondary),
                      const Gap(4),
                      Expanded(
                        child: Text(
                          slot.format(context),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (!isBooked)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.primaryBorder),
                          ),
                          child: Text(
                            'Available',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                      if (isBooked)
                        Icon(Icons.chevron_right_rounded,
                            size: 16, color: AppTheme.primary),
                    ],
                  ),
                  const Gap(8),
                  if (isBooked) ...[
                    Text(
                      patient!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const Gap(2),
                    Text(
                      patient!.assignedDoctor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const Gap(4),
                    Text(
                      patient!.treatments.isEmpty
                          ? 'Treatment not added'
                          : patient!.treatments.first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const Gap(4),
                    Text(
                      'Session ${_formatCurrency(patient!.nextVisitAmount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    const Gap(6),
                    if (isPaid)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.success.withAlpha(30),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.success),
                        ),
                        child: Text(
                          'Billed ✓',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.success,
                          ),
                        ),
                      ),
                  ] else ...[
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: ElevatedButton(
                        onPressed: onBook,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'Book Slot',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _BookingLinkCard extends StatelessWidget {
  const _BookingLinkCard({required this.doctorName});

  final String doctorName;

  Future<void> _openBookingLink(BuildContext context, String link) async {
    final uri = Uri.parse('https://$link');

    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Copy fallback below keeps the control useful on simulators and web.
    }

    await Clipboard.setData(ClipboardData(text: link));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Booking link copied to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final slug = doctorName.toLowerCase().replaceAll(' ', '-');
    final link =
        '${Uri.parse(AppConfig.current.consentShareBaseUrl).host}/dr-$slug';

    return Material(
      color: AppTheme.primaryLight,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => _openBookingLink(context, link),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.primaryBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: AppTheme.primary,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.share_rounded,
                    size: 18, color: Colors.white),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Booking Link Active',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                    const Gap(2),
                    Text(
                      link,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 22, color: AppTheme.textPrimary),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: AppTheme.divider,
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}

class _ActionSheetFrame extends StatelessWidget {
  const _ActionSheetFrame({
    required this.child,
    this.maxHeightFactor = 0.92,
  });

  final Widget child;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * maxHeightFactor;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: child,
          ),
        ),
      ),
    );
  }
}

class SearchableDropdown<T> extends StatefulWidget {
  const SearchableDropdown({
    super.key,
    this.value,
    required this.items,
    required this.onChanged,
    this.hintText,
    this.searchHintText,
    this.decoration,
    this.prefixIcon,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? hintText;
  final String? searchHintText;
  final InputDecoration? decoration;
  final Widget? prefixIcon;

  @override
  State<SearchableDropdown<T>> createState() => _SearchableDropdownState<T>();
}

class _SearchableDropdownState<T> extends State<SearchableDropdown<T>> {
  final LayerLink _layerLink = LayerLink();
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  OverlayEntry? _overlayEntry;
  List<DropdownMenuItem<T>> _filteredItems = [];
  bool _isDropdownOpen = false;

  String _itemLabel(DropdownMenuItem<T> item) {
    final child = item.child;
    if (child is Text) {
      return child.data ?? item.value?.toString() ?? '';
    }
    return item.value?.toString() ?? '';
  }

  @override
  void initState() {
    super.initState();
    _controller.text = widget.value != null
        ? _itemLabel(widget.items.firstWhere(
            (item) => item.value == widget.value,
            orElse: () => const DropdownMenuItem(child: SizedBox.shrink()),
          ))
        : '';
    _focusNode.addListener(_onFocusChange);
    _controller.addListener(_onTextChange);
  }

  @override
  void didUpdateWidget(SearchableDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _controller.text = widget.value != null
          ? _itemLabel(widget.items.firstWhere(
              (item) => item.value == widget.value,
              orElse: () => const DropdownMenuItem(child: SizedBox.shrink()),
            ))
          : '';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.removeListener(_onTextChange);
    _focusNode.dispose();
    _controller.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      _showDropdown();
    } else {
      _hideDropdown();
    }
  }

  void _onTextChange() {
    _filterItems();
    if (_isDropdownOpen) {
      _updateOverlay();
    }
  }

  void _filterItems() {
    final query = _controller.text.trim().toLowerCase();
    setState(() {
      _filteredItems = query.isEmpty
          ? widget.items
          : widget.items.where((item) {
              return _itemLabel(item).toLowerCase().contains(query);
            }).toList();
    });
  }

  void _showDropdown() {
    if (_isDropdownOpen) return;
    // Clear filter to show all items when dropdown opens
    _controller.clear();
    _filterItems();
    _overlayEntry = _createOverlayEntry();
    Overlay.of(context).insert(_overlayEntry!);
    setState(() => _isDropdownOpen = true);
  }

  void _hideDropdown() {
    if (!_isDropdownOpen) return;
    _removeOverlay();
    setState(() => _isDropdownOpen = false);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _updateOverlay() {
    _overlayEntry?.markNeedsBuild();
  }

  OverlayEntry _createOverlayEntry() {
    final renderBox = context.findRenderObject() as RenderBox;
    final size = renderBox.size;
    final offset = renderBox.localToGlobal(Offset.zero);

    return OverlayEntry(
      builder: (context) => Positioned(
        left: offset.dx,
        top: offset.dy + size.height + 6,
        width: size.width,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: Offset(0, size.height + 6),
          child: Material(
            elevation: 0,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 320),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppTheme.divider,
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                    spreadRadius: 0,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                    spreadRadius: 0,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _filteredItems.isEmpty
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 24,
                        ),
                        color: AppTheme.surface,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_off_outlined,
                              size: 40,
                              color: AppTheme.textSecondary,
                            ),
                            const Gap(8),
                            Text(
                              'No matching items',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _filteredItems.length,
                        itemBuilder: (context, index) {
                          final item = _filteredItems[index];
                          final selected = item.value == widget.value;
                          final isLast = index == _filteredItems.length - 1;

                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                _controller.text = _itemLabel(item);
                                widget.onChanged(item.value);
                                _focusNode.unfocus();
                                _hideDropdown();
                              },
                              splashColor:
                                  AppTheme.primary.withValues(alpha: 0.1),
                              highlightColor:
                                  AppTheme.primary.withValues(alpha: 0.08),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppTheme.primaryLight
                                      : Colors.transparent,
                                  border: !isLast
                                      ? Border(
                                          bottom: BorderSide(
                                            color: AppTheme.divider,
                                            width: 0.5,
                                          ),
                                        )
                                      : null,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: DefaultTextStyle(
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 14,
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: selected
                                                ? AppTheme.primary
                                                : AppTheme.textPrimary,
                                          ),
                                          child: item.child,
                                        ),
                                      ),
                                      const Gap(12),
                                      if (selected)
                                        Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: AppTheme.primary,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 16,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inputDecoration =
        (widget.decoration ?? const InputDecoration()).copyWith(
      labelText: widget.decoration?.labelText ?? widget.hintText,
      prefixIcon: widget.prefixIcon ?? widget.decoration?.prefixIcon,
      suffixIcon: IconButton(
        icon: Icon(
          _isDropdownOpen
              ? Icons.arrow_drop_up_rounded
              : Icons.arrow_drop_down_rounded,
          color: AppTheme.primary,
        ),
        onPressed: () {
          if (_isDropdownOpen) {
            _hideDropdown();
          } else {
            _focusNode.requestFocus();
          }
        },
      ),
      filled: widget.decoration?.filled ?? true,
      fillColor: widget.decoration?.fillColor ?? AppTheme.surface,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: AppTheme.divider,
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: AppTheme.primary,
          width: 2,
        ),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      contentPadding: widget.decoration?.contentPadding ??
          const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
    );

    return CompositedTransformTarget(
      link: _layerLink,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        decoration: inputDecoration,
        cursorColor: AppTheme.primary,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppTheme.textPrimary,
        ),
        onTap: () {
          if (!_isDropdownOpen) {
            _showDropdown();
          }
        },
      ),
    );
  }
}

class _SimpleInfoSheet extends StatelessWidget {
  const _SimpleInfoSheet({
    required this.title,
    required this.message,
    required this.icon,
    this.actions = const [],
  });

  final String title;
  final String message;
  final IconData icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppTheme.primary),
          ),
          const Gap(14),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(8),
          Text(
            message,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 13),
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          ),
          if (actions.isNotEmpty) ...[
            const Gap(18),
            ...actions,
          ],
        ],
      ),
    );
  }
}

// ─── Schedule Visit Sheet ────────────────────────────────────────────────────

class _ScheduleVisitSheet extends StatefulWidget {
  const _ScheduleVisitSheet({
    required this.patients,
    required this.scheduledPatients,
    required this.doctorNames,
    required this.doctorAvailability,
    this.initialPatient,
    this.initialDoctorName,
    this.initialDate,
    this.initialSlot,
    this.onMarkVisitPaid,
    this.onCompleteVisit,
  });

  final List<Patient> patients;
  final List<Patient> scheduledPatients;
  final List<String> doctorNames;
  final void Function(Patient patient)? onCompleteVisit;
  final Map<String, StaffMember> doctorAvailability;
  final Patient? initialPatient;
  final String? initialDoctorName;
  final DateTime? initialDate;
  final TimeOfDay? initialSlot;
  final ValueChanged<Patient>? onMarkVisitPaid;

  @override
  State<_ScheduleVisitSheet> createState() => _ScheduleVisitSheetState();
}

class _ScheduleVisitSheetState extends State<_ScheduleVisitSheet> {
  Patient? _selectedPatient;
  String? _selectedDoctor;
  DateTime _selectedDate = DateTime.now();
  TimeOfDay? _selectedSlot;
  String? _saveError;
  final _sessionAmountController = TextEditingController();
  final _notesController = TextEditingController();
  final _dateController = TextEditingController();
  List<CaseMedia> _caseMedia = [];
  List<PrescriptionItem> _prescriptions = [];

  @override
  void initState() {
    super.initState();
    // Find the matching patient from widget.patients by ID to ensure dropdown match
    if (widget.initialPatient != null) {
      _selectedPatient = widget.patients.firstWhere(
        (p) => p.id == widget.initialPatient!.id,
        orElse: () => widget.patients.isNotEmpty
            ? widget.patients.first
            : widget.initialPatient!,
      );
    } else {
      _selectedPatient =
          widget.patients.isNotEmpty ? widget.patients.first : null;
    }
    _selectedDoctor = widget.doctorNames.contains(widget.initialDoctorName)
        ? widget.initialDoctorName
        : widget.doctorNames.isNotEmpty
            ? widget.doctorNames.first
            : null;

    final initialDate = widget.initialDate;
    if (initialDate != null) {
      _selectedDate = DateTime(
        initialDate.year,
        initialDate.month,
        initialDate.day,
      );
    }

    final patient = _selectedPatient;
    if (widget.initialDoctorName == null &&
        patient != null &&
        patient.assignedDoctor.isNotEmpty &&
        widget.doctorNames.contains(patient.assignedDoctor)) {
      _selectedDoctor = patient.assignedDoctor;
    }

    final visitAt = patient == null ? null : _parseVisitDateTime(patient);
    if (visitAt != null) {
      _selectedDate = DateTime(visitAt.year, visitAt.month, visitAt.day);
      _selectedSlot = TimeOfDay.fromDateTime(visitAt);
    }

    if (widget.initialSlot != null) {
      _selectedSlot = widget.initialSlot;
    }

    if (_selectedSlot != null && !_availableSlots.any(_sameSlotAsSelected)) {
      _selectedSlot = null;
    }

    final selectedPatientAmount = _selectedPatient?.nextVisitAmount;
    _sessionAmountController.text =
        selectedPatientAmount == null || selectedPatientAmount <= 0
            ? ''
            : selectedPatientAmount.toString();

    _notesController.text = _selectedPatient?.estimateNotes ?? '';
    _caseMedia = List.of(_selectedPatient?.caseMedia ?? []);
    _prescriptions = List.of(_selectedPatient?.prescriptions ?? []);
    _dateController.text =
        '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';
  }

  @override
  void dispose() {
    _sessionAmountController.dispose();
    _notesController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  List<TimeOfDay> get _availableSlots {
    if (_selectedDoctor == null) return [];
    final doctor = widget.doctorAvailability[_selectedDoctor];
    final selectedDateKey = _dateKey(_selectedDate);
    final occupiedSlots = <String>{};

    for (final scheduledPatient in widget.scheduledPatients) {
      if (scheduledPatient.assignedDoctor != _selectedDoctor) {
        continue;
      }

      final visitAt = _parseVisitDateTime(scheduledPatient);
      if (visitAt == null || _dateKey(visitAt) != selectedDateKey) {
        continue;
      }

      final currentVisitAt = widget.initialPatient == null
          ? null
          : _parseVisitDateTime(widget.initialPatient!);
      final isEditingSameAppointment = currentVisitAt != null &&
          scheduledPatient.id == widget.initialPatient!.id &&
          visitAt == currentVisitAt;

      if (isEditingSameAppointment) {
        continue;
      }

      occupiedSlots.add(_slotKey(TimeOfDay.fromDateTime(visitAt)));
    }

    return _appointmentSlotsForDoctor(doctor, _selectedDate).where((slot) {
      return _isFutureSlot(_selectedDate, slot) &&
          !occupiedSlots.contains(_slotKey(slot));
    }).toList();
  }

  String _slotKey(TimeOfDay slot) => '${slot.hour}:${slot.minute}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );

    if (selectedDate == null || !mounted) return;

    setState(() {
      _selectedDate =
          DateTime(selectedDate.year, selectedDate.month, selectedDate.day);
      _dateController.text =
          '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';
      if (_selectedSlot != null && !_availableSlots.any(_sameSlotAsSelected)) {
        _selectedSlot = null;
      }
    });
  }

  bool _sameSlotAsSelected(TimeOfDay slot) {
    return slot.hour == _selectedSlot?.hour &&
        slot.minute == _selectedSlot?.minute;
  }

  bool _isVisitBilled(Patient patient, DateTime date) {
    final visitAt = date.toIso8601String();
    return patient.billingRecords.any((record) => record.visitAt == visitAt);
  }

  int _maxSessionAmountFor(Patient patient) {
    final finalized = patient.finalizedTreatmentAmount;
    final totalInvoiced = patient.billingRecords
        .fold<int>(0, (total, record) => total + record.amount);
    final remaining = finalized - totalInvoiced;
    return remaining > 0 ? remaining : 0;
  }

  String? _sessionAmountError(Patient patient, int sessionAmount) {
    if (sessionAmount <= 0) return null;

    if (patient.finalizedTreatmentAmount <= 0) {
      return 'Add finalized treatment amount before adding a session amount.';
    }

    final maxAmount = _maxSessionAmountFor(patient);
    if (maxAmount <= 0) {
      return 'No remaining treatment amount is available for this patient.';
    }

    if (sessionAmount > maxAmount) {
      return 'Session amount cannot be greater than remaining amount (${_formatCurrency(maxAmount)}).';
    }

    return null;
  }

  void _saveVisit() {
    setState(() => _saveError = null);
    final patient = _selectedPatient;
    final slot = _selectedSlot;
    final doctor = _selectedDoctor;
    if (patient == null || slot == null || doctor == null) {
      setState(
          () => _saveError = 'Select a patient, doctor, and available slot.');
      return;
    }

    final visitAt = _combineDateAndTime(_selectedDate, slot);
    final sessionAmount =
        int.tryParse(_sessionAmountController.text.trim()) ?? 0;
    final amountError = _sessionAmountError(patient, sessionAmount);
    if (amountError != null) {
      setState(() => _saveError = amountError);
      return;
    }

    // Schedule reminders if patient has reminders enabled
    if (patient.remindersEnabled) {
      _scheduleRemindersForVisit(
        patient,
        visitAt,
        doctor,
      );
    }

    final existingBillingRecord = _billingRecordForVisit(patient, visitAt);
    final nextVisitId = patient.nextVisitAt == visitAt.toIso8601String() &&
            patient.nextVisitId.isNotEmpty
        ? patient.nextVisitId
        : existingBillingRecord?.id ?? _generateVisitId(patient.id, visitAt);

    final updatedBillingRecords = existingBillingRecord == null
        ? patient.billingRecords
        : patient.billingRecords.map((record) {
            if (record.id != existingBillingRecord.id) return record;
            return record.copyWith(
              visitAt: visitAt.toIso8601String(),
              doctorName: doctor,
              amount: record.isPaid ? record.amount : sessionAmount,
            );
          }).toList();

    final updatedPatient = patient.copyWith(
      nextVisitAt: visitAt.toIso8601String(),
      nextVisit: _formatVisitDateTime(context, visitAt),
      nextVisitId: nextVisitId,
      assignedDoctor: doctor,
      nextVisitAmount: sessionAmount,
      estimateNotes: _notesController.text.trim(),
      caseMedia: List.unmodifiable(_caseMedia),
      prescriptions: List.unmodifiable(_prescriptions),
      billingRecords: List.unmodifiable(updatedBillingRecords),
    );

    Navigator.pop(context, updatedPatient);
  }

  List<AppointmentReminder> _scheduleRemindersForVisit(
    Patient patient,
    DateTime visitAt,
    String doctorName,
  ) {
    final reminders = <AppointmentReminder>[];

    // Schedule 24 hours before reminder
    final dayBefore = visitAt.subtract(const Duration(hours: 24));
    if (dayBefore.isAfter(DateTime.now())) {
      reminders.add(AppointmentReminder(
        id: 'reminder_${patient.id}_${visitAt.millisecondsSinceEpoch}_day_before',
        patientId: patient.id,
        patientName: patient.name,
        patientPhone: patient.phone,
        visitAt: visitAt,
        doctorName: doctorName,
        reminderType: ReminderType.dayBefore,
        scheduledFor: dayBefore,
      ));
    }

    // Schedule 1 hour before reminder
    final hourBefore = visitAt.subtract(const Duration(hours: 1));
    if (hourBefore.isAfter(DateTime.now())) {
      reminders.add(AppointmentReminder(
        id: 'reminder_${patient.id}_${visitAt.millisecondsSinceEpoch}_hour_before',
        patientId: patient.id,
        patientName: patient.name,
        patientPhone: patient.phone,
        visitAt: visitAt,
        doctorName: doctorName,
        reminderType: ReminderType.hourBefore,
        scheduledFor: hourBefore,
      ));
    }

    // Schedule morning of reminder (9 AM on the day of appointment)
    final morningOf = DateTime(visitAt.year, visitAt.month, visitAt.day, 9, 0);
    if (morningOf.isAfter(DateTime.now()) && morningOf.isBefore(visitAt)) {
      reminders.add(AppointmentReminder(
        id: 'reminder_${patient.id}_${visitAt.millisecondsSinceEpoch}_morning_of',
        patientId: patient.id,
        patientName: patient.name,
        patientPhone: patient.phone,
        visitAt: visitAt,
        doctorName: doctorName,
        reminderType: ReminderType.morningOf,
        scheduledFor: morningOf,
      ));
    }

    return reminders;
  }

  void _openCaseMedia() async {
    final result = await showModalBottomSheet<List<CaseMedia>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _CaseMediaSheet(
        initialMedia: _caseMedia,
      ),
    );
    if (result != null) {
      setState(() {
        _caseMedia = result;
      });
    }
  }

  void _openPrescriptions() async {
    final result = await showModalBottomSheet<List<PrescriptionItem>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _PrescriptionSheet(
        initialPrescriptions: _prescriptions,
      ),
    );
    if (result != null) {
      setState(() {
        _prescriptions = result;
      });
    }
  }

  void _cancelVisit() async {
    final patient = widget.initialPatient;
    if (patient == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Visit'),
        content: const Text('Are you sure you want to cancel this visit?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed == true) {
      Navigator.pop(
        context,
        _ScheduleVisitRequest(
          patient: patient,
          cancel: true,
        ),
      );
    }
  }

  void _markVisitPaid() async {
    final patient = widget.initialPatient;
    if (patient == null || widget.onMarkVisitPaid == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark Visit Paid'),
        content:
            const Text('Are you sure you want to mark this visit as paid?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      widget.onMarkVisitPaid!(patient);
      if (!mounted) return;
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxSheetHeight = screenHeight * 0.92;
    final sheetHeight =
        bottomInset > 0 ? maxSheetHeight - bottomInset : maxSheetHeight;
    final availableSlots = _availableSlots;
    final selectedPatient = _selectedPatient;
    final maxSessionAmount =
        selectedPatient == null ? 0 : _maxSessionAmountFor(selectedPatient);
    final editingPatient = widget.initialPatient;
    final visitPaid = editingPatient != null &&
        (() {
          final visitAt = _parseVisitDateTime(editingPatient);
          if (visitAt == null) return false;
          return editingPatient.billingRecords.any((record) {
            return _doesBillingRecordApplyToVisit(
                  editingPatient,
                  record,
                  visitAt,
                ) &&
                record.isPaid;
          });
        })();

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxHeight: sheetHeight),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.divider,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const Gap(20),
                Text(
                  widget.initialPatient != null
                      ? 'Edit Visit'
                      : 'Schedule Visit',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 20),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Gap(6),
                Text(
                  'Choose a patient, doctor, date, and available slot.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 13),
                    color: AppTheme.textSecondary,
                  ),
                ),
                const Gap(20),
                SearchableDropdown<String>(
                  value: _selectedPatient?.id,
                  items: widget.patients
                      .map((patient) => DropdownMenuItem(
                            value: patient.id,
                            child: Text(patient.name),
                          ))
                      .toList(),
                  hintText: 'Patient',
                  searchHintText: 'Search patient',
                  onChanged: (patientId) {
                    setState(() {
                      _selectedPatient = widget.patients.firstWhere(
                        (patient) => patient.id == patientId,
                        orElse: () => widget.patients.first,
                      );
                      _selectedSlot = null;
                      _sessionAmountController.text =
                          _selectedPatient == null ||
                                  _selectedPatient!.nextVisitAmount <= 0
                              ? ''
                              : _selectedPatient!.nextVisitAmount.toString();
                    });
                  },
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                ),
                const Gap(12),
                SearchableDropdown<String>(
                  value: _selectedDoctor,
                  items: widget.doctorNames
                      .map((doctor) => DropdownMenuItem(
                            value: doctor,
                            child: Text(doctor),
                          ))
                      .toList(),
                  hintText: 'Doctor',
                  searchHintText: 'Search doctor',
                  onChanged: (doctor) {
                    if (doctor == null) return;
                    setState(() {
                      _selectedDoctor = doctor;
                      _selectedSlot = null;
                    });
                  },
                  prefixIcon: const Icon(Icons.medical_services_outlined),
                ),
                const Gap(12),
                TextFormField(
                  readOnly: true,
                  onTap: _pickDate,
                  decoration: InputDecoration(
                    labelText: 'Date',
                    hintText: 'Select visit date',
                    prefixIcon: const Icon(Icons.calendar_today_outlined),
                    suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
                  ),
                  controller: _dateController,
                ),
                const Gap(12),
                TextFormField(
                  controller: _sessionAmountController,
                  readOnly: selectedPatient != null &&
                      _isVisitBilled(selectedPatient, _selectedDate),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Session Amount',
                    hintText: selectedPatient != null &&
                            _isVisitBilled(selectedPatient, _selectedDate)
                        ? 'Amount already billed'
                        : 'Amount patient will pay this visit',
                    prefixIcon: const Icon(Icons.payments_outlined),
                  ),
                ),
                if (selectedPatient != null) ...[
                  const Gap(6),
                  Text(
                    'Finalized: ${_formatCurrency(selectedPatient.finalizedTreatmentAmount)} | Pending: ${_formatCurrency(selectedPatient.amountPending)} | Max session: ${_formatCurrency(maxSessionAmount)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 11),
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
                const Gap(12),
                TextFormField(
                  controller: _notesController,
                  maxLines: 3,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(
                    labelText: 'Notes',
                    hintText: 'Additional notes for this visit',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
                if (_saveError != null) ...[
                  const Gap(8),
                  Text(
                    _saveError!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 12),
                      color: AppTheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const Gap(12),
                InkWell(
                  onTap: _openCaseMedia,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Case Media',
                      prefixIcon: Icon(Icons.photo_library_outlined),
                      suffixIcon: Icon(Icons.chevron_right_rounded),
                    ),
                    child: Text(
                      _caseMedia.isEmpty
                          ? 'Add photos and files'
                          : '${_caseMedia.length} item${_caseMedia.length == 1 ? '' : 's'}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
                const Gap(12),
                InkWell(
                  onTap: _openPrescriptions,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Prescriptions',
                      prefixIcon: Icon(Icons.medication_outlined),
                      suffixIcon: Icon(Icons.chevron_right_rounded),
                    ),
                    child: Text(
                      _prescriptions.isEmpty
                          ? 'Add prescriptions'
                          : '${_prescriptions.length} prescription${_prescriptions.length == 1 ? '' : 's'}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
                const Gap(18),
                _SectionLabel(title: 'Available Slots'),
                const Gap(10),
                if (availableSlots.isEmpty)
                  Text(
                    'No slots available for this doctor on this date.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      color: AppTheme.textMuted,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: availableSlots.map((slot) {
                      final selected = _sameSlotAsSelected(slot);
                      return ChoiceChip(
                        label: Text(slot.format(context)),
                        selected: selected,
                        onSelected: (_) => setState(() => _selectedSlot = slot),
                        selectedColor: AppTheme.primaryLight,
                        side: BorderSide(
                          color: selected
                              ? AppTheme.primaryBorder
                              : AppTheme.divider,
                        ),
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? AppTheme.primary
                              : AppTheme.textSecondary,
                        ),
                      );
                    }).toList(),
                  ),
                const Gap(20),
                if (widget.initialPatient != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _cancelVisit,
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppTheme.error),
                            foregroundColor: AppTheme.error,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            'Cancel Visit',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const Gap(12),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: widget.onCompleteVisit == null
                              ? null
                              : () {
                                  widget
                                      .onCompleteVisit!(widget.initialPatient!);
                                  if (mounted) Navigator.pop(context);
                                },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppTheme.primaryBorder),
                            foregroundColor: AppTheme.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            'Complete Visit',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: visitPaid ? null : _markVisitPaid,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: Text(
                            visitPaid ? 'Billed ✓' : 'Mark Paid',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                ],
                const Gap(20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _saveVisit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      widget.initialPatient != null
                          ? 'Update Visit'
                          : 'Schedule Visit',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 15),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Add Patient Sheet ────────────────────────────────────────────────────────

class _AddPatientSheet extends StatefulWidget {
  const _AddPatientSheet({
    required this.nextPatientNumber,
    this.patient,
  });

  final int nextPatientNumber;
  final Patient? patient;

  @override
  State<_AddPatientSheet> createState() => _AddPatientSheetState();
}

class _AddPatientSheetState extends State<_AddPatientSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _phoneController = TextEditingController();
  final _nextVisitController = TextEditingController();
  final _finalizedAmountController = TextEditingController();
  final _customDiagnosisController = TextEditingController();
  final _currentMedicationsController = TextEditingController();
  final _socialHistoryController = TextEditingController();
  final Set<String> _agreedConsentConditions = {
    ..._defaultConsentConditions,
  };

  // ── Treatment plan controllers ──
  final _customTreatmentController = TextEditingController();
  String? _selectedTreatmentDropdown;
  final List<String> _selectedTreatments = [];
  final Set<String> _selectedToothNumbers = {};

  String _gender = 'Female';
  final List<String> _selectedDiagnoses = [];
  bool get _isEditing => widget.patient != null;

  // ── Dental treatment options ──
  static const List<String> _commonTreatments = [
    'Root Canal Treatment',
    'Tooth Extraction',
    'Dental Implant',
    'Teeth Whitening',
    'Orthodontic Braces',
    'Dental Crown',
    'Dental Bridge',
    'Composite Filling',
    'Scaling & Polishing',
    'Gum Treatment (Periodontitis)',
    'Veneers',
    'Dentures (Full/Partial)',
    'Wisdom Tooth Removal',
    'Fluoride Treatment',
    'Night Guard / Splint',
    'Bone Grafting',
    'Sinus Lift',
    'Teeth Cleaning',
    'Cavity Filling',
    'X-Ray & Consultation',
  ];

  static const List<String> _commonDiagnoses = [
    'Hypertension',
    'Diabetes',
    'Asthma',
    'COPD',
    'Anxiety',
    'Depression',
    'Arthritis',
    'Migraine',
  ];

  @override
  void initState() {
    super.initState();

    final patient = widget.patient;
    if (patient == null) return;

    _nameController.text = patient.name;
    _ageController.text = patient.age.toString();
    _phoneController.text = patient.phone;
    _nextVisitController.text = patient.nextVisit;
    _finalizedAmountController.text = patient.finalizedTreatmentAmount <= 0
        ? ''
        : patient.finalizedTreatmentAmount.toString();
    _currentMedicationsController.text = patient.currentMedications;
    _socialHistoryController.text = patient.socialHistory;
    _gender = patient.gender;
    _selectedDiagnoses.addAll(patient.diagnoses);
    _selectedTreatments.addAll(patient.treatments);
    _selectedToothNumbers
        .addAll(patient.toothRecords.map((record) => record.toothNumber));
    _agreedConsentConditions
      ..clear()
      ..addAll(
        patient.consentForms.isEmpty
            ? _defaultConsentConditions
            : patient.consentForms,
      );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _phoneController.dispose();
    _nextVisitController.dispose();
    _finalizedAmountController.dispose();
    _customDiagnosisController.dispose();
    _customTreatmentController.dispose();
    _currentMedicationsController.dispose();
    _socialHistoryController.dispose();
    super.dispose();
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'This field is required';
    }
    return null;
  }

  String? _ageValidator(String? value) {
    final requiredError = _requiredValidator(value);
    if (requiredError != null) return requiredError;

    final age = int.tryParse(value!.trim());
    if (age == null || age <= 0 || age > 130) {
      return 'Enter a valid age';
    }
    return null;
  }

  String? _phoneValidator(String? value) {
    final requiredError = _requiredValidator(value);
    if (requiredError != null) return requiredError;

    final phone = value!.trim();
    if (phone.length > 10) {
      return 'Mobile number should not exceed 10 digits';
    }
    if (!RegExp(r'^\d{10}$').hasMatch(phone)) {
      return 'Enter a valid 10-digit mobile number';
    }
    return null;
  }

  void _toggleDiagnosis(String diagnosis) {
    setState(() {
      if (_selectedDiagnoses.contains(diagnosis)) {
        _selectedDiagnoses.remove(diagnosis);
      } else {
        _selectedDiagnoses.add(diagnosis);
      }
    });
  }

  void _toggleTooth(String toothNumber) {
    setState(() {
      if (_selectedToothNumbers.contains(toothNumber)) {
        _selectedToothNumbers.remove(toothNumber);
      } else {
        _selectedToothNumbers.add(toothNumber);
      }
    });
  }

  Widget _buildToothSelector() {
    final selectedCount = _selectedToothNumbers.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select teeth for treatment',
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 13),
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
        const Gap(10),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _openToothSelectionSheet,
                icon: const Icon(Icons.medical_services_outlined),
                label: Text(
                  selectedCount > 0
                      ? 'Edit selected teeth ($selectedCount)'
                      : 'Select teeth',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _openToothSelectionSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        final toothNumbers =
            List<String>.generate(32, (index) => '${index + 1}');
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.divider,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
                const Gap(18),
                Text(
                  'Tooth Map',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 18),
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Gap(6),
                Text(
                  'Tap each tooth to include or remove it from treatment.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 13),
                    color: AppTheme.textSecondary,
                  ),
                ),
                const Gap(16),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: toothNumbers.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 8,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1,
                  ),
                  itemBuilder: (context, index) {
                    final tooth = toothNumbers[index];
                    final selected = _selectedToothNumbers.contains(tooth);
                    return AnimatedScale(
                      scale: selected ? 1.05 : 1,
                      duration: const Duration(milliseconds: 180),
                      child: GestureDetector(
                        onTap: () => _toggleTooth(tooth),
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected
                                ? AppTheme.primary
                                : AppTheme.primaryLight,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? AppTheme.primary
                                  : AppTheme.divider,
                              width: selected ? 1.5 : 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            tooth,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const Gap(16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      'Done',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  List<ToothRecord> _buildToothRecords(Patient? existingPatient) {
    final existingMap = <String, ToothRecord>{
      for (final record
          in existingPatient?.toothRecords ?? const <ToothRecord>[])
        record.toothNumber: record,
    };

    return _selectedToothNumbers.map((toothNumber) {
      final existing = existingMap[toothNumber];
      return existing ??
          ToothRecord(
            toothNumber: toothNumber,
            status: 'Planned',
            treatment: '',
          );
    }).toList();
  }

  void _addCustomDiagnosis() {
    final diagnosis = _customDiagnosisController.text.trim();
    if (diagnosis.isEmpty) return;

    final exists = _selectedDiagnoses
        .any((item) => item.toLowerCase() == diagnosis.toLowerCase());
    if (!exists) {
      setState(() => _selectedDiagnoses.add(diagnosis));
    }
    _customDiagnosisController.clear();
  }

  // ── Treatment helpers ──────────────────────────────────────────────────────

  void _addCustomTreatment() {
    final treatment = _customTreatmentController.text.trim();
    if (treatment.isEmpty) return;
    final exists = _selectedTreatments
        .any((t) => t.toLowerCase() == treatment.toLowerCase());
    if (!exists) setState(() => _selectedTreatments.add(treatment));
    _customTreatmentController.clear();
  }

  void _removeTreatment(String treatment) {
    setState(() => _selectedTreatments.remove(treatment));
  }

  void _toggleConsentCondition(String condition, bool agreed) {
    setState(() {
      if (agreed) {
        _agreedConsentConditions.add(condition);
      } else {
        _agreedConsentConditions.remove(condition);
      }
    });
  }

  void _savePatient() {
    if (!_formKey.currentState!.validate()) return;

    final patientNumber = widget.nextPatientNumber.toString().padLeft(4, '0');
    final existingPatient = widget.patient;
    final patient = Patient(
      id: existingPatient?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameController.text.trim(),
      age: int.parse(_ageController.text.trim()),
      gender: _gender,
      patientId: existingPatient?.patientId ?? 'P-$patientNumber',
      nextVisit: existingPatient?.nextVisit ?? '',
      phone: _phoneController.text.trim(),
      nextVisitAt: existingPatient?.nextVisitAt,
      assignedDoctor: existingPatient?.assignedDoctor ?? '',
      diagnoses: List.unmodifiable(_selectedDiagnoses),
      treatments: List.unmodifiable(_selectedTreatments),
      currentMedications: _currentMedicationsController.text.trim(),
      socialHistory: _socialHistoryController.text.trim(),
      finalizedTreatmentAmount:
          int.tryParse(_finalizedAmountController.text.trim()) ?? 0,
      nextVisitAmount: existingPatient?.nextVisitAmount ?? 0,
      billingRecords: existingPatient?.billingRecords ?? const [],
      timelineEntries: existingPatient?.timelineEntries ?? const [],
      toothRecords: _buildToothRecords(existingPatient),
      caseMedia: existingPatient?.caseMedia ?? const [],
      prescriptions: existingPatient?.prescriptions ?? const [],
      estimateNotes: existingPatient?.estimateNotes ?? '',
      consentForms: List.unmodifiable(_agreedConsentConditions),
      consentSignature: _nameController.text.trim(),
      isLinked: existingPatient?.isLinked ?? false,
      isOnline: existingPatient?.isOnline ?? false,
      avatarUrl: existingPatient?.avatarUrl,
    );

    Navigator.pop(context, patient);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.92;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.divider,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const Gap(20),
                  Text(
                    _isEditing ? 'Edit Patient' : 'Add Patient',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(6),
                  Text(
                    _isEditing
                        ? 'Update patient details and medical intake.'
                        : 'New records appear in the patient list after saving.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Gap(20),
                  TextFormField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    validator: _requiredValidator,
                    decoration: const InputDecoration(
                      labelText: 'Full Name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const Gap(12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _ageController,
                          textInputAction: TextInputAction.next,
                          keyboardType: TextInputType.number,
                          validator: _ageValidator,
                          decoration: const InputDecoration(
                            labelText: 'Age',
                            prefixIcon: Icon(Icons.cake_outlined),
                          ),
                        ),
                      ),
                      const Gap(12),
                      Expanded(
                        child: SearchableDropdown<String>(
                          value: _gender,
                          items: const [
                            DropdownMenuItem(
                                value: 'Female', child: Text('Female')),
                            DropdownMenuItem(
                                value: 'Male', child: Text('Male')),
                            DropdownMenuItem(
                                value: 'Other', child: Text('Other')),
                          ],
                          hintText: 'Select gender',
                          searchHintText: 'Search gender',
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _gender = value);
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Gender',
                            prefixIcon: Icon(Icons.wc_rounded),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _phoneController,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.phone,
                    validator: _phoneValidator,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number',
                      prefixIcon: Icon(Icons.phone_outlined),
                      hintText: 'Enter 10-digit number',
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _nextVisitController,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Next Visit',
                      hintText: 'Auto-filled from Schedule',
                      prefixIcon: const Icon(Icons.calendar_today_rounded),
                      suffixIcon: _nextVisitController.text.trim().isEmpty
                          ? null
                          : Icon(Icons.lock_outline_rounded,
                              size: 18, color: AppTheme.textMuted),
                    ),
                    style: GoogleFonts.plusJakartaSans(
                      color: _nextVisitController.text.trim().isEmpty
                          ? AppTheme.textMuted
                          : AppTheme.textPrimary,
                    ),
                  ),

                  // ── Treatment Plan Section ──────────────────────────────────
                  const Gap(20),
                  const _SectionLabel(title: 'Treatment Plan'),
                  const Gap(10),

                  // Dropdown to pick from common treatments
                  SearchableDropdown<String>(
                    value: _selectedTreatmentDropdown,
                    items: [
                      for (final t in _commonTreatments)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    hintText: 'Select a treatment',
                    searchHintText: 'Search treatments',
                    onChanged: (value) {
                      if (value == null) return;
                      final exists = _selectedTreatments
                          .any((t) => t.toLowerCase() == value.toLowerCase());
                      if (!exists) {
                        setState(() {
                          _selectedTreatments.add(value);
                          _selectedTreatmentDropdown = null;
                        });
                      } else {
                        setState(() => _selectedTreatmentDropdown = null);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('"$value" is already added.'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Add from list',
                      prefixIcon: Icon(Icons.healing_outlined),
                    ),
                  ),
                  const Gap(10),

                  // Custom treatment text input
                  TextField(
                    controller: _customTreatmentController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addCustomTreatment(),
                    decoration: InputDecoration(
                      labelText: 'Custom Treatment',
                      hintText: 'Type treatment name and tap add',
                      prefixIcon: const Icon(Icons.add_circle_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: _addCustomTreatment,
                        icon: const Icon(Icons.add_rounded),
                        tooltip: 'Add custom treatment',
                      ),
                    ),
                  ),

                  // Selected treatments chips
                  if (_selectedTreatments.isNotEmpty) ...[
                    const Gap(10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _selectedTreatments.map((treatment) {
                        return Chip(
                          label: Text(
                            treatment,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                          ),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          onDeleted: () => _removeTreatment(treatment),
                          backgroundColor: AppTheme.primaryLight,
                          side: BorderSide(color: AppTheme.primaryBorder),
                        );
                      }).toList(),
                    ),
                  ],

                  const Gap(16),
                  const _SectionLabel(title: 'Tooth Map'),
                  const Gap(10),
                  _buildToothSelector(),
                  if (_selectedToothNumbers.isNotEmpty) ...[
                    const Gap(10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _selectedToothNumbers.map((tooth) {
                        return Chip(
                          label: Text(
                            tooth,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          backgroundColor: AppTheme.primary,
                          onDeleted: () => _toggleTooth(tooth),
                        );
                      }).toList(),
                    ),
                  ],

                  // ── Finalized Amount ────────────────────────────────────────
                  const Gap(12),
                  TextFormField(
                    controller: _finalizedAmountController,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.number,
                    validator: _requiredValidator,
                    decoration: const InputDecoration(
                      labelText: 'Finalized Treatment Amount',
                      hintText: 'Total amount agreed for treatment',
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    ),
                  ),

                  if (_isEditing && widget.patient != null) ...[
                    const Gap(10),
                    _PaymentSummaryPanel(patient: widget.patient!),
                  ],

                  // ── Medical Intake ──────────────────────────────────────────
                  const Gap(20),
                  const _SectionLabel(title: 'Medical Intake'),
                  const Gap(10),
                  Text(
                    'Common Diagnoses',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _commonDiagnoses.map((diagnosis) {
                      final selected = _selectedDiagnoses.contains(diagnosis);
                      return FilterChip(
                        label: Text(diagnosis),
                        selected: selected,
                        onSelected: (_) => _toggleDiagnosis(diagnosis),
                        selectedColor: AppTheme.primaryLight,
                        checkmarkColor: AppTheme.primary,
                        side: BorderSide(
                          color: selected
                              ? AppTheme.primaryBorder
                              : AppTheme.divider,
                        ),
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? AppTheme.primary
                              : AppTheme.textSecondary,
                        ),
                      );
                    }).toList(),
                  ),
                  const Gap(12),
                  TextField(
                    controller: _customDiagnosisController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addCustomDiagnosis(),
                    decoration: InputDecoration(
                      labelText: 'Add Diagnosis',
                      hintText: 'Type diagnosis and tap add',
                      prefixIcon:
                          const Icon(Icons.medical_information_outlined),
                      suffixIcon: IconButton(
                        onPressed: _addCustomDiagnosis,
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ),
                  ),
                  if (_selectedDiagnoses.isNotEmpty) ...[
                    const Gap(10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _selectedDiagnoses.map((diagnosis) {
                        return Chip(
                          label: Text(diagnosis),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          onDeleted: () => _toggleDiagnosis(diagnosis),
                          backgroundColor: AppTheme.primaryLight,
                          side: BorderSide(color: AppTheme.primaryBorder),
                          labelStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primary,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                  const Gap(12),
                  TextFormField(
                    controller: _currentMedicationsController,
                    minLines: 2,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      labelText: 'Current Medications',
                      hintText: 'Medication names, dose, frequency',
                      prefixIcon: Icon(Icons.medication_outlined),
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _socialHistoryController,
                    minLines: 2,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      labelText: 'Social History',
                      hintText: 'Smoking, alcohol, occupation, lifestyle',
                      prefixIcon: Icon(Icons.groups_outlined),
                    ),
                  ),
                  const Gap(20),
                  const _SectionLabel(title: 'Consent Form'),
                  const Gap(10),
                  Container(
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceTint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.divider),
                    ),
                    child: Column(
                      children: [
                        ..._defaultConsentConditions.map((condition) {
                          final agreed =
                              _agreedConsentConditions.contains(condition);
                          return CheckboxListTile(
                            value: agreed,
                            onChanged: (value) => _toggleConsentCondition(
                              condition,
                              value ?? false,
                            ),
                            dense: true,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: AppTheme.primary,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            title: Text(
                              condition,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: Responsive.fontSize(context, 12),
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          );
                        }),
                        Divider(height: 1, color: AppTheme.divider),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryLight,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.draw_outlined,
                                  size: 18,
                                  color: AppTheme.primary,
                                ),
                              ),
                              const Gap(12),
                              Expanded(
                                child: ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: _nameController,
                                  builder: (context, value, child) {
                                    final signature = value.text.trim();
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Signature',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: Responsive.fontSize(
                                                context, 11),
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.textMuted,
                                          ),
                                        ),
                                        const Gap(2),
                                        Text(
                                          signature.isEmpty
                                              ? 'Taken from patient name'
                                              : signature,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: Responsive.fontSize(
                                                context, 14),
                                            fontWeight: FontWeight.w700,
                                            color: signature.isEmpty
                                                ? AppTheme.textSecondary
                                                : AppTheme.textPrimary,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Gap(20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _savePatient,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        _isEditing ? 'Update Patient' : 'Save Patient',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 15),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: GoogleFonts.plusJakartaSans(
        fontSize: Responsive.fontSize(context, 11),
        fontWeight: FontWeight.w700,
        color: AppTheme.textMuted,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _PaymentSummaryPanel extends StatelessWidget {
  const _PaymentSummaryPanel({required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _MiniAmountBlock(
              label: 'FINALIZED',
              value: _formatCurrency(patient.finalizedTreatmentAmount),
            ),
          ),
          Expanded(
            child: _MiniAmountBlock(
              label: 'PAID',
              value: _formatCurrency(patient.amountPaid),
            ),
          ),
          Expanded(
            child: _MiniAmountBlock(
              label: 'PENDING',
              value: _formatCurrency(patient.amountPending),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniAmountBlock extends StatelessWidget {
  const _MiniAmountBlock({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: AppTheme.textMuted,
          ),
        ),
        const Gap(3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 12),
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}

// ─── Clinical Tab ────────────────────────────────────────────────────────────

class _ClinicalTab extends StatelessWidget {
  const _ClinicalTab({
    required this.patients,
    required this.onOpenPatient,
    required this.onScheduleFollowUp,
    required this.onOpenStaff,
  });

  final List<Patient> patients;
  final ValueChanged<Patient> onOpenPatient;
  final ValueChanged<Patient> onScheduleFollowUp;
  final VoidCallback onOpenStaff;

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final today = DateTime.now();
    final todayVisits = patients.where((patient) {
      if (patient.nextVisitAt == null) return false;
      final visitDate = DateTime.tryParse(patient.nextVisitAt!);
      return visitDate != null &&
          visitDate.year == today.year &&
          visitDate.month == today.month &&
          visitDate.day == today.day;
    }).toList();

    final totalPatients = patients.length;
    final activeTreatments =
        patients.where((patient) => patient.treatments.isNotEmpty).length;
    final pendingFollowUps =
        patients.where((patient) => patient.nextVisitAt != null).length;
    final todayRevenue = todayVisits.fold<int>(
        0, (total, patient) => total + patient.nextVisitAmount);
    final avgTreatments = patients.isEmpty
        ? 0
        : (patients.fold<int>(
                    0, (total, patient) => total + patient.treatments.length) /
                patients.length)
            .round();
    final openCases = patients
        .where((patient) =>
            patient.treatments.isNotEmpty && patient.nextVisitAt != null)
        .length;
    final activeDoctors = patients
        .map((patient) => patient.assignedDoctor.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .length;
    final followUpRate = patients.isEmpty
        ? 0
        : ((pendingFollowUps * 100) / patients.length).round();

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TabHeader(
            title: 'Clinical Dashboard',
            icon: Icons.medical_services_rounded,
          ).animate().fadeIn(duration: 300.ms),
          const Gap(18),
          // Dashboard Cards Row 1
          Row(
            children: [
              Expanded(
                child: _DashboardCard(
                  icon: Icons.people_alt_rounded,
                  title: 'Total Patients',
                  value: totalPatients.toString(),
                  color: AppTheme.primary,
                  onTap: () => _showPatientsPopup(
                    context,
                    patients,
                    'All Patients',
                    onPatientTap: onOpenPatient,
                  ),
                ),
              ),
              const Gap(12),
              Expanded(
                child: _DashboardCard(
                  icon: Icons.healing_rounded,
                  title: 'Active Treatments',
                  value: activeTreatments.toString(),
                  color: AppTheme.accent,
                  onTap: () => _showPatientsPopup(
                    context,
                    patients.where((p) => p.treatments.isNotEmpty).toList(),
                    'Patients with Active Treatments',
                    onPatientTap: onOpenPatient,
                  ),
                ),
              ),
            ],
          ),
          const Gap(12),
          // Dashboard Cards Row 2
          Row(
            children: [
              Expanded(
                child: _DashboardCard(
                  icon: Icons.calendar_today_rounded,
                  title: 'Today\'s Visits',
                  value: todayVisits.length.toString(),
                  color: AppTheme.success,
                  onTap: () => _showPatientsPopup(
                    context,
                    todayVisits,
                    'Today\'s Scheduled Visits',
                    onPatientTap: onOpenPatient,
                  ),
                ),
              ),
              const Gap(12),
              Expanded(
                child: _DashboardCard(
                  icon: Icons.attach_money_rounded,
                  title: 'Today\'s Revenue',
                  value: '₹${_formatCurrency(todayRevenue)}',
                  color: AppTheme.warning,
                  onTap: () => _showRevenuePopup(context, todayVisits),
                ),
              ),
            ],
          ),
          const Gap(12),
          // Dashboard Cards Row 3
          Row(
            children: [
              Expanded(
                child: _DashboardCard(
                  icon: Icons.schedule_rounded,
                  title: 'Pending Follow-ups',
                  value: pendingFollowUps.toString(),
                  color: AppTheme.accent,
                  onTap: () => _showPatientsPopup(
                    context,
                    patients.where((p) => p.nextVisitAt != null).toList(),
                    'Patients with Pending Follow-ups',
                    onPatientTap: onScheduleFollowUp,
                  ),
                ),
              ),
              const Gap(12),
              Expanded(
                child: _DashboardCard(
                  icon: Icons.badge_rounded,
                  title: 'Staff Management',
                  value: 'Manage',
                  color: AppTheme.primary,
                  onTap: onOpenStaff,
                ),
              ),
            ],
          ),
          const Gap(24),
          const _SectionLabel(title: 'Clinical Insights'),
          const Gap(10),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'AVG TREATMENTS',
                  value: avgTreatments.toString(),
                  icon: Icons.timeline_rounded,
                ),
              ),
              const Gap(12),
              Expanded(
                child: _MetricCard(
                  label: 'FOLLOW-UP RATE',
                  value: '$followUpRate%',
                  icon: Icons.sync_alt_rounded,
                ),
              ),
            ],
          ),
          const Gap(12),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'OPEN CASES',
                  value: openCases.toString(),
                  icon: Icons.folder_open_outlined,
                ),
              ),
              const Gap(12),
              Expanded(
                child: _MetricCard(
                  label: 'DOCTORS ACTIVE',
                  value: activeDoctors.toString(),
                  icon: Icons.person_search_rounded,
                ),
              ),
            ],
          ),
          const Gap(24),
        ],
      ),
    );
  }

  void _showPatientsPopup(
    BuildContext context,
    List<Patient> patients,
    String title, {
    required ValueChanged<Patient> onPatientTap,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _PatientsPopup(
          title: title, patients: patients, onPatientTap: onPatientTap),
    );
  }

  void _showRevenuePopup(BuildContext context, List<Patient> todayVisits) {
    final totalRevenue = todayVisits.fold<int>(
        0, (total, patient) => total + patient.nextVisitAmount);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _RevenuePopup(todayVisits: todayVisits, totalRevenue: totalRevenue),
    );
  }
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.divider),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                const Spacer(),
                Icon(Icons.chevron_right_rounded,
                    size: 20, color: AppTheme.textMuted),
              ],
            ),
            const Gap(12),
            Text(
              value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const Gap(4),
            Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PatientsPopup extends StatelessWidget {
  const _PatientsPopup({
    required this.title,
    required this.patients,
    required this.onPatientTap,
  });

  final String title;
  final List<Patient> patients;
  final ValueChanged<Patient> onPatientTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.divider)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon:
                          Icon(Icons.close_rounded, color: AppTheme.textMuted),
                    ),
                  ],
                ),
                const Gap(8),
                Text(
                  '${patients.length} ${patients.length == 1 ? 'patient' : 'patients'} with active treatment plans',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: AppTheme.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (patients.isEmpty)
            Container(
              padding: const EdgeInsets.all(40),
              child: Column(
                children: [
                  Icon(Icons.people_alt_outlined,
                      size: 48, color: AppTheme.textMuted),
                  const Gap(16),
                  Text(
                    'No patients found',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: patients.length,
                itemBuilder: (context, index) {
                  final patient = patients[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.divider),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppTheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              patient.name.isNotEmpty
                                  ? patient.name[0].toUpperCase()
                                  : '?',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const Gap(12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                patient.name,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              if (patient.treatments.isNotEmpty) ...[
                                const Gap(4),
                                Text(
                                  patient.treatments.join(', '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                              if (patient.nextVisitAt != null) ...[
                                const Gap(6),
                                Text(
                                  'Next visit: ${patient.nextVisit}',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    color: AppTheme.success,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            onPatientTap(patient);
                          },
                          icon: Icon(Icons.chevron_right_rounded,
                              color: AppTheme.primary),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _RevenuePopup extends StatelessWidget {
  const _RevenuePopup({
    required this.todayVisits,
    required this.totalRevenue,
  });

  final List<Patient> todayVisits;
  final int totalRevenue;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.divider)),
            ),
            child: Row(
              children: [
                Text(
                  'Today\'s Revenue',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.primaryBorder),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '₹${_formatCurrency(totalRevenue)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                      const Gap(8),
                      Text(
                        'Total Expected Revenue',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(20),
                Text(
                  'Scheduled Visits (${todayVisits.length})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Gap(12),
                if (todayVisits.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No visits scheduled for today',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  )
                else
                  ...todayVisits.map((patient) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.background,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.divider),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                patient.name,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              '₹${_formatCurrency(patient.nextVisitAmount)}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Patient Detail Screen ───────────────────────────────────────────────────

class _PatientDetailScreen extends StatefulWidget {
  const _PatientDetailScreen({
    required this.patient,
    required this.onEdit,
    required this.onSave,
    required this.onCall,
    required this.onOpenConsultForm,
    required this.onScheduleFollowUp,
  });

  final Patient patient;
  final Future<Patient?> Function(Patient patient) onEdit;
  final Future<Patient> Function(Patient patient) onSave;
  final Future<void> Function(Patient patient) onCall;
  final Future<void> Function(Patient patient) onOpenConsultForm;
  final Future<Patient?> Function(Patient patient) onScheduleFollowUp;

  @override
  State<_PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<_PatientDetailScreen> {
  late Patient _patient = widget.patient;

  Future<void> _editPatient() async {
    final updated = await widget.onEdit(_patient);
    if (updated != null && mounted) {
      setState(() => _patient = updated);
    }
  }

  Future<void> _saveCasePatient(Patient patient) async {
    final updated = await widget.onSave(patient);
    if (mounted) setState(() => _patient = updated);
  }

  Future<void> _openConsentForms() async {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConsentFormsScreen(
          patient: _patient,
          onSaveConsent: (consentForm) {
            // Handle consent form saved
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('Consent form created successfully')),
            );
          },
        ),
      ),
    );
  }

  Future<void> _openCaseMedia() async {
    await _showMediaSourcePicker();
  }

  Future<void> _showMediaSourcePicker() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _MediaSourceSheet(),
    );
    if (source == null) return;
    await _pickMediaFromSource(source);
  }

  Future<void> _pickMediaFromSource(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: source);
    if (pickedFile == null) return;

    final newMedia = CaseMedia(
      label: 'Photo',
      url: pickedFile.path,
      kind: 'Photo',
    );

    await _saveCasePatient(
      _patient.copyWith(
        caseMedia: List.unmodifiable([..._patient.caseMedia, newMedia]),
      ),
    );
  }

  Future<void> _viewCaseMedia(CaseMedia media) async {
    final isNetwork =
        media.url.startsWith('http://') || media.url.startsWith('https://');
    final isImage = media.url.toLowerCase().contains('.png') ||
        media.url.toLowerCase().contains('.jpg') ||
        media.url.toLowerCase().contains('.jpeg') ||
        media.url.toLowerCase().contains('.webp');

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          media.label.isEmpty ? media.kind : media.label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 16),
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: isImage
              ? isNetwork
                  ? Image.network(
                      media.url,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Text(
                        'Unable to load image.',
                        style: GoogleFonts.plusJakartaSans(
                          color: AppTheme.textMuted,
                        ),
                      ),
                    )
                  : Image.file(
                      File(media.url),
                      fit: BoxFit.contain,
                    )
              : Text(
                  media.url,
                  style: GoogleFonts.plusJakartaSans(
                    color: AppTheme.textSecondary,
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final treatmentSummary = _patient.treatments.isEmpty
        ? 'No treatment plan added'
        : _patient.treatments.join(', ');
    final nextVisit = _patient.nextVisit.trim().isEmpty
        ? 'Not scheduled'
        : _patient.nextVisit;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 10),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Gap(6),
                  Expanded(
                    child: Text(
                      'Patient record',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 18),
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _editPatient,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 28),
                children: [
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(Responsive.size(context, 16)),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.divider),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: Responsive.size(context, 30),
                          backgroundColor: AppTheme.primaryLight,
                          backgroundImage: _patient.avatarUrl != null
                              ? NetworkImage(_patient.avatarUrl!)
                              : null,
                          child: _patient.avatarUrl == null
                              ? Text(
                                  _patient.name.trim().isEmpty
                                      ? '?'
                                      : _patient.name.trim()[0].toUpperCase(),
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.primary,
                                  ),
                                )
                              : null,
                        ),
                        const Gap(14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _patient.name,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: Responsive.fontSize(context, 18),
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const Gap(4),
                              Text(
                                '${_patient.patientId} | ${_patient.age}Y | ${_patient.gender}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: Responsive.fontSize(context, 12),
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Gap(14),
                  Row(
                    children: [
                      Expanded(
                        child: _PatientDetailAction(
                          icon: Icons.phone_outlined,
                          label: 'Call',
                          onTap: () => widget.onCall(_patient),
                        ),
                      ),
                      const Gap(10),
                      Expanded(
                        child: _PatientDetailAction(
                          icon: Icons.event_available_outlined,
                          label: 'Follow-up',
                          onTap: () async {
                            final updated =
                                await widget.onScheduleFollowUp(_patient);
                            if (updated != null && mounted) {
                              setState(() => _patient = updated);
                            }
                          },
                        ),
                      ),
                      const Gap(10),
                      Expanded(
                        child: _PatientDetailAction(
                          icon: Icons.description_outlined,
                          label: 'Consent',
                          onTap: () => _openConsentForms(),
                        ),
                      ),
                      const Gap(10),
                      Expanded(
                        child: _PatientDetailAction(
                          icon: Icons.picture_as_pdf_outlined,
                          label: 'PDF',
                          onTap: () => widget.onOpenConsultForm(_patient),
                        ),
                      ),
                    ],
                  ),
                  const Gap(18),
                  const _SectionLabel(title: 'Treatment'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: Text(
                      treatmentSummary,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const Gap(16),
                  const _SectionLabel(title: 'Follow-up'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today_rounded,
                            color: AppTheme.primary, size: 19),
                        const Gap(10),
                        Expanded(
                          child: Text(
                            nextVisit,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Gap(16),
                  const _SectionLabel(title: 'Billing'),
                  const Gap(8),
                  _PaymentSummaryPanel(patient: _patient),
                  const Gap(16),
                  const _SectionLabel(title: 'Tooth Map'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: _patient.toothRecords.isEmpty
                        ? const Text('No tooth numbers tracked yet.')
                        : Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _patient.toothRecords.map((record) {
                              return Chip(
                                label: Text(
                                  '${record.toothNumber} - ${record.status}',
                                ),
                                avatar: const Icon(Icons.circle, size: 10),
                              );
                            }).toList(),
                          ),
                  ),
                  const Gap(16),
                  const _SectionLabel(title: 'Prescription'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: _patient.prescriptions.isEmpty
                        ? const Text('No prescription added yet.')
                        : Column(
                            children: _patient.prescriptions.map((item) {
                              return _PatientDetailRow(
                                label: item.medicine,
                                value:
                                    '${item.dose}${item.instructions.isEmpty ? '' : ' | ${item.instructions}'}',
                              );
                            }).toList(),
                          ),
                  ),
                  const Gap(16),
                  const _SectionLabel(title: 'Case Media'),
                  const Gap(8),
                  _PatientMediaPanel(
                    media: _patient.caseMedia,
                    onOpenMedia: _openCaseMedia,
                    onOpenMediaViewer: _viewCaseMedia,
                  ),
                  const Gap(16),
                  const _SectionLabel(title: 'Notes'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: Text(
                      _patient.estimateNotes.trim().isEmpty
                          ? 'No notes added.'
                          : _patient.estimateNotes,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PatientDetailAction extends StatelessWidget {
  const _PatientDetailAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.divider),
          ),
          child: Column(
            children: [
              Icon(icon, color: AppTheme.primary, size: 20),
              const Gap(6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 11),
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CaseMediaSheet extends StatefulWidget {
  const _CaseMediaSheet({required this.initialMedia});

  final List<CaseMedia> initialMedia;

  @override
  State<_CaseMediaSheet> createState() => _CaseMediaSheetState();
}

class _CaseMediaSheetState extends State<_CaseMediaSheet> {
  final _labelController = TextEditingController();
  final _urlController = TextEditingController();
  String _kind = 'Photo';

  @override
  void dispose() {
    _labelController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _save() {
    final url = _urlController.text.trim();
    if (url.isEmpty) return;
    Navigator.pop(
      context,
      [
        ...widget.initialMedia,
        CaseMedia(
          label: _labelController.text.trim().isEmpty
              ? _kind
              : _labelController.text.trim(),
          url: url,
          kind: _kind,
        ),
      ],
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: source);
    if (pickedFile != null) {
      setState(() {
        _urlController.text = pickedFile.path;
        if (_labelController.text.trim().isEmpty) {
          _labelController.text = 'Photo';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _CaseFormFrame(
      title: 'Add Case Media',
      children: [
        SearchableDropdown<String>(
          value: _kind,
          items: const [
            DropdownMenuItem(value: 'Photo', child: Text('Photo')),
            DropdownMenuItem(
                value: 'Prescription', child: Text('Prescription')),
            DropdownMenuItem(value: 'Tooth Map', child: Text('Tooth Map')),
          ],
          hintText: 'Select type',
          searchHintText: 'Search media type',
          onChanged: (value) {
            if (value != null) {
              setState(() => _kind = value);
            }
          },
          decoration: const InputDecoration(
            labelText: 'Type',
            prefixIcon: Icon(Icons.perm_media_outlined),
          ),
        ),
        const Gap(12),
        TextField(
          controller: _labelController,
          decoration: const InputDecoration(
            labelText: 'Label',
            prefixIcon: Icon(Icons.label_outline_rounded),
          ),
        ),
        const Gap(12),
        if (_kind == 'Photo') ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _pickImage(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose from Gallery'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ),
          const Gap(8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _pickImage(ImageSource.camera),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Take Photo'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ),
          if (_urlController.text.isNotEmpty) ...[
            const Gap(12),
            Text(
              'Selected file: ${_urlController.text.split('/').last}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 12),
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ] else
          TextField(
            controller: _urlController,
            decoration: const InputDecoration(
              labelText: 'File / image URL',
              prefixIcon: Icon(Icons.link_rounded),
            ),
          ),
        const Gap(18),
        _SheetSaveButton(label: 'Save Media', onTap: _save),
      ],
    );
  }
}

class _PrescriptionSheet extends StatefulWidget {
  const _PrescriptionSheet({required this.initialPrescriptions});

  final List<PrescriptionItem> initialPrescriptions;

  @override
  State<_PrescriptionSheet> createState() => _PrescriptionSheetState();
}

class _PrescriptionSheetState extends State<_PrescriptionSheet> {
  List<PrescriptionItem> _prescriptions = [];
  List<String> _medicines = [];

  @override
  void initState() {
    super.initState();
    _prescriptions = List.from(widget.initialPrescriptions);
    _loadMedicines();
  }

  Future<void> _loadMedicines() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _medicines = prefs.getStringList('medicines') ?? [];
    });
  }

  Future<void> _saveMedicines() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('medicines', _medicines);
  }

  void _addPrescription() {
    setState(() {
      _prescriptions.add(
          const PrescriptionItem(medicine: '', dose: '', instructions: ''));
    });
  }

  void _removePrescription(int index) {
    setState(() {
      _prescriptions.removeAt(index);
    });
  }

  void _updatePrescription(int index, PrescriptionItem item) {
    setState(() {
      _prescriptions[index] = item;
    });
  }

  void _addMedicine(String medicine) {
    if (medicine.isNotEmpty && !_medicines.contains(medicine)) {
      setState(() {
        _medicines.add(medicine);
      });
      _saveMedicines();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _CaseFormFrame(
      title: 'Prescriptions',
      children: [
        ..._prescriptions.asMap().entries.map((entry) {
          final index = entry.key;
          final prescription = entry.value;
          return Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SearchableDropdown<String>(
                      value: prescription.medicine,
                      items: _medicines
                          .map(
                              (m) => DropdownMenuItem(value: m, child: Text(m)))
                          .toList(),
                      onChanged: (value) {
                        if (value != null) {
                          _updatePrescription(
                              index, prescription.copyWith(medicine: value));
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Medicine',
                        prefixIcon: Icon(Icons.medication),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () async {
                      final newMedicine = await showDialog<String>(
                        context: context,
                        builder: (context) => _AddMedicineDialog(),
                      );
                      if (newMedicine != null) {
                        _addMedicine(newMedicine);
                        _updatePrescription(index,
                            prescription.copyWith(medicine: newMedicine));
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed: () => _removePrescription(index),
                  ),
                ],
              ),
              const Gap(12),
              TextFormField(
                initialValue: prescription.dose,
                onChanged: (value) {
                  _updatePrescription(
                      index, prescription.copyWith(dose: value));
                },
                decoration: const InputDecoration(
                  labelText: 'Dose',
                  hintText: 'e.g., 500mg twice daily',
                ),
              ),
              const Gap(12),
              TextFormField(
                initialValue: prescription.instructions,
                onChanged: (value) {
                  _updatePrescription(
                      index, prescription.copyWith(instructions: value));
                },
                decoration: const InputDecoration(
                  labelText: 'Instructions',
                  hintText: 'e.g., After meals',
                ),
              ),
              const Gap(16),
            ],
          );
        }),
        ElevatedButton.icon(
          onPressed: _addPrescription,
          icon: const Icon(Icons.add),
          label: const Text('Add Prescription'),
        ),
        const Gap(18),
        _SheetSaveButton(
          label: 'Save Prescriptions',
          onTap: () => Navigator.pop(context, _prescriptions),
        ),
      ],
    );
  }
}

class _AddMedicineDialog extends StatefulWidget {
  @override
  State<_AddMedicineDialog> createState() => _AddMedicineDialogState();
}

class _AddMedicineDialogState extends State<_AddMedicineDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Medicine'),
      content: TextField(
        controller: _controller,
        decoration: const InputDecoration(
          labelText: 'Medicine Name',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _CaseFormFrame extends StatelessWidget {
  const _CaseFormFrame({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w900,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(16),
          ...children,
        ],
      ),
    );
  }
}

class _SheetSaveButton extends StatelessWidget {
  const _SheetSaveButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: onTap,
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _PatientDetailPanel extends StatelessWidget {
  const _PatientDetailPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.divider),
      ),
      child: child,
    );
  }
}

class _PatientDetailRow extends StatelessWidget {
  const _PatientDetailRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 12),
              fontWeight: FontWeight.w800,
              color: AppTheme.textMuted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 13),
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _PatientMediaPanel extends StatelessWidget {
  const _PatientMediaPanel({
    required this.media,
    required this.onOpenMedia,
    required this.onOpenMediaViewer,
  });

  final List<CaseMedia> media;
  final VoidCallback onOpenMedia;
  final ValueChanged<CaseMedia> onOpenMediaViewer;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (media.isEmpty)
            Text(
              'No case media added.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 13),
                color: AppTheme.textMuted,
              ),
            )
          else
            for (final m in media)
              GestureDetector(
                onTap: () => onOpenMediaViewer(m),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.divider),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _MediaThumbnail(url: m.url),
                      const Gap(10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.label.isEmpty ? m.kind : m.label,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: Responsive.fontSize(context, 14),
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const Gap(4),
                            Text(
                              m.kind,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: Responsive.fontSize(context, 12),
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Gap(10),
                      Icon(Icons.chevron_right_rounded,
                          color: AppTheme.primary, size: 18),
                    ],
                  ),
                ),
              ),
          const Gap(12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onOpenMedia,
              icon: const Icon(Icons.add),
              label: const Text('Add Media'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MediaThumbnail extends StatelessWidget {
  const _MediaThumbnail({required this.url});

  final String url;

  bool get _isNetwork =>
      url.toLowerCase().startsWith('http://') ||
      url.toLowerCase().startsWith('https://');

  bool get _isImage =>
      url.toLowerCase().contains('.png') ||
      url.toLowerCase().contains('.jpg') ||
      url.toLowerCase().contains('.jpeg') ||
      url.toLowerCase().contains('.webp');

  @override
  Widget build(BuildContext context) {
    if (_isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 56,
          height: 56,
          color: AppTheme.primaryLight,
          child: _isNetwork
              ? Image.network(url, fit: BoxFit.cover)
              : Image.file(File(url), fit: BoxFit.cover),
        ),
      );
    }

    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: AppTheme.primaryLight,
      ),
      child: Icon(Icons.insert_drive_file_outlined,
          color: AppTheme.primary, size: 26),
    );
  }
}

class _MediaSourceSheet extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Add Case Media',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const Gap(16),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take Photo'),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            const Gap(10),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Billing Tab ─────────────────────────────────────────────────────────────

class _BillingTab extends StatefulWidget {
  const _BillingTab({
    required this.patients,
    required this.onOpenPatient,
    this.onMarkInvoicePaid,
  });

  final List<Patient> patients;
  final ValueChanged<Patient> onOpenPatient;
  final void Function(Patient patient, BillingRecord record)? onMarkInvoicePaid;

  @override
  State<_BillingTab> createState() => _BillingTabState();
}

class _BillingTabState extends State<_BillingTab> {
  DateTime? _startDate;
  DateTime? _endDate;

  List<_PatientBillingRecord> get _billingRecords {
    final records = <_PatientBillingRecord>[
      for (final patient in widget.patients)
        for (final record in patient.billingRecords)
          _PatientBillingRecord(patient: patient, record: record),
    ];

    records.sort((a, b) {
      final visitA = DateTime.tryParse(a.record.visitAt) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final visitB = DateTime.tryParse(b.record.visitAt) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return visitB.compareTo(visitA);
    });
    return records;
  }

  List<_PatientBillingRecord> get _filteredRecords {
    final allRecords = _billingRecords;
    if (_startDate == null && _endDate == null) return allRecords;

    return allRecords.where((entry) {
      final visitDate = DateTime.tryParse(entry.record.visitAt);
      if (visitDate == null) return false;

      if (_startDate != null) {
        final start =
            DateTime(_startDate!.year, _startDate!.month, _startDate!.day);
        if (visitDate.isBefore(start)) return false;
      }
      if (_endDate != null) {
        final end = DateTime(
            _endDate!.year, _endDate!.month, _endDate!.day, 23, 59, 59);
        if (visitDate.isAfter(end)) return false;
      }

      return true;
    }).toList();
  }

  Future<void> _openInvoiceSheet(
    BuildContext context,
    Patient patient,
    BillingRecord record,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SimpleInfoSheet(
        title: 'Invoice Details',
        icon: Icons.receipt_long_outlined,
        message:
            '${patient.name} ${record.isPaid ? 'paid' : 'has an unpaid invoice for'} ${_formatCurrency(record.amount)} for the session on ${_formatBillingDate(context, record.visitAt)}.\n\nDoctor: ${record.doctorName}\nInvoice ID: ${record.id}\nPaid At: ${record.paidAt.isNotEmpty ? _formatBillingDate(context, record.paidAt) : 'UNPAID'}\n\nPending treatment amount: ${_formatCurrency(patient.amountPending)}.',
        actions: [
          if (!record.isPaid && widget.onMarkInvoicePaid != null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  widget.onMarkInvoicePaid!(patient, record);
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'Mark Paid',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 14),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openFilterSheet() async {
    final result = await showModalBottomSheet<_BillingFilterResult>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _BillingFilterSheet(
        initialStartDate: _startDate,
        initialEndDate: _endDate,
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _startDate = result.startDate;
        _endDate = result.endDate;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final billingRecords = _filteredRecords;
    final paidRecords =
        billingRecords.where((entry) => entry.record.isPaid).toList();
    final unpaidRecords =
        billingRecords.where((entry) => !entry.record.isPaid).toList();
    final paidTotal =
        paidRecords.fold<int>(0, (total, entry) => total + entry.record.amount);
    final pendingTotal = unpaidRecords.fold<int>(
        0, (total, entry) => total + entry.record.amount);
    final averageInvoice = billingRecords.isEmpty
        ? 0
        : (paidTotal / billingRecords.length).round();
    final unpaidPatientCount =
        unpaidRecords.map((entry) => entry.patient.id).toSet().length;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _TabHeader(
            title: 'Billing',
            icon: Icons.credit_card_rounded,
          ).animate().fadeIn(duration: 300.ms),
          const Gap(18),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'PAID',
                  value: _formatCurrency(paidTotal),
                  icon: Icons.event_note_outlined,
                ),
              ),
              const Gap(12),
              Expanded(
                child: _MetricCard(
                  label: 'PENDING',
                  value: _formatCurrency(pendingTotal),
                  icon: Icons.payments_outlined,
                ),
              ),
            ],
          ),
          const Gap(12),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  label: 'AVG INVOICE',
                  value: _formatCurrency(averageInvoice),
                  icon: Icons.calculate_rounded,
                ),
              ),
              const Gap(12),
              Expanded(
                child: _MetricCard(
                  label: 'UNPAID PATIENTS',
                  value: unpaidPatientCount.toString(),
                  icon: Icons.person_off_rounded,
                ),
              ),
            ],
          ),
          const Gap(12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _openFilterSheet,
              icon: const Icon(Icons.filter_list),
              label: const Text('Filter by Date'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ),
          const Gap(22),
          const _SectionLabel(title: 'Invoices By Date'),
          const Gap(10),
          const _SectionLabel(title: 'Unpaid Invoices'),
          const Gap(10),
          if (unpaidRecords.isEmpty)
            _EmptyActionCard(
              icon: Icons.receipt_long_outlined,
              message: 'No unpaid invoices found.',
            )
          else
            ...unpaidRecords.take(20).map((entry) {
              final patient = entry.patient;
              final record = entry.record;
              return _ActionListTile(
                icon: Icons.receipt_long_outlined,
                title: patient.name,
                subtitle:
                    '${_formatBillingDate(context, record.visitAt)} • UNPAID',
                trailing: _formatCurrency(record.amount),
                onTap: () => _openInvoiceSheet(context, patient, record),
                onLongPress: () => widget.onOpenPatient(patient),
              );
            }),
          const Gap(20),
          const _SectionLabel(title: 'Paid Invoices'),
          const Gap(10),
          if (paidRecords.isEmpty)
            _EmptyActionCard(
              icon: Icons.receipt_long_outlined,
              message: 'No paid invoices found.',
            )
          else
            ...paidRecords.take(20).map((entry) {
              final patient = entry.patient;
              final record = entry.record;
              return _ActionListTile(
                icon: Icons.receipt_long_outlined,
                title: patient.name,
                subtitle:
                    '${_formatBillingDate(context, record.visitAt)} • PAID',
                trailing: _formatCurrency(record.amount),
                onTap: () => _openInvoiceSheet(context, patient, record),
                onLongPress: () => widget.onOpenPatient(patient),
              );
            }),
        ],
      ),
    );
  }
}

class _BillingFilterResult {
  const _BillingFilterResult({
    this.startDate,
    this.endDate,
  });

  final DateTime? startDate;
  final DateTime? endDate;
}

class _BillingFilterSheet extends StatefulWidget {
  const _BillingFilterSheet({
    this.initialStartDate,
    this.initialEndDate,
  });

  final DateTime? initialStartDate;
  final DateTime? initialEndDate;

  @override
  State<_BillingFilterSheet> createState() => _BillingFilterSheetState();
}

class _BillingFilterSheetState extends State<_BillingFilterSheet> {
  late DateTime? _startDate = widget.initialStartDate;
  late DateTime? _endDate = widget.initialEndDate;

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _startDate ?? now,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 365)),
    );

    if (selectedDate != null && mounted) {
      setState(() => _startDate = selectedDate);
    }
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _endDate ?? now,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 365)),
    );

    if (selectedDate != null && mounted) {
      setState(() => _endDate = selectedDate);
    }
  }

  void _clearFilter() {
    setState(() {
      _startDate = null;
      _endDate = null;
    });
  }

  void _applyFilter() {
    Navigator.pop(
        context,
        _BillingFilterResult(
          startDate: _startDate,
          endDate: _endDate,
        ));
  }

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(16),
          Text(
            'Filter Invoices by Date',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 18),
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(20),
          Text(
            'Start Date',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 14),
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(8),
          GestureDetector(
            onTap: _pickStartDate,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.divider),
              ),
              child: Text(
                _startDate != null
                    ? DateFormat('MMM dd, yyyy').format(_startDate!)
                    : 'Select start date',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 14),
                  color: _startDate != null
                      ? AppTheme.textPrimary
                      : AppTheme.textSecondary,
                ),
              ),
            ),
          ),
          const Gap(16),
          Text(
            'End Date',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 14),
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(8),
          GestureDetector(
            onTap: _pickEndDate,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.divider),
              ),
              child: Text(
                _endDate != null
                    ? DateFormat('MMM dd, yyyy').format(_endDate!)
                    : 'Select end date',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 14),
                  color: _endDate != null
                      ? AppTheme.textPrimary
                      : AppTheme.textSecondary,
                ),
              ),
            ),
          ),
          const Gap(24),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _clearFilter,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'Clear',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 14),
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
              ),
              const Gap(12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _applyFilter,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    'Apply',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 14),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const Gap(16),
        ],
      ),
    );
  }
}

class _PatientBillingRecord {
  const _PatientBillingRecord({
    required this.patient,
    required this.record,
  });

  final Patient patient;
  final BillingRecord record;
}

class _TabHeader extends StatelessWidget {
  const _TabHeader({
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppTheme.textPrimary,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
        const Gap(10),
        Text(
          title,
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 20),
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.divider),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppTheme.primary, size: 20),
          const Gap(12),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 18),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(3),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 10),
              fontWeight: FontWeight.w700,
              color: AppTheme.textMuted,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyActionCard extends StatelessWidget {
  const _EmptyActionCard({
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.primaryLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primaryBorder),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primary),
          const Gap(12),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 13),
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionListTile extends StatelessWidget {
  const _ActionListTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
    this.onLongPress,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.divider),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: AppTheme.primary, size: 19),
                ),
                const Gap(12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 14),
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const Gap(2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 12),
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(10),
                InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 112),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.primaryBorder),
                    ),
                    child: Text(
                      trailing,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 11),
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Me Tab ───────────────────────────────────────────────────────────────────

class _MeTab extends StatefulWidget {
  const _MeTab({
    required this.onLogout,
    required this.onBackupData,
    required this.onImportData,
  });

  final VoidCallback onLogout;
  final Future<void> Function() onBackupData;
  final Future<void> Function() onImportData;

  @override
  State<_MeTab> createState() => _MeTabState();
}

class _MeTabState extends State<_MeTab> {
  String? _profilePhotoPath;

  @override
  void initState() {
    super.initState();
    _loadProfilePhoto();
  }

  Future<void> _loadProfilePhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_userProfilePhotoPathKey);
    if (path == null) return;

    if (!await File(path).exists()) {
      await prefs.remove(_userProfilePhotoPathKey);
      return;
    }

    if (!mounted) return;
    setState(() => _profilePhotoPath = path);
  }

  Future<void> _openChangePasswordSheet(BuildContext context) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ChangePasswordSheet(),
    );

    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated successfully.')),
      );
    }
  }

  Future<void> _openEditProfileSheet(BuildContext context) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _EditProfileSheet(),
    );

    if (updated == true) {
      await _loadProfilePhoto();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
    }
  }

  Future<void> _openNotificationsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => const _NotificationsSheet(),
    );
  }

  Future<void> _openHelpSupportSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SimpleInfoSheet(
        title: 'Help & Support',
        icon: Icons.help_outline_rounded,
        message: AppConfig.current.helpSupportMessage,
        actions: [
          _SupportActionButton(
            icon: Icons.email_outlined,
            label: 'Email Support',
            uri: Uri(
              scheme: 'mailto',
              path: AppConfig.current.supportEmail,
              queryParameters: {
                'subject': AppConfig.current.supportEmailSubject
              },
            ),
          ),
          const Gap(10),
          _SupportActionButton(
            icon: Icons.phone_outlined,
            label: 'Call Clinic Desk',
            uri: Uri(scheme: 'tel', path: AppConfig.current.supportPhone),
          ),
        ],
      ),
    );
  }

  Future<void> _openClinicSettings(BuildContext context) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ClinicSettingsScreen()),
    );

    if (updated == true && mounted) {
      setState(() {});
    }
  }

  Future<void> _openAboutSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SimpleInfoSheet(
        title: 'About ${AppConfig.current.appName}',
        icon: Icons.info_outline_rounded,
        message: AppConfig.current.aboutMessage,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final user = FirebaseAuth.instance.currentUser;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 24),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.primaryBorder),
            ),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: AppTheme.primary,
                  backgroundImage: _profilePhotoPath != null
                      ? FileImage(File(_profilePhotoPath!))
                      : null,
                  child: _profilePhotoPath == null
                      ? const Icon(Icons.person_rounded,
                          color: Colors.white, size: 36)
                      : null,
                ),
                const Gap(14),
                Text(
                  user?.displayName ?? 'Clinic Staff',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 18),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Gap(4),
                Text(
                  user?.email ?? '',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 13),
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.1, end: 0),
          const Gap(24),
          _MenuSection(
            title: 'Account',
            items: [
              _MenuItem(
                icon: Icons.person_outline_rounded,
                label: 'Edit Profile',
                onTap: () => _openEditProfileSheet(context),
              ),
              _MenuItem(
                icon: Icons.lock_outline_rounded,
                label: 'Change Password',
                onTap: () => _openChangePasswordSheet(context),
              ),
              _MenuItem(
                icon: Icons.notifications_outlined,
                label: 'Notifications',
                onTap: () => _openNotificationsSheet(context),
              ),
            ],
          ).animate(delay: 100.ms).fadeIn(duration: 400.ms),
          const Gap(16),
          _MenuSection(
            title: 'App',
            items: [
              _MenuItem(
                icon: Icons.download_for_offline_outlined,
                label: 'Backup App Data',
                onTap: () => unawaited(widget.onBackupData()),
              ),
              _MenuItem(
                icon: Icons.upload_file_outlined,
                label: 'Import App Data',
                onTap: () => unawaited(widget.onImportData()),
              ),
              _MenuItem(
                icon: Icons.settings_outlined,
                label: 'Clinic Settings',
                onTap: () => _openClinicSettings(context),
              ),
              _MenuItem(
                icon: Icons.help_outline_rounded,
                label: 'Help & Support',
                onTap: () => _openHelpSupportSheet(context),
              ),
              _MenuItem(
                icon: Icons.info_outline_rounded,
                label: 'About ${AppConfig.current.appName}',
                onTap: () => _openAboutSheet(context),
              ),
            ],
          ).animate(delay: 160.ms).fadeIn(duration: 400.ms),
          const Gap(24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded,
                  color: AppTheme.error, size: 18),
              label: Text(
                'Sign Out',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 15),
                  fontWeight: FontWeight.w600,
                  color: AppTheme.error,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                    color: AppTheme.error.withValues(alpha: 0.4), width: 1.5),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ).animate(delay: 220.ms).fadeIn(duration: 400.ms),
          const Gap(8),
          Text(
            AppConfig.current.appName,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: AppTheme.textMuted,
              letterSpacing: 0.5,
            ),
          ).animate(delay: 280.ms).fadeIn(duration: 400.ms),
          const Gap(16),
        ],
      ),
    );
  }
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet();

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _isSaving = false;
  String? _errorMessage;
  String? _profilePhotoPath;

  @override
  void initState() {
    super.initState();
    _nameController.text = FirebaseAuth.instance.currentUser?.displayName ?? '';
    _loadProfilePhoto();
  }

  Future<void> _loadProfilePhoto() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_userProfilePhotoPathKey);
    if (path == null) return;

    if (!await File(path).exists()) {
      await prefs.remove(_userProfilePhotoPathKey);
      return;
    }

    if (!mounted) return;
    setState(() => _profilePhotoPath = path);
  }

  Future<void> _pickProfilePhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final documents = await getApplicationDocumentsDirectory();
      final savedFile = File('${documents.path}/profile_photo.jpg');
      await savedFile.writeAsBytes(bytes);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userProfilePhotoPathKey, savedFile.path);

      if (!mounted) return;
      setState(() => _profilePhotoPath = savedFile.path);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update profile photo.')),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _errorMessage = 'No signed-in account was found.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await user.updateDisplayName(_nameController.text.trim());
      await user.reload();
      if (mounted) Navigator.pop(context, true);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.message ?? 'Could not update profile.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Could not update profile.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SheetHandle(),
            const Gap(20),
            Text(
              'Edit Profile',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 20),
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const Gap(16),
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 38,
                    backgroundColor: AppTheme.primary,
                    backgroundImage: _profilePhotoPath != null
                        ? FileImage(File(_profilePhotoPath!))
                        : null,
                    child: _profilePhotoPath == null
                        ? const Icon(Icons.person_rounded,
                            color: Colors.white, size: 36)
                        : null,
                  ),
                  const Gap(12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: () => _pickProfilePhoto(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Camera'),
                      ),
                      const Gap(12),
                      TextButton.icon(
                        onPressed: () => _pickProfilePhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Gap(16),
            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _isSaving ? null : _saveProfile(),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a display name.';
                }
                return null;
              },
              decoration: const InputDecoration(
                labelText: 'Display Name',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
            ),
            if (_errorMessage != null) ...[
              const Gap(12),
              Text(
                _errorMessage!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 12),
                  color: AppTheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const Gap(20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveProfile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        'Save Profile',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 15),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotificationsSheet extends StatefulWidget {
  const _NotificationsSheet();

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  bool _visitReminders = true;
  bool _staffAlerts = true;
  bool _billingAlerts = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _visitReminders =
          prefs.getBool(_notificationPrefsKeyVisitReminders) ?? true;
      _staffAlerts = prefs.getBool(_notificationPrefsKeyStaffAlerts) ?? true;
      _billingAlerts =
          prefs.getBool(_notificationPrefsKeyBillingAlerts) ?? false;
    });
  }

  Future<void> _savePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationPrefsKeyVisitReminders, _visitReminders);
    await prefs.setBool(_notificationPrefsKeyStaffAlerts, _staffAlerts);
    await prefs.setBool(_notificationPrefsKeyBillingAlerts, _billingAlerts);
  }

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Text(
            'Notifications',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(6),
          Text(
            'These preferences are active for this session. Persistent notification delivery can be added with push setup later.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 13),
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
          ),
          const Gap(12),
          SwitchListTile.adaptive(
            value: _visitReminders,
            onChanged: (value) => setState(() {
              _visitReminders = value;
              _savePreferences();
            }),
            title: const Text('Visit reminders'),
            secondary: const Icon(Icons.event_available_outlined),
          ),
          SwitchListTile.adaptive(
            value: _staffAlerts,
            onChanged: (value) => setState(() {
              _staffAlerts = value;
              _savePreferences();
            }),
            title: const Text('Staff availability alerts'),
            secondary: const Icon(Icons.badge_outlined),
          ),
          SwitchListTile.adaptive(
            value: _billingAlerts,
            onChanged: (value) => setState(() {
              _billingAlerts = value;
              _savePreferences();
            }),
            title: const Text('Billing draft alerts'),
            secondary: const Icon(Icons.receipt_long_outlined),
          ),
        ],
      ),
    );
  }
}

class _SupportActionButton extends StatelessWidget {
  const _SupportActionButton({
    required this.icon,
    required this.label,
    required this.uri,
  });

  final IconData icon;
  final String label;
  final Uri uri;

  Future<void> _open(BuildContext context) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // SnackBar below gives a consistent fallback.
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Unable to open $label.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: () => _open(context),
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.primary,
          side: BorderSide(color: AppTheme.primaryBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isSaving = false;
  bool _hideCurrentPassword = true;
  bool _hideNewPassword = true;
  bool _hideConfirmPassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _requiredPasswordValidator(String? value) {
    if (value == null || value.isEmpty) return 'Password is required.';
    return null;
  }

  String? _newPasswordValidator(String? value) {
    if (value == null || value.isEmpty) return 'New password is required.';
    if (value.length < 6) return 'Use at least 6 characters.';
    if (value == _currentPasswordController.text) {
      return 'New password must be different.';
    }
    return null;
  }

  String? _confirmPasswordValidator(String? value) {
    if (value == null || value.isEmpty) return 'Confirm your new password.';
    if (value != _newPasswordController.text) return 'Passwords do not match.';
    return null;
  }

  String _friendlyPasswordError(FirebaseAuthException error) {
    switch (error.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Current password is incorrect.';
      case 'requires-recent-login':
        return 'Please sign out, sign in again, and try changing the password.';
      case 'weak-password':
        return 'The new password is too weak.';
      case 'user-mismatch':
      case 'user-not-found':
        return 'Could not verify the signed-in account.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      default:
        return error.message ?? 'Could not update password. Please try again.';
    }
  }

  Future<void> _changePassword() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email;

    if (user == null || email == null || email.trim().isEmpty) {
      setState(() {
        _errorMessage = 'No signed-in email account was found.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final credential = EmailAuthProvider.credential(
        email: email,
        password: _currentPasswordController.text,
      );
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(_newPasswordController.text);

      if (mounted) Navigator.pop(context, true);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _friendlyPasswordError(error);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not update password. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  InputDecoration _passwordDecoration({
    required String label,
    required IconData icon,
    required bool hidden,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: IconButton(
        onPressed: onToggle,
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.divider,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const Gap(20),
                  Text(
                    'Change Password',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(6),
                  Text(
                    'Enter your current password to set a new one.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Gap(20),
                  TextFormField(
                    controller: _currentPasswordController,
                    obscureText: _hideCurrentPassword,
                    textInputAction: TextInputAction.next,
                    validator: _requiredPasswordValidator,
                    decoration: _passwordDecoration(
                      label: 'Current Password',
                      icon: Icons.lock_outline_rounded,
                      hidden: _hideCurrentPassword,
                      onToggle: () {
                        setState(() {
                          _hideCurrentPassword = !_hideCurrentPassword;
                        });
                      },
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _newPasswordController,
                    obscureText: _hideNewPassword,
                    textInputAction: TextInputAction.next,
                    validator: _newPasswordValidator,
                    decoration: _passwordDecoration(
                      label: 'New Password',
                      icon: Icons.lock_reset_rounded,
                      hidden: _hideNewPassword,
                      onToggle: () {
                        setState(() {
                          _hideNewPassword = !_hideNewPassword;
                        });
                      },
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _hideConfirmPassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) =>
                        _isSaving ? null : _changePassword(),
                    validator: _confirmPasswordValidator,
                    decoration: _passwordDecoration(
                      label: 'Confirm New Password',
                      icon: Icons.verified_user_outlined,
                      hidden: _hideConfirmPassword,
                      onToggle: () {
                        setState(() {
                          _hideConfirmPassword = !_hideConfirmPassword;
                        });
                      },
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const Gap(12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.error.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 12),
                          fontWeight: FontWeight.w600,
                          color: AppTheme.error,
                        ),
                      ),
                    ),
                  ],
                  const Gap(20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _changePassword,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Update Password',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: Responsive.fontSize(context, 15),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Staff Screen ────────────────────────────────────────────────────────────

class _StaffScreen extends StatefulWidget {
  const _StaffScreen({
    required this.staff,
    required this.onSaveStaff,
    required this.onDeleteStaff,
  });

  final List<StaffMember> staff;
  final Future<void> Function(StaffMember member) onSaveStaff;
  final Future<void> Function(StaffMember member) onDeleteStaff;

  @override
  State<_StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<_StaffScreen> {
  late final List<StaffMember> _staff;

  @override
  void initState() {
    super.initState();
    _staff = List<StaffMember>.of(widget.staff);
  }

  Future<void> _openStaffSheet([StaffMember? member]) async {
    final result = await showModalBottomSheet<_StaffSheetResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddStaffSheet(member: member),
    );

    if (result == null || !mounted) return;

    if (result.delete) {
      final deletedMember = result.member;
      if (deletedMember == null) return;
      setState(() {
        _staff.removeWhere((item) => item.id == deletedMember.id);
      });
      await widget.onDeleteStaff(deletedMember);
    } else {
      final savedMember = result.member;
      if (savedMember == null) return;
      setState(() {
        final index = _staff.indexWhere((item) => item.id == savedMember.id);
        if (index == -1) {
          _staff.add(savedMember);
        } else {
          _staff[index] = savedMember;
        }
        _staff.sort((a, b) => a.name.compareTo(b.name));
      });
      await widget.onSaveStaff(savedMember);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
              child: Row(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(Icons.arrow_back_rounded,
                            color: AppTheme.textPrimary),
                      ),
                    ),
                  ),
                  const Gap(6),
                  Text(
                    'Staff',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Material(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => _openStaffSheet(),
                      borderRadius: BorderRadius.circular(12),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(Icons.add_rounded,
                            color: Colors.white, size: 22),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'TEAM MEMBERS (${_staff.length})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 11),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
            const Gap(12),
            Expanded(
              child: _staff.isEmpty
                  ? Center(
                      child: Text(
                        'No staff members yet. Tap + to add one.',
                        style: GoogleFonts.plusJakartaSans(
                          color: AppTheme.textMuted,
                          fontSize: Responsive.fontSize(context, 14),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      itemCount: _staff.length,
                      separatorBuilder: (_, __) => const Gap(12),
                      itemBuilder: (context, index) {
                        final member = _staff[index];
                        return _StaffCard(
                          member: member,
                          onTap: () => _openStaffSheet(member),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffCard extends StatelessWidget {
  const _StaffCard({
    required this.member,
    required this.onTap,
  });

  final StaffMember member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDoctor = member.isDoctor;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.divider),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color:
                      isDoctor ? AppTheme.primaryLight : AppTheme.accentLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isDoctor
                      ? Icons.medical_services_outlined
                      : Icons.badge_outlined,
                  color: isDoctor ? AppTheme.primary : AppTheme.accent,
                  size: 20,
                ),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 15),
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const Gap(3),
                    Text(
                      '${member.role}  |  ${member.phone}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 12),
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (member.specialization.isNotEmpty) ...[
                      const Gap(2),
                      Text(
                        member.specialization,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 12),
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 22, color: AppTheme.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _StaffSheetResult {
  const _StaffSheetResult.save(this.member) : delete = false;
  const _StaffSheetResult.delete(this.member) : delete = true;

  final StaffMember? member;
  final bool delete;
}

class _AddStaffSheet extends StatefulWidget {
  const _AddStaffSheet({this.member});

  final StaffMember? member;

  @override
  State<_AddStaffSheet> createState() => _AddStaffSheetState();
}

class _AddStaffSheetState extends State<_AddStaffSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _specializationController = TextEditingController();
  String _role = 'Doctor';
  List<int> _availableWeekdays = List<int>.of(_defaultAvailableWeekdays);
  int _availableStartMinutes = _defaultAvailabilityStartMinutes;
  int _availableEndMinutes = _defaultAvailabilityEndMinutes;
  final List<UnavailablePeriod> _unavailablePeriods = [];

  static const List<String> _roles = [
    'Doctor',
    'Nurse',
    'Receptionist',
    'Assistant',
    'Hygienist',
    'Admin',
  ];

  static const Map<int, String> _weekdayLabels = {
    DateTime.monday: 'Mon',
    DateTime.tuesday: 'Tue',
    DateTime.wednesday: 'Wed',
    DateTime.thursday: 'Thu',
    DateTime.friday: 'Fri',
    DateTime.saturday: 'Sat',
    DateTime.sunday: 'Sun',
  };

  bool get _isEditing => widget.member != null;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    if (member == null) return;

    _nameController.text = member.name;
    _phoneController.text = member.phone;
    _specializationController.text = member.specialization;
    if (_roles.contains(member.role)) _role = member.role;
    _availableWeekdays = List<int>.of(member.availableWeekdays);
    _availableStartMinutes = member.availableStartMinutes;
    _availableEndMinutes = member.availableEndMinutes;
    if (!_availabilityStartTimeOptions.contains(_availableStartMinutes)) {
      _availableStartMinutes = _defaultAvailabilityStartMinutes;
    }
    if (!_availabilityEndTimeOptions.contains(_availableEndMinutes) ||
        _availableEndMinutes <= _availableStartMinutes) {
      _availableEndMinutes = _nextEndTimeAfter(_availableStartMinutes);
    }
    _unavailablePeriods.addAll(member.unavailablePeriods);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _specializationController.dispose();
    super.dispose();
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'This field is required';
    }
    return null;
  }

  void _saveStaff() {
    if (!_formKey.currentState!.validate()) return;

    if (_role == 'Doctor' && _availableEndMinutes <= _availableStartMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End time must be after start time.')),
      );
      return;
    }

    final existing = widget.member;
    final member = StaffMember(
      id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameController.text.trim(),
      role: _role,
      phone: _phoneController.text.trim(),
      specialization: _specializationController.text.trim(),
      availableWeekdays: _role == 'Doctor'
          ? List<int>.unmodifiable(_availableWeekdays)
          : List<int>.of(_defaultAvailableWeekdays),
      availableStartMinutes: _role == 'Doctor'
          ? _availableStartMinutes
          : _defaultAvailabilityStartMinutes,
      availableEndMinutes: _role == 'Doctor'
          ? _availableEndMinutes
          : _defaultAvailabilityEndMinutes,
      unavailablePeriods: _role == 'Doctor'
          ? List<UnavailablePeriod>.unmodifiable(_unavailablePeriods)
          : const [],
    );

    Navigator.pop(context, _StaffSheetResult.save(member));
  }

  Future<void> _confirmDelete() async {
    final member = widget.member;
    if (member == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Staff',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Remove ${member.name} from the staff list?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: AppTheme.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(color: AppTheme.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Delete',
              style: GoogleFonts.plusJakartaSans(
                color: AppTheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.pop(context, _StaffSheetResult.delete(member));
    }
  }

  void _toggleWeekday(int day) {
    setState(() {
      if (_availableWeekdays.contains(day)) {
        if (_availableWeekdays.length == 1) return;
        _availableWeekdays.remove(day);
      } else {
        _availableWeekdays.add(day);
        _availableWeekdays.sort();
      }
    });
  }

  List<int> get _availabilityTimeOptions {
    final optionCount = ((_staffAvailabilityLatestMinutes -
                _staffAvailabilityEarliestMinutes) ~/
            _staffAvailabilityStepMinutes) +
        1;
    return List<int>.generate(
      optionCount,
      (index) =>
          _staffAvailabilityEarliestMinutes +
          index * _staffAvailabilityStepMinutes,
    );
  }

  List<int> get _availabilityStartTimeOptions {
    return _availabilityTimeOptions
        .where((minutes) => minutes < _staffAvailabilityLatestMinutes)
        .toList();
  }

  List<int> get _availabilityEndTimeOptions {
    return _availabilityTimeOptions
        .where((minutes) => minutes > _availableStartMinutes)
        .toList();
  }

  int _nextEndTimeAfter(int startMinutes) {
    for (final minutes in _availabilityTimeOptions) {
      if (minutes > startMinutes) return minutes;
    }
    return _staffAvailabilityLatestMinutes;
  }

  String _formatMinutes12Hour(int minutes) {
    final hour = minutes ~/ 60;
    final minute = minutes % 60;
    final suffix = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    return '$displayHour:${minute.toString().padLeft(2, '0')} $suffix';
  }

  String _formatUnavailablePeriod(
    BuildContext context,
    UnavailablePeriod period,
  ) {
    final localizations = MaterialLocalizations.of(context);
    final sameDate = _dateKey(period.startsAt) == _dateKey(period.endsAt);
    final startTime = TimeOfDay.fromDateTime(period.startsAt).format(context);
    final endTime = TimeOfDay.fromDateTime(period.endsAt).format(context);

    if (sameDate) {
      return '${localizations.formatMediumDate(period.startsAt)}, $startTime - $endTime';
    }

    return 'Daily, ${localizations.formatMediumDate(period.startsAt)} - ${localizations.formatMediumDate(period.endsAt)}, $startTime - $endTime';
  }

  Future<DateTime?> _pickUnavailablePoint({
    required DateTime initialDateTime,
    DateTime? firstDate,
  }) async {
    final now = DateTime.now();
    final earliest = firstDate ?? DateTime(now.year, now.month, now.day);
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDateTime.isBefore(earliest)
          ? earliest
          : DateTime(
              initialDateTime.year,
              initialDateTime.month,
              initialDateTime.day,
            ),
      firstDate: DateTime(earliest.year, earliest.month, earliest.day),
      lastDate: DateTime(now.year + 2),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );

    if (selectedDate == null || !mounted) return null;

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDateTime),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );

    if (selectedTime == null || !mounted) return null;

    return DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );
  }

  Future<void> _addUnavailablePeriod() async {
    final now = DateTime.now();
    final initialStart = DateTime(now.year, now.month, now.day, now.hour + 1);
    final startsAt = await _pickUnavailablePoint(initialDateTime: initialStart);
    if (startsAt == null || !mounted) return;

    final endsAt = await _pickUnavailablePoint(
      initialDateTime:
          startsAt.add(const Duration(minutes: _clinicSlotDurationMinutes)),
      firstDate: startsAt,
    );
    if (endsAt == null || !mounted) return;

    if (!endsAt.isAfter(startsAt)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End time must be after start time.')),
      );
      return;
    }

    setState(() {
      _unavailablePeriods.add(
        UnavailablePeriod(startsAt: startsAt, endsAt: endsAt),
      );
      _unavailablePeriods.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    });
  }

  void _removeUnavailablePeriod(UnavailablePeriod period) {
    setState(() => _unavailablePeriods.remove(period));
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.92;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.divider,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const Gap(20),
                  Text(
                    _isEditing ? 'Edit Staff' : 'Add Staff',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(6),
                  Text(
                    'Doctors added here appear on the Schedule screen.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Gap(20),
                  TextFormField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    validator: _requiredValidator,
                    decoration: const InputDecoration(
                      labelText: 'Full Name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const Gap(12),
                  SearchableDropdown<String>(
                    value: _role,
                    items: _roles.map((role) {
                      return DropdownMenuItem(
                        value: role,
                        child: Text(role),
                      );
                    }).toList(),
                    hintText: 'Select role',
                    searchHintText: 'Search role',
                    onChanged: (role) {
                      if (role != null) setState(() => _role = role);
                    },
                    decoration: const InputDecoration(
                      labelText: 'Role',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    validator: _requiredValidator,
                    decoration: const InputDecoration(
                      labelText: 'Phone Number',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _specializationController,
                    textInputAction: TextInputAction.done,
                    validator: _role == 'Doctor' ? _requiredValidator : null,
                    onFieldSubmitted: (_) => _saveStaff(),
                    decoration: InputDecoration(
                      labelText: 'Specialization',
                      hintText:
                          _role == 'Doctor' ? 'Orthodontist, Endodontist' : '',
                      prefixIcon:
                          const Icon(Icons.medical_information_outlined),
                    ),
                  ),
                  if (_role == 'Doctor') ...[
                    const Gap(20),
                    const _SectionLabel(title: 'Doctor Availability'),
                    const Gap(10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _weekdayLabels.entries.map((entry) {
                        final selected = _availableWeekdays.contains(entry.key);
                        return FilterChip(
                          label: Text(entry.value),
                          selected: selected,
                          onSelected: (_) => _toggleWeekday(entry.key),
                          selectedColor: AppTheme.primaryLight,
                          checkmarkColor: AppTheme.primary,
                          side: BorderSide(
                            color: selected
                                ? AppTheme.primaryBorder
                                : AppTheme.divider,
                          ),
                          labelStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppTheme.primary
                                : AppTheme.textSecondary,
                          ),
                        );
                      }).toList(),
                    ),
                    const Gap(12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SearchableDropdown<int>(
                            value: _availableStartMinutes,
                            items: _availabilityStartTimeOptions.map((minutes) {
                              return DropdownMenuItem(
                                value: minutes,
                                child: Text(_formatMinutes12Hour(minutes)),
                              );
                            }).toList(),
                            hintText: 'Select start time',
                            searchHintText: 'Search start time',
                            onChanged: (minutes) {
                              if (minutes == null) return;
                              setState(() {
                                _availableStartMinutes = minutes;
                                if (_availableEndMinutes <= minutes) {
                                  _availableEndMinutes =
                                      _nextEndTimeAfter(minutes);
                                }
                              });
                            },
                            decoration: const InputDecoration(
                              labelText: 'Starts',
                              prefixIcon: Icon(Icons.schedule_rounded),
                            ),
                          ),
                        ),
                        const Gap(12),
                        Expanded(
                          child: SearchableDropdown<int>(
                            key: ValueKey(_availableStartMinutes),
                            value: _availableEndMinutes,
                            items: _availabilityEndTimeOptions.map((minutes) {
                              return DropdownMenuItem(
                                value: minutes,
                                child: Text(_formatMinutes12Hour(minutes)),
                              );
                            }).toList(),
                            hintText: 'Select end time',
                            searchHintText: 'Search end time',
                            onChanged: (minutes) {
                              if (minutes != null) {
                                setState(() => _availableEndMinutes = minutes);
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: 'Ends',
                              prefixIcon: Icon(Icons.update_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Gap(18),
                    Row(
                      children: [
                        const Expanded(
                          child: _SectionLabel(title: 'Unavailable Duration'),
                        ),
                        TextButton.icon(
                          onPressed: _addUnavailablePeriod,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(
                            'Add',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                    if (_unavailablePeriods.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F7FB),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.divider),
                        ),
                        child: Text(
                          'No unavailable duration added.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: Responsive.fontSize(context, 13),
                            color: AppTheme.textMuted,
                          ),
                        ),
                      )
                    else
                      Column(
                        children: _unavailablePeriods.map((period) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.errorLight,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppTheme.error.withValues(alpha: 0.22),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.event_busy_rounded,
                                      size: 18, color: AppTheme.error),
                                  const Gap(10),
                                  Expanded(
                                    child: Text(
                                      _formatUnavailablePeriod(
                                        context,
                                        period,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize:
                                            Responsive.fontSize(context, 12),
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () =>
                                        _removeUnavailablePeriod(period),
                                    icon: const Icon(Icons.close_rounded),
                                    color: AppTheme.error,
                                    tooltip: 'Remove',
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                  ],
                  const Gap(20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _saveStaff,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        _isEditing ? 'Update Staff' : 'Save Staff',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 15),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  if (_isEditing) ...[
                    const Gap(10),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _confirmDelete,
                        icon:
                            const Icon(Icons.delete_outline_rounded, size: 18),
                        label: Text(
                          'Delete Staff',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: Responsive.fontSize(context, 14),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.error,
                          side: BorderSide(
                            color: AppTheme.error.withValues(alpha: 0.35),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Menu Section ─────────────────────────────────────────────────────────────

class _MenuSection extends StatelessWidget {
  const _MenuSection({required this.title, required this.items});
  final String title;
  final List<_MenuItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppTheme.textMuted,
            letterSpacing: 0.8,
          ),
        ),
        const Gap(8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.divider),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: items.asMap().entries.map((entry) {
              final isLast = entry.key == items.length - 1;
              return Column(
                children: [
                  entry.value,
                  if (!isLast)
                    Divider(height: 1, color: AppTheme.divider, indent: 52),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// ─── Menu Item ────────────────────────────────────────────────────────────────

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: AppTheme.primary),
              ),
              const Gap(12),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 14),
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: AppTheme.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Patient Card ─────────────────────────────────────────────────────────────

class _PatientCard extends StatelessWidget {
  const _PatientCard({
    required this.patient,
    required this.index,
    required this.onCall,
    required this.onOpen,
    required this.onOpenConsultForm,
    required this.onScheduleFollowUp,
  });

  final Patient patient;
  final int index;
  final VoidCallback onCall;
  final VoidCallback onOpen;
  final VoidCallback onOpenConsultForm;
  final VoidCallback onScheduleFollowUp;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.divider),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: AppTheme.divider,
                          backgroundImage: patient.avatarUrl != null &&
                                  patient.avatarUrl!.isNotEmpty
                              ? Image.network(
                                  patient.avatarUrl!,
                                  cacheHeight: 104,
                                  cacheWidth: 104,
                                  filterQuality: FilterQuality.medium,
                                ).image
                              : null,
                          child: (patient.avatarUrl == null ||
                                  patient.avatarUrl!.isEmpty)
                              ? Text(
                                  patient.name.trim().isEmpty
                                      ? '?'
                                      : patient.name.trim()[0].toUpperCase(),
                                  style: GoogleFonts.plusJakartaSans(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 18,
                                    color: AppTheme.textPrimary,
                                  ),
                                )
                              : null,
                        ),
                        Positioned(
                          bottom: 2,
                          right: 2,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: patient.isOnline
                                  ? const Color(0xFF22C55E)
                                  : const Color(0xFFF59E0B),
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: Colors.white, width: 1.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Gap(12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            patient.name,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 15),
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const Gap(3),
                          Text(
                            '${patient.age}Y • ${patient.gender}  |  ${patient.patientId}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 12),
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (patient.isLinked) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEFDF4),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color:
                                const Color(0xFF22C55E).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.link_rounded,
                                size: 12, color: Color(0xFF16A34A)),
                            const Gap(3),
                            Text(
                              'LINKED',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF16A34A),
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const Gap(12),
                Divider(color: AppTheme.divider, height: 1),
                const Gap(12),
                if (patient.treatments.isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: patient.treatments.take(3).map((t) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryLight,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppTheme.primaryBorder),
                          ),
                          child: Text(
                            t,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const Gap(12),
                  Divider(color: AppTheme.divider, height: 1),
                  const Gap(12),
                ],
                if (patient.finalizedTreatmentAmount > 0 ||
                    patient.billingRecords.isNotEmpty) ...[
                  Row(
                    children: [
                      Expanded(
                        child: _MiniAmountBlock(
                          label: 'FINALIZED',
                          value:
                              _formatCurrency(patient.finalizedTreatmentAmount),
                        ),
                      ),
                      Expanded(
                        child: _MiniAmountBlock(
                          label: 'PAID',
                          value: _formatCurrency(patient.amountPaid),
                        ),
                      ),
                      Expanded(
                        child: _MiniAmountBlock(
                          label: 'PENDING',
                          value: _formatCurrency(patient.amountPending),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                  Divider(color: AppTheme.divider, height: 1),
                  const Gap(12),
                ],
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.calendar_today_rounded,
                          size: 15, color: AppTheme.primary),
                    ),
                    const Gap(10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NEXT VISIT',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 10),
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textMuted,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const Gap(1),
                          Text(
                            patient.nextVisit.trim().isEmpty
                                ? 'Not scheduled'
                                : patient.nextVisit,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 13),
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _PatientIconAction(
                      icon: Icons.phone_outlined,
                      onTap: onCall,
                    ),
                    _PatientIconAction(
                      icon: Icons.event_available_outlined,
                      onTap: onScheduleFollowUp,
                    ),
                    _PatientIconAction(
                      icon: Icons.picture_as_pdf_outlined,
                      onTap: onOpenConsultForm,
                    ),
                    Icon(Icons.chevron_right_rounded,
                        size: 22, color: AppTheme.textSecondary),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PatientIconAction extends StatelessWidget {
  const _PatientIconAction({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 20, color: AppTheme.textSecondary),
    );
  }
}

// ─── Bottom Nav ───────────────────────────────────────────────────────────────

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.currentIndex, required this.onTap});
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.people_alt_rounded, Icons.people_alt_outlined, 'Patients'),
      (Icons.calendar_month_rounded, Icons.calendar_month_outlined, 'Schedule'),
      (
        Icons.medical_services_rounded,
        Icons.medical_services_outlined,
        'Clinical'
      ),
      (Icons.credit_card_rounded, Icons.credit_card_outlined, 'Billing'),
      (Icons.person_rounded, Icons.person_outline_rounded, 'Me'),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.divider)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: List.generate(items.length, (i) {
              final selected = i == currentIndex;
              final item = items[i];
              return Expanded(
                child: GestureDetector(
                  onTap: () => onTap(i),
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        selected ? item.$1 : item.$2,
                        size: 22,
                        color: selected ? AppTheme.primary : AppTheme.textMuted,
                      ),
                      const Gap(3),
                      Text(
                        item.$3,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                          color:
                              selected ? AppTheme.primary : AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _PatientsLoadingView extends StatelessWidget {
  const _PatientsLoadingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DentalLogo(
            size: 100,
            animated: true,
          )
              .animate(onPlay: (controller) => controller.repeat())
              .scale(
                begin: const Offset(0.96, 0.96),
                end: const Offset(1.04, 1.04),
                duration: 900.ms,
                curve: Curves.easeInOut,
              )
              .then()
              .scale(
                begin: const Offset(1.04, 1.04),
                end: const Offset(0.96, 0.96),
                duration: 900.ms,
                curve: Curves.easeInOut,
              ),
          const Gap(20),
          Text(
            'Loading patients...',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.primaryDark,
              letterSpacing: 0,
            ),
          ).animate().fadeIn(duration: 400.ms),
          const Gap(12),
          SizedBox(
            width: 80,
            child: LinearProgressIndicator(
              minHeight: 3,
              borderRadius: BorderRadius.circular(999),
              backgroundColor: AppTheme.primaryBorder,
              color: AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
