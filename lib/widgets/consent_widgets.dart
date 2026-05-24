import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:signature/signature.dart';

import '../models/consent_form.dart';
import '../theme/app_theme.dart';
import '../utils/responsive.dart';

// ─── Signature Pad Widget ──────────────────────────────────────────────────────

class SignaturePadWidget extends StatefulWidget {
  const SignaturePadWidget({
    super.key,
    required this.onSignatureCaptured,
    this.signatureMethod = 'canvas',
  });

  final Function(Uint8List, String) onSignatureCaptured; // (imageData, method)
  final String signatureMethod; // 'canvas', 'photo', 'typed'

  @override
  State<SignaturePadWidget> createState() => _SignaturePadWidgetState();
}

class _SignaturePadWidgetState extends State<SignaturePadWidget> {
  late SignatureController _controller;
  final ImagePicker _picker = ImagePicker();
  String _selectedMethod = 'canvas';
  final _typedNameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedMethod = widget.signatureMethod;
    _controller = SignatureController(
      penStrokeWidth: 3,
      penColor: AppTheme.textPrimary,
      exportBackgroundColor: Colors.white,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _typedNameController.dispose();
    super.dispose();
  }

  Future<void> _capturePhotoSignature() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.camera);
    if (image != null) {
      final bytes = await image.readAsBytes();
      widget.onSignatureCaptured(bytes, 'photo');
    }
  }

  Future<void> _captureCanvasSignature() async {
    if (!_controller.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please draw your signature')),
      );
      return;
    }

    final signature = await _controller.toPngBytes();
    if (signature != null) {
      widget.onSignatureCaptured(signature, 'canvas');
    }
  }

  void _captureTypedSignature() {
    if (_typedNameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name')),
      );
      return;
    }

    final text = _typedNameController.text;
    final bytes = utf8.encode(text);
    widget.onSignatureCaptured(Uint8List.fromList(bytes), 'typed');
  }

  void _clearCanvas() {
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Capture Signature',
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 16),
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const Gap(16),
        DefaultTabController(
          length: 3,
          child: Column(
            children: [
              TabBar(
                onTap: (index) {
                  setState(() {
                    _selectedMethod = ['canvas', 'photo', 'typed'][index];
                  });
                },
                tabs: const [
                  Tab(icon: Icon(Icons.draw), text: 'Draw'),
                  Tab(icon: Icon(Icons.photo_camera), text: 'Photo'),
                  Tab(icon: Icon(Icons.text_fields), text: 'Type'),
                ],
              ),
              const Gap(16),
              IndexedStack(
                index: ['canvas', 'photo', 'typed'].indexOf(_selectedMethod),
                children: [
                  // Canvas Signature
                  Column(
                    children: [
                      Container(
                        height: 200,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppTheme.divider),
                          borderRadius: BorderRadius.circular(12),
                          color: Colors.white,
                        ),
                        child: Signature(
                          controller: _controller,
                          backgroundColor: Colors.white,
                        ),
                      ),
                      const Gap(12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _clearCanvas,
                              icon: const Icon(Icons.clear),
                              label: const Text('Clear'),
                            ),
                          ),
                          const Gap(12),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _captureCanvasSignature,
                              icon: const Icon(Icons.check),
                              label: const Text('Confirm'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Photo Signature
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 200,
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: AppTheme.divider),
                            borderRadius: BorderRadius.circular(12),
                            color: AppTheme.primaryLight,
                          ),
                          child: Center(
                            child: Icon(
                              Icons.photo_camera_outlined,
                              size: 64,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      const Gap(12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _capturePhotoSignature,
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Take Photo'),
                        ),
                      ),
                    ],
                  ),
                  // Typed Signature
                  Column(
                    children: [
                      TextField(
                        controller: _typedNameController,
                        decoration: InputDecoration(
                          labelText: 'Your Full Name',
                          hintText: 'Enter your name as signature',
                          prefixIcon: const Icon(Icons.person),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const Gap(12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _captureTypedSignature,
                          icon: const Icon(Icons.check),
                          label: const Text('Confirm Signature'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Consent Form Viewer ────────────────────────────────────────────────────────

class ConsentFormViewer extends StatelessWidget {
  const ConsentFormViewer({
    super.key,
    required this.form,
    this.isSignedView = false,
    this.signatureImageBase64,
  });

  final ConsentForm form;
  final bool isSignedView;
  final String? signatureImageBase64;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primaryBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  form.title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 18),
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Gap(6),
                Text(
                  'Treatment: ${form.treatmentType}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 12),
                    color: AppTheme.textSecondary,
                  ),
                ),
                const Gap(8),
                Row(
                  children: [
                    Text(
                      'Patient: ',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 12),
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '${form.patientName} (Age: ${form.patientAge})',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 12),
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Gap(20),
          // Content
          Text(
            form.content,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 13),
              height: 1.6,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(20),
          // Sections
          if (form.sections.isNotEmpty) ...[
            for (final section in form.sections) ...[
              Text(
                section,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 13),
                  height: 1.6,
                  color: AppTheme.textPrimary,
                ),
              ),
              const Gap(12),
            ]
          ],
          // Signature Display
          if (isSignedView && signatureImageBase64 != null) ...[
            const Divider(),
            const Gap(16),
            Text(
              'Digital Signature',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 14),
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const Gap(12),
            if (form.signature?.method == 'canvas' ||
                form.signature?.method == 'photo') ...[
              Container(
                width: double.infinity,
                height: 150,
                decoration: BoxDecoration(
                  border: Border.all(color: AppTheme.divider),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Image.memory(
                  base64Decode(signatureImageBase64!),
                  fit: BoxFit.contain,
                ),
              ),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: AppTheme.divider),
                  borderRadius: BorderRadius.circular(12),
                  color: AppTheme.primaryLight,
                ),
                child: Text(
                  form.signature?.signedByName ?? 'Digitally Signed',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 18),
                    fontStyle: FontStyle.italic,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
            const Gap(12),
            Text(
              'Signed on: ${DateFormat('MMM dd, yyyy • hh:mm a').format(form.signedAt ?? DateTime.now())}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 11),
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── QR Code Share Sheet ────────────────────────────────────────────────────────

class ConsentQRCodeSheet extends StatelessWidget {
  const ConsentQRCodeSheet({
    super.key,
    required this.form,
  });

  final ConsentForm form;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'Share Consent Form',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 18),
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.divider),
            ),
            child: QrImageView(
              data: form.shareLink,
              version: QrVersions.auto,
              size: 220,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: AppTheme.textPrimary,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          const Gap(20),
          Text(
            'Patient can scan this QR code or use the link:',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 12),
              color: AppTheme.textSecondary,
            ),
          ),
          const Gap(12),
          SelectableText(
            form.shareLink,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 11),
              color: AppTheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Gap(20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
              const Gap(12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await Share.share(form.shareLink);
                    } catch (_) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Unable to open share sheet. Link copied to clipboard.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.share),
                  label: const Text('Share Link'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
