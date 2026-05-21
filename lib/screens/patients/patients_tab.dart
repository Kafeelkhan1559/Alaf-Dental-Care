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
