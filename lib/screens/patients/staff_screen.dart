part of '../patients_screen.dart';

// ─── Staff Screen ────────────────────────────────────────────────────────────

class _StaffScreen extends StatefulWidget {
  const _StaffScreen({
    required this.staff,
    required this.onSaveStaff,
    required this.onDeleteStaff,
  });

  final List<StaffMember> staff;
  final Future<void> Function(StaffMember member) onSaveStaff;
  final Future<void> Function(StaffMember member) onDeleteStaff;

  @override
  State<_StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<_StaffScreen> {
  late final List<StaffMember> _staff;

  @override
  void initState() {
    super.initState();
    _staff = List<StaffMember>.of(widget.staff);
  }

  Future<void> _openStaffSheet([StaffMember? member]) async {
    final result = await showModalBottomSheet<_StaffSheetResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddStaffSheet(member: member),
    );

    if (result == null || !mounted) return;

    if (result.delete) {
      final deletedMember = result.member;
      if (deletedMember == null) return;
      setState(() {
        _staff.removeWhere((item) => item.id == deletedMember.id);
      });
      await widget.onDeleteStaff(deletedMember);
    } else {
      final savedMember = result.member;
      if (savedMember == null) return;
      setState(() {
        final index = _staff.indexWhere((item) => item.id == savedMember.id);
        if (index == -1) {
          _staff.add(savedMember);
        } else {
          _staff[index] = savedMember;
        }
        _staff.sort((a, b) => a.name.compareTo(b.name));
      });
      await widget.onSaveStaff(savedMember);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);

    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
              child: Row(
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(Icons.arrow_back_rounded,
                            color: AppTheme.textPrimary),
                      ),
                    ),
                  ),
                  const Gap(6),
                  Text(
                    'Staff',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Material(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () => _openStaffSheet(),
                      borderRadius: BorderRadius.circular(12),
                      child: const SizedBox(
                        width: 40,
                        height: 40,
                        child: Icon(Icons.add_rounded,
                            color: Colors.white, size: 22),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'TEAM MEMBERS (${_staff.length})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 11),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
            const Gap(12),
            Expanded(
              child: _staff.isEmpty
                  ? Center(
                      child: Text(
                        'No staff members yet. Tap + to add one.',
                        style: GoogleFonts.plusJakartaSans(
                          color: AppTheme.textMuted,
                          fontSize: Responsive.fontSize(context, 14),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      itemCount: _staff.length,
                      separatorBuilder: (_, __) => const Gap(12),
                      itemBuilder: (context, index) {
                        final member = _staff[index];
                        return _StaffCard(
                          member: member,
                          onTap: () => _openStaffSheet(member),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffCard extends StatelessWidget {
  const _StaffCard({
    required this.member,
    required this.onTap,
  });

  final StaffMember member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDoctor = member.isDoctor;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.divider),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color:
                      isDoctor ? AppTheme.primaryLight : AppTheme.accentLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isDoctor
                      ? Icons.medical_services_outlined
                      : Icons.badge_outlined,
                  color: isDoctor ? AppTheme.primary : AppTheme.accent,
                  size: 20,
                ),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 15),
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const Gap(3),
                    Text(
                      '${member.role}  |  ${member.phone}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 12),
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (member.specialization.isNotEmpty) ...[
                      const Gap(2),
                      Text(
                        member.specialization,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 12),
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 22, color: AppTheme.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _StaffSheetResult {
  const _StaffSheetResult.save(this.member) : delete = false;
  const _StaffSheetResult.delete(this.member) : delete = true;

  final StaffMember? member;
  final bool delete;
}

class _AddStaffSheet extends StatefulWidget {
  const _AddStaffSheet({this.member});

  final StaffMember? member;

  @override
  State<_AddStaffSheet> createState() => _AddStaffSheetState();
}

class _AddStaffSheetState extends State<_AddStaffSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _specializationController = TextEditingController();
  String _role = 'Doctor';
  List<int> _availableWeekdays = List<int>.of(_defaultAvailableWeekdays);
  int _availableStartMinutes = _defaultAvailabilityStartMinutes;
  int _availableEndMinutes = _defaultAvailabilityEndMinutes;
  final List<UnavailablePeriod> _unavailablePeriods = [];

  static const List<String> _roles = [
    'Doctor',
    'Nurse',
    'Receptionist',
    'Assistant',
    'Hygienist',
    'Admin',
  ];

  static const Map<int, String> _weekdayLabels = {
    DateTime.monday: 'Mon',
    DateTime.tuesday: 'Tue',
    DateTime.wednesday: 'Wed',
    DateTime.thursday: 'Thu',
    DateTime.friday: 'Fri',
    DateTime.saturday: 'Sat',
    DateTime.sunday: 'Sun',
  };

  bool get _isEditing => widget.member != null;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    if (member == null) return;

    _nameController.text = member.name;
    _phoneController.text = member.phone;
    _specializationController.text = member.specialization;
    if (_roles.contains(member.role)) _role = member.role;
    _availableWeekdays = List<int>.of(member.availableWeekdays);
    _availableStartMinutes = member.availableStartMinutes;
    _availableEndMinutes = member.availableEndMinutes;
    if (!_availabilityStartTimeOptions.contains(_availableStartMinutes)) {
      _availableStartMinutes = _defaultAvailabilityStartMinutes;
    }
    if (!_availabilityEndTimeOptions.contains(_availableEndMinutes) ||
        _availableEndMinutes <= _availableStartMinutes) {
      _availableEndMinutes = _nextEndTimeAfter(_availableStartMinutes);
    }
    _unavailablePeriods.addAll(member.unavailablePeriods);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _specializationController.dispose();
    super.dispose();
  }

  String? _requiredValidator(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'This field is required';
    }
    return null;
  }

  void _saveStaff() {
    if (!_formKey.currentState!.validate()) return;

    if (_role == 'Doctor' && _availableEndMinutes <= _availableStartMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End time must be after start time.')),
      );
      return;
    }

    final existing = widget.member;
    final member = StaffMember(
      id: existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameController.text.trim(),
      role: _role,
      phone: _phoneController.text.trim(),
      specialization: _specializationController.text.trim(),
      availableWeekdays: _role == 'Doctor'
          ? List<int>.unmodifiable(_availableWeekdays)
          : List<int>.of(_defaultAvailableWeekdays),
      availableStartMinutes: _role == 'Doctor'
          ? _availableStartMinutes
          : _defaultAvailabilityStartMinutes,
      availableEndMinutes: _role == 'Doctor'
          ? _availableEndMinutes
          : _defaultAvailabilityEndMinutes,
      unavailablePeriods: _role == 'Doctor'
          ? List<UnavailablePeriod>.unmodifiable(_unavailablePeriods)
          : const [],
    );

    Navigator.pop(context, _StaffSheetResult.save(member));
  }

  Future<void> _confirmDelete() async {
    final member = widget.member;
    if (member == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Staff',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Remove ${member.name} from the staff list?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: AppTheme.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(color: AppTheme.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Delete',
              style: GoogleFonts.plusJakartaSans(
                color: AppTheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      Navigator.pop(context, _StaffSheetResult.delete(member));
    }
  }

  void _toggleWeekday(int day) {
    setState(() {
      if (_availableWeekdays.contains(day)) {
        if (_availableWeekdays.length == 1) return;
        _availableWeekdays.remove(day);
      } else {
        _availableWeekdays.add(day);
        _availableWeekdays.sort();
      }
    });
  }

  List<int> get _availabilityTimeOptions {
    final optionCount = ((_staffAvailabilityLatestMinutes -
                _staffAvailabilityEarliestMinutes) ~/
            _staffAvailabilityStepMinutes) +
        1;
    return List<int>.generate(
      optionCount,
      (index) =>
          _staffAvailabilityEarliestMinutes +
          index * _staffAvailabilityStepMinutes,
    );
  }

  List<int> get _availabilityStartTimeOptions {
    return _availabilityTimeOptions
        .where((minutes) => minutes < _staffAvailabilityLatestMinutes)
        .toList();
  }

  List<int> get _availabilityEndTimeOptions {
    return _availabilityTimeOptions
        .where((minutes) => minutes > _availableStartMinutes)
        .toList();
  }

  int _nextEndTimeAfter(int startMinutes) {
    for (final minutes in _availabilityTimeOptions) {
      if (minutes > startMinutes) return minutes;
    }
    return _staffAvailabilityLatestMinutes;
  }

  String _formatMinutes12Hour(int minutes) {
    final hour = minutes ~/ 60;
    final minute = minutes % 60;
    final suffix = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    return '$displayHour:${minute.toString().padLeft(2, '0')} $suffix';
  }

  String _formatUnavailablePeriod(
    BuildContext context,
    UnavailablePeriod period,
  ) {
    final localizations = MaterialLocalizations.of(context);
    final sameDate = _dateKey(period.startsAt) == _dateKey(period.endsAt);
    final startTime = TimeOfDay.fromDateTime(period.startsAt).format(context);
    final endTime = TimeOfDay.fromDateTime(period.endsAt).format(context);

    if (sameDate) {
      return '${localizations.formatMediumDate(period.startsAt)}, $startTime - $endTime';
    }

    return 'Daily, ${localizations.formatMediumDate(period.startsAt)} - ${localizations.formatMediumDate(period.endsAt)}, $startTime - $endTime';
  }

  Future<DateTime?> _pickUnavailablePoint({
    required DateTime initialDateTime,
    DateTime? firstDate,
  }) async {
    final now = DateTime.now();
    final earliest = firstDate ?? DateTime(now.year, now.month, now.day);
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDateTime.isBefore(earliest)
          ? earliest
          : DateTime(
              initialDateTime.year,
              initialDateTime.month,
              initialDateTime.day,
            ),
      firstDate: DateTime(earliest.year, earliest.month, earliest.day),
      lastDate: DateTime(now.year + 2),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );

    if (selectedDate == null || !mounted) return null;

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDateTime),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: AppTheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );

    if (selectedTime == null || !mounted) return null;

    return DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );
  }

  Future<void> _addUnavailablePeriod() async {
    final now = DateTime.now();
    final initialStart = DateTime(now.year, now.month, now.day, now.hour + 1);
    final startsAt = await _pickUnavailablePoint(initialDateTime: initialStart);
    if (startsAt == null || !mounted) return;

    final endsAt = await _pickUnavailablePoint(
      initialDateTime:
          startsAt.add(const Duration(minutes: _clinicSlotDurationMinutes)),
      firstDate: startsAt,
    );
    if (endsAt == null || !mounted) return;

    if (!endsAt.isAfter(startsAt)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('End time must be after start time.')),
      );
      return;
    }

    setState(() {
      _unavailablePeriods.add(
        UnavailablePeriod(startsAt: startsAt, endsAt: endsAt),
      );
      _unavailablePeriods.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    });
  }

  void _removeUnavailablePeriod(UnavailablePeriod period) {
    setState(() => _unavailablePeriods.remove(period));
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
                    _isEditing ? 'Edit Staff' : 'Add Staff',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Gap(6),
                  Text(
                    'Doctors added here appear on the Schedule screen.',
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
                  SearchableDropdown<String>(
                    value: _role,
                    items: _roles.map((role) {
                      return DropdownMenuItem(
                        value: role,
                        child: Text(role),
                      );
                    }).toList(),
                    hintText: 'Select role',
                    searchHintText: 'Search role',
                    onChanged: (role) {
                      if (role != null) setState(() => _role = role);
                    },
                    decoration: const InputDecoration(
                      labelText: 'Role',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    validator: _requiredValidator,
                    decoration: const InputDecoration(
                      labelText: 'Phone Number',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const Gap(12),
                  TextFormField(
                    controller: _specializationController,
                    textInputAction: TextInputAction.done,
                    validator: _role == 'Doctor' ? _requiredValidator : null,
                    onFieldSubmitted: (_) => _saveStaff(),
                    decoration: InputDecoration(
                      labelText: 'Specialization',
                      hintText:
                          _role == 'Doctor' ? 'Orthodontist, Endodontist' : '',
                      prefixIcon:
                          const Icon(Icons.medical_information_outlined),
                    ),
                  ),
                  if (_role == 'Doctor') ...[
                    const Gap(20),
                    const _SectionLabel(title: 'Doctor Availability'),
                    const Gap(10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _weekdayLabels.entries.map((entry) {
                        final selected = _availableWeekdays.contains(entry.key);
                        return FilterChip(
                          label: Text(entry.value),
                          selected: selected,
                          onSelected: (_) => _toggleWeekday(entry.key),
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
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppTheme.primary
                                : AppTheme.textSecondary,
                          ),
                        );
                      }).toList(),
                    ),
                    const Gap(12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SearchableDropdown<int>(
                            value: _availableStartMinutes,
                            items: _availabilityStartTimeOptions.map((minutes) {
                              return DropdownMenuItem(
                                value: minutes,
                                child: Text(_formatMinutes12Hour(minutes)),
                              );
                            }).toList(),
                            hintText: 'Select start time',
                            searchHintText: 'Search start time',
                            onChanged: (minutes) {
                              if (minutes == null) return;
                              setState(() {
                                _availableStartMinutes = minutes;
                                if (_availableEndMinutes <= minutes) {
                                  _availableEndMinutes =
                                      _nextEndTimeAfter(minutes);
                                }
                              });
                            },
                            decoration: const InputDecoration(
                              labelText: 'Starts',
                              prefixIcon: Icon(Icons.schedule_rounded),
                            ),
                          ),
                        ),
                        const Gap(12),
                        Expanded(
                          child: SearchableDropdown<int>(
                            key: ValueKey(_availableStartMinutes),
                            value: _availableEndMinutes,
                            items: _availabilityEndTimeOptions.map((minutes) {
                              return DropdownMenuItem(
                                value: minutes,
                                child: Text(_formatMinutes12Hour(minutes)),
                              );
                            }).toList(),
                            hintText: 'Select end time',
                            searchHintText: 'Search end time',
                            onChanged: (minutes) {
                              if (minutes != null) {
                                setState(() => _availableEndMinutes = minutes);
                              }
                            },
                            decoration: const InputDecoration(
                              labelText: 'Ends',
                              prefixIcon: Icon(Icons.update_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Gap(18),
                    Row(
                      children: [
                        const Expanded(
                          child: _SectionLabel(title: 'Unavailable Duration'),
                        ),
                        TextButton.icon(
                          onPressed: _addUnavailablePeriod,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(
                            'Add',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                    if (_unavailablePeriods.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF6F7FB),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.divider),
                        ),
                        child: Text(
                          'No unavailable duration added.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: Responsive.fontSize(context, 13),
                            color: AppTheme.textMuted,
                          ),
                        ),
                      )
                    else
                      Column(
                        children: _unavailablePeriods.map((period) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.errorLight,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppTheme.error.withValues(alpha: 0.22),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.event_busy_rounded,
                                      size: 18, color: AppTheme.error),
                                  const Gap(10),
                                  Expanded(
                                    child: Text(
                                      _formatUnavailablePeriod(
                                        context,
                                        period,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize:
                                            Responsive.fontSize(context, 12),
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () =>
                                        _removeUnavailablePeriod(period),
                                    icon: const Icon(Icons.close_rounded),
                                    color: AppTheme.error,
                                    tooltip: 'Remove',
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                  ],
                  const Gap(20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _saveStaff,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        _isEditing ? 'Update Staff' : 'Save Staff',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: Responsive.fontSize(context, 15),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  if (_isEditing) ...[
                    const Gap(10),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _confirmDelete,
                        icon:
                            const Icon(Icons.delete_outline_rounded, size: 18),
                        label: Text(
                          'Delete Staff',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: Responsive.fontSize(context, 14),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.error,
                          side: BorderSide(
                            color: AppTheme.error.withValues(alpha: 0.35),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
