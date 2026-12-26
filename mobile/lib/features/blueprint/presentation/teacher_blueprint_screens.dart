import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/widgets/saic_cards.dart';
import '../data/blueprint_api.dart';
import 'blueprint_widgets.dart';

String _offeringLabel(Map<String, dynamic> o) {
  final subject = bpStr(o, ['subject_code', 'subjectCode', 'subject_name']);
  final section = bpStr(o, ['section_code', 'sectionCode', 'section_name']);
  final batch = bpStr(o, ['batch_code', 'batchCode']);
  return [subject, batch, section].where((s) => s.isNotEmpty).join(' · ');
}

String _offeringId(Map<String, dynamic> o) =>
    bpStr(o, ['offering_id', 'offeringId', 'id']);

/// Dashboard stats + quick actions, embedded on the teacher home.
class TeacherBlueprintSection extends StatelessWidget {
  const TeacherBlueprintSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SaicSectionHeader(title: 'Teaching Overview'),
        const SizedBox(height: SaicSpacing.xs),
        BpLoader<dynamic>(
          loader: (api) => api.get('/teacher/dashboard'),
          builder: (context, data, reload) {
            final d = bpMap(data);
            String v(List<String> keys) => bpStr(d, keys, '0');
            return BpStatGrid(
              stats: [
                (
                  icon: Icons.class_outlined,
                  label: 'Total classes',
                  value: v(['total_classes', 'totalClasses']),
                ),
                (
                  icon: Icons.groups_outlined,
                  label: 'Total students',
                  value: v(['total_students', 'totalStudents']),
                ),
                (
                  icon: Icons.today_outlined,
                  label: 'Classes today',
                  value: v(['today_classes', 'todayClasses']),
                ),
                (
                  icon: Icons.fact_check_outlined,
                  label: 'Pending attendance',
                  value: v(['pending_attendance', 'pendingAttendance']),
                ),
                (
                  icon: Icons.assignment_outlined,
                  label: 'Pending assignments',
                  value: v(['pending_assignments', 'pendingAssignments']),
                ),
                (
                  icon: Icons.grading_outlined,
                  label: 'Marks to submit',
                  value: v(['pending_marks_submission', 'pendingMarks']),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: SaicSpacing.md),
        SaicQuickActionTile(
          icon: Icons.fact_check_outlined,
          label: 'Take Attendance',
          onTap: () => context.push('/teacher/attendance'),
        ),
        const SizedBox(height: SaicSpacing.xs),
        SaicQuickActionTile(
          icon: Icons.grading_outlined,
          label: 'Enter Marks',
          onTap: () => context.push('/teacher/marks'),
        ),
        const SizedBox(height: SaicSpacing.xs),
        SaicQuickActionTile(
          icon: Icons.event_busy_outlined,
          label: 'Leave Requests',
          onTap: () => context.push('/teacher/leave'),
        ),
      ],
    );
  }
}

class TeacherAttendanceScreen extends StatefulWidget {
  const TeacherAttendanceScreen({super.key});

  @override
  State<TeacherAttendanceScreen> createState() =>
      _TeacherAttendanceScreenState();
}

class _TeacherAttendanceScreenState extends State<TeacherAttendanceScreen> {
  List<Map<String, dynamic>> _offerings = const [];
  List<Map<String, dynamic>> _students = const [];
  String? _selectedOfferingId;
  final Map<String, String> _status = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOfferings();
  }

  Future<void> _loadOfferings() async {
    try {
      final data = await context.read<BlueprintApi>().get('/teacher/classes');
      if (!mounted) return;
      setState(() {
        _offerings = bpList(data, ['classes', 'offerings']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = bpError(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadStudents(String offeringId) async {
    setState(() {
      _selectedOfferingId = offeringId;
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<BlueprintApi>().get(
            '/teacher/attendance/students',
            query: {'offeringId': offeringId},
          );
      if (!mounted) return;
      final students = bpList(data, ['students']);
      setState(() {
        _students = students;
        _status
          ..clear()
          ..addEntries(
            students.map(
              (s) => MapEntry(
                bpStr(s, ['student_profile_id', 'studentProfileId', 'id']),
                bpStr(s, ['status'], 'PRESENT'),
              ),
            ),
          );
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = bpError(e);
        _loading = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_selectedOfferingId == null) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      final date =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await context.read<BlueprintApi>().post('/teacher/attendance', {
        'offeringId': _selectedOfferingId,
        'date': date,
        'records': [
          for (final entry in _status.entries)
            {'studentProfileId': entry.key, 'status': entry.value},
        ],
      });
      if (!mounted) return;
      bpToast(context, 'Attendance saved.');
    } catch (e) {
      if (!mounted) return;
      bpToast(context, bpError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BpScaffold(
      title: 'Take Attendance',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(SaicSpacing.md),
              child: Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(SaicSpacing.md),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _selectedOfferingId,
                  decoration: const InputDecoration(
                    labelText: 'Class',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final o in _offerings)
                      DropdownMenuItem(
                        value: _offeringIdOf(o),
                        child: Text(_offeringLabel(o)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) _loadStudents(value);
                  },
                ),
                const SizedBox(height: SaicSpacing.md),
                if (_selectedOfferingId != null && _students.isEmpty)
                  const BpEmpty(title: 'No students in this class'),
                for (final s in _students)
                  BpRecordCard(
                    title: bpStr(s, ['full_name', 'fullName', 'name']),
                    lines: [
                      bpStr(s, ['student_id_number', 'studentIdNumber']),
                    ],
                    actions: [
                      for (final status in const [
                        'PRESENT',
                        'ABSENT',
                        'LATE',
                        'LEAVE',
                      ])
                        ChoiceChip(
                          label: Text(status),
                          selected:
                              _status[bpStr(s, [
                                'student_profile_id',
                                'studentProfileId',
                                'id',
                              ])] ==
                              status,
                          onSelected: (_) => setState(
                            () =>
                                _status[bpStr(s, [
                                      'student_profile_id',
                                      'studentProfileId',
                                      'id',
                                    ])] =
                                    status,
                          ),
                        ),
                    ],
                  ),
                if (_students.isNotEmpty)
                  FilledButton(
                    onPressed: _saving ? null : _submit,
                    child: Text(_saving ? 'Saving...' : 'Submit Attendance'),
                  ),
              ],
            ),
    );
  }

  String _offeringIdOf(Map<String, dynamic> o) => _offeringId(o);
}

class TeacherMarksScreen extends StatefulWidget {
  const TeacherMarksScreen({super.key});

  @override
  State<TeacherMarksScreen> createState() => _TeacherMarksScreenState();
}

class _TeacherMarksScreenState extends State<TeacherMarksScreen> {
  List<Map<String, dynamic>> _exams = const [];
  List<Map<String, dynamic>> _students = const [];
  String? _examId;
  final Map<String, Map<String, TextEditingController>> _controllers = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  static const _components = [
    ('writtenMarks', 'Written'),
    ('mcqMarks', 'MCQ'),
    ('practicalMarks', 'Practical'),
    ('attendanceMarks', 'Attendance'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final map in _controllers.values) {
      for (final controller in map.values) {
        controller.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = context.read<BlueprintApi>();
      final exams = bpList(await api.get('/teacher/exams'), ['exams']);
      if (!mounted) return;
      setState(() {
        _exams = exams;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = bpError(e);
        _loading = false;
      });
    }
  }

  Future<void> _onExamSelected(String? examId) async {
    setState(() {
      _examId = examId;
      _students = const [];
      _error = null;
    });
    for (final map in _controllers.values) {
      for (final controller in map.values) {
        controller.dispose();
      }
    }
    _controllers.clear();
    if (examId == null || examId.isEmpty) return;

    setState(() => _loading = true);
    try {
      final api = context.read<BlueprintApi>();
      final detail = await api.get('/exams/$examId');
      final sectionId = bpStr(detail, ['section_id', 'sectionId']);
      final existingMarks = bpList(detail, ['marks']);
      final existingByStudent = <String, Map<String, dynamic>>{};
      for (final m in existingMarks) {
        final sid = bpStr(m, ['student_profile_id', 'studentProfileId']);
        if (sid.isNotEmpty) {
          existingByStudent[sid] = m;
        }
      }

      List<Map<String, dynamic>> roster = const [];
      if (sectionId.isNotEmpty) {
        roster = bpList(
          await api.get('/teachers/me/classes/$sectionId'),
          ['students'],
        );
      } else {
        roster = bpList(await api.get('/teacher/students'), ['students']);
      }

      for (final s in roster) {
        final sid = bpStr(s, ['student_profile_id', 'studentProfileId', 'id']);
        final prev = existingByStudent[sid];
        if (sid.isNotEmpty && prev != null) {
          final ctrls = _forStudent(sid);
          final written = prev['written_marks'] ?? prev['writtenMarks'];
          final mcq = prev['mcq_marks'] ?? prev['mcqMarks'];
          final practical = prev['practical_marks'] ?? prev['practicalMarks'];
          final attendance =
              prev['attendance_marks'] ?? prev['attendanceMarks'];
          if (written != null) ctrls['writtenMarks']?.text = '$written';
          if (mcq != null) ctrls['mcqMarks']?.text = '$mcq';
          if (practical != null) ctrls['practicalMarks']?.text = '$practical';
          if (attendance != null) {
            ctrls['attendanceMarks']?.text = '$attendance';
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _students = roster;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = bpError(e);
        _loading = false;
      });
    }
  }

  Map<String, TextEditingController> _forStudent(String id) {
    return _controllers.putIfAbsent(
      id,
      () => {for (final (key, _) in _components) key: TextEditingController()},
    );
  }

  Future<void> _save({required bool submit}) async {
    if (_examId == null) return;
    final payload = <Map<String, dynamic>>[];
    for (final s in _students) {
      final sid = bpStr(s, ['student_profile_id', 'studentProfileId', 'id']);
      if (sid.isEmpty) continue;
      final ctrls = _controllers[sid];
      if (ctrls == null) continue;
      // Never overwrite unmarked students with 0: only submit rows where at
      // least one component has been explicitly entered.
      final hasAnyValue = _components.any(
        (c) => (ctrls[c.$1]?.text.trim() ?? '').isNotEmpty,
      );
      if (!hasAnyValue) continue;
      payload.add({
        'studentProfileId': sid,
        for (final (key, _) in _components)
          key: bpNum(ctrls[key]?.text),
      });
    }
    if (payload.isEmpty) {
      bpToast(context, 'Enter marks for at least one student before saving.');
      return;
    }
    setState(() => _saving = true);
    try {
      final api = context.read<BlueprintApi>();
      await api.post('/teacher/marks', {'examId': _examId, 'marks': payload});
      if (submit) {
        await api.post('/teacher/marks/submit', {'examId': _examId});
      }
      if (!mounted) return;
      bpToast(
        context,
        submit
            ? 'Submitted marks for ${payload.length} student(s) for review.'
            : 'Saved marks for ${payload.length} student(s).',
      );
    } catch (e) {
      if (!mounted) return;
      bpToast(context, bpError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BpScaffold(
      title: 'Enter Marks',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(SaicSpacing.md),
              child: Text(_error!),
            )
          : ListView(
              padding: const EdgeInsets.all(SaicSpacing.md),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _examId,
                  decoration: const InputDecoration(
                    labelText: 'Exam',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final e in _exams)
                      DropdownMenuItem(
                        value: bpStr(e, ['id']),
                        child: Text(
                          '${bpStr(e, ['title', 'name', 'exam_name'])} (${bpStr(e, ['status'])})',
                        ),
                      ),
                  ],
                  onChanged: _onExamSelected,
                ),
                const SizedBox(height: SaicSpacing.md),
                if (_students.isEmpty)
                  const BpEmpty(title: 'No students found'),
                for (final s in _students)
                  BpRecordCard(
                    title: bpStr(s, ['full_name', 'fullName', 'name']),
                    lines: [
                      bpStr(s, ['student_id_number', 'studentIdNumber']),
                    ],
                    actions: [
                      for (final (key, label) in _components)
                        SizedBox(
                          width: 104,
                          child: TextField(
                            controller: _forStudent(
                              bpStr(s, [
                                'student_profile_id',
                                'studentProfileId',
                                'id',
                              ]),
                            )[key],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: label,
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                    ],
                  ),
                if (_examId != null && _students.isNotEmpty)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => _save(submit: false),
                          child: const Text('Save Marks'),
                        ),
                      ),
                      const SizedBox(width: SaicSpacing.xs),
                      Expanded(
                        child: FilledButton(
                          onPressed: _saving ? null : () => _save(submit: true),
                          child: const Text('Save + Submit'),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
}

class TeacherLeaveScreen extends StatefulWidget {
  const TeacherLeaveScreen({super.key});

  @override
  State<TeacherLeaveScreen> createState() => _TeacherLeaveScreenState();
}

class _TeacherLeaveScreenState extends State<TeacherLeaveScreen> {
  int _reloadTick = 0;

  @override
  Widget build(BuildContext context) {
    return BpScaffold(
      title: 'Leave Requests',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final api = context.read<BlueprintApi>();
          final values = await bpFormDialog(
            context,
            title: 'Apply for Leave',
            submitLabel: 'Apply',
            fields: [
              bpField('leaveType', 'Leave type (SICK/CASUAL/OTHER)'),
              bpField('startDate', 'Start date (YYYY-MM-DD)'),
              bpField('endDate', 'End date (YYYY-MM-DD)'),
              bpField('reason', 'Reason'),
            ],
          );
          if (values == null || !context.mounted) return;
          try {
            await api.post('/teacher/leave-requests', values);
            if (mounted) setState(() => _reloadTick++);
            if (context.mounted) bpToast(context, 'Leave request sent.');
          } catch (e) {
            if (context.mounted) bpToast(context, bpError(e));
          }
        },
        icon: const Icon(Icons.add),
        label: const Text('Apply'),
      ),
      child: BpLoader<dynamic>(
        key: ValueKey(_reloadTick),
        loader: (api) => api.get('/teacher/leave-requests'),
        builder: (context, data, reload) {
          final items = bpList(data, ['leaveRequests', 'requests']);
          if (items.isEmpty) {
            return ListView(
              children: const [BpEmpty(title: 'No leave requests')],
            );
          }
          return ListView(
            padding: const EdgeInsets.all(SaicSpacing.md),
            children: [
              for (final item in items)
                BpRecordCard(
                  title: bpStr(item, ['leave_type', 'leaveType'], 'Leave'),
                  badge: bpStr(item, ['status']),
                  lines: [
                    '${bpStr(item, ['start_date', 'startDate'])} to ${bpStr(item, ['end_date', 'endDate'])}',
                    bpStr(item, ['reason']),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
