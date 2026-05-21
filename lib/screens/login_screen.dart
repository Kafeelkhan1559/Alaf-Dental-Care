import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/user_role.dart';
import '../services/auth_service.dart';
import '../services/clinic_service.dart';
import '../models/app_config.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/clinic_logo.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.role});
  final UserRole role;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _emailError;
  String? _loginError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  bool get _isAdmin => widget.role == UserRole.admin;
  Color get _accentColor => _isAdmin ? AppTheme.accent : AppTheme.primary;

  String? _validateEmailOrPhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your email or phone number.';
    }
    final trimmed = value.trim();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    final phoneRegex = RegExp(r'^\+?[\d\s\-()]{7,15}$');
    if (!emailRegex.hasMatch(trimmed) && !phoneRegex.hasMatch(trimmed)) {
      return 'Please enter a valid email address or phone number.';
    }
    return null;
  }

  Future<void> _handleLogin() async {
    setState(() {
      _emailError = null;
      _loginError = null;
    });

    final emailVal = _validateEmailOrPhone(_emailController.text);
    if (emailVal != null) {
      setState(() => _emailError = emailVal);
      return;
    }
    if (_passwordController.text.isEmpty) {
      setState(() => _loginError = 'Please enter your password.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final authService = AuthService();
      await authService.signInWithEmailAndPassword(
        email: _emailController.text,
        password: _passwordController.text,
      );
      await ClinicService.loadAppConfig();
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(widget.role.dashboardRoute, (_) => false);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _loginError = AuthService.friendlyError(e));
    } catch (_) {
      if (!mounted) return;
      setState(() => _loginError = 'An unexpected error occurred.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showForgotPassword() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ForgotPasswordSheet(accentColor: _accentColor),
    );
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
            colors: [
              Color(0xFFEFFBFB),
              AppTheme.background,
              AppTheme.surface,
            ],
            stops: [0, 0.5, 1],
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Gap(Responsive.size(context, isTabletOrUp ? 44 : 30)),
                    Center(
                      child: ClinicLogo(
                        size: Responsive.size(context, 92),
                        imagePath: AppConfig.current.clinicLogoPath,
                      ),
                    )
                        .animate()
                        .fadeIn(duration: 500.ms)
                        .scale(begin: const Offset(0.86, 0.86)),
                    Gap(Responsive.size(context, 18)),
                    Text(
                      AppConfig.current.appName,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 13),
                        fontWeight: FontWeight.w900,
                        color: AppTheme.primaryDark,
                        letterSpacing: 1.4,
                      ),
                      textAlign: TextAlign.center,
                    ).animate(delay: 80.ms).fadeIn(duration: 450.ms),
                    Gap(Responsive.size(context, 8)),
                    Text(
                      _isAdmin ? 'Admin sign in' : 'Doctor sign in',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 30),
                        fontWeight: FontWeight.w900,
                        color: AppTheme.textPrimary,
                        letterSpacing: 0,
                      ),
                      textAlign: TextAlign.center,
                    )
                        .animate(delay: 120.ms)
                        .fadeIn(duration: 450.ms)
                        .slideY(begin: 0.14, end: 0),
                    Gap(Responsive.size(context, 8)),
                    Text(
                      'Access appointments, treatment notes, billing, and patient records.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textSecondary,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    )
                        .animate(delay: 160.ms)
                        .fadeIn(duration: 450.ms)
                        .slideY(begin: 0.14, end: 0),
                    Gap(Responsive.size(context, 28)),
                    Container(
                      padding: EdgeInsets.all(Responsive.size(context, 20)),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AppTheme.cardBorder),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.primaryDark.withValues(alpha: 0.08),
                            blurRadius: 28,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _FieldLabel(
                            text: 'Email or phone',
                            fontSize: Responsive.fontSize(context, 13),
                          ),
                          Gap(Responsive.size(context, 8)),
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              color: AppTheme.textPrimary,
                            ),
                            onChanged: (_) {
                              if (_emailError != null) {
                                setState(() => _emailError = null);
                              }
                            },
                            decoration: _inputDecoration(
                              context: context,
                              hintText: 'name@clinic.com',
                              icon: Icons.alternate_email_rounded,
                              errorText: _emailError,
                              hasError: _emailError != null,
                            ),
                          ),
                          Gap(Responsive.size(context, 18)),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: _FieldLabel(
                                  text: 'Password',
                                  fontSize: Responsive.fontSize(context, 13),
                                ),
                              ),
                              Flexible(
                                child: TextButton(
                                  onPressed: _showForgotPassword,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 32),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    foregroundColor: _accentColor,
                                  ),
                                  child: Text(
                                    'Forgot password?',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize:
                                          Responsive.fontSize(context, 13),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Gap(Responsive.size(context, 8)),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              color: AppTheme.textPrimary,
                            ),
                            onChanged: (_) {
                              if (_loginError != null) {
                                setState(() => _loginError = null);
                              }
                            },
                            decoration: _inputDecoration(
                              context: context,
                              hintText: 'Enter password',
                              icon: Icons.lock_outline_rounded,
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: Responsive.size(context, 18),
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ),
                          ),
                          if (_loginError != null) ...[
                            Gap(Responsive.size(context, 12)),
                            Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: Responsive.size(context, 12),
                                vertical: Responsive.size(context, 10),
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.errorLight,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AppTheme.error.withValues(alpha: 0.22),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: Responsive.size(context, 16),
                                    color: AppTheme.error,
                                  ),
                                  const Gap(8),
                                  Expanded(
                                    child: Text(
                                      _loginError!,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize:
                                            Responsive.fontSize(context, 12),
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.error,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ).animate().fadeIn(duration: 300.ms).shake(hz: 2),
                          ],
                          Gap(Responsive.size(context, 24)),
                          Container(
                            height: Responsive.size(context, 54),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  _accentColor,
                                  _isAdmin ? AppTheme.coral : AppTheme.mint,
                                ],
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: _accentColor.withValues(alpha: 0.26),
                                  blurRadius: 18,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: ElevatedButton.icon(
                              onPressed: _isLoading ? null : _handleLogin,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                disabledBackgroundColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shadowColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              icon: _isLoading
                                  ? SizedBox(
                                      width: Responsive.size(context, 20),
                                      height: Responsive.size(context, 20),
                                      child: const CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                                Colors.white),
                                      ),
                                    )
                                  : const Icon(Icons.arrow_forward_rounded),
                              label: Text(
                                _isLoading ? 'Signing in' : 'Sign in',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: Responsive.fontSize(context, 16),
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                        .animate(delay: 220.ms)
                        .fadeIn(duration: 450.ms)
                        .slideY(begin: 0.12, end: 0),
                    Gap(Responsive.size(context, 28)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required BuildContext context,
    required String hintText,
    required IconData icon,
    String? errorText,
    bool hasError = false,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      filled: true,
      fillColor: AppTheme.surfaceTint,
      prefixIcon: Icon(
        icon,
        size: Responsive.size(context, 18),
        color: hasError ? AppTheme.error : AppTheme.textMuted,
      ),
      suffixIcon: suffixIcon,
      hintText: hintText,
      hintStyle: GoogleFonts.plusJakartaSans(
        color: AppTheme.textMuted,
        fontSize: Responsive.fontSize(context, 14),
      ),
      errorText: errorText,
      errorStyle: GoogleFonts.plusJakartaSans(
        fontSize: Responsive.fontSize(context, 12),
        fontWeight: FontWeight.w600,
        color: AppTheme.error,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: _accentColor, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.error, width: 2),
      ),
    );
  }
}

// ─── Field Label ─────────────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text, required this.fontSize});
  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: GoogleFonts.plusJakartaSans(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: AppTheme.textPrimary,
        ));
  }
}

// ─── Forgot Password Sheet ────────────────────────────────────────────────────

class _ForgotPasswordSheet extends StatefulWidget {
  const _ForgotPasswordSheet({required this.accentColor});
  final Color accentColor;

  @override
  State<_ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<_ForgotPasswordSheet> {
  final _emailController = TextEditingController();
  bool _sent = false;

  Future<void> _sendReset() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) return;
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } catch (_) {}
    setState(() => _sent = true);
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: hPad,
        right: hPad,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: AppTheme.divider,
                  borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Gap(Responsive.size(context, 20)),
          if (!_sent) ...[
            Text('Reset Password',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 20),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary)),
            Gap(Responsive.size(context, 8)),
            Text("Enter your email and we'll send you a reset link.",
                style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 13),
                    color: AppTheme.textSecondary)),
            Gap(Responsive.size(context, 20)),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 14),
                  color: AppTheme.textPrimary),
              decoration: InputDecoration(
                hintText: 'your@email.com',
                hintStyle: GoogleFonts.plusJakartaSans(
                    color: AppTheme.textMuted,
                    fontSize: Responsive.fontSize(context, 14)),
                prefixIcon: Icon(Icons.mail_outline_rounded,
                    size: Responsive.size(context, 18),
                    color: AppTheme.textMuted),
              ),
            ),
            Gap(Responsive.size(context, 20)),
            ElevatedButton(
              onPressed: _sendReset,
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.accentColor,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: EdgeInsets.symmetric(
                    vertical: Responsive.size(context, 14)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('Send Reset Link',
                  style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      fontSize: Responsive.fontSize(context, 15))),
            ),
          ] else ...[
            Icon(Icons.check_circle_rounded,
                color: const Color(0xFF22C55E),
                size: Responsive.size(context, 48)),
            Gap(Responsive.size(context, 12)),
            Text('Check your email',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 20),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary),
                textAlign: TextAlign.center),
            Gap(Responsive.size(context, 8)),
            Text(
                'If an account exists for that email, a reset link has been sent.',
                style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 13),
                    color: AppTheme.textSecondary),
                textAlign: TextAlign.center),
            Gap(Responsive.size(context, 20)),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.symmetric(
                    vertical: Responsive.size(context, 14)),
                side: BorderSide(
                    color: widget.accentColor.withValues(alpha: 0.4)),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Text('Done',
                  style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      fontSize: Responsive.fontSize(context, 15),
                      color: widget.accentColor)),
            ),
          ],
        ],
      ),
    );
  }
}
