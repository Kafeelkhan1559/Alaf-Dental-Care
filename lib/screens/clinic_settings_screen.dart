import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

import '../models/app_config.dart';
import '../services/clinic_service.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/clinic_logo.dart';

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
    _clinicLogoPath = current.clinicLogoPath;
  }

  @override
  void dispose() {
    _appNameController.dispose();
    _clinicNameController.dispose();
    _supportEmailController.dispose();
    _supportPhoneController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final clinicName = _clinicNameController.text.trim();
    final appName = _appNameController.text.trim();
    final updatedConfig = AppConfig.current.copyWith(
      appName: appName,
      clinicName: clinicName,
      supportEmail: _supportEmailController.text.trim(),
      supportPhone: _supportPhoneController.text.trim(),
      supportEmailSubject: '$clinicName contact request',
      aboutMessage:
          '$appName helps manage patients, visits, staff availability, clinical notes, and billing from one mobile workspace.',
      clinicLogoPath: _clinicLogoPath ?? '',
    );

    try {
      await ClinicService.saveAppConfig(config: updatedConfig);
    } catch (_) {
      await updatedConfig.saveToPreferences();
      AppConfig.current = updatedConfig;
    }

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
          'Clinic Logo & In-App Icon',
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 13),
            fontWeight: FontWeight.w700,
          ),
        ),
        Gap(Responsive.size(context, 4)),
        Text(
          'Used on the Flutter splash screen, login screen, and app header. The installed launcher icon uses the generic clinic icon bundled with the app.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 12),
            color: AppTheme.textSecondary,
            height: 1.4,
          ),
        ),
        Gap(Responsive.size(context, 10)),
        Row(
          children: [
            ClinicLogo(
              size: Responsive.size(context, 62),
              compact: true,
              imagePath: _clinicLogoPath,
            ),
            Gap(Responsive.size(context, 12)),
            Expanded(
              child: ElevatedButton(
                onPressed: _selectLogo,
                child: Text('Select Logo',
                    style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700)),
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: hPad,
              vertical: Responsive.size(context, 24),
            ),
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
                  Gap(Responsive.size(context, 16)),
                  Text(
                    'Customize clinic branding and clinic contacts from within the app.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 14),
                      color: AppTheme.textSecondary,
                      height: 1.6,
                    ),
                  ),
                  Gap(Responsive.size(context, 24)),
                  _buildTextField(
                    controller: _appNameController,
                    label: 'App Brand Name',
                    hintText: 'Clinic Assistant',
                    validator: _validateRequired,
                  ),
                  Gap(Responsive.size(context, 18)),
                  _buildTextField(
                    controller: _clinicNameController,
                    label: 'Clinic Name',
                    hintText: 'Your Clinic',
                    validator: _validateRequired,
                  ),
                  Gap(Responsive.size(context, 18)),
                  _buildTextField(
                    controller: _supportEmailController,
                    label: 'Clinic Email ID',
                    hintText: 'frontdesk@yourclinic.com',
                    validator: _validateEmail,
                    keyboardType: TextInputType.emailAddress,
                  ),
                  Gap(Responsive.size(context, 18)),
                  _buildTextField(
                    controller: _supportPhoneController,
                    label: 'Clinic Phone Number',
                    hintText: '+91 9876543210',
                    keyboardType: TextInputType.phone,
                  ),
                  Gap(Responsive.size(context, 18)),
                  _buildLogoSelector(context),
                  Gap(Responsive.size(context, 32)),
                  SizedBox(
                    width: double.infinity,
                    height: Responsive.size(context, 52),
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
                  Gap(Responsive.size(context, 16)),
                  TextButton(
                    onPressed: _isSaving
                        ? null
                        : () {
                            setState(() {
                              final defaultConfig = AppConfig.defaultConfig;
                              _appNameController.text = defaultConfig.appName;
                              _clinicNameController.text =
                                  defaultConfig.clinicName;
                              _supportEmailController.text =
                                  defaultConfig.supportEmail;
                              _supportPhoneController.text =
                                  defaultConfig.supportPhone;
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
        Gap(Responsive.size(context, 8)),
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
            contentPadding: EdgeInsets.symmetric(
              horizontal: Responsive.size(context, 16),
              vertical: Responsive.size(context, 16),
            ),
          ),
        ),
      ],
    );
  }
}
