import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../models/app_config.dart';
import '../models/consent_form.dart';
import '../models/patient.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/app_icon_loader.dart';
import '../widgets/consent_widgets.dart';

// ─── Consent Forms Management Screen ──────────────────────────────────────────

class ConsentFormsScreen extends StatefulWidget {
  const ConsentFormsScreen({
    super.key,
    required this.patient,
    required this.onSaveConsent,
  });

  final Patient patient;
  final Function(ConsentForm) onSaveConsent;

  @override
  State<ConsentFormsScreen> createState() => _ConsentFormsScreenState();
}

class _ConsentFormsScreenState extends State<ConsentFormsScreen> {
  List<ConsentForm> _consentForms = [];
  bool _isLoading = true;

  static final List<ConsentTemplate> _defaultTemplates = [
    ConsentTemplate(
      id: 'template-general-treatment',
      title: 'General Treatment Consent',
      treatmentType: 'General Treatment',
      content:
          '''I hereby consent to undergo treatment as recommended by the clinician.

I understand that:
1. Treatment is recommended based on my clinical condition and care needs
2. The treatment may require one or more appointments
3. Expected benefits, risks, and alternatives have been explained
4. Results may vary based on individual health factors
5. Follow-up care may be required after treatment
6. Possible risks include discomfort, side effects, infection, or need for further care

I have been given the opportunity to ask questions and understand the procedure.''',
      sections: [
        'Alternative treatments have been discussed with me.',
        'I understand the risks and benefits of this treatment.',
        'I consent to clinically necessary care being provided.',
      ],
    ),
    ConsentTemplate(
      id: 'template-minor-procedure',
      title: 'Minor Procedure Consent',
      treatmentType: 'Minor Procedure',
      content: '''I hereby consent to undergo the recommended procedure.

I understand that:
1. The procedure is recommended for my current health condition
2. Local anesthesia, medicines, or supportive care may be used if needed
3. Procedure time and recovery can vary
4. Post-procedure care instructions must be followed strictly
5. Possible risks and complications include:
   - Pain, swelling, bruising, or bleeding
   - Infection
   - Allergic reaction or medicine side effects
   - Need for additional treatment
6. Follow-up options will be discussed after the procedure

I have been informed of alternatives and choose to proceed.''',
      sections: [
        'I will follow all post-procedure care instructions.',
        'I understand recovery time may vary.',
        'I consent to anesthesia, medicines, and necessary procedure steps.',
      ],
    ),
    ConsentTemplate(
      id: 'template-diagnostics',
      title: 'Diagnostic Test Consent',
      treatmentType: 'Diagnostic Test',
      content:
          '''I hereby consent to undergo the recommended diagnostic tests or imaging.

I understand that:
1. Tests or imaging help the clinician diagnose and plan care
2. The test may involve samples, scans, measurements, or clinical photographs
3. Results may require interpretation and additional follow-up
4. Multiple tests or repeat testing may be required
5. Potential risks include:
   - Minor discomfort
   - Allergic reaction to contrast or materials, where applicable
   - Incidental findings requiring further evaluation
6. My records will be handled according to clinic privacy practices

I have discussed the test purpose and choose to proceed.''',
      sections: [
        'I understand why the diagnostic test is recommended.',
        'I will attend required follow-up appointments.',
        'I consent to clinically necessary tests or imaging.',
      ],
    ),
    ConsentTemplate(
      id: 'template-elective',
      title: 'Elective Procedure Consent',
      treatmentType: 'Elective Procedure',
      content: '''I hereby consent to undergo an elective clinical procedure.

I understand that:
1. This procedure is elective and intended for agreed clinical or personal goals
2. Results are based on individual factors and may vary
3. The procedure may require maintenance or replacement
4. Possible side effects include temporary sensitivity or soreness
5. The clinician has explained the expected outcome

I have realistic expectations and understand that perfection cannot be guaranteed.

I accept full responsibility for the outcomes of this elective procedure.''',
      sections: [
        'I understand the expected outcome and limitations.',
        'I understand the follow-up or maintenance requirements.',
        'I consent to this elective procedure.',
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadConsentForms();
  }

  Future<void> _loadConsentForms() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('consent_forms')
          .where('patientId', isEqualTo: widget.patient.id)
          .orderBy('createdAt', descending: true)
          .get();

      if (!mounted) return;
      setState(() {
        _consentForms = snapshot.docs
            .map((doc) => ConsentForm.fromJson({...doc.data(), 'id': doc.id}))
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading forms: $e')),
        );
      }
    }
  }

  Future<void> _createConsentForm(ConsentTemplate template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(template.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Create consent form for ${widget.patient.name}?'),
            Gap(Responsive.size(context, 16)),
            Text(
              'The form will be:',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
            ),
            Gap(Responsive.size(context, 8)),
            const Text(
                '• Generated with patient details\n• Assigned a unique share link\n• Ready to send to patient'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final now = DateTime.now();
      final formId = FirebaseFirestore.instance.collection('_').doc().id;
      final shareLink = AppConfig.current.consentShareLink(
        userUid: user.uid,
        consentId: formId,
      );

      final form = ConsentForm(
        id: formId,
        patientId: widget.patient.id,
        patientName: widget.patient.name,
        patientPhone: widget.patient.phone,
        patientAge: widget.patient.age,
        templateId: template.id,
        treatmentType: template.treatmentType,
        title: AppConfig.current.clinicName,
        content: template.content,
        sections: template.sections,
        shareLink: shareLink,
        createdBy: user.uid,
        createdAt: now,
        status: 'pending',
        expiresAt: now.add(const Duration(days: 7)),
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('consent_forms')
          .doc(formId)
          .set(form.toJson());

      if (!mounted) return;
      setState(() => _consentForms.insert(0, form));

      widget.onSaveConsent(form);

      // Show QR code share sheet
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        builder: (context) => ConsentQRCodeSheet(form: form),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error creating form: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('Consent Forms - ${widget.patient.name}'),
      ),
      body: _isLoading
          ? const AppIconLoader()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(hPad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Create New Consent Form',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 16),
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Gap(Responsive.size(context, 12)),
                      ..._defaultTemplates.map((template) {
                        return Padding(
                          padding: EdgeInsets.only(
                              bottom: Responsive.size(context, 10)),
                          child: Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              onTap: () => _createConsentForm(template),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                padding: EdgeInsets.all(
                                    Responsive.size(context, 14)),
                                decoration: BoxDecoration(
                                  border: Border.all(color: AppTheme.divider),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      template.title,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize:
                                            Responsive.fontSize(context, 13),
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                    Gap(Responsive.size(context, 4)),
                                    Text(
                                      'Treatment: ${template.treatmentType}',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize:
                                            Responsive.fontSize(context, 11),
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                      Gap(Responsive.size(context, 24)),
                      Text(
                        'Existing Consent Forms',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 16),
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Gap(Responsive.size(context, 12)),
                      if (_consentForms.isEmpty)
                        Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                                vertical: Responsive.size(context, 32)),
                            child: Text(
                              'No consent forms yet',
                              style: GoogleFonts.plusJakartaSans(
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        )
                      else
                        ..._consentForms.map((form) {
                          final statusColor = form.status == 'signed'
                              ? Colors.green
                              : form.status == 'declined'
                                  ? Colors.red
                                  : AppTheme.primary;

                          return Padding(
                            padding: EdgeInsets.only(
                                bottom: Responsive.size(context, 10)),
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                onTap: () => _showFormDetails(form),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: EdgeInsets.all(
                                      Responsive.size(context, 14)),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: AppTheme.divider),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              form.title,
                                              style:
                                                  GoogleFonts.plusJakartaSans(
                                                fontSize: Responsive.fontSize(
                                                    context, 13),
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.textPrimary,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: EdgeInsets.symmetric(
                                              horizontal:
                                                  Responsive.size(context, 10),
                                              vertical:
                                                  Responsive.size(context, 4),
                                            ),
                                            decoration: BoxDecoration(
                                              color: statusColor.withAlpha(
                                                  (0.1 * 255).round()),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              form.status.toUpperCase(),
                                              style:
                                                  GoogleFonts.plusJakartaSans(
                                                fontSize: Responsive.fontSize(
                                                    context, 10),
                                                fontWeight: FontWeight.w700,
                                                color: statusColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Gap(Responsive.size(context, 8)),
                                      Row(
                                        children: [
                                          Icon(Icons.calendar_today,
                                              size:
                                                  Responsive.size(context, 14),
                                              color: AppTheme.textSecondary),
                                          Gap(Responsive.size(context, 4)),
                                          Text(
                                            DateFormat('MMM dd, yyyy')
                                                .format(form.createdAt),
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: Responsive.fontSize(
                                                  context, 11),
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                          Gap(Responsive.size(context, 16)),
                                          Icon(Icons.visibility,
                                              size:
                                                  Responsive.size(context, 14),
                                              color: AppTheme.textSecondary),
                                          Gap(Responsive.size(context, 4)),
                                          Text(
                                            '${form.viewCount} views',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: Responsive.fontSize(
                                                  context, 11),
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  void _showFormDetails(ConsentForm form) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.9,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.all(Responsive.size(context, 16)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Form Details',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 16),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                    horizontal: Responsive.size(context, 16)),
                child: ConsentFormViewer(form: form),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
