part of '../patients_screen.dart';

// ─── Me Tab ───────────────────────────────────────────────────────────────────

class _MeTab extends StatefulWidget {
  const _MeTab({
    required this.patients,
    required this.onLogout,
    required this.onBackupData,
    required this.onImportData,
    required this.onClearAccountData,
  });

  final List<Patient> patients;
  final VoidCallback onLogout;
  final Future<void> Function() onBackupData;
  final Future<void> Function() onImportData;
  final Future<void> Function() onClearAccountData;

  @override
  State<_MeTab> createState() => _MeTabState();
}

class _MeTabState extends State<_MeTab> {
  static const String _appProviderSupportEmail = 'kafeelquraishy@gmail.com';
  static const String _appProviderSupportPhone = '8668762428';

  Future<void> _openChangePasswordSheet(BuildContext context) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ChangePasswordSheet(),
    );

    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated successfully.')),
      );
    }
  }

  Future<void> _openNotificationsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _NotificationsSheet(patients: widget.patients),
    );
  }

  Future<void> _openHelpSupportSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SimpleInfoSheet(
        title: 'Help & Support',
        icon: Icons.help_outline_rounded,
        message:
            'For app login, backup, import, sync, or technical help, contact the app provider support team.',
        actions: [
          _SupportActionButton(
            icon: Icons.email_outlined,
            label: 'Email App Support',
            uri: Uri(
              scheme: 'mailto',
              path: _appProviderSupportEmail,
              queryParameters: {'subject': 'App support request'},
            ),
          ),
          const Gap(10),
          _SupportActionButton(
            icon: Icons.phone_outlined,
            label: 'Call App Support',
            uri: Uri(scheme: 'tel', path: _appProviderSupportPhone),
          ),
        ],
      ),
    );
  }

  Future<void> _openClinicSettings(BuildContext context) async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ClinicSettingsScreen()),
    );

    if (updated == true && mounted) {
      setState(() {});
    }
  }

  Future<void> _openAboutSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SimpleInfoSheet(
        title: 'About ${AppConfig.current.appName}',
        icon: Icons.info_outline_rounded,
        message: AppConfig.current.aboutMessage,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final clinicPhone = AppConfig.current.supportPhone.trim();
    final clinicEmail = AppConfig.current.supportEmail.trim();

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 24),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.primaryBorder),
            ),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 42,
                  backgroundColor: Colors.transparent,
                  child: ClinicLogo(
                    size: 78,
                    compact: true,
                    imagePath: AppConfig.current.clinicLogoPath,
                  ),
                ),
                const Gap(14),
                Text(
                  AppConfig.current.clinicName,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 18),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Gap(4),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (clinicEmail.isNotEmpty)
                      Text(
                        clinicEmail,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 13),
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    if (clinicPhone.isNotEmpty)
                      Text(
                        clinicPhone,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 13),
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.1, end: 0),
          const Gap(24),
          _MenuSection(
            title: 'Account',
            items: [
              _MenuItem(
                icon: Icons.lock_outline_rounded,
                label: 'Change Password',
                onTap: () => _openChangePasswordSheet(context),
              ),
              _MenuItem(
                icon: Icons.notifications_outlined,
                label: 'Notifications',
                onTap: () => _openNotificationsSheet(context),
              ),
            ],
          ).animate(delay: 100.ms).fadeIn(duration: 400.ms),
          const Gap(16),
          _MenuSection(
            title: 'App',
            items: [
              _MenuItem(
                icon: Icons.download_for_offline_outlined,
                label: 'Backup App Data',
                onTap: () => unawaited(widget.onBackupData()),
              ),
              _MenuItem(
                icon: Icons.upload_file_outlined,
                label: 'Import App Data',
                onTap: () => unawaited(widget.onImportData()),
              ),
              _MenuItem(
                icon: Icons.delete_outline_rounded,
                label: 'Clear This Account Data',
                onTap: () => unawaited(widget.onClearAccountData()),
              ),
              _MenuItem(
                icon: Icons.settings_outlined,
                label: 'Clinic Settings',
                onTap: () => _openClinicSettings(context),
              ),
              _MenuItem(
                icon: Icons.help_outline_rounded,
                label: 'Help & Support',
                onTap: () => _openHelpSupportSheet(context),
              ),
              _MenuItem(
                icon: Icons.info_outline_rounded,
                label: 'About ${AppConfig.current.appName}',
                onTap: () => _openAboutSheet(context),
              ),
            ],
          ).animate(delay: 160.ms).fadeIn(duration: 400.ms),
          const Gap(24),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded,
                  color: AppTheme.error, size: 18),
              label: Text(
                'Sign Out',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 15),
                  fontWeight: FontWeight.w600,
                  color: AppTheme.error,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(
                    color: AppTheme.error.withValues(alpha: 0.4), width: 1.5),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ).animate(delay: 220.ms).fadeIn(duration: 400.ms),
          const Gap(8),
          Text(
            AppConfig.current.appName,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: AppTheme.textMuted,
              letterSpacing: 0.5,
            ),
          ).animate(delay: 280.ms).fadeIn(duration: 400.ms),
          const Gap(16),
        ],
      ),
    );
  }
}

class _NotificationsSheet extends StatefulWidget {
  const _NotificationsSheet({required this.patients});

  final List<Patient> patients;

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  bool _visitReminders = true;
  bool _staffAlerts = true;
  bool _billingAlerts = true;

  int get _pendingBillCount {
    return widget.patients.fold<int>(
      0,
      (total, patient) =>
          total +
          patient.billingRecords.where((record) => !record.isPaid).length,
    );
  }

  int get _pendingBillAmount {
    return widget.patients.fold<int>(
      0,
      (total, patient) =>
          total +
          patient.billingRecords
              .where((record) => !record.isPaid)
              .fold<int>(0, (subtotal, record) => subtotal + record.amount),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _visitReminders =
          prefs.getBool(_notificationPrefsKeyVisitReminders) ?? true;
      _staffAlerts = prefs.getBool(_notificationPrefsKeyStaffAlerts) ?? true;
      _billingAlerts =
          prefs.getBool(_notificationPrefsKeyBillingAlerts) ?? true;
    });
  }

  Future<void> _savePreferences(String label, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationPrefsKeyVisitReminders, _visitReminders);
    await prefs.setBool(_notificationPrefsKeyStaffAlerts, _staffAlerts);
    await prefs.setBool(_notificationPrefsKeyBillingAlerts, _billingAlerts);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label ${value ? 'enabled' : 'disabled'}.'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingBillCount = _pendingBillCount;
    final pendingBillAmount = _pendingBillAmount;

    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Text(
            'Notifications',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(6),
          Text(
            'Choose which in-app alerts should stay enabled on this device.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 13),
              color: AppTheme.textSecondary,
              height: 1.5,
            ),
          ),
          const Gap(12),
          SwitchListTile.adaptive(
            value: _visitReminders,
            onChanged: (value) => setState(() {
              _visitReminders = value;
              _savePreferences('Visit reminders', value);
            }),
            title: const Text('Visit reminders'),
            secondary: const Icon(Icons.event_available_outlined),
          ),
          SwitchListTile.adaptive(
            value: _staffAlerts,
            onChanged: (value) => setState(() {
              _staffAlerts = value;
              _savePreferences('Staff availability alerts', value);
            }),
            title: const Text('Staff availability alerts'),
            secondary: const Icon(Icons.badge_outlined),
          ),
          SwitchListTile.adaptive(
            value: _billingAlerts,
            onChanged: (value) => setState(() {
              _billingAlerts = value;
              _savePreferences('Pending bill alerts', value);
            }),
            title: const Text('Pending bill alerts'),
            subtitle: Text(
              pendingBillCount == 0
                  ? 'No pending bills right now.'
                  : '$pendingBillCount pending ${pendingBillCount == 1 ? 'bill' : 'bills'} worth ${_formatCurrency(pendingBillAmount)}.',
            ),
            secondary: const Icon(Icons.receipt_long_outlined),
          ),
        ],
      ),
    );
  }
}

class _SupportActionButton extends StatelessWidget {
  const _SupportActionButton({
    required this.icon,
    required this.label,
    required this.uri,
  });

  final IconData icon;
  final String label;
  final Uri uri;

  Future<void> _open(BuildContext context) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // SnackBar below gives a consistent fallback.
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Unable to open $label.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: () => _open(context),
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.primary,
          side: BorderSide(color: AppTheme.primaryBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isSaving = false;
  bool _hideCurrentPassword = true;
  bool _hideNewPassword = true;
  bool _hideConfirmPassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _requiredPasswordValidator(String? value) {
    if (value == null || value.isEmpty) return 'Password is required.';
    return null;
  }

  String? _newPasswordValidator(String? value) {
    if (value == null || value.isEmpty) return 'New password is required.';
    if (value.length < 6) return 'Use at least 6 characters.';
    if (value == _currentPasswordController.text) {
      return 'New password must be different.';
    }
    return null;
  }

  String? _confirmPasswordValidator(String? value) {
    if (value == null || value.isEmpty) return 'Confirm your new password.';
    if (value != _newPasswordController.text) return 'Passwords do not match.';
    return null;
  }

  String _friendlyPasswordError(FirebaseAuthException error) {
    switch (error.code) {
      case 'wrong-password':
      case 'invalid-credential':
        return 'Current password is incorrect.';
      case 'requires-recent-login':
        return 'Please sign out, sign in again, and try changing the password.';
      case 'weak-password':
        return 'The new password is too weak.';
      case 'user-mismatch':
      case 'user-not-found':
        return 'Could not verify the signed-in account.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      default:
        return error.message ?? 'Could not update password. Please try again.';
    }
  }

  Future<void> _changePassword() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email;

    if (user == null || email == null || email.trim().isEmpty) {
      setState(() {
        _errorMessage = 'No signed-in email account was found.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final credential = EmailAuthProvider.credential(
        email: email,
        password: _currentPasswordController.text,
      );
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(_newPasswordController.text);

      if (mounted) Navigator.pop(context, true);
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = _friendlyPasswordError(error);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not update password. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  InputDecoration _passwordDecoration({
    required String label,
    required IconData icon,
    required bool hidden,
    required VoidCallback onToggle,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: IconButton(
        onPressed: onToggle,
        icon: Icon(
          hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppTheme.divider,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const Gap(20),
                  Text(
                    'Change Password',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(6),
                  Text(
                    'Enter your current password to set a new one.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Gap(20),
                  TextFormField(
                    controller: _currentPasswordController,
                    obscureText: _hideCurrentPassword,
                    textInputAction: TextInputAction.next,
                    validator: _requiredPasswordValidator,
                    decoration: _passwordDecoration(
                      label: 'Current Password',
                      icon: Icons.lock_outline_rounded,
                      hidden: _hideCurrentPassword,
                      onToggle: () {
                        setState(() {
                          _hideCurrentPassword = !_hideCurrentPassword;
                        });
                      },
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _newPasswordController,
                    obscureText: _hideNewPassword,
                    textInputAction: TextInputAction.next,
                    validator: _newPasswordValidator,
                    decoration: _passwordDecoration(
                      label: 'New Password',
                      icon: Icons.lock_reset_rounded,
                      hidden: _hideNewPassword,
                      onToggle: () {
                        setState(() {
                          _hideNewPassword = !_hideNewPassword;
                        });
                      },
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _hideConfirmPassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) =>
                        _isSaving ? null : _changePassword(),
                    validator: _confirmPasswordValidator,
                    decoration: _passwordDecoration(
                      label: 'Confirm New Password',
                      icon: Icons.verified_user_outlined,
                      hidden: _hideConfirmPassword,
                      onToggle: () {
                        setState(() {
                          _hideConfirmPassword = !_hideConfirmPassword;
                        });
                      },
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const Gap(12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppTheme.error.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 12),
                          fontWeight: FontWeight.w600,
                          color: AppTheme.error,
                        ),
                      ),
                    ),
                  ],
                  const Gap(20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _changePassword,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Update Password',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: Responsive.fontSize(context, 15),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
