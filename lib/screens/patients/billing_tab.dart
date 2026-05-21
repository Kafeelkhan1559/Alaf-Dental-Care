part of '../patients_screen.dart';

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
  });

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClinicLogo(
          size: 36,
          compact: true,
          imagePath: AppConfig.current.clinicLogoPath,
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
