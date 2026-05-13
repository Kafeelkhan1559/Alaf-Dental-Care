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
      id: 'template-root-canal',
      title: 'Root Canal Treatment Consent',
      treatmentType: 'Root Canal Treatment',
      content:
          '''I hereby consent to undergo root canal treatment as recommended by the dentist.

I understand that:
1. Root canal treatment is performed to remove infected or damaged pulp from inside the tooth
2. The procedure may require one or more appointments
3. Success rate is typically 90-95%
4. Pain relief may be experienced after the procedure
5. The tooth may require a crown or permanent restoration after treatment
6. There are risks including but not limited to:
   - Incomplete removal of infected tissue
   - Damage to the tooth root
   - Swelling or infection post-treatment
   - Need for re-treatment or extraction

I have been given the opportunity to ask questions and understand the procedure.''',
      sections: [
        'Alternative treatments have been discussed with me.',
        'I understand the risks and benefits of this treatment.',
        'I consent to local anesthesia being administered.',
      ],
    ),
    ConsentTemplate(
      id: 'template-extraction',
      title: 'Tooth Extraction Consent',
      treatmentType: 'Tooth Extraction',
      content:
          '''I hereby consent to have the tooth (or teeth) extracted as recommended by the dentist.

I understand that:
1. The tooth requires extraction due to decay, infection, or other dental issues
2. Local or general anesthesia will be administered
3. The extraction procedure may take 15-30 minutes
4. Post-operative care instructions must be followed strictly
5. Possible risks and complications include:
   - Pain, swelling, or bruising
   - Dry socket (if blood clot is dislodged)
   - Infection
   - Nerve damage (temporary or permanent)
   - Sinus perforation (if upper tooth)
6. Replacement options will be discussed after healing

I have been informed of alternatives to extraction and choose to proceed.''',
      sections: [
        'I will follow all post-extraction care instructions.',
        'I understand the healing period is typically 7-10 days.',
        'I consent to anesthesia and all necessary procedures.',
      ],
    ),
    ConsentTemplate(
      id: 'template-implant',
      title: 'Dental Implant Consent',
      treatmentType: 'Dental Implant',
      content:
          '''I hereby consent to undergo dental implant placement as discussed.

I understand that:
1. Dental implant is a surgical procedure to replace missing tooth/teeth
2. The procedure involves implant placement, osseointegration (3-6 months), and crown placement
3. Success rates are 95%+ with proper care
4. Multiple appointments and follow-ups will be required
5. Potential risks include:
   - Infection or implant failure
   - Nerve or blood vessel damage
   - Sinus problems (upper implants)
   - Allergic reactions
   - Implant rejection
6. Proper oral hygiene is essential for implant longevity

I have discussed all alternatives and choose to proceed with implant therapy.''',
      sections: [
        'I understand the long-term commitment to oral hygiene.',
        'I will attend all required follow-up appointments.',
        'I consent to the surgical procedure and anesthesia.',
      ],
    ),
    ConsentTemplate(
      id: 'template-cosmetic',
      title: 'Cosmetic Dental Procedure Consent',
      treatmentType: 'Cosmetic Procedure',
      content: '''I hereby consent to undergo cosmetic dental treatment.

I understand that:
1. This procedure is elective and for cosmetic improvement
2. Results are based on individual factors and may vary
3. The procedure may require maintenance or replacement
4. Possible side effects include temporary sensitivity or soreness
5. The dentist has explained the expected outcome

I have realistic expectations and understand that perfection cannot be guaranteed.

I accept full responsibility for the outcomes of this elective procedure.''',
      sections: [
        'I have viewed before/after examples.',
        'I understand the maintenance requirements.',
        'I consent to this elective cosmetic procedure.',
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
            const Gap(16),
            Text(
              'The form will be:',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
            ),
            const Gap(8),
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
        title: template.title,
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
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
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
                  const Gap(12),
                  ..._defaultTemplates.map((template) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: () => _createConsentForm(template),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.all(14),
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
                                    fontSize: Responsive.fontSize(context, 13),
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                const Gap(4),
                                Text(
                                  'Treatment: ${template.treatmentType}',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: Responsive.fontSize(context, 11),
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
                  const Gap(24),
                  Text(
                    'Existing Consent Forms',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 16),
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(12),
                  if (_consentForms.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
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
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () => _showFormDetails(form),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                border: Border.all(color: AppTheme.divider),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          form.title,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: Responsive.fontSize(
                                                context, 13),
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: statusColor
                                              .withAlpha((0.1 * 255).round()),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          form.status.toUpperCase(),
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: Responsive.fontSize(
                                                context, 10),
                                            fontWeight: FontWeight.w700,
                                            color: statusColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Gap(8),
                                  Row(
                                    children: [
                                      Icon(Icons.calendar_today,
                                          size: 14,
                                          color: AppTheme.textSecondary),
                                      const Gap(4),
                                      Text(
                                        DateFormat('MMM dd, yyyy')
                                            .format(form.createdAt),
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize:
                                              Responsive.fontSize(context, 11),
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                      const Gap(16),
                                      Icon(Icons.visibility,
                                          size: 14,
                                          color: AppTheme.textSecondary),
                                      const Gap(4),
                                      Text(
                                        '${form.viewCount} views',
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize:
                                              Responsive.fontSize(context, 11),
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
              padding: const EdgeInsets.all(16),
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
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ConsentFormViewer(form: form),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
