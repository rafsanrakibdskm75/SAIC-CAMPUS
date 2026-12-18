import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/saic_tokens.dart';
import '../../../core/widgets/saic_cards.dart';
import '../../authentication/application/auth_controller.dart';
import '../data/blueprint_api.dart';
import 'blueprint_widgets.dart';

Future<void> _act(
  BuildContext context,
  WidgetRef ref,
  Future<dynamic> Function(BlueprintApi api) action,
  String doneMessage,
  VoidCallback reload,
) async {
  try {
    await action(ref.read(blueprintApiProvider));
    if (context.mounted) bpToast(context, doneMessage);
    reload();
  } catch (e) {
    if (context.mounted) bpToast(context, bpError(e));
  }
}

Widget _listPage(
  List<Map<String, dynamic>> items,
  Widget Function(Map<String, dynamic> item) card,
  String emptyTitle,
) {
  if (items.isEmpty) {
    return ListView(children: [BpEmpty(title: emptyTitle)]);
  }
  return ListView(
    padding: const EdgeInsets.all(SaicSpacing.md),
    children: [for (final item in items) card(item)],
  );
}

class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final isSuper = user?.isSuperAdmin ?? false;
    final modules = <(IconData, String, String)>[
      (
        Icons.verified_user_outlined,
        'Student Verifications',
        '/admin/verifications',
      ),
      (Icons.payments_outlined, 'Fees & Accounts', '/admin/fees'),
      (Icons.local_library_outlined, 'Library', '/admin/library'),
      (Icons.directions_bus_outlined, 'Transport', '/admin/transport'),
      (Icons.event_busy_outlined, 'Leave Approvals', '/admin/leave'),
      (
        Icons.fact_check_outlined,
        'Attendance Corrections',
        '/admin/corrections',
      ),
      (Icons.assessment_outlined, 'Reports', '/admin/reports'),
      (
        Icons.construction_outlined,
        'Maintenance Control',
        '/admin/maintenance',
      ),
      if (isSuper) ...[
        (Icons.apartment_outlined, 'Campuses', '/admin/campuses'),
        (Icons.people_outline, 'Users', '/admin/users'),
        (
          Icons.admin_panel_settings_outlined,
          'Roles & Permissions',
          '/admin/roles',
        ),
        (
          Icons.monitor_heart_outlined,
          'System Health & Backup',
          '/admin/system',
        ),
      ],
    ];
    return BpScaffold(
      title: isSuper ? 'Super Admin' : 'Admin',
      child: ListView(
        padding: const EdgeInsets.all(SaicSpacing.md),
        children: [
          Text(
            'Welcome, ${user?.fullName ?? ''}',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: SaicSpacing.md),
          BpLoader<dynamic>(
            loader: (api) => api.get('/admin/dashboard'),
            builder: (context, data, reload) {
              final kpis = bpMap(bpMap(data)['kpis']);
              String v(String key) => bpStr(kpis, [key], '0');
              return BpStatGrid(
                stats: [
                  (
                    icon: Icons.school_outlined,
                    label: 'Students',
                    value: v('students'),
                  ),
                  (
                    icon: Icons.pending_actions_outlined,
                    label: 'Pending verifications',
                    value: v('pendingVerifications'),
                  ),
                  (
                    icon: Icons.person_outline,
                    label: 'Teachers',
                    value: v('teachers'),
                  ),
                  (
                    icon: Icons.campaign_outlined,
                    label: 'Published notices',
                    value: v('publishedNotices'),
                  ),
                ],
              );
            },
          ),
          if (isSuper) ...[
            const SizedBox(height: SaicSpacing.md),
            BpLoader<dynamic>(
              loader: (api) => api.get('/superadmin/dashboard'),
              builder: (context, data, reload) {
                final d = bpMap(data);
                String v(List<String> keys) => bpStr(d, keys, '0');
                return BpStatGrid(
                  stats: [
                    (
                      icon: Icons.apartment_outlined,
                      label: 'Active campuses',
                      value: v(['activeCampuses', 'campuses_active']),
                    ),
                    (
                      icon: Icons.people_outline,
                      label: 'Total users',
                      value: v(['totalUsers', 'users']),
                    ),
                    (
                      icon: Icons.school_outlined,
                      label: 'Students',
                      value: v(['totalStudents', 'students']),
                    ),
                    (
                      icon: Icons.devices_outlined,
                      label: 'Active sessions',
                      value: v(['activeSessions', 'sessions']),
                    ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: SaicSpacing.lg),
          const SaicSectionHeader(title: 'Modules'),
          const SizedBox(height: SaicSpacing.xs),
          for (final (icon, label, route) in modules) ...[
            SaicQuickActionTile(
              icon: icon,
              label: label,
              onTap: () => context.push(route),
            ),
            const SizedBox(height: SaicSpacing.xs),
          ],
          SaicQuickActionTile(
            icon: Icons.logout_outlined,
            label: 'Sign Out',
            onTap: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
    );
  }
}

class AdminVerificationsScreen extends ConsumerWidget {
  const AdminVerificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Student Verifications',
      child: BpLoader<dynamic>(
        loader: (api) => api.get('/admin/verifications'),
        builder: (context, data, reload) {
          final items = bpList(data);
          return _listPage(items, (v) {
            final status = bpStr(v, ['status']);
            final decided = status == 'VERIFIED' || status == 'REJECTED';
            return BpRecordCard(
              title: bpStr(v, ['full_name', 'fullName']),
              badge: status,
              lines: [
                bpStr(v, ['email']),
                'ID: ${bpStr(v, ['submitted_student_id', 'submittedStudentId'])}',
                '${bpStr(v, ['department_code'])} · ${bpStr(v, ['batch_code'])} · ${bpStr(v, ['section_code'])}',
              ],
              actions: [
                FilledButton(
                  onPressed: decided
                      ? null
                      : () => _act(
                          context,
                          ref,
                          (api) => api.post(
                            '/admin/verifications/${v['id']}/approve',
                          ),
                          'Approved.',
                          reload,
                        ),
                  child: const Text('Approve'),
                ),
                OutlinedButton(
                  onPressed: decided
                      ? null
                      : () => _act(
                          context,
                          ref,
                          (api) => api.post(
                            '/admin/verifications/${v['id']}/reject',
                          ),
                          'Rejected.',
                          reload,
                        ),
                  child: const Text('Reject'),
                ),
              ],
            );
          }, 'No verification requests');
        },
      ),
    );
  }
}

class AdminFeesScreen extends ConsumerWidget {
  const AdminFeesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Fees & Accounts',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final values = await bpFormDialog(
            context,
            title: 'Create Invoice',
            submitLabel: 'Create',
            fields: [
              bpField('studentProfileId', 'Student profile ID'),
              bpField('title', 'Title'),
              bpField('itemName', 'Item name'),
              bpField('amount', 'Amount (BDT)', number: true),
              bpField('dueDate', 'Due date (YYYY-MM-DD)'),
            ],
          );
          if (values == null || !context.mounted) return;
          await _act(
            context,
            ref,
            (api) => api.post('/admin/fees/invoices', {
              'studentProfileId': values['studentProfileId'],
              'title': values['title'],
              'dueDate': values['dueDate'],
              'items': [
                {'name': values['itemName'], 'amount': bpNum(values['amount'])},
              ],
            }),
            'Invoice created.',
            () {},
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Invoice'),
      ),
      child: BpLoader<dynamic>(
        loader: (api) => api.get('/admin/fees'),
        builder: (context, data, reload) {
          final d = bpMap(data);
          final summary = bpMap(d['summary']);
          final invoices = bpList(data, ['invoices']);
          return ListView(
            padding: const EdgeInsets.all(SaicSpacing.md),
            children: [
              BpStatGrid(
                stats: [
                  (
                    icon: Icons.receipt_long_outlined,
                    label: 'Total invoiced',
                    value: bpStr(summary, [
                      'totalInvoiced',
                      'total_invoiced',
                    ], '0'),
                  ),
                  (
                    icon: Icons.payments_outlined,
                    label: 'Total collected',
                    value: bpStr(summary, [
                      'totalCollected',
                      'total_paid',
                      'collected',
                    ], '0'),
                  ),
                  (
                    icon: Icons.pending_actions_outlined,
                    label: 'Total due',
                    value: bpStr(summary, [
                      'totalDue',
                      'total_due',
                      'due',
                    ], '0'),
                  ),
                  (
                    icon: Icons.description_outlined,
                    label: 'Invoices',
                    value: '${invoices.length}',
                  ),
                ],
              ),
              const SizedBox(height: SaicSpacing.md),
              if (invoices.isEmpty) const BpEmpty(title: 'No invoices yet'),
              for (final inv in invoices)
                BpRecordCard(
                  title: bpStr(inv, [
                    'title',
                    'invoice_number',
                    'invoiceNumber',
                  ]),
                  badge: bpStr(inv, ['status']),
                  lines: [
                    bpStr(inv, ['student_name', 'full_name', 'studentName']),
                    'Total: ${bpStr(inv, ['total_amount', 'totalAmount'])} · Paid: ${bpStr(inv, ['paid_amount', 'paidAmount'])}',
                    'Due: ${bpStr(inv, ['due_date', 'dueDate'])}',
                  ],
                  actions: [
                    FilledButton(
                      onPressed: bpStr(inv, ['status']) == 'PAID'
                          ? null
                          : () async {
                              final values = await bpFormDialog(
                                context,
                                title: 'Record Payment',
                                submitLabel: 'Record',
                                fields: [
                                  bpField(
                                    'amount',
                                    'Amount (BDT)',
                                    number: true,
                                  ),
                                  bpField(
                                    'method',
                                    'Method (CASH/BKASH/NAGAD/BANK)',
                                  ),
                                ],
                              );
                              if (values == null || !context.mounted) return;
                              await _act(
                                context,
                                ref,
                                (api) => api.post('/admin/fees/payments', {
                                  'invoiceId': inv['id'],
                                  'amount': bpNum(values['amount']),
                                  'method': values['method'],
                                }),
                                'Payment recorded.',
                                reload,
                              );
                            },
                      child: const Text('Record Payment'),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class AdminLibraryScreen extends ConsumerStatefulWidget {
  const AdminLibraryScreen({super.key});

  @override
  ConsumerState<AdminLibraryScreen> createState() => _AdminLibraryScreenState();
}

class _AdminLibraryScreenState extends ConsumerState<AdminLibraryScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return BpScaffold(
      title: 'Library',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final values = await bpFormDialog(
            context,
            title: 'Add Book',
            submitLabel: 'Add',
            fields: [
              bpField('title', 'Title'),
              bpField('author', 'Author'),
              bpField('isbn', 'ISBN'),
              bpField('totalCopies', 'Total copies', number: true),
            ],
          );
          if (values == null || !mounted) return;
          await _act(
            context,
            ref,
            (api) => api.post('/admin/library/books', {
              'title': values['title'],
              'author': values['author'],
              'isbn': values['isbn'],
              'totalCopies': bpNum(values['totalCopies']).toInt(),
            }),
            'Book added.',
            () => setState(() {}),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Book'),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(SaicSpacing.md),
            child: TextField(
              decoration: const InputDecoration(
                labelText: 'Search books',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (value) => setState(() => _search = value.trim()),
            ),
          ),
          Expanded(
            child: BpLoader<dynamic>(
              key: ValueKey(_search),
              loader: (api) => api.get(
                '/admin/library/books',
                query: _search.isEmpty ? null : {'search': _search},
              ),
              builder: (context, data, reload) {
                final books = bpList(data, ['books']);
                return _listPage(books, (book) {
                  return BpRecordCard(
                    title: bpStr(book, ['title']),
                    badge:
                        '${bpStr(book, ['available_copies', 'availableCopies'], '0')} available',
                    lines: [
                      bpStr(book, ['author']),
                      'ISBN: ${bpStr(book, ['isbn'])}',
                    ],
                    actions: [
                      FilledButton(
                        onPressed: () async {
                          final values = await bpFormDialog(
                            context,
                            title: 'Issue Book',
                            submitLabel: 'Issue',
                            fields: [
                              bpField('studentProfileId', 'Student profile ID'),
                            ],
                          );
                          if (values == null || !context.mounted) return;
                          await _act(
                            context,
                            ref,
                            (api) => api.post('/admin/library/issue', {
                              'bookId': book['id'],
                              'studentProfileId': values['studentProfileId'],
                            }),
                            'Book issued.',
                            reload,
                          );
                        },
                        child: const Text('Issue'),
                      ),
                      OutlinedButton(
                        onPressed: () => context.push('/admin/library/issues'),
                        child: const Text('Issues'),
                      ),
                    ],
                  );
                }, 'No books found');
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AdminLibraryIssuesScreen extends ConsumerWidget {
  const AdminLibraryIssuesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Book Issues',
      child: BpLoader<dynamic>(
        loader: (api) => api.get('/admin/library/issues'),
        builder: (context, data, reload) {
          final items = bpList(data, ['issues']);
          return _listPage(items, (issue) {
            final status = bpStr(issue, ['status']);
            return BpRecordCard(
              title: bpStr(issue, ['book_title', 'title'], 'Book'),
              badge: status,
              lines: [
                bpStr(issue, ['student_name', 'full_name']),
                'Due: ${bpStr(issue, ['due_date', 'dueDate'])}',
                if (bpStr(issue, ['fine_amount', 'fineAmount']).isNotEmpty)
                  'Fine: ${bpStr(issue, ['fine_amount', 'fineAmount'])}',
              ],
              actions: [
                FilledButton(
                  onPressed: status == 'ISSUED'
                      ? () => _act(
                          context,
                          ref,
                          (api) => api.post('/admin/library/return', {
                            'issueId': issue['id'],
                          }),
                          'Book returned.',
                          reload,
                        )
                      : null,
                  child: const Text('Return'),
                ),
              ],
            );
          }, 'No book issues');
        },
      ),
    );
  }
}

class AdminTransportScreen extends ConsumerWidget {
  const AdminTransportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: BpScaffold(
        title: 'Transport',
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Vehicles'),
                Tab(text: 'Drivers'),
                Tab(text: 'Routes'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _TransportTab(
                    path: '/admin/transport/vehicles',
                    titleField: [
                      'registration_number',
                      'registrationNumber',
                      'name',
                    ],
                    addTitle: 'Add Vehicle',
                    fields: [
                      bpField('registrationNumber', 'Registration number'),
                      bpField('type', 'Type (BUS/MICROBUS)'),
                      bpField('capacity', 'Capacity', number: true),
                    ],
                  ),
                  _TransportTab(
                    path: '/admin/transport/drivers',
                    titleField: ['name', 'full_name'],
                    addTitle: 'Add Driver',
                    fields: [
                      bpField('name', 'Name'),
                      bpField('phone', 'Phone'),
                      bpField('licenseNumber', 'License number'),
                    ],
                  ),
                  _TransportTab(
                    path: '/admin/transport/routes',
                    titleField: ['name', 'route_name'],
                    addTitle: 'Add Route',
                    fields: [
                      bpField('name', 'Route name'),
                      bpField('startPoint', 'Start point'),
                      bpField('endPoint', 'End point'),
                      bpField('fare', 'Fare (BDT)', number: true),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransportTab extends ConsumerWidget {
  const _TransportTab({
    required this.path,
    required this.titleField,
    required this.addTitle,
    required this.fields,
  });

  final String path;
  final List<String> titleField;
  final String addTitle;
  final List<({String key, String label, bool number, bool obscure})> fields;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpLoader<dynamic>(
      loader: (api) => api.get(path),
      builder: (context, data, reload) {
        final items = bpList(data);
        return Stack(
          children: [
            _listPage(items, (item) {
              return BpRecordCard(
                title: bpStr(item, titleField, 'Record'),
                badge: bpStr(item, ['status']),
                lines: [
                  for (final entry in item.entries)
                    if (entry.value != null &&
                        !['id', 'created_at', 'updated_at'].contains(entry.key))
                      '${entry.key}: ${entry.value}',
                ].take(4).toList(),
              );
            }, 'Nothing here yet'),
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton.extended(
                heroTag: path,
                onPressed: () async {
                  final values = await bpFormDialog(
                    context,
                    title: addTitle,
                    submitLabel: 'Add',
                    fields: fields,
                  );
                  if (values == null || !context.mounted) return;
                  await _act(
                    context,
                    ref,
                    (api) => api.post(path, {
                      for (final field in fields)
                        field.key: field.number
                            ? bpNum(values[field.key])
                            : values[field.key],
                    }),
                    'Added.',
                    reload,
                  );
                },
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class AdminLeaveScreen extends ConsumerWidget {
  const AdminLeaveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Leave Approvals',
      child: BpLoader<dynamic>(
        loader: (api) => api.get('/admin/leave-requests'),
        builder: (context, data, reload) {
          final items = bpList(data, ['leaveRequests', 'requests']);
          return _listPage(items, (item) {
            final status = bpStr(item, ['status']);
            final decided = status == 'APPROVED' || status == 'REJECTED';
            return BpRecordCard(
              title: bpStr(item, [
                'full_name',
                'teacher_name',
                'name',
              ], 'Teacher'),
              badge: status,
              lines: [
                bpStr(item, ['leave_type', 'leaveType']),
                '${bpStr(item, ['start_date', 'startDate'])} to ${bpStr(item, ['end_date', 'endDate'])}',
                bpStr(item, ['reason']),
              ],
              actions: [
                FilledButton(
                  onPressed: decided
                      ? null
                      : () => _act(
                          context,
                          ref,
                          (api) => api.post(
                            '/admin/leave-requests/${item['id']}/approve',
                          ),
                          'Leave approved.',
                          reload,
                        ),
                  child: const Text('Approve'),
                ),
                OutlinedButton(
                  onPressed: decided
                      ? null
                      : () => _act(
                          context,
                          ref,
                          (api) => api.post(
                            '/admin/leave-requests/${item['id']}/reject',
                          ),
                          'Leave rejected.',
                          reload,
                        ),
                  child: const Text('Reject'),
                ),
              ],
            );
          }, 'No leave requests');
        },
      ),
    );
  }
}

class AdminCorrectionsScreen extends ConsumerWidget {
  const AdminCorrectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Attendance Corrections',
      child: BpLoader<dynamic>(
        loader: (api) => api.get('/admin/attendance/corrections'),
        builder: (context, data, reload) {
          final items = bpList(data, ['corrections']);
          return _listPage(items, (item) {
            final status = bpStr(item, ['status']);
            final decided = status == 'APPROVED' || status == 'REJECTED';
            return BpRecordCard(
              title: bpStr(item, ['student_name', 'full_name'], 'Student'),
              badge: status,
              lines: [
                '${bpStr(item, ['old_status', 'oldStatus'])} → ${bpStr(item, ['new_status', 'newStatus'])}',
                bpStr(item, ['reason']),
                bpStr(item, ['date', 'attendance_date']),
              ],
              actions: [
                FilledButton(
                  onPressed: decided
                      ? null
                      : () => _act(
                          context,
                          ref,
                          (api) => api.post(
                            '/admin/attendance/corrections/${item['id']}/approve',
                          ),
                          'Correction approved.',
                          reload,
                        ),
                  child: const Text('Approve'),
                ),
                OutlinedButton(
                  onPressed: decided
                      ? null
                      : () => _act(
                          context,
                          ref,
                          (api) => api.post(
                            '/admin/attendance/corrections/${item['id']}/reject',
                          ),
                          'Correction rejected.',
                          reload,
                        ),
                  child: const Text('Reject'),
                ),
              ],
            );
          }, 'No correction requests');
        },
      ),
    );
  }
}

class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen> {
  String _type = 'summary';
  static const _types = [
    'summary',
    'students',
    'teachers',
    'attendance',
    'exams',
    'fees',
    'due',
    'admissions',
  ];

  @override
  Widget build(BuildContext context) {
    return BpScaffold(
      title: 'Reports',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(SaicSpacing.md),
            child: DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'Report type',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final type in _types)
                  DropdownMenuItem(value: type, child: Text(type)),
              ],
              onChanged: (value) => setState(() => _type = value ?? 'summary'),
            ),
          ),
          Expanded(
            child: BpLoader<dynamic>(
              key: ValueKey(_type),
              loader: (api) =>
                  api.get('/admin/reports', query: {'type': _type}),
              builder: (context, data, reload) {
                final rows = bpList(data, ['rows', 'report']);
                if (rows.isNotEmpty) {
                  return _listPage(rows, (row) {
                    final entries = row.entries
                        .where((e) => e.value != null)
                        .toList();
                    return BpRecordCard(
                      title: entries.isEmpty
                          ? 'Record'
                          : '${entries.first.value}',
                      lines: [
                        for (final entry in entries.skip(1).take(5))
                          '${entry.key}: ${entry.value}',
                      ],
                    );
                  }, 'No report data');
                }
                final map = bpMap(data);
                return ListView(
                  padding: const EdgeInsets.all(SaicSpacing.md),
                  children: [
                    BpStatGrid(
                      stats: [
                        for (final entry in map.entries.where(
                          (e) => e.value is num || e.value is String,
                        ))
                          (
                            icon: Icons.assessment_outlined,
                            label: entry.key,
                            value: '${entry.value}',
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AdminMaintenanceScreen extends ConsumerStatefulWidget {
  const AdminMaintenanceScreen({super.key});

  @override
  ConsumerState<AdminMaintenanceScreen> createState() =>
      _AdminMaintenanceScreenState();
}

class _AdminMaintenanceScreenState
    extends ConsumerState<AdminMaintenanceScreen> {
  bool _enabled = false;
  String _animation = 'orbit';
  bool _loading = true;
  bool _saving = false;
  final _title = TextEditingController();
  final _message = TextEditingController();
  final _eta = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    _eta.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = bpMap(
        await ref.read(blueprintApiProvider).get('/settings/public'),
      );
      if (!mounted) return;
      setState(() {
        _enabled = data['maintenanceMode'] == true;
        _title.text = bpStr(data, [
          'maintenanceTitle',
        ], 'Scheduled Maintenance');
        _message.text = bpStr(data, ['maintenanceMessage']);
        _eta.text = bpStr(data, ['maintenanceEta']);
        _animation = bpStr(data, ['maintenanceAnimation'], 'orbit');
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(blueprintApiProvider).put('/admin/maintenance', {
        'enabled': _enabled,
        'title': _title.text.trim(),
        'message': _message.text.trim(),
        'eta': _eta.text.trim(),
        'animation': _animation,
      });
      if (mounted) bpToast(context, 'Maintenance screen saved.');
    } catch (e) {
      if (mounted) bpToast(context, bpError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _uploadMedia() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'mp4', 'webm'],
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final file = picked.first;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    try {
      await ref
          .read(blueprintApiProvider)
          .postForm(
            '/admin/maintenance/media',
            FormData.fromMap({
              'media': MultipartFile.fromBytes(bytes, filename: file.name),
            }),
          );
      if (mounted) bpToast(context, 'Maintenance media uploaded.');
    } catch (e) {
      if (mounted) bpToast(context, bpError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return BpScaffold(
      title: 'Maintenance Control',
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(SaicSpacing.md),
              children: [
                SwitchListTile(
                  title: const Text('Maintenance mode'),
                  subtitle: const Text(
                    'Students and teachers see the maintenance screen. Admins keep access.',
                  ),
                  value: _enabled,
                  onChanged: (value) => setState(() => _enabled = value),
                ),
                const SizedBox(height: SaicSpacing.sm),
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: SaicSpacing.sm),
                TextField(
                  controller: _message,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Message',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: SaicSpacing.sm),
                TextField(
                  controller: _eta,
                  decoration: const InputDecoration(
                    labelText: 'Back by (e.g. tonight 10 PM)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: SaicSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _animation,
                  decoration: const InputDecoration(
                    labelText: 'Animation',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'orbit', child: Text('Orbit')),
                    DropdownMenuItem(value: 'pulse', child: Text('Pulse')),
                    DropdownMenuItem(value: 'wave', child: Text('Wave')),
                    DropdownMenuItem(value: 'none', child: Text('None')),
                  ],
                  onChanged: (value) =>
                      setState(() => _animation = value ?? 'orbit'),
                ),
                const SizedBox(height: SaicSpacing.md),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving...' : 'Save'),
                ),
                const SizedBox(height: SaicSpacing.xs),
                OutlinedButton.icon(
                  onPressed: _uploadMedia,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: const Text('Upload Animation / Image / Video'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _act(
                    context,
                    ref,
                    (api) => api.delete('/admin/maintenance/media'),
                    'Media removed.',
                    () {},
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove Media'),
                ),
              ],
            ),
    );
  }
}

class SuperCampusesScreen extends ConsumerWidget {
  const SuperCampusesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Campuses',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final values = await bpFormDialog(
            context,
            title: 'Create Campus',
            submitLabel: 'Create',
            fields: [
              bpField('code', 'Code'),
              bpField('name', 'Name'),
              bpField('address', 'Address'),
            ],
          );
          if (values == null || !context.mounted) return;
          await _act(
            context,
            ref,
            (api) => api.post('/superadmin/campuses', values),
            'Campus created.',
            () {},
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Campus'),
      ),
      child: BpLoader<dynamic>(
        loader: (api) => api.get('/superadmin/campuses'),
        builder: (context, data, reload) {
          final items = bpList(data, ['campuses', 'branches']);
          return _listPage(items, (campus) {
            final status = bpStr(campus, ['status'], 'ACTIVE');
            return BpRecordCard(
              title: bpStr(campus, ['name']),
              badge: status,
              lines: [
                bpStr(campus, ['code']),
                bpStr(campus, ['address']),
              ],
              actions: [
                if (status != 'SUSPENDED')
                  OutlinedButton(
                    onPressed: () => _act(
                      context,
                      ref,
                      (api) => api.put('/superadmin/campuses/${campus['id']}', {
                        'status': 'SUSPENDED',
                      }),
                      'Campus suspended.',
                      reload,
                    ),
                    child: const Text('Suspend'),
                  )
                else
                  FilledButton(
                    onPressed: () => _act(
                      context,
                      ref,
                      (api) => api.put('/superadmin/campuses/${campus['id']}', {
                        'status': 'ACTIVE',
                      }),
                      'Campus activated.',
                      reload,
                    ),
                    child: const Text('Activate'),
                  ),
              ],
            );
          }, 'No campuses');
        },
      ),
    );
  }
}

class SuperUsersScreen extends ConsumerWidget {
  const SuperUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Users',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final values = await bpFormDialog(
            context,
            title: 'Create User',
            submitLabel: 'Create',
            fields: [
              bpField('fullName', 'Full name'),
              bpField('email', 'Email'),
              bpField('password', 'Password (min 10)', obscure: true),
              bpField(
                'role',
                'Role (ADMIN/TEACHER/ACCOUNTANT/LIBRARIAN/STAFF)',
              ),
            ],
          );
          if (values == null || !context.mounted) return;
          await _act(
            context,
            ref,
            (api) => api.post('/superadmin/users', values),
            'User created.',
            () {},
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('User'),
      ),
      child: BpLoader<dynamic>(
        loader: (api) => api.get('/superadmin/users'),
        builder: (context, data, reload) {
          final items = bpList(data, ['users']);
          return _listPage(items, (user) {
            Widget action(String label, String verb) => OutlinedButton(
              onPressed: () => _act(
                context,
                ref,
                (api) => api.post('/superadmin/users/${user['id']}/$verb'),
                '$label done.',
                reload,
              ),
              child: Text(label),
            );
            return BpRecordCard(
              title: bpStr(user, ['full_name', 'fullName', 'name']),
              badge: bpStr(user, ['account_status', 'accountStatus']),
              lines: [
                bpStr(user, ['email']),
                bpStr(user, ['roles']),
              ],
              actions: [
                action('Activate', 'activate'),
                action('Deactivate', 'deactivate'),
                action('Lock', 'lock'),
                action('Unlock', 'unlock'),
                action('Force Logout', 'force-logout'),
              ],
            );
          }, 'No users');
        },
      ),
    );
  }
}

class SuperRolesScreen extends ConsumerWidget {
  const SuperRolesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'Roles & Permissions',
      child: BpLoader<dynamic>(
        loader: (api) async {
          final roles = await api.get('/superadmin/roles');
          final permissions = await api.get('/superadmin/permissions');
          return {'roles': roles, 'permissions': permissions};
        },
        builder: (context, data, reload) {
          final map = bpMap(data);
          final roles = bpList(map['roles'], ['roles']);
          final permissions = bpList(map['permissions'], ['permissions']);
          return ListView(
            padding: const EdgeInsets.all(SaicSpacing.md),
            children: [
              const SaicSectionHeader(title: 'Roles'),
              const SizedBox(height: SaicSpacing.xs),
              for (final role in roles)
                BpRecordCard(
                  title: bpStr(role, ['name', 'code']),
                  badge: bpStr(role, ['code']),
                  lines: [
                    bpStr(role, ['permissions']),
                  ],
                ),
              const SizedBox(height: SaicSpacing.md),
              const SaicSectionHeader(title: 'Permissions'),
              const SizedBox(height: SaicSpacing.xs),
              for (final permission in permissions)
                BpRecordCard(
                  title: bpStr(permission, ['code']),
                  lines: [
                    bpStr(permission, ['description']),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class SuperSystemScreen extends ConsumerWidget {
  const SuperSystemScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return BpScaffold(
      title: 'System Health & Backup',
      child: ListView(
        padding: const EdgeInsets.all(SaicSpacing.md),
        children: [
          BpLoader<dynamic>(
            loader: (api) => api.get('/superadmin/system/health'),
            builder: (context, data, reload) {
              final d = bpMap(data);
              return BpStatGrid(
                stats: [
                  (
                    icon: Icons.storage_outlined,
                    label: 'Database',
                    value: bpStr(d, ['database', 'db'], '-'),
                  ),
                  (
                    icon: Icons.table_chart_outlined,
                    label: 'Tables',
                    value: bpStr(d, ['tables', 'tableCount'], '0'),
                  ),
                  (
                    icon: Icons.code_outlined,
                    label: 'PHP',
                    value: bpStr(d, ['phpVersion', 'php_version'], '-'),
                  ),
                  (
                    icon: Icons.backup_outlined,
                    label: 'Backups',
                    value: '${bpList(d, ['backups', 'recentBackups']).length}',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: SaicSpacing.md),
          FilledButton.icon(
            onPressed: () async {
              final values = await bpFormDialog(
                context,
                title: 'Create Encrypted Backup',
                submitLabel: 'Backup',
                fields: [bpField('password', 'Your password', obscure: true)],
              );
              if (values == null || !context.mounted) return;
              await _act(
                context,
                ref,
                (api) => api.post('/superadmin/database/backup', values),
                'Backup created.',
                () {},
              );
            },
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Create Backup'),
          ),
          const SizedBox(height: SaicSpacing.md),
          const SaicSectionHeader(title: 'Security Logs'),
          const SizedBox(height: SaicSpacing.xs),
          BpLoader<dynamic>(
            loader: (api) => api.get('/superadmin/security/logs'),
            builder: (context, data, reload) {
              final attempts = bpList(data, ['loginAttempts', 'attempts']);
              if (attempts.isEmpty) {
                return const BpEmpty(title: 'No login attempts logged');
              }
              return Column(
                children: [
                  for (final attempt in attempts.take(20))
                    BpRecordCard(
                      title: bpStr(attempt, ['email'], 'Login attempt'),
                      badge:
                          bpStr(attempt, ['success']) == '1' ||
                              attempt['success'] == true
                          ? 'SUCCESS'
                          : 'FAILED',
                      lines: [
                        bpStr(attempt, ['ip_address', 'ip']),
                        bpStr(attempt, ['created_at', 'createdAt']),
                      ],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
