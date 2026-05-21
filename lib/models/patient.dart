import 'package:flutter/material.dart';

// ─── Helper Functions ────────────────────────────────────────────────────────

int? _intFromJson(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

int? _availabilityMinutesFromJson(dynamic value) {
  final minutes = _intFromJson(value);
  if (minutes == null) return null;
  if (minutes < _staffAvailabilityEarliestMinutes ||
      minutes > _staffAvailabilityLatestMinutes) {
    return null;
  }
  return minutes;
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

int _minutesFromTime(TimeOfDay time) => time.hour * 60 + time.minute;

// ─── Constants ──────────────────────────────────────────────────────────────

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
const int _clinicSlotDurationMinutes = 60;

// ─── Patient Model ───────────────────────────────────────────────────────────

class Patient {
  const Patient({
    required this.id,
    required this.name,
    required this.age,
    required this.gender,
    required this.patientId,
    required this.nextVisit,
    required this.phone,
    this.nextVisitAt,
    this.nextVisitId = '',
    this.assignedDoctor = '',
    this.diagnoses = const [],
    this.treatments = const [],
    this.currentMedications = '',
    this.socialHistory = '',
    this.finalizedTreatmentAmount = 0,
    this.treatmentCompletedAt = '',
    this.nextVisitAmount = 0,
    this.billingRecords = const [],
    this.timelineEntries = const [],
    this.toothRecords = const [],
    this.caseMedia = const [],
    this.prescriptions = const [],
    this.estimateNotes = '',
    this.consentForms = const [],
    this.consentSignature = '',
    this.isLinked = false,
    this.isOnline = false,
    this.avatarUrl,
    this.recurringAppointments = const [],
    this.waitlistEntries = const [],
    this.remindersEnabled = true,
    this.ownerUid = '',
    this.ownerEmail = '',
  });

  final String id;
  final String name;
  final int age;
  final String gender;
  final String patientId;
  final String nextVisit;
  final String phone;
  final String? nextVisitAt;
  final String nextVisitId;
  final String assignedDoctor;
  final List<String> diagnoses;
  final List<String> treatments;
  final String currentMedications;
  final String socialHistory;
  final int finalizedTreatmentAmount;
  final String treatmentCompletedAt;
  final int nextVisitAmount;
  final List<BillingRecord> billingRecords;
  final List<TreatmentTimelineEntry> timelineEntries;
  final List<ToothRecord> toothRecords;
  final List<CaseMedia> caseMedia;
  final List<PrescriptionItem> prescriptions;
  final String estimateNotes;
  final List<String> consentForms;
  final String consentSignature;
  final bool isLinked;
  final bool isOnline;
  final String? avatarUrl;
  final List<RecurringAppointment> recurringAppointments;
  final List<WaitlistEntry> waitlistEntries;
  final bool remindersEnabled;
  final String ownerUid;
  final String ownerEmail;

  String get searchableText => '$name $patientId $assignedDoctor'.toLowerCase();

  DateTime? get visitDateTime {
    final value = nextVisitAt;
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  int get amountPaid {
    return billingRecords.fold<int>(
        0,
        (total, record) =>
            total + (record.paidAt.isNotEmpty ? record.amount : 0));
  }

  int get amountPending {
    final pending = finalizedTreatmentAmount - amountPaid;
    return pending < 0 ? 0 : pending;
  }

  int get unpaidInvoiceAmount {
    return billingRecords.fold<int>(
      0,
      (total, record) => total + (record.paidAt.isEmpty ? record.amount : 0),
    );
  }

  factory Patient.fromJson(Map<String, dynamic> json) {
    return Patient(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      age: _intFromJson(json['age']) ?? 0,
      gender: json['gender'] as String? ?? '',
      patientId: json['patientId'] as String? ?? '',
      nextVisit: json['nextVisit'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      nextVisitAt: json['nextVisitAt'] as String?,
      nextVisitId: json['nextVisitId'] as String? ?? '',
      assignedDoctor: json['assignedDoctor'] as String? ?? '',
      diagnoses: (json['diagnoses'] as List<dynamic>? ?? [])
          .map((item) => item.toString())
          .toList(),
      treatments: (json['treatments'] as List<dynamic>? ?? [])
          .map((item) => item.toString())
          .toList(),
      currentMedications: json['currentMedications'] as String? ?? '',
      socialHistory: json['socialHistory'] as String? ?? '',
      finalizedTreatmentAmount:
          _intFromJson(json['finalizedTreatmentAmount']) ?? 0,
      treatmentCompletedAt: json['treatmentCompletedAt'] as String? ?? '',
      nextVisitAmount: _intFromJson(json['nextVisitAmount']) ?? 0,
      billingRecords: (json['billingRecords'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(BillingRecord.fromJson)
          .where((record) => record.id.isNotEmpty)
          .toList(),
      timelineEntries: (json['timelineEntries'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(TreatmentTimelineEntry.fromJson)
          .where((entry) => entry.id.isNotEmpty)
          .toList(),
      toothRecords: (json['toothRecords'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ToothRecord.fromJson)
          .where((record) => record.toothNumber.isNotEmpty)
          .toList(),
      caseMedia: (json['caseMedia'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(CaseMedia.fromJson)
          .where((media) => media.url.isNotEmpty)
          .toList(),
      prescriptions: (json['prescriptions'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(PrescriptionItem.fromJson)
          .where((item) => item.medicine.isNotEmpty)
          .toList(),
      estimateNotes: json['estimateNotes'] as String? ?? '',
      consentForms: (json['consentForms'] as List<dynamic>? ?? [])
          .map((item) => item.toString())
          .toList(),
      consentSignature: json['consentSignature'] as String? ?? '',
      isLinked: json['isLinked'] as bool? ?? false,
      isOnline: json['isOnline'] as bool? ?? false,
      avatarUrl: json['avatarUrl'] as String?,
      recurringAppointments:
          (json['recurringAppointments'] as List<dynamic>? ?? [])
              .whereType<Map<String, dynamic>>()
              .map(RecurringAppointment.fromJson)
              .where((appointment) => appointment.id.isNotEmpty)
              .toList(),
      waitlistEntries: (json['waitlistEntries'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(WaitlistEntry.fromJson)
          .where((entry) => entry.id.isNotEmpty)
          .toList(),
      remindersEnabled: json['remindersEnabled'] as bool? ?? true,
      ownerUid: json['ownerUid'] as String? ?? '',
      ownerEmail: json['ownerEmail'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'age': age,
      'gender': gender,
      'patientId': patientId,
      'nextVisit': nextVisit,
      'phone': phone,
      'nextVisitAt': nextVisitAt,
      'nextVisitId': nextVisitId,
      'assignedDoctor': assignedDoctor,
      'diagnoses': diagnoses,
      'treatments': treatments,
      'currentMedications': currentMedications,
      'socialHistory': socialHistory,
      'finalizedTreatmentAmount': finalizedTreatmentAmount,
      'treatmentCompletedAt': treatmentCompletedAt,
      'nextVisitAmount': nextVisitAmount,
      'billingRecords':
          billingRecords.map((record) => record.toJson()).toList(),
      'timelineEntries':
          timelineEntries.map((entry) => entry.toJson()).toList(),
      'toothRecords': toothRecords.map((record) => record.toJson()).toList(),
      'caseMedia': caseMedia.map((media) => media.toJson()).toList(),
      'prescriptions': prescriptions.map((item) => item.toJson()).toList(),
      'estimateNotes': estimateNotes,
      'consentForms': consentForms,
      'consentSignature': consentSignature,
      'isLinked': isLinked,
      'isOnline': isOnline,
      'avatarUrl': avatarUrl,
      'recurringAppointments': recurringAppointments
          .map((appointment) => appointment.toJson())
          .toList(),
      'waitlistEntries':
          waitlistEntries.map((entry) => entry.toJson()).toList(),
      'remindersEnabled': remindersEnabled,
      'ownerUid': ownerUid,
      'ownerEmail': ownerEmail,
    };
  }

  Patient copyWith({
    String? id,
    String? name,
    int? age,
    String? gender,
    String? patientId,
    String? nextVisit,
    String? phone,
    String? nextVisitAt,
    String? nextVisitId,
    String? assignedDoctor,
    List<String>? diagnoses,
    List<String>? treatments,
    String? currentMedications,
    String? socialHistory,
    int? finalizedTreatmentAmount,
    String? treatmentCompletedAt,
    int? nextVisitAmount,
    List<BillingRecord>? billingRecords,
    List<TreatmentTimelineEntry>? timelineEntries,
    List<ToothRecord>? toothRecords,
    List<CaseMedia>? caseMedia,
    List<PrescriptionItem>? prescriptions,
    String? estimateNotes,
    List<String>? consentForms,
    String? consentSignature,
    bool? isLinked,
    bool? isOnline,
    String? avatarUrl,
    List<RecurringAppointment>? recurringAppointments,
    List<WaitlistEntry>? waitlistEntries,
    bool? remindersEnabled,
    String? ownerUid,
    String? ownerEmail,
    bool clearNextVisitAt = false,
    bool clearNextVisitId = false,
  }) {
    return Patient(
      id: id ?? this.id,
      name: name ?? this.name,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      patientId: patientId ?? this.patientId,
      nextVisit: nextVisit ?? this.nextVisit,
      phone: phone ?? this.phone,
      nextVisitAt: clearNextVisitAt ? null : nextVisitAt ?? this.nextVisitAt,
      nextVisitId: clearNextVisitId ? '' : nextVisitId ?? this.nextVisitId,
      assignedDoctor: assignedDoctor ?? this.assignedDoctor,
      diagnoses: diagnoses ?? this.diagnoses,
      treatments: treatments ?? this.treatments,
      currentMedications: currentMedications ?? this.currentMedications,
      socialHistory: socialHistory ?? this.socialHistory,
      finalizedTreatmentAmount:
          finalizedTreatmentAmount ?? this.finalizedTreatmentAmount,
      treatmentCompletedAt: treatmentCompletedAt ?? this.treatmentCompletedAt,
      nextVisitAmount: nextVisitAmount ?? this.nextVisitAmount,
      billingRecords: billingRecords ?? this.billingRecords,
      timelineEntries: timelineEntries ?? this.timelineEntries,
      toothRecords: toothRecords ?? this.toothRecords,
      caseMedia: caseMedia ?? this.caseMedia,
      prescriptions: prescriptions ?? this.prescriptions,
      estimateNotes: estimateNotes ?? this.estimateNotes,
      consentForms: consentForms ?? this.consentForms,
      consentSignature: consentSignature ?? this.consentSignature,
      isLinked: isLinked ?? this.isLinked,
      isOnline: isOnline ?? this.isOnline,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      recurringAppointments:
          recurringAppointments ?? this.recurringAppointments,
      waitlistEntries: waitlistEntries ?? this.waitlistEntries,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      ownerUid: ownerUid ?? this.ownerUid,
      ownerEmail: ownerEmail ?? this.ownerEmail,
    );
  }
}

// ─── Billing Record ──────────────────────────────────────────────────────────

class BillingRecord {
  const BillingRecord({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.visitAt,
    required this.paidAt,
    required this.doctorName,
    required this.amount,
    this.completedAt = '',
  });

  final String id;
  final String patientId;
  final String patientName;
  final String visitAt;
  final String paidAt;
  final String doctorName;
  final int amount;
  final String completedAt;

  bool get isPaid => paidAt.isNotEmpty;
  bool get isCompleted => completedAt.isNotEmpty;

  BillingRecord copyWith({
    String? id,
    String? patientId,
    String? patientName,
    String? visitAt,
    String? paidAt,
    String? doctorName,
    int? amount,
    String? completedAt,
  }) {
    return BillingRecord(
      id: id ?? this.id,
      patientId: patientId ?? this.patientId,
      patientName: patientName ?? this.patientName,
      visitAt: visitAt ?? this.visitAt,
      paidAt: paidAt ?? this.paidAt,
      doctorName: doctorName ?? this.doctorName,
      amount: amount ?? this.amount,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  factory BillingRecord.fromJson(Map<String, dynamic> json) {
    return BillingRecord(
      id: json['id'] as String? ?? '',
      patientId: json['patientId'] as String? ?? '',
      patientName: json['patientName'] as String? ?? '',
      visitAt: json['visitAt'] as String? ?? '',
      paidAt: json['paidAt'] as String? ?? '',
      doctorName: json['doctorName'] as String? ?? '',
      amount: _intFromJson(json['amount']) ?? 0,
      completedAt: json['completedAt'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'patientId': patientId,
      'patientName': patientName,
      'visitAt': visitAt,
      'paidAt': paidAt,
      'doctorName': doctorName,
      'amount': amount,
      'completedAt': completedAt,
    };
  }
}

// ─── Treatment Timeline Entry ────────────────────────────────────────────────

class TreatmentTimelineEntry {
  const TreatmentTimelineEntry({
    required this.id,
    required this.date,
    required this.title,
    required this.notes,
    required this.amount,
    required this.followUpReason,
  });

  final String id;
  final String date;
  final String title;
  final String notes;
  final int amount;
  final String followUpReason;

  factory TreatmentTimelineEntry.fromJson(Map<String, dynamic> json) {
    return TreatmentTimelineEntry(
      id: json['id'] as String? ?? '',
      date: json['date'] as String? ?? '',
      title: json['title'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      amount: _intFromJson(json['amount']) ?? 0,
      followUpReason: json['followUpReason'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date,
      'title': title,
      'notes': notes,
      'amount': amount,
      'followUpReason': followUpReason,
    };
  }
}

// ─── Tooth Record ────────────────────────────────────────────────────────────

class ToothRecord {
  const ToothRecord({
    required this.toothNumber,
    required this.status,
    required this.treatment,
  });

  final String toothNumber;
  final String status;
  final String treatment;

  factory ToothRecord.fromJson(Map<String, dynamic> json) {
    return ToothRecord(
      toothNumber: json['toothNumber'] as String? ?? '',
      status: json['status'] as String? ?? '',
      treatment: json['treatment'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'toothNumber': toothNumber,
      'status': status,
      'treatment': treatment,
    };
  }
}

// ─── Case Media ──────────────────────────────────────────────────────────────

class CaseMedia {
  const CaseMedia({
    required this.label,
    required this.url,
    required this.kind,
  });

  final String label;
  final String url;
  final String kind;

  factory CaseMedia.fromJson(Map<String, dynamic> json) {
    return CaseMedia(
      label: json['label'] as String? ?? '',
      url: json['url'] as String? ?? '',
      kind: json['kind'] as String? ?? 'Image',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'label': label,
      'url': url,
      'kind': kind,
    };
  }
}

// ─── Prescription Item ───────────────────────────────────────────────────────

class PrescriptionItem {
  const PrescriptionItem({
    required this.medicine,
    required this.dose,
    required this.instructions,
  });

  final String medicine;
  final String dose;
  final String instructions;

  factory PrescriptionItem.fromJson(Map<String, dynamic> json) {
    return PrescriptionItem(
      medicine: json['medicine'] as String? ?? '',
      dose: json['dose'] as String? ?? '',
      instructions: json['instructions'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'medicine': medicine,
      'dose': dose,
      'instructions': instructions,
    };
  }

  PrescriptionItem copyWith({
    String? medicine,
    String? dose,
    String? instructions,
  }) {
    return PrescriptionItem(
      medicine: medicine ?? this.medicine,
      dose: dose ?? this.dose,
      instructions: instructions ?? this.instructions,
    );
  }
}

// ─── Unavailable Period ──────────────────────────────────────────────────────

class UnavailablePeriod {
  const UnavailablePeriod({
    required this.startsAt,
    required this.endsAt,
  });

  final DateTime startsAt;
  final DateTime endsAt;

  bool overlaps(DateTime slotStart, DateTime slotEnd) {
    if (!endsAt.isAfter(startsAt)) return false;

    final periodStartDate = _dateOnly(startsAt);
    final periodEndDate = _dateOnly(endsAt);

    if (_dateKey(periodStartDate) != _dateKey(periodEndDate)) {
      final slotDate = _dateOnly(slotStart);
      if (slotDate.isBefore(periodStartDate) ||
          slotDate.isAfter(periodEndDate)) {
        return false;
      }

      final periodStartMinutes = startsAt.hour * 60 + startsAt.minute;
      final periodEndMinutes = endsAt.hour * 60 + endsAt.minute;
      final slotStartMinutes = slotStart.hour * 60 + slotStart.minute;
      final slotEndMinutes = slotEnd.hour * 60 + slotEnd.minute;

      if (periodStartMinutes == periodEndMinutes) return false;

      if (periodStartMinutes < periodEndMinutes) {
        return slotStartMinutes < periodEndMinutes &&
            slotEndMinutes > periodStartMinutes;
      }

      return slotStartMinutes < periodEndMinutes ||
          slotEndMinutes > periodStartMinutes;
    }

    return slotStart.isBefore(endsAt) && slotEnd.isAfter(startsAt);
  }

  factory UnavailablePeriod.fromJson(Map<String, dynamic> json) {
    final startsAt = DateTime.tryParse(json['startsAt'] as String? ?? '');
    final endsAt = DateTime.tryParse(json['endsAt'] as String? ?? '');

    return UnavailablePeriod(
      startsAt: startsAt ?? DateTime.now(),
      endsAt:
          endsAt ?? startsAt?.add(const Duration(hours: 1)) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'startsAt': startsAt.toIso8601String(),
      'endsAt': endsAt.toIso8601String(),
    };
  }
}

// ─── Staff Member ────────────────────────────────────────────────────────────

class StaffMember {
  const StaffMember({
    required this.id,
    required this.name,
    required this.role,
    required this.phone,
    required this.specialization,
    this.availableWeekdays = _defaultAvailableWeekdays,
    this.availableStartMinutes = _defaultAvailabilityStartMinutes,
    this.availableEndMinutes = _defaultAvailabilityEndMinutes,
    this.unavailablePeriods = const [],
    this.ownerUid = '',
    this.ownerEmail = '',
  });

  final String id;
  final String name;
  final String role;
  final String phone;
  final String specialization;
  final List<int> availableWeekdays;
  final int availableStartMinutes;
  final int availableEndMinutes;
  final List<UnavailablePeriod> unavailablePeriods;
  final String ownerUid;
  final String ownerEmail;

  bool get isDoctor => role.toLowerCase() == 'doctor';

  bool isAvailableFor(DateTime date, TimeOfDay slot) {
    if (!isDoctor) return false;
    final slotMinutes = _minutesFromTime(slot);
    final slotEndMinutes = slotMinutes + _clinicSlotDurationMinutes;
    final slotStart = _combineDateAndTime(date, slot);
    final slotEnd =
        slotStart.add(const Duration(minutes: _clinicSlotDurationMinutes));
    final blocked =
        unavailablePeriods.any((period) => period.overlaps(slotStart, slotEnd));

    return !blocked &&
        availableWeekdays.contains(date.weekday) &&
        slotMinutes >= availableStartMinutes &&
        slotEndMinutes <= availableEndMinutes;
  }

  factory StaffMember.fromJson(Map<String, dynamic> json) {
    var availableStartMinutes =
        _availabilityMinutesFromJson(json['availableStartMinutes']) ??
            _defaultAvailabilityStartMinutes;
    var availableEndMinutes =
        _availabilityMinutesFromJson(json['availableEndMinutes']) ??
            _defaultAvailabilityEndMinutes;

    if (availableEndMinutes <= availableStartMinutes) {
      availableStartMinutes = _defaultAvailabilityStartMinutes;
      availableEndMinutes = _defaultAvailabilityEndMinutes;
    }

    return StaffMember(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      role: json['role'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      specialization: json['specialization'] as String? ?? '',
      availableWeekdays: (json['availableWeekdays'] as List<dynamic>? ?? [])
          .map((item) => int.tryParse(item.toString()))
          .whereType<int>()
          .where((day) => day >= DateTime.monday && day <= DateTime.sunday)
          .toList()
          .ifEmpty(_defaultAvailableWeekdays),
      availableStartMinutes: availableStartMinutes,
      availableEndMinutes: availableEndMinutes,
      unavailablePeriods: (json['unavailablePeriods'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(UnavailablePeriod.fromJson)
          .where((period) => period.endsAt.isAfter(period.startsAt))
          .toList(),
      ownerUid: json['ownerUid'] as String? ?? '',
      ownerEmail: json['ownerEmail'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'role': role,
      'phone': phone,
      'specialization': specialization,
      'availableWeekdays': availableWeekdays,
      'availableStartMinutes': availableStartMinutes,
      'availableEndMinutes': availableEndMinutes,
      'unavailablePeriods':
          unavailablePeriods.map((period) => period.toJson()).toList(),
      'ownerUid': ownerUid,
      'ownerEmail': ownerEmail,
    };
  }

  StaffMember copyWith({
    String? id,
    String? name,
    String? role,
    String? phone,
    String? specialization,
    List<int>? availableWeekdays,
    int? availableStartMinutes,
    int? availableEndMinutes,
    List<UnavailablePeriod>? unavailablePeriods,
    String? ownerUid,
    String? ownerEmail,
  }) {
    return StaffMember(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      specialization: specialization ?? this.specialization,
      availableWeekdays: availableWeekdays ?? this.availableWeekdays,
      availableStartMinutes:
          availableStartMinutes ?? this.availableStartMinutes,
      availableEndMinutes: availableEndMinutes ?? this.availableEndMinutes,
      unavailablePeriods: unavailablePeriods ?? this.unavailablePeriods,
      ownerUid: ownerUid ?? this.ownerUid,
      ownerEmail: ownerEmail ?? this.ownerEmail,
    );
  }
}

extension _ListDefaults<T> on List<T> {
  List<T> ifEmpty(List<T> fallback) => isEmpty ? List<T>.of(fallback) : this;
}

// ─── Appointment Templates ───────────────────────────────────────────────────

class AppointmentTemplate {
  const AppointmentTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.durationMinutes,
    required this.defaultAmount,
    required this.category,
    required this.color,
  });

  final String id;
  final String name;
  final String description;
  final int durationMinutes;
  final int defaultAmount;
  final String category;
  final Color color;

  static const List<AppointmentTemplate> defaults = [
    AppointmentTemplate(
      id: 'consultation',
      name: 'Initial Consultation',
      description: 'First visit assessment and treatment planning',
      durationMinutes: 60,
      defaultAmount: 500,
      category: 'Consultation',
      color: Color(0xFF2196F3),
    ),
    AppointmentTemplate(
      id: 'follow-up',
      name: 'Follow-up Visit',
      description: 'Review progress and adjust the care plan',
      durationMinutes: 45,
      defaultAmount: 800,
      category: 'Follow-up',
      color: Color(0xFF4CAF50),
    ),
    AppointmentTemplate(
      id: 'procedure',
      name: 'Clinic Procedure',
      description: 'Planned in-clinic procedure or intervention',
      durationMinutes: 60,
      defaultAmount: 1500,
      category: 'Procedure',
      color: Color(0xFFFF9800),
    ),
    AppointmentTemplate(
      id: 'minor-surgery',
      name: 'Minor Procedure',
      description: 'Minor surgical or procedural appointment',
      durationMinutes: 45,
      defaultAmount: 1200,
      category: 'Procedure',
      color: Color(0xFFF44336),
    ),
    AppointmentTemplate(
      id: 'therapy',
      name: 'Therapy Session',
      description: 'Therapy, rehabilitation, or counseling session',
      durationMinutes: 90,
      defaultAmount: 3000,
      category: 'Therapy',
      color: Color(0xFF9C27B0),
    ),
    AppointmentTemplate(
      id: 'diagnostics',
      name: 'Diagnostic Review',
      description: 'Review reports, scans, labs, or clinical findings',
      durationMinutes: 120,
      defaultAmount: 2500,
      category: 'Diagnostics',
      color: Color(0xFF795548),
    ),
    AppointmentTemplate(
      id: 'screening',
      name: 'Preventive Screening',
      description: 'Routine screening and preventive care visit',
      durationMinutes: 60,
      defaultAmount: 2000,
      category: 'Preventive',
      color: Color(0xFFFFC107),
    ),
    AppointmentTemplate(
      id: 'specialist-consult',
      name: 'Specialist Consultation',
      description: 'Consultation with a specialist or visiting clinician',
      durationMinutes: 45,
      defaultAmount: 300,
      category: 'Consultation',
      color: Color(0xFF00BCD4),
    ),
  ];
}

// ─── Recurring Appointments ──────────────────────────────────────────────────

class RecurringAppointment {
  const RecurringAppointment({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.doctorName,
    required this.templateId,
    required this.startDate,
    required this.frequency,
    required this.interval,
    required this.endDate,
    required this.amount,
    required this.notes,
    this.generatedVisits = const [],
  });

  final String id;
  final String patientId;
  final String patientName;
  final String doctorName;
  final String templateId;
  final DateTime startDate;
  final RecurringFrequency frequency;
  final int interval;
  final DateTime? endDate;
  final int amount;
  final String notes;
  final List<String> generatedVisits; // IDs of generated visits

  bool get isActive => endDate == null || endDate!.isAfter(DateTime.now());

  DateTime? getNextOccurrence() {
    if (!isActive) return null;

    final now = DateTime.now();
    DateTime current = startDate;

    while (current.isBefore(now) || current.isAtSameMomentAs(now)) {
      current = _addInterval(current);
      if (endDate != null && current.isAfter(endDate!)) return null;
    }

    return current;
  }

  DateTime _addInterval(DateTime date) {
    switch (frequency) {
      case RecurringFrequency.daily:
        return date.add(Duration(days: interval));
      case RecurringFrequency.weekly:
        return date.add(Duration(days: interval * 7));
      case RecurringFrequency.monthly:
        return DateTime(date.year, date.month + interval, date.day);
      case RecurringFrequency.yearly:
        return DateTime(date.year + interval, date.month, date.day);
    }
  }

  factory RecurringAppointment.fromJson(Map<String, dynamic> json) {
    return RecurringAppointment(
      id: json['id'] as String? ?? '',
      patientId: json['patientId'] as String? ?? '',
      patientName: json['patientName'] as String? ?? '',
      doctorName: json['doctorName'] as String? ?? '',
      templateId: json['templateId'] as String? ?? '',
      startDate: DateTime.parse(json['startDate'] as String? ?? ''),
      frequency: RecurringFrequency.values[json['frequency'] as int? ?? 0],
      interval: json['interval'] as int? ?? 1,
      endDate: json['endDate'] != null ? DateTime.parse(json['endDate']) : null,
      amount: json['amount'] as int? ?? 0,
      notes: json['notes'] as String? ?? '',
      generatedVisits: (json['generatedVisits'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'patientId': patientId,
      'patientName': patientName,
      'doctorName': doctorName,
      'templateId': templateId,
      'startDate': startDate.toIso8601String(),
      'frequency': frequency.index,
      'interval': interval,
      'endDate': endDate?.toIso8601String(),
      'amount': amount,
      'notes': notes,
      'generatedVisits': generatedVisits,
    };
  }
}

enum RecurringFrequency {
  daily('Daily'),
  weekly('Weekly'),
  monthly('Monthly'),
  yearly('Yearly');

  const RecurringFrequency(this.displayName);
  final String displayName;
}

// ─── Waitlist Management ─────────────────────────────────────────────────────

class WaitlistEntry {
  const WaitlistEntry({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.doctorName,
    required this.preferredDate,
    required this.preferredSlot,
    required this.templateId,
    required this.notes,
    required this.addedAt,
    this.notifiedAt,
  });

  final String id;
  final String patientId;
  final String patientName;
  final String doctorName;
  final DateTime preferredDate;
  final TimeOfDay preferredSlot;
  final String templateId;
  final String notes;
  final DateTime addedAt;
  final DateTime? notifiedAt;

  bool get isNotified => notifiedAt != null;

  factory WaitlistEntry.fromJson(Map<String, dynamic> json) {
    return WaitlistEntry(
      id: json['id'] as String? ?? '',
      patientId: json['patientId'] as String? ?? '',
      patientName: json['patientName'] as String? ?? '',
      doctorName: json['doctorName'] as String? ?? '',
      preferredDate: DateTime.parse(json['preferredDate'] as String? ?? ''),
      preferredSlot: TimeOfDay(
        hour: json['preferredSlotHour'] as int? ?? 9,
        minute: json['preferredSlotMinute'] as int? ?? 0,
      ),
      templateId: json['templateId'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      addedAt: DateTime.parse(json['addedAt'] as String? ?? ''),
      notifiedAt: json['notifiedAt'] != null
          ? DateTime.parse(json['notifiedAt'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'patientId': patientId,
      'patientName': patientName,
      'doctorName': doctorName,
      'preferredDate': preferredDate.toIso8601String(),
      'preferredSlotHour': preferredSlot.hour,
      'preferredSlotMinute': preferredSlot.minute,
      'templateId': templateId,
      'notes': notes,
      'addedAt': addedAt.toIso8601String(),
      'notifiedAt': notifiedAt?.toIso8601String(),
    };
  }
}

// ─── Reminder System ─────────────────────────────────────────────────────────

class AppointmentReminder {
  const AppointmentReminder({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.patientPhone,
    required this.visitAt,
    required this.doctorName,
    required this.reminderType,
    required this.scheduledFor,
    this.sentAt,
    this.status = ReminderStatus.pending,
  });

  final String id;
  final String patientId;
  final String patientName;
  final String patientPhone;
  final DateTime visitAt;
  final String doctorName;
  final ReminderType reminderType;
  final DateTime scheduledFor;
  final DateTime? sentAt;
  final ReminderStatus status;

  bool get isPending => status == ReminderStatus.pending;
  bool get isSent => status == ReminderStatus.sent;
  bool get isFailed => status == ReminderStatus.failed;

  factory AppointmentReminder.fromJson(Map<String, dynamic> json) {
    return AppointmentReminder(
      id: json['id'] as String? ?? '',
      patientId: json['patientId'] as String? ?? '',
      patientName: json['patientName'] as String? ?? '',
      patientPhone: json['patientPhone'] as String? ?? '',
      visitAt: DateTime.parse(json['visitAt'] as String? ?? ''),
      doctorName: json['doctorName'] as String? ?? '',
      reminderType: ReminderType.values[json['reminderType'] as int? ?? 0],
      scheduledFor: DateTime.parse(json['scheduledFor'] as String? ?? ''),
      sentAt: json['sentAt'] != null ? DateTime.parse(json['sentAt']) : null,
      status: ReminderStatus.values[json['status'] as int? ?? 0],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'patientId': patientId,
      'patientName': patientName,
      'patientPhone': patientPhone,
      'visitAt': visitAt.toIso8601String(),
      'doctorName': doctorName,
      'reminderType': reminderType.index,
      'scheduledFor': scheduledFor.toIso8601String(),
      'sentAt': sentAt?.toIso8601String(),
      'status': status.index,
    };
  }
}

enum ReminderType {
  dayBefore('24 hours before'),
  hourBefore('30 minutes before'),
  morningOf('Morning of appointment');

  const ReminderType(this.displayName);
  final String displayName;
}

enum ReminderStatus {
  pending('Pending'),
  sent('Sent'),
  failed('Failed');

  const ReminderStatus(this.displayName);
  final String displayName;
}
