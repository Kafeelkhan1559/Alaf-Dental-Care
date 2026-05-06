import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/user_role.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import 'login_screen.dart';

class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  UserRole? _selectedRole;

  void _selectRole(UserRole role) {
    setState(() => _selectedRole = role);
    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      Navigator.of(context)
          .push(PageRouteBuilder(
            pageBuilder: (_, animation, __) => LoginScreen(role: role),
            transitionsBuilder: (_, animation, __, child) => SlideTransition(
              position:
                  Tween<Offset>(begin: const Offset(1.0, 0.0), end: Offset.zero)
                      .animate(CurvedAnimation(
                          parent: animation, curve: Curves.easeOutCubic)),
              child: child,
            ),
            transitionDuration: const Duration(milliseconds: 380),
          ))
          .then((_) => setState(() => _selectedRole = null));
    });
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final isTabletOrUp = !Responsive.isMobile(context);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Gap(Responsive.size(context, isTabletOrUp ? 64 : 48)),

                  _LogoIcon(size: Responsive.size(context, 72))
                      .animate()
                      .fadeIn(duration: 500.ms)
                      .scale(begin: const Offset(0.8, 0.8)),

                  Gap(Responsive.size(context, 28)),

                  Text(
                    'Choose your role',
                    style: GoogleFonts.inter(
                      fontSize: Responsive.fontSize(context, 26),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                      letterSpacing: -0.5,
                    ),
                    textAlign: TextAlign.center,
                  )
                      .animate(delay: 100.ms)
                      .fadeIn(duration: 400.ms)
                      .slideY(begin: 0.2, end: 0),

                  Gap(Responsive.size(context, 10)),

                  Text(
                    'Select the workspace access level to\ncontinue to your dashboard.',
                    style: GoogleFonts.inter(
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
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(10),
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
                            style: GoogleFonts.inter(
                              fontSize: Responsive.fontSize(context, 12),
                              color: AppTheme.textMuted,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ).animate(delay: 380.ms).fadeIn(duration: 400.ms),

                  Gap(Responsive.size(context, 48)),

                  // ✅ "Need help accessing your account?" REMOVED

                  Text(
                    'MEDFLOW CLINIC OS V2.4',
                    style: GoogleFonts.inter(
                      fontSize: Responsive.fontSize(context, 10),
                      color: AppTheme.textMuted,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 1.2,
                    ),
                  ).animate(delay: 440.ms).fadeIn(duration: 400.ms),

                  Gap(Responsive.size(context, 32)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Logo Icon ───────────────────────────────────────────────────────────────

class _LogoIcon extends StatelessWidget {
  const _LogoIcon({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.primary,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Icon(Icons.medical_services_outlined,
          color: Colors.white, size: size * 0.47),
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
                            style: GoogleFonts.inter(
                              fontSize: titleSize,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          if (isSelected)
                            Text(
                              'SELECTED',
                              style: GoogleFonts.inter(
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
                        style: GoogleFonts.inter(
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
