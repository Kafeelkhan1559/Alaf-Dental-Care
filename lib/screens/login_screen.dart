import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/user_role.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.role});
  final UserRole role;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();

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
      await _authService.signInWithEmailAndPassword(
        email: _emailController.text,
        password: _passwordController.text,
      );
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
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Gap(Responsive.size(context, isTabletOrUp ? 64 : 48)),

                  // Logo
                  Center(
                    child: Container(
                      width: Responsive.size(context, 64),
                      height: Responsive.size(context, 64),
                      decoration: BoxDecoration(
                        color: _accentColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _accentColor.withValues(alpha: 0.35),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Icon(Icons.diamond_outlined,
                          color: Colors.white,
                          size: Responsive.size(context, 28)),
                    ),
                  )
                      .animate()
                      .fadeIn(duration: 400.ms)
                      .scale(begin: const Offset(0.8, 0.8)),

                  Gap(Responsive.size(context, 16)),

                  Center(
                    child: Text(
                      'Clinic Access',
                      style: GoogleFonts.inter(
                        fontSize: Responsive.fontSize(context, 14),
                        fontWeight: FontWeight.w600,
                        color: _accentColor,
                      ),
                    ),
                  ).animate(delay: 80.ms).fadeIn(duration: 400.ms),

                  Gap(Responsive.size(context, 20)),

                  Text(
                    'Sign in to your account',
                    style: GoogleFonts.inter(
                      fontSize: Responsive.fontSize(context, 24),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                      letterSpacing: -0.4,
                    ),
                    textAlign: TextAlign.center,
                  )
                      .animate(delay: 120.ms)
                      .fadeIn(duration: 400.ms)
                      .slideY(begin: 0.2, end: 0),

                  Gap(Responsive.size(context, 10)),

                  Text(
                    'Use your registered phone number or\nemail to continue to your dashboard.',
                    style: GoogleFonts.inter(
                      fontSize: Responsive.fontSize(context, 14),
                      color: AppTheme.textSecondary,
                      height: 1.5,
                    ),
                    textAlign: TextAlign.center,
                  )
                      .animate(delay: 160.ms)
                      .fadeIn(duration: 400.ms)
                      .slideY(begin: 0.2, end: 0),

                  Gap(Responsive.size(context, 36)),

                  // Email / Phone field
                  _FieldLabel(
                      text: 'Phone number or email',
                      fontSize: Responsive.fontSize(context, 13)),
                  Gap(Responsive.size(context, 8)),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    style: GoogleFonts.inter(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary),
                    onChanged: (_) {
                      if (_emailError != null) {
                        setState(() => _emailError = null);
                      }
                    },
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.mail_outline_rounded,
                          size: Responsive.size(context, 18),
                          color: _emailError != null
                              ? AppTheme.error
                              : AppTheme.textMuted),
                      hintText: 'Enter email or phone',
                      hintStyle: GoogleFonts.inter(
                          color: AppTheme.textMuted,
                          fontSize: Responsive.fontSize(context, 14)),
                      errorText: _emailError,
                      errorStyle: GoogleFonts.inter(
                          fontSize: Responsive.fontSize(context, 12),
                          color: AppTheme.error),
                    ),
                  ).animate(delay: 220.ms).fadeIn(duration: 400.ms),

                  Gap(Responsive.size(context, 20)),

                  // Password field
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _FieldLabel(
                          text: 'Password',
                          fontSize: Responsive.fontSize(context, 13)),
                      GestureDetector(
                        onTap: _showForgotPassword,
                        child: Text(
                          'Forgot password?',
                          style: GoogleFonts.inter(
                            fontSize: Responsive.fontSize(context, 13),
                            fontWeight: FontWeight.w500,
                            color: _accentColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Gap(Responsive.size(context, 8)),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    style: GoogleFonts.inter(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary),
                    onChanged: (_) {
                      if (_loginError != null) {
                        setState(() => _loginError = null);
                      }
                    },
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.lock_outline_rounded,
                          size: Responsive.size(context, 18),
                          color: AppTheme.textMuted),
                      hintText: 'Enter your password',
                      hintStyle: GoogleFonts.inter(
                          color: AppTheme.textMuted,
                          fontSize: Responsive.fontSize(context, 14)),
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
                  ).animate(delay: 280.ms).fadeIn(duration: 400.ms),

                  // Login error
                  if (_loginError != null) ...[
                    Gap(Responsive.size(context, 12)),
                    Container(
                      padding: EdgeInsets.symmetric(
                          horizontal: Responsive.size(context, 12),
                          vertical: Responsive.size(context, 10)),
                      decoration: BoxDecoration(
                        color: AppTheme.errorLight,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: AppTheme.error.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline_rounded,
                              size: Responsive.size(context, 16),
                              color: AppTheme.error),
                          const Gap(8),
                          Expanded(
                            child: Text(_loginError!,
                                style: GoogleFonts.inter(
                                    fontSize: Responsive.fontSize(context, 12),
                                    color: AppTheme.error)),
                          ),
                        ],
                      ),
                    ).animate().fadeIn(duration: 300.ms).shake(hz: 2),
                  ],

                  Gap(Responsive.size(context, 28)),

                  // Login button
                  SizedBox(
                    height: Responsive.size(context, 52),
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _accentColor,
                        disabledBackgroundColor:
                            _accentColor.withValues(alpha: 0.6),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: _isLoading
                          ? SizedBox(
                              width: Responsive.size(context, 20),
                              height: Responsive.size(context, 20),
                              child: const CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Text('Log in',
                              style: GoogleFonts.inter(
                                  fontSize: Responsive.fontSize(context, 16),
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white)),
                    ),
                  ).animate(delay: 340.ms).fadeIn(duration: 400.ms),

                  Gap(Responsive.size(context, 20)),

                  // Back link
                  Center(
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back_rounded,
                          size: Responsive.size(context, 15),
                          color: AppTheme.textSecondary),
                      label: Text('Back to role selection',
                          style: GoogleFonts.inter(
                              fontSize: Responsive.fontSize(context, 13),
                              color: AppTheme.textSecondary)),
                    ),
                  ).animate(delay: 400.ms).fadeIn(duration: 400.ms),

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

// ─── Field Label ─────────────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text, required this.fontSize});
  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: GoogleFonts.inter(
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
                style: GoogleFonts.inter(
                    fontSize: Responsive.fontSize(context, 20),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary)),
            Gap(Responsive.size(context, 8)),
            Text("Enter your email and we'll send you a reset link.",
                style: GoogleFonts.inter(
                    fontSize: Responsive.fontSize(context, 13),
                    color: AppTheme.textSecondary)),
            Gap(Responsive.size(context, 20)),
            TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              style: GoogleFonts.inter(
                  fontSize: Responsive.fontSize(context, 14),
                  color: AppTheme.textPrimary),
              decoration: InputDecoration(
                hintText: 'your@email.com',
                hintStyle: GoogleFonts.inter(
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
                  style: GoogleFonts.inter(
                      fontWeight: FontWeight.w600,
                      fontSize: Responsive.fontSize(context, 15))),
            ),
          ] else ...[
            Icon(Icons.check_circle_rounded,
                color: const Color(0xFF22C55E),
                size: Responsive.size(context, 48)),
            Gap(Responsive.size(context, 12)),
            Text('Check your email',
                style: GoogleFonts.inter(
                    fontSize: Responsive.fontSize(context, 20),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary),
                textAlign: TextAlign.center),
            Gap(Responsive.size(context, 8)),
            Text(
                'If an account exists for that email, a reset link has been sent.',
                style: GoogleFonts.inter(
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
                  style: GoogleFonts.inter(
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
