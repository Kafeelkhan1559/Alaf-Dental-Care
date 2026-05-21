part of '../patients_screen.dart';

// ─── Add Patient Sheet ────────────────────────────────────────────────────────

class _AddPatientSheet extends StatefulWidget {
  const _AddPatientSheet({
    required this.nextPatientNumber,
    this.patient,
  });

  final int nextPatientNumber;
  final Patient? patient;

  @override
  State<_AddPatientSheet> createState() => _AddPatientSheetState();
}

class _AddPatientSheetState extends State<_AddPatientSheet> {
  static const String _customTreatmentsPrefsKey =
      'patient_custom_treatments_v1';

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _phoneController = TextEditingController();
  final _nextVisitController = TextEditingController();
  final _finalizedAmountController = TextEditingController();
  final _customDiagnosisController = TextEditingController();
  final _currentMedicationsController = TextEditingController();
  final _socialHistoryController = TextEditingController();
  final Set<String> _agreedConsentConditions = {
    ..._defaultConsentConditions,
  };

  // ── Treatment plan controllers ──
  final _customTreatmentController = TextEditingController();
  String? _selectedTreatmentDropdown;
  final List<String> _selectedTreatments = [];
  List<String> _savedCustomTreatments = const [];
  final Set<String> _selectedToothNumbers = {};

  String _gender = 'Female';
  final List<String> _selectedDiagnoses = [];
  bool get _isEditing => widget.patient != null;

  // ── Common treatment options ──
  static const List<String> _commonTreatments = [
    'General Consultation',
    'Follow-up Visit',
    'Preventive Screening',
    'Diagnostic Review',
    'Medication Review',
    'Minor Procedure',
    'Wound Care',
    'Dressing Change',
    'Injection / Infusion',
    'Physiotherapy Session',
    'Counseling Session',
    'Lab Test Review',
    'Imaging / Scan Review',
    'Chronic Care Management',
    'Vaccination',
    'Health Checkup',
    'Pre-operative Assessment',
    'Post-operative Review',
    'Specialist Referral',
    'Emergency Consultation',
  ];

  List<String> get _treatmentOptions {
    final options = <String>[..._commonTreatments];
    for (final treatment in _savedCustomTreatments) {
      final exists =
          options.any((item) => item.toLowerCase() == treatment.toLowerCase());
      if (!exists) options.add(treatment);
    }
    return options;
  }

  static const List<String> _commonDiagnoses = [
    'Hypertension',
    'Diabetes',
    'Asthma',
    'COPD',
    'Anxiety',
    'Depression',
    'Arthritis',
    'Migraine',
  ];

  @override
  void initState() {
    super.initState();
    _loadSavedCustomTreatments();

    final patient = widget.patient;
    if (patient == null) return;

    _nameController.text = patient.name;
    _ageController.text = patient.age.toString();
    _phoneController.text = patient.phone;
    _nextVisitController.text = patient.nextVisit;
    _finalizedAmountController.text = patient.finalizedTreatmentAmount <= 0
        ? ''
        : patient.finalizedTreatmentAmount.toString();
    _currentMedicationsController.text = patient.currentMedications;
    _socialHistoryController.text = patient.socialHistory;
    _gender = patient.gender;
    _selectedDiagnoses.addAll(patient.diagnoses);
    _selectedTreatments.addAll(patient.treatments);
    _selectedToothNumbers
        .addAll(patient.toothRecords.map((record) => record.toothNumber));
    _agreedConsentConditions
      ..clear()
      ..addAll(
        patient.consentForms.isEmpty
            ? _defaultConsentConditions
            : patient.consentForms,
      );
  }

  Future<void> _loadSavedCustomTreatments() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_customTreatmentsPrefsKey) ?? const [];
    if (!mounted) return;
    setState(() {
      _savedCustomTreatments = List.unmodifiable(saved);
    });
  }

  Future<void> _rememberCustomTreatment(String treatment) async {
    final alreadySaved = _savedCustomTreatments.any(
      (item) => item.toLowerCase() == treatment.toLowerCase(),
    );
    final builtIn = _commonTreatments.any(
      (item) => item.toLowerCase() == treatment.toLowerCase(),
    );
    if (alreadySaved || builtIn) return;

    final updated = List<String>.unmodifiable([
      ..._savedCustomTreatments,
      treatment,
    ]);
    setState(() => _savedCustomTreatments = updated);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_customTreatmentsPrefsKey, updated);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _phoneController.dispose();
    _nextVisitController.dispose();
    _finalizedAmountController.dispose();
    _customDiagnosisController.dispose();
    _customTreatmentController.dispose();
    _currentMedicationsController.dispose();
    _socialHistoryController.dispose();
    super.dispose();
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'This field is required';
    }
    return null;
  }

  String? _ageValidator(String? value) {
    final requiredError = _requiredValidator(value);
    if (requiredError != null) return requiredError;

    final age = int.tryParse(value!.trim());
    if (age == null || age <= 0 || age > 130) {
      return 'Enter a valid age';
    }
    return null;
  }

  String? _phoneValidator(String? value) {
    final requiredError = _requiredValidator(value);
    if (requiredError != null) return requiredError;

    final phone = value!.trim();
    if (phone.length > 10) {
      return 'Mobile number should not exceed 10 digits';
    }
    if (!RegExp(r'^\d{10}$').hasMatch(phone)) {
      return 'Enter a valid 10-digit mobile number';
    }
    return null;
  }

  void _toggleDiagnosis(String diagnosis) {
    setState(() {
      if (_selectedDiagnoses.contains(diagnosis)) {
        _selectedDiagnoses.remove(diagnosis);
      } else {
        _selectedDiagnoses.add(diagnosis);
      }
    });
  }

  List<ToothRecord> _buildToothRecords(Patient? existingPatient) {
    final existingMap = <String, ToothRecord>{
      for (final record
          in existingPatient?.toothRecords ?? const <ToothRecord>[])
        record.toothNumber: record,
    };

    return _selectedToothNumbers.map((toothNumber) {
      final existing = existingMap[toothNumber];
      return existing ??
          ToothRecord(
            toothNumber: toothNumber,
            status: 'Planned',
            treatment: '',
          );
    }).toList();
  }

  void _addCustomDiagnosis() {
    final diagnosis = _customDiagnosisController.text.trim();
    if (diagnosis.isEmpty) return;

    final exists = _selectedDiagnoses
        .any((item) => item.toLowerCase() == diagnosis.toLowerCase());
    if (!exists) {
      setState(() => _selectedDiagnoses.add(diagnosis));
    }
    _customDiagnosisController.clear();
  }

  // ── Treatment helpers ──────────────────────────────────────────────────────

  void _addCustomTreatment() {
    final treatment = _customTreatmentController.text.trim();
    if (treatment.isEmpty) return;
    final exists = _selectedTreatments
        .any((t) => t.toLowerCase() == treatment.toLowerCase());
    if (!exists) {
      setState(() => _selectedTreatments.add(treatment));
      unawaited(_rememberCustomTreatment(treatment));
    }
    _customTreatmentController.clear();
  }

  void _removeTreatment(String treatment) {
    setState(() => _selectedTreatments.remove(treatment));
  }

  void _savePatient() {
    if (!_formKey.currentState!.validate()) return;

    final patientNumber = widget.nextPatientNumber.toString().padLeft(4, '0');
    final existingPatient = widget.patient;
    final patient = Patient(
      id: existingPatient?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameController.text.trim(),
      age: int.parse(_ageController.text.trim()),
      gender: _gender,
      patientId: existingPatient?.patientId ?? 'P-$patientNumber',
      nextVisit: existingPatient?.nextVisit ?? '',
      phone: _phoneController.text.trim(),
      nextVisitAt: existingPatient?.nextVisitAt,
      assignedDoctor: existingPatient?.assignedDoctor ?? '',
      diagnoses: List.unmodifiable(_selectedDiagnoses),
      treatments: List.unmodifiable(_selectedTreatments),
      currentMedications: _currentMedicationsController.text.trim(),
      socialHistory: _socialHistoryController.text.trim(),
      finalizedTreatmentAmount:
          int.tryParse(_finalizedAmountController.text.trim()) ?? 0,
      treatmentCompletedAt: existingPatient?.treatmentCompletedAt ?? '',
      nextVisitAmount: existingPatient?.nextVisitAmount ?? 0,
      billingRecords: existingPatient?.billingRecords ?? const [],
      timelineEntries: existingPatient?.timelineEntries ?? const [],
      toothRecords: _buildToothRecords(existingPatient),
      caseMedia: existingPatient?.caseMedia ?? const [],
      prescriptions: existingPatient?.prescriptions ?? const [],
      estimateNotes: existingPatient?.estimateNotes ?? '',
      consentForms: List.unmodifiable(_agreedConsentConditions),
      consentSignature: _nameController.text.trim(),
      isLinked: existingPatient?.isLinked ?? false,
      isOnline: existingPatient?.isOnline ?? false,
      avatarUrl: existingPatient?.avatarUrl,
      nextVisitId: existingPatient?.nextVisitId ?? '',
      recurringAppointments:
          existingPatient?.recurringAppointments ?? const [],
      waitlistEntries: existingPatient?.waitlistEntries ?? const [],
      remindersEnabled: existingPatient?.remindersEnabled ?? true,
      ownerUid: existingPatient?.ownerUid ?? '',
      ownerEmail: existingPatient?.ownerEmail ?? '',
    );

    Navigator.pop(context, patient);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.92;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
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
                    _isEditing ? 'Edit Patient' : 'Add Patient',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(6),
                  Text(
                    _isEditing
                        ? 'Update patient details and medical intake.'
                        : 'New records appear in the patient list after saving.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Gap(20),
                  TextFormField(
                    controller: _nameController,
                    textInputAction: TextInputAction.next,
                    validator: _requiredValidator,
                    decoration: const InputDecoration(
                      labelText: 'Full Name',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const Gap(12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _ageController,
                          textInputAction: TextInputAction.next,
                          keyboardType: TextInputType.number,
                          validator: _ageValidator,
                          decoration: const InputDecoration(
                            labelText: 'Age',
                            prefixIcon: Icon(Icons.cake_outlined),
                          ),
                        ),
                      ),
                      const Gap(12),
                      Expanded(
                        child: SearchableDropdown<String>(
                          value: _gender,
                          items: const [
                            DropdownMenuItem(
                                value: 'Female', child: Text('Female')),
                            DropdownMenuItem(
                                value: 'Male', child: Text('Male')),
                            DropdownMenuItem(
                                value: 'Other', child: Text('Other')),
                          ],
                          hintText: 'Select gender',
                          searchHintText: 'Search gender',
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _gender = value);
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Gender',
                            prefixIcon: Icon(Icons.wc_rounded),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _phoneController,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.phone,
                    validator: _phoneValidator,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number',
                      prefixIcon: Icon(Icons.phone_outlined),
                      hintText: 'Enter 10-digit number',
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _nextVisitController,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Next Visit',
                      hintText: 'Auto-filled from Schedule',
                      prefixIcon: const Icon(Icons.calendar_today_rounded),
                      suffixIcon: _nextVisitController.text.trim().isEmpty
                          ? null
                          : Icon(Icons.lock_outline_rounded,
                              size: 18, color: AppTheme.textMuted),
                    ),
                    style: GoogleFonts.plusJakartaSans(
                      color: _nextVisitController.text.trim().isEmpty
                          ? AppTheme.textMuted
                          : AppTheme.textPrimary,
                    ),
                  ),

                  // ── Treatment Plan Section ──────────────────────────────────
                  const Gap(20),
                  const _SectionLabel(title: 'Treatment Plan'),
                  const Gap(10),

                  // Dropdown to pick from common treatments
                  SearchableDropdown<String>(
                    value: _selectedTreatmentDropdown,
                    items: [
                      for (final t in _treatmentOptions)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    hintText: 'Select a treatment',
                    searchHintText: 'Search treatments',
                    onChanged: (value) {
                      if (value == null) return;
                      final exists = _selectedTreatments
                          .any((t) => t.toLowerCase() == value.toLowerCase());
                      if (!exists) {
                        setState(() {
                          _selectedTreatments.add(value);
                          _selectedTreatmentDropdown = null;
                        });
                      } else {
                        setState(() => _selectedTreatmentDropdown = null);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('"$value" is already added.'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Add from list',
                      prefixIcon: Icon(Icons.healing_outlined),
                    ),
                  ),
                  const Gap(10),

                  // Custom treatment text input
                  TextField(
                    controller: _customTreatmentController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addCustomTreatment(),
                    decoration: InputDecoration(
                      labelText: 'Custom Treatment',
                      hintText: 'Type treatment name and tap add',
                      prefixIcon: const Icon(Icons.add_circle_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: _addCustomTreatment,
                        icon: const Icon(Icons.add_rounded),
                        tooltip: 'Add custom treatment',
                      ),
                    ),
                  ),

                  // Selected treatments chips
                  if (_selectedTreatments.isNotEmpty) ...[
                    const Gap(10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _selectedTreatments.map((treatment) {
                        return Chip(
                          label: Text(
                            treatment,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primary,
                            ),
                          ),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          onDeleted: () => _removeTreatment(treatment),
                          backgroundColor: AppTheme.primaryLight,
                          side: BorderSide(color: AppTheme.primaryBorder),
                        );
                      }).toList(),
                    ),
                  ],

                  // ── Finalized Amount ────────────────────────────────────────
                  const Gap(12),
                  TextFormField(
                    controller: _finalizedAmountController,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.number,
                    validator: _requiredValidator,
                    decoration: const InputDecoration(
                      labelText: 'Finalized Treatment Amount',
                      hintText: 'Total amount agreed for treatment',
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    ),
                  ),

                  if (_isEditing && widget.patient != null) ...[
                    const Gap(10),
                    _PaymentSummaryPanel(patient: widget.patient!),
                  ],

                  // ── Medical Intake ──────────────────────────────────────────
                  const Gap(20),
                  const _SectionLabel(title: 'Medical Intake'),
                  const Gap(10),
                  Text(
                    'Common Diagnoses',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _commonDiagnoses.map((diagnosis) {
                      final selected = _selectedDiagnoses.contains(diagnosis);
                      return FilterChip(
                        label: Text(diagnosis),
                        selected: selected,
                        onSelected: (_) => _toggleDiagnosis(diagnosis),
                        selectedColor: AppTheme.primaryLight,
                        checkmarkColor: AppTheme.primary,
                        side: BorderSide(
                          color: selected
                              ? AppTheme.primaryBorder
                              : AppTheme.divider,
                        ),
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? AppTheme.primary
                              : AppTheme.textSecondary,
                        ),
                      );
                    }).toList(),
                  ),
                  const Gap(12),
                  TextField(
                    controller: _customDiagnosisController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addCustomDiagnosis(),
                    decoration: InputDecoration(
                      labelText: 'Add Diagnosis',
                      hintText: 'Type diagnosis and tap add',
                      prefixIcon:
                          const Icon(Icons.medical_information_outlined),
                      suffixIcon: IconButton(
                        onPressed: _addCustomDiagnosis,
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ),
                  ),
                  if (_selectedDiagnoses.isNotEmpty) ...[
                    const Gap(10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _selectedDiagnoses.map((diagnosis) {
                        return Chip(
                          label: Text(diagnosis),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          onDeleted: () => _toggleDiagnosis(diagnosis),
                          backgroundColor: AppTheme.primaryLight,
                          side: BorderSide(color: AppTheme.primaryBorder),
                          labelStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.primary,
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                  const Gap(12),
                  TextFormField(
                    controller: _currentMedicationsController,
                    minLines: 2,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      labelText: 'Current Medications',
                      hintText: 'Medication names, dose, frequency',
                      prefixIcon: Icon(Icons.medication_outlined),
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _socialHistoryController,
                    minLines: 2,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    decoration: const InputDecoration(
                      labelText: 'Social History',
                      hintText: 'Smoking, alcohol, occupation, lifestyle',
                      prefixIcon: Icon(Icons.groups_outlined),
                    ),
                  ),
                  const Gap(20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _savePatient,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        _isEditing ? 'Update Patient' : 'Save Patient',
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: GoogleFonts.plusJakartaSans(
        fontSize: Responsive.fontSize(context, 11),
        fontWeight: FontWeight.w700,
        color: AppTheme.textMuted,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _PaymentSummaryPanel extends StatelessWidget {
  const _PaymentSummaryPanel({required this.patient});

  final Patient patient;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.primaryLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: _MiniAmountBlock(
              label: 'FINALIZED',
              value: _formatCurrency(patient.finalizedTreatmentAmount),
            ),
          ),
          Expanded(
            child: _MiniAmountBlock(
              label: 'PAID',
              value: _formatCurrency(patient.amountPaid),
            ),
          ),
          Expanded(
            child: _MiniAmountBlock(
              label: 'PENDING',
              value: _formatCurrency(patient.amountPending),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniAmountBlock extends StatelessWidget {
  const _MiniAmountBlock({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 9,
            fontWeight: FontWeight.w800,
            color: AppTheme.textMuted,
          ),
        ),
        const Gap(3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.plusJakartaSans(
            fontSize: Responsive.fontSize(context, 12),
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}
