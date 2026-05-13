import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/user_role.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../models/app_config.dart';
import '../widgets/dental_logo.dart';
import 'login_screen.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  UserRole? _selectedRole;

  Future<void> _selectRole(UserRole role) async {
    setState(() => _selectedRole = role);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;

    await Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, animation, __) => LoginScreen(role: role),
        transitionsBuilder: (_, animation, __, child) => SlideTransition(
          position:
              Tween<Offset>(begin: const Offset(1.0, 0.0), end: Offset.zero)
                  .animate(CurvedAnimation(
                      parent: animation, curve: Curves.easeOutCubic)),
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 380),
      ),
    );

    if (mounted) {
      setState(() => _selectedRole = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final isTabletOrUp = !Responsive.isMobile(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEFFBFB), AppTheme.background, Colors.white],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: hPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Gap(Responsive.size(context, isTabletOrUp ? 64 : 48)),
                    DentalLogo(
                      size: Responsive.size(context, 78),
                      imagePath: AppConfig.current.clinicLogoPath,
                    )
                        .animate()
                        .fadeIn(duration: 500.ms)
                        .scale(begin: const Offset(0.8, 0.8)),
                    Gap(Responsive.size(context, 22)),
                    Text(
                      AppConfig.current.appName,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 12),
                        color: AppTheme.primaryDark,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.3,
                      ),
                    ).animate(delay: 60.ms).fadeIn(duration: 400.ms),
                    Gap(Responsive.size(context, 18)),
                    Text(
                      'Choose your role',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 26),
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                        letterSpacing: 0,
                      ),
                      textAlign: TextAlign.center,
                    )
                        .animate(delay: 100.ms)
                        .fadeIn(duration: 400.ms)
                        .slideY(begin: 0.2, end: 0),
                    Gap(Responsive.size(context, 10)),
                    Text(
                      'Select the workspace access level to continue to your dashboard.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textSecondary,
                        height: 1.55,
                      ),
                      textAlign: TextAlign.center,
                    )
                        .animate(delay: 150.ms)
                        .fadeIn(duration: 400.ms)
                        .slideY(begin: 0.2, end: 0),
                    Gap(Responsive.size(context, 36)),
                    _RoleCard(
                      role: UserRole.doctor,
                      isSelected: _selectedRole == UserRole.doctor,
                      onTap: () => _selectRole(UserRole.doctor),
                      icon: Icons.person_outline_rounded,
                      iconColor: AppTheme.primary,
                      iconBg: AppTheme.primaryLight,
                    )
                        .animate(delay: 220.ms)
                        .fadeIn(duration: 400.ms)
                        .slideY(begin: 0.25, end: 0),
                    Gap(Responsive.size(context, 14)),
                    _RoleCard(
                      role: UserRole.admin,
                      isSelected: _selectedRole == UserRole.admin,
                      onTap: () => _selectRole(UserRole.admin),
                      icon: Icons.grid_view_rounded,
                      iconColor: AppTheme.accent,
                      iconBg: AppTheme.accentLight,
                    )
                        .animate(delay: 300.ms)
                        .fadeIn(duration: 400.ms)
                        .slideY(begin: 0.25, end: 0),
                    Gap(Responsive.size(context, 20)),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: Responsive.size(context, 14),
                        vertical: Responsive.size(context, 10),
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.78),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.cardBorder),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.shield_outlined,
                              size: Responsive.size(context, 16),
                              color: AppTheme.textMuted),
                          const Gap(8),
                          Expanded(
                            child: Text(
                              'Your role determines the dashboard tools and permissions within the clinic environment.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: Responsive.fontSize(context, 12),
                                color: AppTheme.textMuted,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ).animate(delay: 380.ms).fadeIn(duration: 400.ms),
                    Gap(Responsive.size(context, 32)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Role Card ───────────────────────────────────────────────────────────────

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.role,
    required this.isSelected,
    required this.onTap,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
  });

  final UserRole role;
  final bool isSelected;
  final VoidCallback onTap;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;

  bool get _isAdmin => role == UserRole.admin;

  @override
  Widget build(BuildContext context) {
    final iconBoxSize = Responsive.size(context, 48);
    final iconSize = Responsive.size(context, 24);
    final titleSize = Responsive.fontSize(context, 15);
    final bodySize = Responsive.fontSize(context, 13);
    final badgeSize = Responsive.fontSize(context, 10);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: isSelected
            ? (_isAdmin ? AppTheme.accentLight : AppTheme.primaryLight)
            : AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSelected
              ? (_isAdmin ? AppTheme.accent : AppTheme.primary)
              : AppTheme.cardBorder,
          width: isSelected ? 2.0 : 1.5,
        ),
        boxShadow: isSelected
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: iconColor.withValues(alpha: 0.08),
          highlightColor: iconColor.withValues(alpha: 0.04),
          child: Padding(
            padding: EdgeInsets.all(Responsive.size(context, 18)),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: iconBoxSize,
                  height: iconBoxSize,
                  decoration: BoxDecoration(
                    color:
                        isSelected ? iconColor.withValues(alpha: 0.15) : iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconColor, size: iconSize),
                ),
                const Gap(16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            role.label,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: titleSize,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          if (isSelected)
                            Text(
                              'SELECTED',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: badgeSize,
                                fontWeight: FontWeight.w700,
                                color: _isAdmin
                                    ? AppTheme.accent
                                    : AppTheme.primary,
                                letterSpacing: 0.8,
                              ),
                            ),
                        ],
                      ),
                      const Gap(3),
                      Text(
                        role.description,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: bodySize,
                          color: AppTheme.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap(8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: isSelected ? iconColor : AppTheme.textMuted,
                  size: Responsive.size(context, 22),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
