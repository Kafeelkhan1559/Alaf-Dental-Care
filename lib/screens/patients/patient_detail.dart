part of '../patients_screen.dart';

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

  Future<void> _markTreatmentCompleted() async {
    if (_patient.treatmentCompletedAt.isNotEmpty) return;

    final pendingAmount = _patient.amountPending;
    final shouldSettle =
        pendingAmount <= 0 || await _confirmBillSettlement(pendingAmount);
    if (!shouldSettle) return;

    final completedAt = DateTime.now().toIso8601String();
    final settledBillingRecords = pendingAmount <= 0
        ? _patient.billingRecords
        : _patient.billingRecords.map((record) {
            return record.paidAt.isEmpty
                ? record.copyWith(paidAt: completedAt)
                : record;
          }).toList();
    final paidAfterSettlement = settledBillingRecords.fold<int>(
      0,
      (total, record) => total + (record.paidAt.isNotEmpty ? record.amount : 0),
    );

    final updated = await widget.onSave(
      _patient.copyWith(
        treatmentCompletedAt: completedAt,
        finalizedTreatmentAmount: pendingAmount <= 0
            ? _patient.finalizedTreatmentAmount
            : paidAfterSettlement,
        billingRecords: List.unmodifiable(settledBillingRecords),
      ),
    );
    if (!mounted) return;
    setState(() => _patient = updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          pendingAmount > 0
              ? 'Treatment completed and pending bill settled.'
              : 'Treatment marked completed.',
        ),
      ),
    );
  }

  Future<bool> _confirmBillSettlement(int pendingAmount) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Settle pending bill?'),
          content: Text(
            'This patient has ${_formatCurrency(pendingAmount)} pending. Settle the bill and mark the pending amount as 0?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Settle & complete'),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  Future<void> _showVisitTimeline() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _PatientVisitTimelineSheet(patient: _patient),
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

    String mediaUrl = pickedFile.path;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final filename = '${DateTime.now().millisecondsSinceEpoch}_${pickedFile.name}';
        final ref = FirebaseStorage.instance
            .ref()
            .child('users/${user.uid}/case_media/${_patient.id}/$filename');
        final uploadTask = ref.putFile(File(pickedFile.path));
        final snapshot = await uploadTask;
        mediaUrl = await snapshot.ref.getDownloadURL();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Upload failed — saved locally.')),
          );
        }
      }
    }

    final newMedia = CaseMedia(
      label: 'Photo',
      url: mediaUrl,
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
    final treatmentCompleted = _patient.treatmentCompletedAt.isNotEmpty;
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
                          label: 'Consent form',
                          onTap: () => widget.onOpenConsultForm(_patient),
                        ),
                      ),
                      const Gap(10),
                      Expanded(
                        child: _PatientDetailAction(
                          icon: Icons.timeline_rounded,
                          label: 'Timeline',
                          onTap: _showVisitTimeline,
                        ),
                      ),
                    ],
                  ),
                  const Gap(18),
                  const _SectionLabel(title: 'Treatment'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          treatmentSummary,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: Responsive.fontSize(context, 14),
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                            height: 1.45,
                          ),
                        ),
                        const Gap(12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: treatmentCompleted
                                ? null
                                : _markTreatmentCompleted,
                            icon: Icon(treatmentCompleted
                                ? Icons.check_circle_rounded
                                : Icons.task_alt_outlined),
                            label: Text(treatmentCompleted
                                ? 'Treatment Completed'
                                : 'Mark Treatment Completed'),
                          ),
                        ),
                      ],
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
                  const _SectionLabel(title: 'Consent Form'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ..._defaultConsentConditions.map((condition) {
                          final agreed =
                              _patient.consentForms.contains(condition);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  agreed
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 18,
                                  color: agreed
                                      ? AppTheme.success
                                      : AppTheme.textMuted,
                                ),
                                const Gap(8),
                                Expanded(
                                  child: Text(
                                    condition,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize:
                                          Responsive.fontSize(context, 13),
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        Divider(color: AppTheme.divider),
                        const Gap(8),
                        _PatientDetailRow(
                          label: 'Signature',
                          value: _patient.consentSignature.trim().isEmpty
                              ? _patient.name
                              : _patient.consentSignature,
                        ),
                      ],
                    ),
                  ),
                  const Gap(16),
                  const _SectionLabel(title: 'Current Medications'),
                  const Gap(8),
                  _PatientDetailPanel(
                    child: Text(
                      _patient.currentMedications.trim().isEmpty
                          ? 'No current medications added.'
                          : _patient.currentMedications,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary,
                      ),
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

class _PatientVisitTimelineSheet extends StatelessWidget {
  const _PatientVisitTimelineSheet({required this.patient});

  final Patient patient;

  List<_PatientVisitTimelineItem> _items(BuildContext context) {
    final items = <_PatientVisitTimelineItem>[];
    final currentVisitAt = patient.visitDateTime;

    if (currentVisitAt != null) {
      items.add(
        _PatientVisitTimelineItem(
          id: patient.nextVisitId.isEmpty
              ? 'current-${currentVisitAt.toIso8601String()}'
              : patient.nextVisitId,
          date: currentVisitAt,
          title: 'Scheduled visit',
          status: 'Upcoming',
          doctor: patient.assignedDoctor,
          amount: patient.nextVisitAmount,
          notes: patient.estimateNotes,
          paid: false,
          completed: false,
        ),
      );
    }

    for (final record in patient.billingRecords) {
      final visitAt = DateTime.tryParse(record.visitAt);
      if (visitAt == null) continue;

      final isCurrentVisit = currentVisitAt != null &&
          record.id == patient.nextVisitId &&
          record.visitAt == currentVisitAt.toIso8601String();
      if (isCurrentVisit) continue;

      items.add(
        _PatientVisitTimelineItem(
          id: record.id,
          date: visitAt,
          title: record.isCompleted ? 'Completed visit' : 'Visit invoice',
          status: record.isCompleted
              ? 'Completed'
              : record.isPaid
                  ? 'Paid'
                  : 'Unpaid',
          doctor: record.doctorName,
          amount: record.amount,
          notes: patient.estimateNotes,
          paid: record.isPaid,
          completed: record.isCompleted,
        ),
      );
    }

    for (final entry in patient.timelineEntries) {
      final date = DateTime.tryParse(entry.date);
      if (date == null) continue;
      final exists = items.any((item) => item.id == entry.id);
      if (exists) continue;

      items.add(
        _PatientVisitTimelineItem(
          id: entry.id,
          date: date,
          title: entry.title.isEmpty ? 'Visit note' : entry.title,
          status: 'Note',
          doctor: patient.assignedDoctor,
          amount: entry.amount,
          notes: entry.notes.isEmpty ? entry.followUpReason : entry.notes,
          paid: false,
          completed: false,
        ),
      );
    }

    items.sort((a, b) => b.date.compareTo(a.date));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final items = _items(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Gap(12),
              const _SheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Visit Timeline',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 20),
                              fontWeight: FontWeight.w900,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const Gap(3),
                          Text(
                            patient.name,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 13),
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'No visit history yet.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Gap(12),
                        itemBuilder: (context, index) {
                          return _PatientVisitTimelineCard(
                            item: items[index],
                            patient: patient,
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PatientVisitTimelineItem {
  const _PatientVisitTimelineItem({
    required this.id,
    required this.date,
    required this.title,
    required this.status,
    required this.doctor,
    required this.amount,
    required this.notes,
    required this.paid,
    required this.completed,
  });

  final String id;
  final DateTime date;
  final String title;
  final String status;
  final String doctor;
  final int amount;
  final String notes;
  final bool paid;
  final bool completed;
}

class _PatientVisitTimelineCard extends StatelessWidget {
  const _PatientVisitTimelineCard({
    required this.item,
    required this.patient,
  });

  final _PatientVisitTimelineItem item;
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    final treatments = patient.treatments.isEmpty
        ? 'No treatment plan recorded'
        : patient.treatments.join(', ');
    final prescriptions = patient.prescriptions.isEmpty
        ? 'No prescription recorded'
        : patient.prescriptions
            .map((item) =>
                '${item.medicine}${item.dose.isEmpty ? '' : ' - ${item.dose}'}')
            .join(', ');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  item.completed
                      ? Icons.check_circle_outline_rounded
                      : Icons.event_note_outlined,
                  size: 19,
                  color: AppTheme.primary,
                ),
              ),
              const Gap(10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 15),
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const Gap(2),
                    Text(
                      _formatVisitDateTime(context, item.date),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 12),
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppTheme.primaryBorder),
                ),
                child: Text(
                  item.status,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 10),
                    fontWeight: FontWeight.w900,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const Gap(12),
          _PatientDetailRow(
            label: 'Doctor',
            value: item.doctor.isEmpty ? 'Not assigned' : item.doctor,
          ),
          const Gap(8),
          _PatientDetailRow(
            label: 'Amount',
            value: item.amount <= 0
                ? 'Not recorded'
                : _formatCurrency(item.amount),
          ),
          const Gap(8),
          _PatientDetailRow(
            label: 'Payment',
            value: item.paid ? 'Paid' : 'Unpaid / not recorded',
          ),
          const Gap(8),
          _PatientDetailRow(label: 'Treatment', value: treatments),
          const Gap(8),
          _PatientDetailRow(label: 'Prescription', value: prescriptions),
          const Gap(8),
          _PatientDetailRow(
            label: 'Notes',
            value: item.notes.trim().isEmpty ? 'No notes added' : item.notes,
          ),
        ],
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
            DropdownMenuItem(
                value: 'Clinical Site Map', child: Text('Clinical Site Map')),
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
    final savedMedicines = prefs.getStringList('medicines') ?? [];
    
    // Add medicines from existing prescriptions to the list
    final allMedicines = <String>{...savedMedicines};
    for (final prescription in _prescriptions) {
      if (prescription.medicine.isNotEmpty) {
        allMedicines.add(prescription.medicine);
      }
    }
    
    setState(() {
      _medicines = allMedicines.toList();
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
