import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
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
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/clinic_logo.dart';
import '../models/app_config.dart';
import '../models/patient.dart';
import '../services/clinic_service.dart';
import 'clinic_settings_screen.dart';

part 'patients/patients_tab.dart';
part 'patients/schedule_tab.dart';
part 'patients/add_patient_sheet.dart';
part 'patients/clinical_tab.dart';
part 'patients/patient_detail.dart';
part 'patients/billing_tab.dart';
part 'patients/me_tab.dart';
part 'patients/staff_screen.dart';
part 'patients/shared_widgets.dart';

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
    if (!record.isCompleted && record.visitAt == visitAtIso) {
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

  return !record.isCompleted && record.visitAt == visitAtIso;
}

Future<Uint8List> _buildPatientConsultFormPdf(
  BuildContext context,
  Patient patient,
) async {
  final document = pw.Document();
  final generatedOn = MaterialLocalizations.of(context).formatFullDate(
    DateTime.now(),
  );
  final treatments = patient.treatments.isEmpty
      ? 'Not recorded'
      : patient.treatments.join(', ');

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
            child: pw.Text(
              value,
              style: const pw.TextStyle(fontSize: 10),
              softWrap: true,
            ),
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
            child: pw.Text(
              text,
              style: const pw.TextStyle(fontSize: 10),
              softWrap: true,
            ),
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
                  'Patient Consent PDF Form',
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
              infoRow('Treatments', treatments),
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
  static const String _patientsStorageKeyPrefix = 'patients_records_v1';
  static const String _staffStorageKeyPrefix = 'staff_records_v1';

  int _currentTab = 0;
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';

  bool _isLoadingPatients = true;

  final List<Patient> _patients = [];
  final List<StaffMember> _staff = [];
  List<Patient> _scheduledPatients = const [];
  List<String> _scheduleDoctorNames = const [];
  List<String> _scheduleDoctorSpecialties = const [];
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
      _scheduleDoctorNames = const [];
      _scheduleDoctorSpecialties = const [];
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
    unawaited(_refreshAppConfig());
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

  Future<void> _refreshAppConfig() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await ClinicService.loadAppConfig(userId: user.uid);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _loadPatients() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        _patients.clear();
        _rebuildPatientDerivedData();
        _isLoadingPatients = false;
      });
      return;
    }

    final localPatients = await _loadPatientsFromLocalCache(user.uid);
    if (!mounted) return;
    setState(() {
      _patients
        ..clear()
        ..addAll(localPatients);
      _rebuildPatientDerivedData();
      _isLoadingPatients = false;
    });

    try {
      final snapshot = await _patientsCollection(user.uid).get();
      final patients = <Patient>[];
      for (final doc in snapshot.docs) {
        final patient = Patient.fromJson({
          ...doc.data(),
          'id': doc.id,
        });
        if (patient.ownerUid.isNotEmpty && patient.ownerUid != user.uid) {
          unawaited(doc.reference.delete());
          continue;
        }
        patients.add(_withPatientOwner(patient, user));
      }
      patients.sort((a, b) => b.id.compareTo(a.id));

      if (!mounted) return;

      if (patients.isNotEmpty) {
        setState(() {
          _patients
            ..clear()
            ..addAll(patients);
          _rebuildPatientDerivedData();
          _isLoadingPatients = false;
        });
        await _savePatientsToLocalCache(user);
        return;
      }

      if (localPatients.isEmpty) {
        setState(() => _isLoadingPatients = false);
        return;
      }

      await _savePatients();
      if (!mounted) return;
      setState(() => _isLoadingPatients = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingPatients = false);
      return;
    }
  }

  Future<void> _savePatients() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await _savePatientsToLocalCache(user);

    final batch = FirebaseFirestore.instance.batch();
    final collection = _patientsCollection(user.uid);

    for (final patient in _patients) {
      final ownedPatient = _withPatientOwner(patient, user);
      batch.set(collection.doc(ownedPatient.id), ownedPatient.toJson());
    }

    await batch.commit();
  }

  Future<void> _savePatientWithFallbackMessage(Patient patient) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final ownedPatient = _withPatientOwner(patient, user);
      final index = _patients.indexWhere((item) => item.id == ownedPatient.id);
      if (index != -1) {
        _patients[index] = ownedPatient;
      }

      await _savePatientsToLocalCache(user);

      await _patientsCollection(user.uid)
          .doc(ownedPatient.id)
          .set(ownedPatient.toJson());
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

  String _patientsStorageKey(String uid) => '${_patientsStorageKeyPrefix}_$uid';

  Patient _withPatientOwner(Patient patient, User user) {
    return patient.copyWith(
      ownerUid: user.uid,
      ownerEmail: user.email ?? '',
    );
  }

  Future<List<Patient>> _loadPatientsFromLocalCache(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final rawPatients = prefs.getString(_patientsStorageKey(uid));
    if (rawPatients == null || rawPatients.isEmpty) return [];

    try {
      final decoded = jsonDecode(rawPatients) as List<dynamic>;
      return decoded
          .map((item) => Patient.fromJson(item as Map<String, dynamic>))
          .where((patient) => patient.id.isNotEmpty)
          .where(
              (patient) => patient.ownerUid.isEmpty || patient.ownerUid == uid)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePatientsToLocalCache(User user) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      _patients
          .map((patient) => _withPatientOwner(patient, user).toJson())
          .toList(),
    );
    await prefs.setString(_patientsStorageKey(user.uid), encoded);
  }

  Future<void> _loadStaff() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (!mounted) return;
      setState(() {
        _staff.clear();
        _rebuildStaffDerivedData();
      });
      return;
    }

    final localStaff = await _loadStaffFromLocalCache(user.uid);
    if (!mounted) return;
    setState(() {
      _staff
        ..clear()
        ..addAll(localStaff);
      _rebuildStaffDerivedData();
    });

    try {
      final snapshot = await _staffCollection(user.uid).get();
      final staff = <StaffMember>[];
      for (final doc in snapshot.docs) {
        final member = StaffMember.fromJson({
          ...doc.data(),
          'id': doc.id,
        });
        if (member.ownerUid.isNotEmpty && member.ownerUid != user.uid) {
          unawaited(doc.reference.delete());
          continue;
        }
        staff.add(_withStaffOwner(member, user));
      }
      staff.sort((a, b) => a.name.compareTo(b.name));

      if (!mounted) return;

      if (staff.isNotEmpty) {
        setState(() {
          _staff
            ..clear()
            ..addAll(staff);
          _rebuildStaffDerivedData();
        });
        await _saveStaffToLocalCache(user);
        return;
      }

      if (localStaff.isEmpty) {
        return;
      }

      await _saveStaff();
    } catch (_) {
      return;
    }
  }

  Future<void> _saveStaff() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await _saveStaffToLocalCache(user);

    final batch = FirebaseFirestore.instance.batch();
    final collection = _staffCollection(user.uid);

    for (final member in _staff) {
      final ownedMember = _withStaffOwner(member, user);
      batch.set(collection.doc(ownedMember.id), ownedMember.toJson());
    }

    await batch.commit();
  }

  Future<void> _saveStaffMemberWithFallbackMessage(StaffMember member) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final ownedMember = _withStaffOwner(member, user);
      final index = _staff.indexWhere((item) => item.id == ownedMember.id);
      if (index != -1) {
        _staff[index] = ownedMember;
      }

      await _saveStaffToLocalCache(user);

      await _staffCollection(user.uid)
          .doc(ownedMember.id)
          .set(ownedMember.toJson());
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

  String _staffStorageKey(String uid) => '${_staffStorageKeyPrefix}_$uid';

  StaffMember _withStaffOwner(StaffMember member, User user) {
    return member.copyWith(
      ownerUid: user.uid,
      ownerEmail: user.email ?? '',
    );
  }

  Future<List<StaffMember>> _loadStaffFromLocalCache(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final rawStaff = prefs.getString(_staffStorageKey(uid));
    if (rawStaff == null || rawStaff.isEmpty) return [];

    try {
      final decoded = jsonDecode(rawStaff) as List<dynamic>;
      return decoded
          .map((item) => StaffMember.fromJson(item as Map<String, dynamic>))
          .where((member) => member.id.isNotEmpty)
          .where((member) => member.ownerUid.isEmpty || member.ownerUid == uid)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveStaffToLocalCache(User user) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      _staff.map((member) => _withStaffOwner(member, user).toJson()).toList(),
    );
    await prefs.setString(_staffStorageKey(user.uid), encoded);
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
            Gap(Responsive.size(context, 20)),
            Text(
              'Import App Data',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 20),
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            Gap(Responsive.size(context, 8)),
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
            Gap(Responsive.size(context, 16)),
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
                  padding:
                      EdgeInsets.only(bottom: Responsive.size(context, 10)),
                  child: SizedBox(
                    width: double.infinity,
                    height: Responsive.size(context, 52),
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
            Gap(Responsive.size(context, 12)),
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

  Future<void> _clearCurrentAccountData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Clear this account data?',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'This removes patients, staff, and consent forms only from ${user.email ?? 'this signed-in account'}. Other accounts are not changed.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: AppTheme.textSecondary,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Clear Data',
              style: GoogleFonts.plusJakartaSans(
                color: AppTheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _deleteCollection(_patientsCollection(user.uid));
      await _deleteCollection(_staffCollection(user.uid));
      await _deleteCollection(
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('consent_forms'),
      );
      await _deleteCollection(
        FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('clinic_config'),
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_patientsStorageKey(user.uid));
      await prefs.remove(_staffStorageKey(user.uid));
      await prefs.remove('clinic_config_${user.uid}');
      await prefs.remove('app_config_${user.uid}');

      if (!mounted) return;
      setState(() {
        _patients.clear();
        _staff.clear();
        _rebuildPatientDerivedData();
        _rebuildStaffDerivedData();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Data cleared for ${user.email ?? 'this account'}.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not clear account data: $error')),
      );
    }
  }

  Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    final snapshot = await collection.get();
    if (snapshot.docs.isEmpty) return;

    var batch = FirebaseFirestore.instance.batch();
    var operations = 0;

    for (final doc in snapshot.docs) {
      batch.delete(doc.reference);
      operations++;
      if (operations == 450) {
        await batch.commit();
        batch = FirebaseFirestore.instance.batch();
        operations = 0;
      }
    }

    if (operations > 0) {
      await batch.commit();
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
          onScheduleFollowUp: (patient) {
            final hasScheduledFollowUp = patient.visitDateTime != null;
            if (!hasScheduledFollowUp) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('No scheduled follow-up for this patient.')),
              );
              return Future.value(null);
            }
            return _openScheduleVisitSheet(
              _ScheduleVisitRequest(patient: patient),
            );
          },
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
          patients: _patients,
          onLogout: _handleLogout,
          onBackupData: _backupAppDataToLocalDevice,
          onImportData: _importAppDataFromLocalDevice,
          onClearAccountData: _clearCurrentAccountData,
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
          onScheduleFollowUp: (patient) {
            final hasScheduledFollowUp = patient.visitDateTime != null;
            if (!hasScheduledFollowUp) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('No scheduled follow-up for this patient.')),
              );
              return Future.value(null);
            }
            return _openScheduleVisitSheet(
              _ScheduleVisitRequest(patient: patient),
            );
          },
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

    final completedAt = DateTime.now().toIso8601String();
    final updatedBillingRecords = existing
        ? patient.billingRecords.map((record) {
            if (record.id != recordId || record.isCompleted) return record;
            return record.copyWith(completedAt: completedAt);
          }).toList()
        : amount <= 0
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
                  completedAt: completedAt,
                ),
              ]);

    final updatedPatient = patient.copyWith(
      clearNextVisitAt: true,
      clearNextVisitId: true,
      nextVisitAmount: 0,
      billingRecords: updatedBillingRecords,
      timelineEntries: List.unmodifiable([
        ...patient.timelineEntries.where((entry) => entry.id != recordId),
        TreatmentTimelineEntry(
          id: recordId,
          date: visitAt.toIso8601String(),
          title: 'Completed visit',
          notes: patient.estimateNotes,
          amount: amount,
          followUpReason: patient.nextVisit,
        ),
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
        name: '${patient.patientId}-consent-form.pdf',
        onLayout: (_) async => pdfBytes,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open consent PDF form.')),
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
          onScheduleFollowUp: (selectedPatient) {
            final hasScheduledFollowUp = selectedPatient.visitDateTime != null;
            if (!hasScheduledFollowUp) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('No scheduled follow-up for this patient.')),
              );
              return Future.value(null);
            }
            return _openScheduleVisitSheet(
              _ScheduleVisitRequest(patient: selectedPatient),
            );
          },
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

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await _saveStaffToLocalCache(user);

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
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: _buildBody(),
          ),
        ),
      ),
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
