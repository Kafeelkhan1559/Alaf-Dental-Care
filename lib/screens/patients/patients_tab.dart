part of '../patients_screen.dart';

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
  final Future<Patient?> Function(Patient patient) onScheduleFollowUp;

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
          child: Row(
            children: [
              ClinicLogo(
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
              ? _PatientsLoadingState(horizontalPadding: hPad)
              : filtered.isEmpty
                  ? _PatientsEmptyState(
                      searchQuery: searchQuery,
                      horizontalPadding: hPad,
                      onAddPatient: onAddPatient,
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
                          onScheduleFollowUp: () {
                            unawaited(onScheduleFollowUp(filtered[index]));
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

class _PatientsLoadingState extends StatelessWidget {
  const _PatientsLoadingState({required this.horizontalPadding});

  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const Gap(12),
            Text(
              'Loading patients...',
              style: GoogleFonts.plusJakartaSans(
                color: AppTheme.textSecondary,
                fontSize: Responsive.fontSize(context, 14),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PatientsEmptyState extends StatelessWidget {
  const _PatientsEmptyState({
    required this.searchQuery,
    required this.horizontalPadding,
    required this.onAddPatient,
  });

  final String searchQuery;
  final double horizontalPadding;
  final VoidCallback onAddPatient;

  @override
  Widget build(BuildContext context) {
    final isSearching = searchQuery.isNotEmpty;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSearching
                    ? Icons.search_off_rounded
                    : Icons.group_add_rounded,
                size: 42,
                color: AppTheme.textMuted,
              ),
              const Gap(14),
              Text(
                isSearching ? 'No patients found' : 'No patient records yet',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: AppTheme.textPrimary,
                  fontSize: Responsive.fontSize(context, 16),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Gap(6),
              Text(
                isSearching
                    ? 'Try a different name, ID, or mobile number.'
                    : 'Tap + to add your first patient.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  color: AppTheme.textMuted,
                  fontSize: Responsive.fontSize(context, 13),
                  height: 1.45,
                ),
              ),
              if (!isSearching) ...[
                const Gap(18),
                FilledButton.icon(
                  onPressed: onAddPatient,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Patient'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
