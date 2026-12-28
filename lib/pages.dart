import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'db.dart';
import 'export.dart';
import 'utils.dart';

// ======================= التحضير اليومي =======================
class AttendancePage extends StatefulWidget {
  final DateTime? initialDay;
  const AttendancePage({super.key, this.initialDay});
  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  late DateTime _day;
  List<Map<String, Object?>> _students = [];
  List<Map<String, Object?>> _classes = [];
  Map<int, int> _status = {};
  int? _classFilter;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _day = widget.initialDay ?? DateTime(now.year, now.month, now.day);
    _load();
  }

  Future<void> _load() async {
    final s = await Db.I.students();
    final c = await Db.I.classes();
    final a = await Db.I.attendanceFor(dayKey(_day));
    if (!mounted) return;
    setState(() {
      _students = s;
      _classes = c;
      _status = a;
      _loading = false;
    });
  }

  List<Map<String, Object?>> get _visible => _students
      .where((s) => _classFilter == null || s['class_id'] == _classFilter)
      .toList();

  int _count(int st) => _status.values.where((v) => v == st).length;

  bool get _isToday {
    final n = DateTime.now();
    return dayKey(_day) == dayKey(DateTime(n.year, n.month, n.day));
  }

  void _moveDay(int delta) {
    setState(() => _day = _day.add(Duration(days: delta)));
    _load();
  }

  Future<void> _pickDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
      locale: const Locale('ar'),
    );
    if (p != null) {
      setState(() => _day = DateTime(p.year, p.month, p.day));
      _load();
    }
  }

  void _set(int id, int st) => setState(() {
        final cur = _status[id] ?? 0;
        if (cur == st) {
          _status.remove(id);
        } else {
          _status[id] = st;
        }
      });

  Future<void> _save() async {
    final map = {for (final s in _visible) (s['id'] as int): (_status[s['id'] as int] ?? 0)};
    await Db.I.saveAttendance(dayKey(_day), map);
    if (mounted) snack(context, 'تم حفظ التحضير بنجاح');
  }

  @override
  Widget build(BuildContext context) {
    final vis = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('التحضير اليومي'),
        actions: [
          IconButton(
            tooltip: 'تصدير PDF',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => exportPdf(_day, context),
          ),
          IconButton(
            tooltip: 'تصدير CSV',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => exportCsv(_day, context),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _dateCard(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButtonFormField<int?>(
                    value: _classFilter,
                    decoration: const InputDecoration(labelText: 'الفصل', border: OutlineInputBorder(), isDense: true),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('كل الطلاب')),
                      ..._classes.map((c) => DropdownMenuItem<int?>(
                            value: c['id'] as int,
                            child: Text(c['name'] as String),
                          )),
                    ],
                    onChanged: (v) => setState(() => _classFilter = v),
                  ),
                ),
                _statsBar(),
                Expanded(
                  child: vis.isEmpty
                      ? const Center(child: Text('لا يوجد طلاب. أضفهم من تبويب الطلاب'))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          itemCount: vis.length,
                          itemBuilder: (_, i) => _studentTile(vis[i]),
                        ),
                ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: _loading || vis.isEmpty ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: const Text('حفظ التحضير'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
        ),
      ),
    );
  }

  Widget _dateCard() {
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            IconButton(tooltip: 'اليوم السابق', icon: const Icon(Icons.chevron_right), onPressed: () => _moveDay(-1)),
            Expanded(
              child: InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  children: [
                    Text(hijriText(_day), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    Text(gregText(_day), style: TextStyle(color: Colors.grey[700])),
                    if (_isToday)
                      const Text('اليوم', style: TextStyle(color: Color(0xFF2E7D32), fontWeight: FontWeight.bold)),
                    const Icon(Icons.calendar_month_outlined, size: 18),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'اليوم التالي',
              icon: const Icon(Icons.chevron_left),
              onPressed: _isToday ? null : () => _moveDay(1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statsBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Row(
        children: [
          for (final st in [1, 2, 3, 4])
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: statusColors[st]!.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text('${_count(st)}',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: statusColors[st])),
                    Text(statusLabels[st]!, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _studentTile(Map<String, Object?> s) {
    final id = s['id'] as int;
    final cur = _status[id] ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            if (s['class_name'] != null)
              Text(s['class_name'] as String, style: TextStyle(color: Colors.grey[600], fontSize: 12)),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final st in [1, 2, 3, 4])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _statusButton(id, st, cur == st),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusButton(int id, int st, bool selected) {
    final c = statusColors[st]!;
    return GestureDetector(
      onTap: () => _set(id, st),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c : Colors.transparent,
          border: Border.all(color: c, width: 1.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          statusLabels[st]!,
          style: TextStyle(color: selected ? Colors.white : c, fontWeight: FontWeight.bold, fontSize: 12),
        ),
      ),
    );
  }
}

// ======================= الطلاب =======================
class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key});
  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  List<Map<String, Object?>> _students = [];
  List<Map<String, Object?>> _classes = [];
  String _q = '';
  int? _classFilter;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await Db.I.students();
    final c = await Db.I.classes();
    if (!mounted) return;
    setState(() {
      _students = s;
      _classes = c;
      _loading = false;
    });
  }

  List<Map<String, Object?>> get _vis => _students
      .where((s) =>
          (_classFilter == null || s['class_id'] == _classFilter) &&
          (s['name'] as String).contains(_q.trim()))
      .toList();

  Future<void> _addClass() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('إضافة فصل / صف'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(hintText: 'مثال: الصف الأول أ')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final ok = await Db.I.addClass(name);
    if (!ok && mounted) snack(context, 'هذا الفصل موجود مسبقاً');
    _load();
  }

  Future<void> _addStudents() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _BulkAddSheet(classes: _classes),
    );
    if (ok == true) _load();
  }

  Future<void> _delete(int id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        content: Text('حذف الطالب "$name" مع سجلات حضوره؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) {
      await Db.I.deleteStudent(id);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vis = _vis;
    return Scaffold(
      appBar: AppBar(
        title: Text('الطلاب (${_students.length})'),
        actions: [
          IconButton(tooltip: 'إضافة فصل', icon: const Icon(Icons.class_outlined), onPressed: _addClass),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addStudents,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('إضافة طلاب'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'بحث بالاسم...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: DropdownButtonFormField<int?>(
                    value: _classFilter,
                    decoration: const InputDecoration(labelText: 'الفصل', border: OutlineInputBorder(), isDense: true),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('كل الفصول')),
                      ..._classes.map((c) => DropdownMenuItem<int?>(
                            value: c['id'] as int,
                            child: Text(c['name'] as String),
                          )),
                    ],
                    onChanged: (v) => setState(() => _classFilter = v),
                  ),
                ),
                Expanded(
                  child: vis.isEmpty
                      ? const Center(child: Text('لا يوجد طلاب مطابقون'))
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                          itemCount: vis.length,
                          itemBuilder: (_, i) {
                            final s = vis[i];
                            return Card(
                              child: ListTile(
                                leading: CircleAvatar(child: Text('${i + 1}')),
                                title: Text(s['name'] as String),
                                subtitle: Text((s['class_name'] as String?) ?? 'بدون فصل'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  onPressed: () => _delete(s['id'] as int, s['name'] as String),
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

class _BulkAddSheet extends StatefulWidget {
  final List<Map<String, Object?>> classes;
  const _BulkAddSheet({required this.classes});
  @override
  State<_BulkAddSheet> createState() => _BulkAddSheetState();
}

class _BulkAddSheetState extends State<_BulkAddSheet> {
  final _ctrl = TextEditingController();
  int? _cls;

  Future<void> _save() async {
    final names = _ctrl.text
        .split(RegExp(r'[\n,،;]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    if (names.isEmpty) {
      snack(context, 'اكتب اسم طالب واحد على الأقل');
      return;
    }
    await Db.I.addStudents(names, _cls);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('إضافة طلاب دفعة واحدة', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _ctrl,
              minLines: 6,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: 'اكتب الأسماء، كل اسم في سطر أو مفصولاً بفاصلة',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              value: _cls,
              decoration: const InputDecoration(labelText: 'الفصل', border: OutlineInputBorder()),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('بدون فصل')),
                ...widget.classes.map((c) => DropdownMenuItem<int?>(
                      value: c['id'] as int,
                      child: Text(c['name'] as String),
                    )),
              ],
              onChanged: (v) => setState(() => _cls = v),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _save, child: const Text('حفظ الطلاب')),
          ],
        ),
      ),
    );
  }
}

// ======================= الأرشيف =======================
class ArchivePage extends StatefulWidget {
  const ArchivePage({super.key});
  @override
  State<ArchivePage> createState() => _ArchivePageState();
}

class _ArchivePageState extends State<ArchivePage> {
  List<String> _days = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await Db.I.attendanceDays();
    if (!mounted) return;
    setState(() {
      _days = d;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأرشيف')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _days.isEmpty
              ? const Center(child: Text('لا توجد سجلات تحضير بعد'))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _days.length,
                  itemBuilder: (_, i) {
                    final d = DateTime.parse(_days[i]);
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Text('${d.day}')),
                        title: Text(hijriText(d)),
                        subtitle: Text(gregText(d)),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) {
                            if (v == 'pdf') {
                              exportPdf(d, context);
                            } else {
                              exportCsv(d, context);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'pdf', child: Text('تصدير PDF')),
                            PopupMenuItem(value: 'csv', child: Text('تصدير CSV / Excel')),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => AttendancePage(initialDay: d)),
                        ).then((_) => _load()),
                      ),
                    );
                  },
                ),
    );
  }
}

// ======================= الإعدادات =======================
class SettingsPage extends StatefulWidget {
  final String email;
  final VoidCallback onLogout;
  const SettingsPage({super.key, required this.email, required this.onLogout});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _name = TextEditingController();
  final _director = TextEditingController();
  final _mail = TextEditingController();
  final _phone = TextEditingController();
  String _iso = 'ET';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = await Db.I.getSchool();
    _name.text = (s['name'] as String?) ?? '';
    _director.text = (s['director'] as String?) ?? '';
    _mail.text = (s['email'] as String?) ?? '';
    _phone.text = (s['phone'] as String?) ?? '';
    _iso = (s['dial_iso'] as String?) ?? 'ET';
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    final mail = _mail.text.trim();
    if (mail.isNotEmpty && !RegExp(r'^[\w.+-]+@[\w-]+\.[\w.]+$').hasMatch(mail)) {
      snack(context, 'البريد الإلكتروني للمدرسة غير صحيح');
      return;
    }
    await Db.I.saveSchool({
      'name': _name.text.trim(),
      'director': _director.text.trim(),
      'email': mail,
      'phone': _phone.text.trim(),
      'dial_iso': _iso,
    });
    if (mounted) snack(context, 'تم حفظ بيانات المدرسة');
  }

  Future<void> _whatsapp() async {
    final ok = await launchUrl(
      Uri.parse('https://wa.me/251925399360'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) snack(context, 'تعذّر فتح واتساب');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.account_circle_outlined, size: 36),
                    title: const Text('الحساب'),
                    subtitle: Text(widget.email),
                    trailing: TextButton.icon(
                      onPressed: widget.onLogout,
                      icon: const Icon(Icons.logout),
                      label: const Text('خروج'),
                    ),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('ملف المدرسة', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 10),
                        TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المدرسة', border: OutlineInputBorder())),
                        const SizedBox(height: 10),
                        TextField(controller: _director, decoration: const InputDecoration(labelText: 'اسم المدير', border: OutlineInputBorder())),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _mail,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'البريد الإلكتروني للمدرسة', border: OutlineInputBorder()),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              flex: 5,
                              child: DropdownButtonFormField<String>(
                                value: _iso,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'مفتاح الدولة', border: OutlineInputBorder()),
                                items: countries
                                    .map((c) => DropdownMenuItem<String>(
                                          value: c[0],
                                          child: Text('${c[1]} (${c[2]})', overflow: TextOverflow.ellipsis),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => _iso = v ?? 'ET'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 4,
                              child: TextField(
                                controller: _phone,
                                keyboardType: TextInputType.phone,
                                decoration: const InputDecoration(labelText: 'رقم الهاتف', border: OutlineInputBorder()),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: _save,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('حفظ بيانات المدرسة'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _whatsapp,
                  icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                  label: const Text('تواصل مع المؤسس'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
              ],
            ),
    );
  }
}
