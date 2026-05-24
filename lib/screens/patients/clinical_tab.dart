part of '../patients_screen.dart';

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
  final Future<Patient?> Function(Patient patient) onScheduleFollowUp;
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
                    onPatientTap: (patient) {
                      unawaited(onScheduleFollowUp(patient));
                    },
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
