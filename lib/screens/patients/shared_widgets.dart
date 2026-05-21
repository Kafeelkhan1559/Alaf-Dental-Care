part of '../patients_screen.dart';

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
          ClinicLogo(
            size: 100,
            animated: true,
            imagePath: AppConfig.current.clinicLogoPath,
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
