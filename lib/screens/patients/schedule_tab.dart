part of '../patients_screen.dart';

// ─── Schedule Tab ────────────────────────────────────────────────────────────

class _ScheduleTab extends StatefulWidget {
  const _ScheduleTab({
    required this.patients,
    required this.scheduledPatients,
    required this.doctorNames,
    required this.doctorSpecialties,
    required this.doctorAvailability,
    required this.onScheduleVisit,
    required this.onMarkVisitPaid,
  });

  final List<Patient> patients;
  final List<Patient> scheduledPatients;
  final List<String> doctorNames;
  final List<String> doctorSpecialties;
  final Map<String, StaffMember> doctorAvailability;
  final ValueChanged<_ScheduleVisitRequest> onScheduleVisit;
  final ValueChanged<Patient> onMarkVisitPaid;

  @override
  State<_ScheduleTab> createState() => _ScheduleTabState();
}

class _ScheduleTabState extends State<_ScheduleTab> {
  static const String _selectedDoctorsKey = 'schedule_selected_doctors';

  List<String> _selectedDoctors = [];
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    _loadSelectedDoctors();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
  }

  Future<void> _loadSelectedDoctors() async {
    final prefs = await SharedPreferences.getInstance();
    final selected = (prefs.getStringList(_selectedDoctorsKey) ?? [])
        .where(widget.doctorNames.contains)
        .toList();
    setState(() => _selectedDoctors = selected);
  }

  Future<void> _saveSelectedDoctors() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_selectedDoctorsKey, _selectedDoctors);
  }

  @override
  void didUpdateWidget(covariant _ScheduleTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Update selected doctors if doctor names changed
    _selectedDoctors
        .removeWhere((doctor) => !widget.doctorNames.contains(doctor));
    if (_selectedDoctors.isEmpty && widget.doctorNames.isNotEmpty) {
      _selectedDoctors = List.from(widget.doctorNames); // Default to all
    }
  }

  List<DateTime> get _visibleDays {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);

    if (_dateKey(_selectedDate) == _dateKey(todayDate)) {
      return List.generate(7, (index) {
        final date = todayDate.add(Duration(days: index));
        return DateTime(date.year, date.month, date.day);
      });
    }

    final weekStart = _selectedDate.subtract(
      Duration(days: _selectedDate.weekday - DateTime.monday),
    );

    return List.generate(7, (index) {
      final date = weekStart.add(Duration(days: index));
      return DateTime(date.year, date.month, date.day);
    });
  }

  List<Patient> _selectedDayVisits(String selectedDateKey) {
    return widget.scheduledPatients.where((patient) {
      if (_selectedDoctors.isNotEmpty &&
          !_selectedDoctors.contains(patient.assignedDoctor)) {
        return false;
      }
      final visitAt = _parseVisitDateTime(patient);
      return visitAt != null && _dateKey(visitAt) == selectedDateKey;
    }).toList();
  }

  Map<String, Patient> _patientsBySlot(List<Patient> selectedDayVisits) {
    return {
      for (final patient in selectedDayVisits)
        if (_parseVisitDateTime(patient) case final visitAt?)
          _slotKey(TimeOfDay.fromDateTime(visitAt)): patient,
    };
  }

  Set<String> _visitDateKeys() {
    return {
      for (final patient in widget.scheduledPatients)
        if (_parseVisitDateTime(patient) case final visitAt?) _dateKey(visitAt),
    };
  }

  String _slotKey(TimeOfDay slot) => '${slot.hour}:${slot.minute}';

  Patient? _patientForSlot(
    TimeOfDay slot,
    Map<String, Patient> patientsBySlot,
  ) {
    return patientsBySlot[_slotKey(slot)];
  }

  int _openSlotCount(
    List<TimeOfDay> availableDoctorSlots,
    Map<String, Patient> patientsBySlot,
  ) {
    var count = 0;
    for (final slot in availableDoctorSlots) {
      if (_patientForSlot(slot, patientsBySlot) == null) count++;
    }
    return count;
  }

  List<TimeOfDay> get _availableDoctorSlots {
    if (_selectedDoctors.isEmpty) {
      // When no doctors selected, show all doctors' slots
      final allSlots = <TimeOfDay>{}; // Use Set to avoid duplicates
      for (final doctorName in widget.doctorNames) {
        final doctor = widget.doctorAvailability[doctorName];
        if (doctor != null) {
          final doctorSlots = _appointmentSlotsForDoctor(doctor, _selectedDate)
              .where((slot) => _isFutureSlot(_selectedDate, slot));
          allSlots.addAll(doctorSlots);
        }
      }
      return allSlots.toList()
        ..sort((a, b) {
          final aMinutes = a.hour * 60 + a.minute;
          final bMinutes = b.hour * 60 + b.minute;
          return aMinutes.compareTo(bMinutes);
        });
    }

    // Show slots for selected doctors
    final allSlots = <TimeOfDay>{};
    for (final doctorName in _selectedDoctors) {
      final doctor = widget.doctorAvailability[doctorName];
      if (doctor != null) {
        final doctorSlots = _appointmentSlotsForDoctor(doctor, _selectedDate)
            .where((slot) => _isFutureSlot(_selectedDate, slot));
        allSlots.addAll(doctorSlots);
      }
    }
    return allSlots.toList()
      ..sort((a, b) {
        final aMinutes = a.hour * 60 + a.minute;
        final bMinutes = b.hour * 60 + b.minute;
        return aMinutes.compareTo(bMinutes);
      });
  }

  String _weekdayLabel(DateTime date) {
    const labels = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    return labels[date.weekday - 1];
  }

  Future<void> _pickScheduleDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(today) ? today : _selectedDate,
      firstDate: today,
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

    if (pickedDate == null || !mounted) return;

    setState(() {
      _selectedDate = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
      );
    });
  }

  Future<void> _openScheduleSearch() async {
    if (widget.scheduledPatients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No scheduled visits to search yet.')),
      );
      return;
    }

    final request = await showModalBottomSheet<_ScheduleVisitRequest>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScheduleSearchSheet(
        scheduledPatients: widget.scheduledPatients,
      ),
    );

    if (request == null || !mounted) return;
    widget.onScheduleVisit(request);
  }

  Future<void> _openScheduleFilterSheet() async {
    final filter = await showModalBottomSheet<_ScheduleFilterResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ScheduleFilterSheet(
        doctorNames: widget.doctorNames,
        initialDoctors: _selectedDoctors,
        initialDate: _selectedDate,
      ),
    );

    if (filter == null || !mounted) return;

    setState(() {
      _selectedDoctors = filter.doctorNames;
      _selectedDate = _dateOnly(filter.date);
    });
    await _saveSelectedDoctors();
  }

  @override
  Widget build(BuildContext context) {
    final hPad = Responsive.pagePadding(context);
    final selectedDateKey = _dateKey(_selectedDate);
    final visibleDays = _visibleDays;
    final daysWithVisits = _visitDateKeys();
    final selectedDayVisits = _selectedDayVisits(selectedDateKey);
    final patientsBySlot = _patientsBySlot(selectedDayVisits);
    final availableDoctorSlots = _availableDoctorSlots;
    final openSlots = _openSlotCount(availableDoctorSlots, patientsBySlot);

    return Stack(
      children: [
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClinicLogo(
                    size: 36,
                    compact: true,
                    imagePath: AppConfig.current.clinicLogoPath,
                  ),
                  const Gap(10),
                  Text(
                    'Schedule',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 20),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _openScheduleSearch,
                    icon: Icon(Icons.search_rounded,
                        size: 24, color: AppTheme.textSecondary),
                    tooltip: 'Search visits',
                  ),
                  IconButton(
                    onPressed: _openScheduleFilterSheet,
                    icon: Icon(Icons.filter_list_rounded,
                        size: 24, color: AppTheme.textSecondary),
                    tooltip: 'Filter schedule',
                  ),
                ],
              ).animate().fadeIn(duration: 300.ms),
              const Gap(28),
              Material(
                color: AppTheme.primaryLight,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: _pickScheduleDate,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.primaryBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_month_rounded,
                            size: 18, color: AppTheme.primary),
                        const Gap(10),
                        Expanded(
                          child: Text(
                            MaterialLocalizations.of(context)
                                .formatMediumDate(_selectedDate),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w800,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          'Change',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: Responsive.fontSize(context, 12),
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Gap(14),
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: visibleDays.length,
                  separatorBuilder: (_, __) => const Gap(8),
                  itemBuilder: (context, index) {
                    final date = visibleDays[index];
                    final dateKey = _dateKey(date);
                    final selected = dateKey == selectedDateKey;
                    return _ScheduleDayChip(
                      weekday: _weekdayLabel(date),
                      day: date.day.toString(),
                      selected: selected,
                      hasVisits: daysWithVisits.contains(dateKey),
                      onTap: () => setState(() => _selectedDate = date),
                    );
                  },
                ),
              ),
              const Gap(30),
              Row(
                children: [
                  Icon(Icons.calendar_today_rounded,
                      size: 16, color: AppTheme.primary),
                  const Gap(8),
                  Text(
                    'Available Slots',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 16),
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryLight,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '$openSlots OPEN',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const Gap(16),
              if (availableDoctorSlots.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.primaryBorder),
                  ),
                  child: Text(
                    widget.doctorNames.isEmpty
                        ? 'No doctors added yet. Add a doctor from Staff to view available slots.'
                        : _selectedDoctors.isEmpty
                            ? 'Select doctors to view available slots.'
                            : 'The selected doctors have no remaining available slots on the selected day.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primary,
                    ),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: availableDoctorSlots.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 0.65,
                  ),
                  itemBuilder: (context, index) {
                    final slot = availableDoctorSlots[index];
                    final patient = _patientForSlot(slot, patientsBySlot);
                    return _ScheduleSlotCard(
                      slot: slot,
                      patient: patient,
                      blocked: false,
                      onMarkPaid: null,
                      // ── Tapping a booked slot opens Edit Visit ──
                      onSlotTap: () => widget.onScheduleVisit(
                        _ScheduleVisitRequest(
                          patient: patient,
                          doctorName: patient!.assignedDoctor,
                          date: _selectedDate,
                          slot: slot,
                        ),
                      ),
                      onBook: patient != null
                          ? null
                          : () => widget.onScheduleVisit(
                                _ScheduleVisitRequest(
                                  doctorName: _selectedDoctors.isNotEmpty
                                      ? _selectedDoctors.first
                                      : null,
                                  date: _selectedDate,
                                  slot: slot,
                                ),
                              ),
                      onScheduleVisit: widget.onScheduleVisit,
                      selectedDoctor: patient != null
                          ? patient.assignedDoctor
                          : (_selectedDoctors.isNotEmpty
                              ? _selectedDoctors.first
                              : null),
                      selectedDate: _selectedDate,
                    );
                  },
                ),
            ],
          ),
        ),
        Positioned(
          right: hPad,
          bottom: 24,
          child: FloatingActionButton(
            onPressed: () => widget.onScheduleVisit(
              _ScheduleVisitRequest(
                doctorName:
                    _selectedDoctors.isNotEmpty ? _selectedDoctors.first : null,
                date: _selectedDate,
              ),
            ),
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            elevation: 8,
            child: const Icon(Icons.add_rounded, size: 28),
          ),
        ),
      ],
    );
  }
}

class _ScheduleFilterResult {
  const _ScheduleFilterResult({
    required this.doctorNames,
    required this.date,
  });

  final List<String> doctorNames;
  final DateTime date;
}

class _ScheduleFilterSheet extends StatefulWidget {
  const _ScheduleFilterSheet({
    required this.doctorNames,
    required this.initialDoctors,
    required this.initialDate,
  });

  final List<String> doctorNames;
  final List<String> initialDoctors;
  final DateTime initialDate;

  @override
  State<_ScheduleFilterSheet> createState() => _ScheduleFilterSheetState();
}

class _ScheduleFilterSheetState extends State<_ScheduleFilterSheet> {
  List<String> _selectedDoctors = [];
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    _selectedDoctors = List.from(widget.initialDoctors);
    _date = widget.initialDate;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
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

    if (pickedDate == null || !mounted) return;
    setState(() => _date = _dateOnly(pickedDate));
  }

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Text(
            'Filter Schedule',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(16),
          if (widget.doctorNames.isEmpty)
            Text(
              'No doctors added yet.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: Responsive.fontSize(context, 13),
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('All doctors'),
                  selected: _selectedDoctors.isEmpty,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedDoctors.clear();
                      } else {
                        _selectedDoctors = List.from(widget.doctorNames);
                      }
                    });
                  },
                  selectedColor: AppTheme.primaryLight,
                  side: BorderSide(
                    color: _selectedDoctors.isEmpty
                        ? AppTheme.primaryBorder
                        : AppTheme.divider,
                  ),
                ),
                ...widget.doctorNames.map((doctor) {
                  final selected = _selectedDoctors.contains(doctor);
                  return FilterChip(
                    label: Text(doctor),
                    selected: selected,
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          _selectedDoctors.add(doctor);
                        } else {
                          _selectedDoctors.remove(doctor);
                        }
                        if (_selectedDoctors.length ==
                            widget.doctorNames.length) {
                          _selectedDoctors.clear(); // Equivalent to all
                        }
                      });
                    },
                    selectedColor: AppTheme.primaryLight,
                    side: BorderSide(
                      color:
                          selected ? AppTheme.primaryBorder : AppTheme.divider,
                    ),
                  );
                }),
              ],
            ),
          const Gap(16),
          InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Date',
                prefixIcon: Icon(Icons.calendar_today_rounded),
              ),
              child: Text(
                MaterialLocalizations.of(context).formatMediumDate(_date),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 14),
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ),
          const Gap(20),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(
                context,
                _ScheduleFilterResult(
                  doctorNames: _selectedDoctors,
                  date: _date,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Apply Filter',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: Responsive.fontSize(context, 15),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleSearchSheet extends StatefulWidget {
  const _ScheduleSearchSheet({required this.scheduledPatients});

  final List<Patient> scheduledPatients;

  @override
  State<_ScheduleSearchSheet> createState() => _ScheduleSearchSheetState();
}

class _ScheduleSearchSheetState extends State<_ScheduleSearchSheet> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Patient> get _results {
    if (_query.trim().isEmpty) return widget.scheduledPatients;
    final query = _query.toLowerCase().trim();
    return widget.scheduledPatients.where((patient) {
      return patient.searchableText.contains(query) ||
          patient.phone.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;

    return _ActionSheetFrame(
      maxHeightFactor: 0.82,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Text(
            'Search Visits',
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(14),
          TextField(
            controller: _controller,
            autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              hintText: 'Patient, doctor, ID, or phone',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const Gap(14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Center(
                      child: Text(
                        'No matching visits.',
                        style: GoogleFonts.plusJakartaSans(
                          color: AppTheme.textMuted,
                          fontSize: Responsive.fontSize(context, 14),
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: results.length,
                    separatorBuilder: (_, __) => const Gap(10),
                    itemBuilder: (context, index) {
                      final patient = results[index];
                      final visitAt = _parseVisitDateTime(patient);
                      return Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => Navigator.pop(
                            context,
                            _ScheduleVisitRequest(
                              patient: patient,
                              doctorName: patient.assignedDoctor,
                              date: visitAt == null ? null : _dateOnly(visitAt),
                              slot: visitAt == null
                                  ? null
                                  : TimeOfDay.fromDateTime(visitAt),
                            ),
                          ),
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.divider),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.event_available_rounded,
                                    color: AppTheme.primary),
                                const Gap(12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        patient.name,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize:
                                              Responsive.fontSize(context, 14),
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.textPrimary,
                                        ),
                                      ),
                                      const Gap(2),
                                      Text(
                                        '${patient.assignedDoctor} | ${patient.nextVisit}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize:
                                              Responsive.fontSize(context, 12),
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded,
                                    color: AppTheme.textMuted),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ScheduleDayChip extends StatelessWidget {
  const _ScheduleDayChip({
    required this.weekday,
    required this.day,
    required this.selected,
    required this.hasVisits,
    required this.onTap,
  });

  final String weekday;
  final String day;
  final bool selected;
  final bool hasVisits;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final width = Responsive.isMobile(context) ? 52.0 : 58.0;

    return Material(
      color: selected ? AppTheme.primary : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: width,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppTheme.primary : AppTheme.divider,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppTheme.primary.withValues(alpha: 0.22),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Text(
                weekday,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white70 : AppTheme.textSecondary,
                ),
              ),
              const Gap(6),
              Text(
                day,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : AppTheme.textPrimary,
                ),
              ),
              const Gap(2),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: hasVisits
                      ? selected
                          ? Colors.white
                          : AppTheme.accent
                      : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Schedule Slot Card ───────────────────────────────────────────────────────
// CHANGED: removed onProfile, added onSlotTap.
// Tapping a booked slot now opens Schedule Visit directly.
// Only "Mark Paid" button remains for booked slots.

class _ScheduleSlotCard extends StatelessWidget {
  const _ScheduleSlotCard({
    required this.slot,
    required this.patient,
    required this.blocked,
    required this.onSlotTap,
    required this.onBook,
    required this.onMarkPaid,
    required this.onScheduleVisit,
    required this.selectedDoctor,
    required this.selectedDate,
  });

  final TimeOfDay slot;
  final Patient? patient;
  final bool blocked;
  final VoidCallback? onSlotTap;
  final VoidCallback? onBook;
  final VoidCallback? onMarkPaid;
  final ValueChanged<_ScheduleVisitRequest> onScheduleVisit;
  final String? selectedDoctor;
  final DateTime selectedDate;

  @override
  Widget build(BuildContext context) {
    final isBooked = patient != null;
    final visitAt = patient == null ? null : _parseVisitDateTime(patient!);
    final isPaid = patient?.billingRecords.any((record) {
          return visitAt != null &&
              _doesBillingRecordApplyToVisit(patient!, record, visitAt) &&
              record.isPaid;
        }) ??
        false;

    return GestureDetector(
      onTap: isBooked ? onSlotTap : null,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: blocked ? const Color(0xFFF6F7FB) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isBooked ? AppTheme.primaryBorder : AppTheme.divider,
            width: isBooked ? 1.4 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: blocked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.access_time_rounded,
                      size: 14, color: AppTheme.textMuted),
                  const Spacer(),
                  Text(
                    'Maintenance / Blocked',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10,
                      fontStyle: FontStyle.italic,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const Spacer(),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.access_time_rounded,
                          size: 14, color: AppTheme.textSecondary),
                      const Gap(4),
                      Expanded(
                        child: Text(
                          slot.format(context),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (!isBooked)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.primaryBorder),
                          ),
                          child: Text(
                            'Available',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                      if (isBooked)
                        Icon(Icons.chevron_right_rounded,
                            size: 16, color: AppTheme.primary),
                    ],
                  ),
                  const Gap(8),
                  if (isBooked) ...[
                    Text(
                      patient!.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const Gap(2),
                    Text(
                      patient!.assignedDoctor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const Gap(4),
                    Text(
                      patient!.treatments.isEmpty
                          ? 'Treatment not added'
                          : patient!.treatments.first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const Gap(4),
                    Text(
                      'Session ${_formatCurrency(patient!.nextVisitAmount)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    const Gap(6),
                    if (isPaid)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.success.withAlpha(30),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.success),
                        ),
                        child: Text(
                          'Billed ✓',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.success,
                          ),
                        ),
                      ),
                  ] else ...[
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: ElevatedButton(
                        onPressed: onBook,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'Book Slot',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: AppTheme.divider,
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}

class _ActionSheetFrame extends StatelessWidget {
  const _ActionSheetFrame({
    required this.child,
    this.maxHeightFactor = 0.92,
  });

  final Widget child;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * maxHeightFactor;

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
            child: child,
          ),
        ),
      ),
    );
  }
}

class SearchableDropdown<T> extends StatefulWidget {
  const SearchableDropdown({
    super.key,
    this.value,
    required this.items,
    required this.onChanged,
    this.hintText,
    this.searchHintText,
    this.decoration,
    this.prefixIcon,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? hintText;
  final String? searchHintText;
  final InputDecoration? decoration;
  final Widget? prefixIcon;

  @override
  State<SearchableDropdown<T>> createState() => _SearchableDropdownState<T>();
}

class _SearchableDropdownState<T> extends State<SearchableDropdown<T>> {
  final LayerLink _layerLink = LayerLink();
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  OverlayEntry? _overlayEntry;
  List<DropdownMenuItem<T>> _filteredItems = [];
  bool _isDropdownOpen = false;

  String _itemLabel(DropdownMenuItem<T> item) {
    final child = item.child;
    if (child is Text) {
      return child.data ?? item.value?.toString() ?? '';
    }
    return item.value?.toString() ?? '';
  }

  @override
  void initState() {
    super.initState();
    _controller.text = widget.value != null
        ? _itemLabel(widget.items.firstWhere(
            (item) => item.value == widget.value,
            orElse: () => const DropdownMenuItem(child: SizedBox.shrink()),
          ))
        : '';
    _focusNode.addListener(_onFocusChange);
    _controller.addListener(_onTextChange);
  }

  @override
  void didUpdateWidget(SearchableDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _controller.text = widget.value != null
          ? _itemLabel(widget.items.firstWhere(
              (item) => item.value == widget.value,
              orElse: () => const DropdownMenuItem(child: SizedBox.shrink()),
            ))
          : '';
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _controller.removeListener(_onTextChange);
    _focusNode.dispose();
    _controller.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      _showDropdown();
    } else {
      _hideDropdown();
    }
  }

  void _onTextChange() {
    _filterItems();
    if (_isDropdownOpen) {
      _updateOverlay();
    }
  }

  void _filterItems() {
    final query = _controller.text.trim().toLowerCase();
    setState(() {
      _filteredItems = query.isEmpty
          ? widget.items
          : widget.items.where((item) {
              return _itemLabel(item).toLowerCase().contains(query);
            }).toList();
    });
  }

  void _showDropdown() {
    if (_isDropdownOpen) return;
    // Clear filter to show all items when dropdown opens
    _controller.clear();
    _filterItems();
    _overlayEntry = _createOverlayEntry();
    Overlay.of(context).insert(_overlayEntry!);
    setState(() => _isDropdownOpen = true);
  }

  void _hideDropdown() {
    if (!_isDropdownOpen) return;
    _removeOverlay();
    setState(() => _isDropdownOpen = false);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _updateOverlay() {
    _overlayEntry?.markNeedsBuild();
  }

  OverlayEntry _createOverlayEntry() {
    final renderBox = context.findRenderObject() as RenderBox;
    final size = renderBox.size;
    final offset = renderBox.localToGlobal(Offset.zero);

    return OverlayEntry(
      builder: (context) => Positioned(
        left: offset.dx,
        top: offset.dy + size.height + 6,
        width: size.width,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: Offset(0, size.height + 6),
          child: Material(
            elevation: 0,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              constraints: const BoxConstraints(maxHeight: 320),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppTheme.divider,
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                    spreadRadius: 0,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                    spreadRadius: 0,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _filteredItems.isEmpty
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 24,
                        ),
                        color: AppTheme.surface,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_off_outlined,
                              size: 40,
                              color: AppTheme.textSecondary,
                            ),
                            const Gap(8),
                            Text(
                              'No matching items',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _filteredItems.length,
                        itemBuilder: (context, index) {
                          final item = _filteredItems[index];
                          final selected = item.value == widget.value;
                          final isLast = index == _filteredItems.length - 1;

                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () {
                                _controller.text = _itemLabel(item);
                                widget.onChanged(item.value);
                                _focusNode.unfocus();
                                _hideDropdown();
                              },
                              splashColor:
                                  AppTheme.primary.withValues(alpha: 0.1),
                              highlightColor:
                                  AppTheme.primary.withValues(alpha: 0.08),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppTheme.primaryLight
                                      : Colors.transparent,
                                  border: !isLast
                                      ? Border(
                                          bottom: BorderSide(
                                            color: AppTheme.divider,
                                            width: 0.5,
                                          ),
                                        )
                                      : null,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: DefaultTextStyle(
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 14,
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: selected
                                                ? AppTheme.primary
                                                : AppTheme.textPrimary,
                                          ),
                                          child: item.child,
                                        ),
                                      ),
                                      const Gap(12),
                                      if (selected)
                                        Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: AppTheme.primary,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 16,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inputDecoration =
        (widget.decoration ?? const InputDecoration()).copyWith(
      labelText: widget.decoration?.labelText ?? widget.hintText,
      prefixIcon: widget.prefixIcon ?? widget.decoration?.prefixIcon,
      suffixIcon: IconButton(
        icon: Icon(
          _isDropdownOpen
              ? Icons.arrow_drop_up_rounded
              : Icons.arrow_drop_down_rounded,
          color: AppTheme.primary,
        ),
        onPressed: () {
          if (_isDropdownOpen) {
            _hideDropdown();
          } else {
            _focusNode.requestFocus();
          }
        },
      ),
      filled: widget.decoration?.filled ?? true,
      fillColor: widget.decoration?.fillColor ?? AppTheme.surface,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: AppTheme.divider,
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: AppTheme.primary,
          width: 2,
        ),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      contentPadding: widget.decoration?.contentPadding ??
          const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
    );

    return CompositedTransformTarget(
      link: _layerLink,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        decoration: inputDecoration,
        cursorColor: AppTheme.primary,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppTheme.textPrimary,
        ),
        onTap: () {
          if (!_isDropdownOpen) {
            _showDropdown();
          }
        },
      ),
    );
  }
}

class _SimpleInfoSheet extends StatelessWidget {
  const _SimpleInfoSheet({
    required this.title,
    required this.message,
    required this.icon,
    this.actions = const [],
  });

  final String title;
  final String message;
  final IconData icon;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return _ActionSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SheetHandle(),
          const Gap(20),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppTheme.primary),
          ),
          const Gap(14),
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 20),
              fontWeight: FontWeight.w800,
              color: AppTheme.textPrimary,
            ),
          ),
          const Gap(8),
          Text(
            message,
            style: GoogleFonts.plusJakartaSans(
              fontSize: Responsive.fontSize(context, 13),
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          ),
          if (actions.isNotEmpty) ...[
            const Gap(18),
            ...actions,
          ],
        ],
      ),
    );
  }
}

// ─── Schedule Visit Sheet ────────────────────────────────────────────────────

class _ScheduleVisitSheet extends StatefulWidget {
  const _ScheduleVisitSheet({
    required this.patients,
    required this.scheduledPatients,
    required this.doctorNames,
    required this.doctorAvailability,
    this.initialPatient,
    this.initialDoctorName,
    this.initialDate,
    this.initialSlot,
    this.onMarkVisitPaid,
    this.onCompleteVisit,
  });

  final List<Patient> patients;
  final List<Patient> scheduledPatients;
  final List<String> doctorNames;
  final void Function(Patient patient)? onCompleteVisit;
  final Map<String, StaffMember> doctorAvailability;
  final Patient? initialPatient;
  final String? initialDoctorName;
  final DateTime? initialDate;
  final TimeOfDay? initialSlot;
  final ValueChanged<Patient>? onMarkVisitPaid;

  @override
  State<_ScheduleVisitSheet> createState() => _ScheduleVisitSheetState();
}

class _ScheduleVisitSheetState extends State<_ScheduleVisitSheet> {
  Patient? _selectedPatient;
  String? _selectedDoctor;
  DateTime _selectedDate = DateTime.now();
  TimeOfDay? _selectedSlot;
  String? _saveError;
  String? _patientError;
  String? _doctorError;
  String? _slotError;
  final _sessionAmountController = TextEditingController();
  final _notesController = TextEditingController();
  final _dateController = TextEditingController();
  List<CaseMedia> _caseMedia = [];
  List<PrescriptionItem> _prescriptions = [];

  @override
  void initState() {
    super.initState();
    // Find the matching patient from widget.patients by ID to ensure dropdown match
    if (widget.initialPatient != null) {
      _selectedPatient = widget.patients.firstWhere(
        (p) => p.id == widget.initialPatient!.id,
        orElse: () => widget.initialPatient!,
      );
    }
    _selectedDoctor = widget.doctorNames.contains(widget.initialDoctorName)
        ? widget.initialDoctorName
        : null;

    final initialDate = widget.initialDate;
    if (initialDate != null) {
      _selectedDate = DateTime(
        initialDate.year,
        initialDate.month,
        initialDate.day,
      );
    }

    final patient = _selectedPatient;
    if (widget.initialDoctorName == null &&
        patient != null &&
        patient.assignedDoctor.isNotEmpty &&
        widget.doctorNames.contains(patient.assignedDoctor)) {
      _selectedDoctor = patient.assignedDoctor;
    }

    final visitAt = patient == null ? null : _parseVisitDateTime(patient);
    if (visitAt != null) {
      _selectedDate = DateTime(visitAt.year, visitAt.month, visitAt.day);
      _selectedSlot = TimeOfDay.fromDateTime(visitAt);
    }

    if (widget.initialSlot != null) {
      _selectedSlot = widget.initialSlot;
    }

    if (_selectedSlot != null && !_availableSlots.any(_sameSlotAsSelected)) {
      _selectedSlot = null;
    }

    final selectedPatientAmount = _selectedPatient?.nextVisitAmount;
    _sessionAmountController.text =
        selectedPatientAmount == null || selectedPatientAmount <= 0
            ? ''
            : selectedPatientAmount.toString();

    _notesController.text = _selectedPatient?.estimateNotes ?? '';
    _caseMedia = List.of(_selectedPatient?.caseMedia ?? []);
    _prescriptions = List.of(_selectedPatient?.prescriptions ?? []);
    _dateController.text =
        '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';
  }

  @override
  void dispose() {
    _sessionAmountController.dispose();
    _notesController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  List<TimeOfDay> get _availableSlots {
    if (_selectedDoctor == null) return [];
    final doctor = widget.doctorAvailability[_selectedDoctor];
    final selectedDateKey = _dateKey(_selectedDate);
    final occupiedSlots = <String>{};

    for (final scheduledPatient in widget.scheduledPatients) {
      if (scheduledPatient.assignedDoctor != _selectedDoctor) {
        continue;
      }

      final visitAt = _parseVisitDateTime(scheduledPatient);
      if (visitAt == null || _dateKey(visitAt) != selectedDateKey) {
        continue;
      }

      final currentVisitAt = widget.initialPatient == null
          ? null
          : _parseVisitDateTime(widget.initialPatient!);
      final isEditingSameAppointment = currentVisitAt != null &&
          scheduledPatient.id == widget.initialPatient!.id &&
          visitAt == currentVisitAt;

      if (isEditingSameAppointment) {
        continue;
      }

      occupiedSlots.add(_slotKey(TimeOfDay.fromDateTime(visitAt)));
    }

    return _appointmentSlotsForDoctor(doctor, _selectedDate).where((slot) {
      return _isFutureSlot(_selectedDate, slot) &&
          !occupiedSlots.contains(_slotKey(slot));
    }).toList();
  }

  String _slotKey(TimeOfDay slot) => '${slot.hour}:${slot.minute}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year, now.month, now.day),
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

    if (selectedDate == null || !mounted) return;

    setState(() {
      _selectedDate =
          DateTime(selectedDate.year, selectedDate.month, selectedDate.day);
      _dateController.text =
          '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}';
      if (_selectedSlot != null && !_availableSlots.any(_sameSlotAsSelected)) {
        _selectedSlot = null;
      }
    });
  }

  bool _sameSlotAsSelected(TimeOfDay slot) {
    return slot.hour == _selectedSlot?.hour &&
        slot.minute == _selectedSlot?.minute;
  }

  bool _isVisitBilled(Patient patient, DateTime date) {
    final visitAt = date.toIso8601String();
    return patient.billingRecords.any((record) => record.visitAt == visitAt);
  }

  int _maxSessionAmountFor(Patient patient) {
    final finalized = patient.finalizedTreatmentAmount;
    final totalInvoiced = patient.billingRecords
        .fold<int>(0, (total, record) => total + record.amount);
    final remaining = finalized - totalInvoiced;
    return remaining > 0 ? remaining : 0;
  }

  String? _sessionAmountError(Patient patient, int sessionAmount) {
    // Session amount is mandatory
    if (sessionAmount <= 0) {
      return 'Session amount is required.';
    }

    if (patient.finalizedTreatmentAmount <= 0) {
      return 'Add finalized treatment amount before adding a session amount.';
    }

    final maxAmount = _maxSessionAmountFor(patient);
    if (maxAmount <= 0) {
      return 'No remaining treatment amount is available for this patient.';
    }

    if (sessionAmount > maxAmount) {
      return 'Session amount cannot be greater than remaining amount (${_formatCurrency(maxAmount)}).';
    }

    return null;
  }

  void _saveVisit() {
    setState(() {
      _saveError = null;
      _patientError = null;
      _doctorError = null;
      _slotError = null;
    });
    final patient = _selectedPatient;
    final slot = _selectedSlot;
    final doctor = _selectedDoctor;
    if (patient == null || slot == null || doctor == null) {
      setState(() {
        _patientError = patient == null ? 'Select a patient.' : null;
        _doctorError = doctor == null ? 'Select a doctor.' : null;
        _slotError = slot == null ? 'Select an available slot.' : null;
      });
      return;
    }

    final visitAt = _combineDateAndTime(_selectedDate, slot);
    final sessionAmount =
        int.tryParse(_sessionAmountController.text.trim()) ?? 0;
    final amountError = _sessionAmountError(patient, sessionAmount);
    if (amountError != null) {
      setState(() => _saveError = amountError);
      return;
    }

    // Schedule reminders if patient has reminders enabled
    if (patient.remindersEnabled) {
      _scheduleRemindersForVisit(
        patient,
        visitAt,
        doctor,
      );
    }

    final existingBillingRecord = _billingRecordForVisit(patient, visitAt);
    final nextVisitId = patient.nextVisitAt == visitAt.toIso8601String() &&
            patient.nextVisitId.isNotEmpty
        ? patient.nextVisitId
        : existingBillingRecord?.id ?? _generateVisitId(patient.id, visitAt);

    final updatedBillingRecords = existingBillingRecord == null
        ? patient.billingRecords
        : patient.billingRecords.map((record) {
            if (record.id != existingBillingRecord.id) return record;
            return record.copyWith(
              visitAt: visitAt.toIso8601String(),
              doctorName: doctor,
              amount: record.isPaid ? record.amount : sessionAmount,
            );
          }).toList();

    // Merge case media: keep existing patient media and add any new media from this sheet
    final mergedCaseMedia = <CaseMedia>[];
    // Add all existing media from patient
    mergedCaseMedia.addAll(patient.caseMedia);
    // Add any new media added in this sheet that don't exist in patient
    for (final media in _caseMedia) {
      final exists = patient.caseMedia.any(
        (existing) => existing.url == media.url && existing.label == media.label,
      );
      if (!exists) {
        mergedCaseMedia.add(media);
      }
    }

    final updatedPatient = patient.copyWith(
      nextVisitAt: visitAt.toIso8601String(),
      nextVisit: _formatVisitDateTime(context, visitAt),
      nextVisitId: nextVisitId,
      assignedDoctor: doctor,
      nextVisitAmount: sessionAmount,
      estimateNotes: _notesController.text.trim(),
      caseMedia: List.unmodifiable(mergedCaseMedia),
      prescriptions: List.unmodifiable(_prescriptions),
      billingRecords: List.unmodifiable(updatedBillingRecords),
    );

    Navigator.pop(context, updatedPatient);
  }

  List<AppointmentReminder> _scheduleRemindersForVisit(
    Patient patient,
    DateTime visitAt,
    String doctorName,
  ) {
    final reminders = <AppointmentReminder>[];

    // Schedule 24 hours before reminder
    final dayBefore = visitAt.subtract(const Duration(hours: 24));
    if (dayBefore.isAfter(DateTime.now())) {
      reminders.add(AppointmentReminder(
        id: 'reminder_${patient.id}_${visitAt.millisecondsSinceEpoch}_day_before',
        patientId: patient.id,
        patientName: patient.name,
        patientPhone: patient.phone,
        visitAt: visitAt,
        doctorName: doctorName,
        reminderType: ReminderType.dayBefore,
        scheduledFor: dayBefore,
      ));
    }

    // Schedule 30 minutes before reminder
    final thirtyMinutesBefore = visitAt.subtract(const Duration(minutes: 30));
    if (thirtyMinutesBefore.isAfter(DateTime.now())) {
      reminders.add(AppointmentReminder(
        id: 'reminder_${patient.id}_${visitAt.millisecondsSinceEpoch}_30_minutes_before',
        patientId: patient.id,
        patientName: patient.name,
        patientPhone: patient.phone,
        visitAt: visitAt,
        doctorName: doctorName,
        reminderType: ReminderType.hourBefore,
        scheduledFor: thirtyMinutesBefore,
      ));
    }

    // Schedule morning of reminder (9 AM on the day of appointment)
    final morningOf = DateTime(visitAt.year, visitAt.month, visitAt.day, 9, 0);
    if (morningOf.isAfter(DateTime.now()) && morningOf.isBefore(visitAt)) {
      reminders.add(AppointmentReminder(
        id: 'reminder_${patient.id}_${visitAt.millisecondsSinceEpoch}_morning_of',
        patientId: patient.id,
        patientName: patient.name,
        patientPhone: patient.phone,
        visitAt: visitAt,
        doctorName: doctorName,
        reminderType: ReminderType.morningOf,
        scheduledFor: morningOf,
      ));
    }

    return reminders;
  }

  void _openCaseMedia() async {
    final result = await showModalBottomSheet<List<CaseMedia>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _CaseMediaSheet(
        initialMedia: _caseMedia,
      ),
    );
    if (result != null) {
      setState(() {
        // Merge the returned media with the current _caseMedia to preserve both
        final mergedMedia = <CaseMedia>[];
        // Add existing media from _caseMedia
        mergedMedia.addAll(_caseMedia);
        // Add any new media from the result that don't already exist
        for (final media in result) {
          final exists = _caseMedia.any(
            (existing) => existing.url == media.url && existing.label == media.label,
          );
          if (!exists) {
            mergedMedia.add(media);
          }
        }
        _caseMedia = mergedMedia;
      });
    }
  }

  void _openPrescriptions() async {
    final result = await showModalBottomSheet<List<PrescriptionItem>>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _PrescriptionSheet(
        initialPrescriptions: _prescriptions,
      ),
    );
    if (result != null) {
      setState(() {
        _prescriptions = result;
      });
    }
  }

  void _cancelVisit() async {
    final patient = widget.initialPatient;
    if (patient == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Visit'),
        content: const Text('Are you sure you want to cancel this visit?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed == true) {
      Navigator.pop(
        context,
        _ScheduleVisitRequest(
          patient: patient,
          cancel: true,
        ),
      );
    }
  }

  void _markVisitPaid() async {
    final patient = widget.initialPatient;
    if (patient == null || widget.onMarkVisitPaid == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark Visit Paid'),
        content:
            const Text('Are you sure you want to mark this visit as paid?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      widget.onMarkVisitPaid!(patient);
      if (!mounted) return;
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxSheetHeight = screenHeight * 0.92;
    final sheetHeight =
        bottomInset > 0 ? maxSheetHeight - bottomInset : maxSheetHeight;
    final availableSlots = _availableSlots;
    final selectedPatient = _selectedPatient;
    final maxSessionAmount =
        selectedPatient == null ? 0 : _maxSessionAmountFor(selectedPatient);
    final editingPatient = widget.initialPatient;
    final visitPaid = editingPatient != null &&
        (() {
          final visitAt = _parseVisitDateTime(editingPatient);
          if (visitAt == null) return false;
          return editingPatient.billingRecords.any((record) {
            return _doesBillingRecordApplyToVisit(
                  editingPatient,
                  record,
                  visitAt,
                ) &&
                record.isPaid;
          });
        })();

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(maxHeight: sheetHeight),
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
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
                  widget.initialPatient != null
                      ? 'Edit Visit'
                      : 'Schedule Visit',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 20),
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const Gap(6),
                Text(
                  'Choose a patient, doctor, date, and available slot.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: Responsive.fontSize(context, 13),
                    color: AppTheme.textSecondary,
                  ),
                ),
                const Gap(20),
                SearchableDropdown<String>(
                  value: _selectedPatient?.id,
                  items: widget.patients
                      .map((patient) => DropdownMenuItem(
                            value: patient.id,
                            child: Text(patient.name),
                          ))
                      .toList(),
                  hintText: 'Patient',
                  searchHintText: 'Search patient',
                  decoration: InputDecoration(errorText: _patientError),
                  onChanged: (patientId) {
                    setState(() {
                      _selectedPatient = widget.patients.firstWhere(
                        (patient) => patient.id == patientId,
                        orElse: () => widget.patients.first,
                      );
                      _patientError = null;
                      _selectedSlot = null;
                      _slotError = null;
                      _sessionAmountController.text =
                          _selectedPatient == null ||
                                  _selectedPatient!.nextVisitAmount <= 0
                              ? ''
                              : _selectedPatient!.nextVisitAmount.toString();
                    });
                  },
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                ),
                const Gap(12),
                SearchableDropdown<String>(
                  value: _selectedDoctor,
                  items: widget.doctorNames
                      .map((doctor) => DropdownMenuItem(
                            value: doctor,
                            child: Text(doctor),
                          ))
                      .toList(),
                  hintText: 'Doctor',
                  searchHintText: 'Search doctor',
                  decoration: InputDecoration(errorText: _doctorError),
                  onChanged: (doctor) {
                    if (doctor == null) return;
                    setState(() {
                      _selectedDoctor = doctor;
                      _doctorError = null;
                      _selectedSlot = null;
                      _slotError = null;
                    });
                  },
                  prefixIcon: const Icon(Icons.medical_services_outlined),
                ),
                const Gap(12),
                TextFormField(
                  readOnly: true,
                  onTap: _pickDate,
                  decoration: InputDecoration(
                    labelText: 'Date',
                    hintText: 'Select visit date',
                    prefixIcon: const Icon(Icons.calendar_today_outlined),
                    suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
                  ),
                  controller: _dateController,
                ),
                const Gap(12),
                TextFormField(
                  controller: _sessionAmountController,
                  readOnly: selectedPatient != null &&
                      _isVisitBilled(selectedPatient, _selectedDate),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Session Amount *',
                    hintText: selectedPatient != null &&
                            _isVisitBilled(selectedPatient, _selectedDate)
                        ? 'Amount already billed'
                        : 'Amount patient will pay this visit',
                    prefixIcon: const Icon(Icons.payments_outlined),
                  ),
                ),
                if (selectedPatient != null) ...[
                  const Gap(6),
                  Text(
                    'Finalized: ${_formatCurrency(selectedPatient.finalizedTreatmentAmount)} | Pending: ${_formatCurrency(selectedPatient.amountPending)} | Max session: ${_formatCurrency(maxSessionAmount)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 11),
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
                const Gap(12),
                TextFormField(
                  controller: _notesController,
                  maxLines: 3,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(
                    labelText: 'Notes',
                    hintText: 'Additional notes for this visit',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
                if (_saveError != null) ...[
                  const Gap(8),
                  Text(
                    _saveError!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 12),
                      color: AppTheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const Gap(12),
                InkWell(
                  onTap: _openCaseMedia,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Case Media',
                      prefixIcon: Icon(Icons.photo_library_outlined),
                      suffixIcon: Icon(Icons.chevron_right_rounded),
                    ),
                    child: Text(
                      _caseMedia.isEmpty
                          ? 'Add photos and files'
                          : '${_caseMedia.length} item${_caseMedia.length == 1 ? '' : 's'}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
                const Gap(12),
                InkWell(
                  onTap: _openPrescriptions,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Prescriptions',
                      prefixIcon: Icon(Icons.medication_outlined),
                      suffixIcon: Icon(Icons.chevron_right_rounded),
                    ),
                    child: Text(
                      _prescriptions.isEmpty
                          ? 'Add prescriptions'
                          : '${_prescriptions.length} prescription${_prescriptions.length == 1 ? '' : 's'}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: Responsive.fontSize(context, 14),
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ),
                const Gap(18),
                _SectionLabel(title: 'Available Slots'),
                const Gap(10),
                if (availableSlots.isEmpty)
                  Text(
                    _selectedDoctor == null
                        ? 'Select a doctor to view available slots.'
                        : 'No slots available for this doctor on this date.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 13),
                      color: _slotError == null
                          ? AppTheme.textMuted
                          : AppTheme.error,
                      fontWeight: _slotError == null
                          ? FontWeight.w500
                          : FontWeight.w700,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: availableSlots.map((slot) {
                      final selected = _sameSlotAsSelected(slot);
                      return ChoiceChip(
                        label: Text(slot.format(context)),
                        selected: selected,
                        onSelected: (_) => setState(() {
                          _selectedSlot = slot;
                          _slotError = null;
                        }),
                        selectedColor: AppTheme.primaryLight,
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
                if (_slotError != null && availableSlots.isNotEmpty) ...[
                  const Gap(8),
                  Text(
                    _slotError!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: Responsive.fontSize(context, 12),
                      color: AppTheme.error,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const Gap(20),
                if (widget.initialPatient != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _cancelVisit,
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppTheme.error),
                            foregroundColor: AppTheme.error,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            'Cancel Visit',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const Gap(12),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: widget.onCompleteVisit == null
                              ? null
                              : () {
                                  widget
                                      .onCompleteVisit!(widget.initialPatient!);
                                  if (mounted) Navigator.pop(context);
                                },
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: AppTheme.primaryBorder),
                            foregroundColor: AppTheme.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            'Complete Visit',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: visitPaid ? null : _markVisitPaid,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: Text(
                            visitPaid ? 'Billed ✓' : 'Mark Paid',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: Responsive.fontSize(context, 14),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                ],
                const Gap(20),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _saveVisit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      widget.initialPatient != null
                          ? 'Update Visit'
                          : 'Schedule Visit',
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
    );
  }
}
