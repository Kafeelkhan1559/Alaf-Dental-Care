import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../models/app_config.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/dental_logo.dart';

class ClinicSettingsScreen extends StatefulWidget {
  const ClinicSettingsScreen({super.key});

  @override
  State<ClinicSettingsScreen> createState() => _ClinicSettingsScreenState();
}

class _ClinicSettingsScreenState extends State<ClinicSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _appNameController;
  late TextEditingController _clinicNameController;
  late TextEditingController _supportEmailController;
  late TextEditingController _supportPhoneController;
  late TextEditingController _consentUrlController;
  late TextEditingController _consentMessageController;
  String? _clinicLogoPath;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final current = AppConfig.current;
    _appNameController = TextEditingController(text: current.appName);
    _clinicNameController = TextEditingController(text: current.clinicName);
    _supportEmailController = TextEditingController(text: current.supportEmail);
    _supportPhoneController = TextEditingController(text: current.supportPhone);
    _consentUrlController = TextEditingController(text: current.consentShareBaseUrl);
    _consentMessageController = TextEditingController(text: current.consentMessageTemplate);
    _clinicLogoPath = current.clinicLogoPath;
  }

  @override
  void dispose() {
    _appNameController.dispose();
    _clinicNameController.dispose();
    _supportEmailController.dispose();
    _supportPhoneController.dispose();
    _consentUrlController.dispose();
    _consentMessageController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final updatedConfig = AppConfig(
      appName: _appNameController.text.trim(),
      clinicName: _clinicNameController.text.trim(),
      supportEmail: _supportEmailController.text.trim(),
      supportPhone: _supportPhoneController.text.trim(),
      supportEmailSubject: AppConfig.current.supportEmailSubject,
      consentShareBaseUrl: _consentUrlController.text.trim(),
      backupMethodChannel: AppConfig.current.backupMethodChannel,
      backupFilePrefix: AppConfig.current.backupFilePrefix,
      backupDirectoryName: AppConfig.current.backupDirectoryName,
      aboutMessage: AppConfig.current.aboutMessage,
      helpSupportMessage: AppConfig.current.helpSupportMessage,
      consentMessageTemplate: _consentMessageController.text.trim(),
      clinicLogoPath: _clinicLogoPath ?? '',
    );

    await updatedConfig.saveToPreferences();
    AppConfig.current = updatedConfig;

    if (!mounted) return;
    setState(() => _isSaving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Clinic settings saved.'),
        backgroundColor: AppTheme.success,
      ),
    );
    Navigator.of(context).pop(true);
  }

  String? _validateRequired(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'This field is required.';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final trimmed = value.trim();
    if (!trimmed.contains('@') || !trimmed.contains('.')) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  String? _validateUrl(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter the consent link base URL.';
    }
    final uri = Uri.tryParse(value.trim());
    if (uri == null || (!uri.hasScheme && !value.trim().startsWith('http')) || !uri.hasAbsolutePath) {
      return 'Enter a valid URL.';
    }
    return null;
  }

  Future<void> _selectLogo() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;

    setState(() {
      _clinicLogoPath = picked.path;
    });
  }

  Widget _buildLogoSelector(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Clinic Logo',
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 13),
            fontWeight: FontWeight.w700,
          ),
        ),
        const Gap(10),
        Row(
          children: [
            DentalLogo(
              size: 62,
              compact: true,
              imagePath: _clinicLogoPath,
            ),
            const Gap(12),
            Expanded(
              child: ElevatedButton(
                onPressed: _selectLogo,
                child: Text('Select Logo',
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppConfig.current.appName),
        automaticallyImplyLeading: true,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Clinic Settings',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 24),
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Gap(16),
              Text(
                'Customize clinic branding, support contacts, and consent sharing from within the app.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 14),
                  color: AppTheme.textSecondary,
                  height: 1.6,
                ),
              ),
              const Gap(24),
              _buildTextField(
                controller: _appNameController,
                label: 'App Brand Name',
                hintText: 'Dental Clinic Assistant',
                validator: _validateRequired,
              ),
              const Gap(18),
              _buildTextField(
                controller: _clinicNameController,
                label: 'Clinic Name',
                hintText: 'Your Dental Clinic',
                validator: _validateRequired,
              ),
              const Gap(18),
              _buildTextField(
                controller: _supportEmailController,
                label: 'Support Email',
                hintText: 'support@yourclinic.com',
                validator: _validateEmail,
                keyboardType: TextInputType.emailAddress,
              ),
              const Gap(18),
              _buildTextField(
                controller: _supportPhoneController,
                label: 'Support Phone',
                hintText: '+000000000000',
                keyboardType: TextInputType.phone,
              ),
              const Gap(18),
              _buildLogoSelector(context),
              const Gap(18),
              _buildTextField(
                controller: _consentUrlController,
                label: 'Consent Link Base URL',
                hintText: 'https://yourclinic.app/consent',
                validator: _validateUrl,
                keyboardType: TextInputType.url,
              ),
              const Gap(18),
              _buildTextField(
                controller: _consentMessageController,
                label: 'Consent Message Template',
                hintText: 'Please review and sign your dental consent form: {link}',
                validator: _validateRequired,
                maxLines: 4,
                keyboardType: TextInputType.multiline,
              ),
              const Gap(32),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveSettings,
                  child: _isSaving
                      ? const CircularProgressIndicator()
                      : Text('Save Settings',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                          )),
                ),
              ),
              const Gap(16),
              TextButton(
                onPressed: _isSaving
                    ? null
                    : () {
                        setState(() {
                          final defaultConfig = AppConfig.defaultConfig;
                          _appNameController.text = defaultConfig.appName;
                          _clinicNameController.text = defaultConfig.clinicName;
                          _supportEmailController.text = defaultConfig.supportEmail;
                          _supportPhoneController.text = defaultConfig.supportPhone;
                          _consentUrlController.text = defaultConfig.consentShareBaseUrl;
                          _consentMessageController.text = defaultConfig.consentMessageTemplate;
                          _clinicLogoPath = defaultConfig.clinicLogoPath;
                        });
                      },
                child: Text('Reset to default',
                    style: GoogleFonts.plusJakartaSans(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w600,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hintText,
    String? Function(String?)? validator,
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 13),
            fontWeight: FontWeight.w700,
          ),
        ),
        const Gap(8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: validator,
          maxLines: maxLines,
          minLines: maxLines > 1 ? 3 : 1,
          decoration: InputDecoration(
            hintText: hintText,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          ),
        ),
      ],
    );
  }
}
