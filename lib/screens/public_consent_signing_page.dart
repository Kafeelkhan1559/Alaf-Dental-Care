import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/consent_form.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';
import '../widgets/app_icon_loader.dart';
import '../widgets/consent_widgets.dart';

// ─── Public Consent Signing Page ──────────────────────────────────────────────

class PublicConsentSigningPage extends StatefulWidget {
  const PublicConsentSigningPage({
    super.key,
    required this.consentId,
    required this.userUid,
  });

  final String consentId;
  final String userUid;

  @override
  State<PublicConsentSigningPage> createState() =>
      _PublicConsentSigningPageState();
}

class _PublicConsentSigningPageState extends State<PublicConsentSigningPage> {
  ConsentForm? _form;
  bool _isLoading = true;
  bool _isAgreed = false;
  Uint8List? _signatureData;
  String? _signatureMethod;

  @override
  void initState() {
    super.initState();
    _loadConsentForm();
  }

  Future<void> _loadConsentForm() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userUid)
          .collection('consent_forms')
          .doc(widget.consentId)
          .get();

      if (!snapshot.exists) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Consent form not found')),
          );
          Navigator.pop(context);
        }
        return;
      }

      final form =
          ConsentForm.fromJson({...snapshot.data()!, 'id': snapshot.id});

      // Check expiry
      if (form.expiresAt.isBefore(DateTime.now())) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('This consent form has expired')),
          );
          Navigator.pop(context);
        }
        return;
      }

      // Record view
      final updatedViewedAt = [...form.viewedAt, DateTime.now()];
      await snapshot.reference.update({
        'viewedAt': updatedViewedAt.map((d) => Timestamp.fromDate(d)).toList(),
        'viewCount': FieldValue.increment(1),
      });

      if (!mounted) return;
      setState(() {
        _form = form;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading form: $e')),
        );
      }
    }
  }

  Future<void> _submitSignature() async {
    if (!_isAgreed || _signatureData == null || _signatureMethod == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please agree to terms and provide signature'),
        ),
      );
      return;
    }

    try {
      final deviceInfo = DeviceInfoPlugin();
      String deviceInfoStr = 'Unknown Device';
      try {
        if (Theme.of(context).platform == TargetPlatform.android) {
          final androidInfo = await deviceInfo.androidInfo;
          deviceInfoStr =
              '${androidInfo.manufacturer} ${androidInfo.model} (Android ${androidInfo.version.release})';
        } else if (Theme.of(context).platform == TargetPlatform.iOS) {
          final iosInfo = await deviceInfo.iosInfo;
          deviceInfoStr = '${iosInfo.systemName} ${iosInfo.systemVersion}';
        }
      } catch (_) {}

      final signature = ESignature(
        data: base64Encode(_signatureData!),
        method: _signatureMethod!,
        timestamp: DateTime.now(),
        ipAddress: '0.0.0.0', // Would be actual IP in production
        deviceInfo: deviceInfoStr,
        signedByName: _form?.patientName,
      );

      final updatedForm = _form!.copyWith(
        status: 'signed',
        signature: signature,
        signedAt: DateTime.now(),
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userUid)
          .collection('consent_forms')
          .doc(widget.consentId)
          .update(updatedForm.toJson());

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Consent form signed successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting signature: $e')),
        );
      }
    }
  }

  void _onSignatureCaptured(Uint8List data, String method) {
    setState(() {
      _signatureData = data;
      _signatureMethod = method;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Consent Form')),
        body: const AppIconLoader(),
      );
    }

    if (_form == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Consent Form')),
        body: const Center(child: Text('Form not found')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Digital Consent'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(Responsive.size(context, 16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConsentFormViewer(form: _form!),
                Gap(Responsive.size(context, 20)),
                CheckboxListTile(
                  value: _isAgreed,
                  onChanged: (value) {
                    setState(() => _isAgreed = value ?? false);
                  },
                  title: Text(
                    'I agree to the terms and conditions above',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  checkColor: Colors.white,
                  activeColor: AppTheme.primary,
                ),
                Gap(Responsive.size(context, 20)),
                if (_signatureData == null)
                  SignaturePadWidget(
                    onSignatureCaptured: _onSignatureCaptured,
                  )
                else ...[
                  Text(
                    'Signature Captured',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 14),
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Gap(Responsive.size(context, 12)),
                  Container(
                    height: Responsive.size(context, 120),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppTheme.divider),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: _signatureMethod == 'typed'
                        ? Center(
                            child: Text(
                              _form!.patientName,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 24,
                                fontStyle: FontStyle.italic,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          )
                        : Image.memory(
                            _signatureData!,
                            fit: BoxFit.contain,
                          ),
                  ),
                  Gap(Responsive.size(context, 12)),
                  OutlinedButton(
                    onPressed: () => setState(() {
                      _signatureData = null;
                      _signatureMethod = null;
                    }),
                    child: const Text('Retake Signature'),
                  ),
                  Gap(Responsive.size(context, 20)),
                ],
                SizedBox(
                  width: double.infinity,
                  height: Responsive.size(context, 50),
                  child: ElevatedButton(
                    onPressed: _isAgreed && _signatureData != null
                        ? _submitSignature
                        : null,
                    child: const Text('Submit & Sign'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
