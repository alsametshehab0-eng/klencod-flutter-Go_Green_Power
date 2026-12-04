import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/auth_state.dart';
import '../../sync/presentation/sync_screen.dart';

class ViolationsScreen extends ConsumerStatefulWidget {
  const ViolationsScreen({super.key});
  @override ConsumerState<ViolationsScreen> createState() => _ViolationsScreenState();
}

class _ViolationsScreenState extends ConsumerState<ViolationsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final meterController = TextEditingController();
  final descriptionController = TextEditingController();
  final searchController = TextEditingController();
  bool saving = false, loading = false;
  String? feedback, error;
  String? filter;
  List<Map<String, dynamic>> items = [];
  int offset = 0, total = 0;
  bool hasMore = false;

  @override
  void initState() { super.initState(); _tabs = TabController(length: 2, vsync: this); _tabs.addListener(() { if (!_tabs.indexIsChanging && _tabs.index == 0) _load(); }); WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _load(); }); }
  @override
  void dispose() { _tabs.dispose(); meterController.dispose(); descriptionController.dispose(); searchController.dispose(); super.dispose(); }

  Future<void> _load({bool more = false}) async {
    final permissions = ref.read(authProvider).permissions;
    if (!permissions.contains('violations.read')) return;
    if (loading) return;
    setState(() { loading = true; error = null; if (!more) offset = 0; });
    try {
      final response = await ref.read(apiClientProvider).dio.get('violations', queryParameters: {
        'limit': 50, 'offset': more ? offset : 0,
        if (filter != null) 'status': filter,
        if (searchController.text.trim().isNotEmpty) 'q': searchController.text.trim(),
      });
      final data = Map<String, dynamic>.from(response.data as Map);
      final next = List<Map<String, dynamic>>.from((data['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      if (!mounted) return;
      setState(() { items = more ? [...items, ...next] : next; total = data['total'] as int? ?? 0; offset = items.length; hasMore = data['has_more'] == true; });
    } on DioException catch (e) { if (mounted) setState(() => error = e.response?.statusCode == 403 ? 'لا تملك صلاحية قراءة سجل المخالفات.' : 'تعذر تحميل سجل المخالفات. تحقق من الاتصال.'); }
    catch (_) { if (mounted) setState(() => error = 'تعذر قراءة استجابة سجل المخالفات.'); }
    finally { if (mounted) setState(() => loading = false); }
  }

  Future<void> _saveOffline() async {
    final meterId = meterController.text.trim(), description = descriptionController.text.trim();
    if (meterId.isEmpty || description.length < 5) { setState(() => feedback = 'أدخل معرّف العداد ووصفاً لا يقل عن 5 أحرف.'); return; }
    setState(() { saving = true; feedback = null; });
    try {
      final store = await ref.read(localStoreProvider.future);
      await store.enqueue('violation.create', jsonEncode({'type': 'violation.create', 'data': {'meter_id': meterId, 'description': description}}));
      if (!mounted) return;
      meterController.clear(); descriptionController.clear(); setState(() => feedback = 'حُفظ البلاغ على الجهاز وسيُرسل عند تنفيذ المزامنة.');
    } catch (_) { if (mounted) setState(() => feedback = 'تعذر حفظ البلاغ محلياً. لم يتم تأكيد تسجيله.'); }
    finally { if (mounted) setState(() => saving = false); }
  }

  Future<String?> _inputDialog(String title, String label, {bool multiline = false}) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text(title), content: TextField(controller: controller, autofocus: true, minLines: multiline ? 2 : 1, maxLines: multiline ? 4 : 1,
        keyboardType: multiline ? TextInputType.multiline : TextInputType.text,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('تأكيد'))],
    ));
    controller.dispose(); return result;
  }

  Future<void> _action(Map<String, dynamic> v, String action) async {
    final id = v['id'] as String; final api = ref.read(apiClientProvider).dio;
    try {
      if (action == 'review') {
        final decision = await showDialog<String>(context: context, builder: (c) => AlertDialog(title: const Text('مراجعة البلاغ'), content: const Text('اختر القرار. لا يمكن للمبلّغ اعتماد بلاغه بنفسه.'), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')), TextButton(onPressed: () => Navigator.pop(c, 'returned'), child: const Text('إعادة')), TextButton(onPressed: () => Navigator.pop(c, 'rejected'), child: const Text('رفض')), FilledButton(onPressed: () => Navigator.pop(c, 'approved'), child: const Text('اعتماد'))]));
        if (decision == null) return;
        final note = await _inputDialog('ملاحظة المراجعة', 'الملاحظة (اختياري)', multiline: true);
        if (note == null) return;
        await api.post('violations/$id/review', data: {'decision': decision, 'note': note});
      } else if (action == 'assess') {
        final amount = await _inputDialog('التقييم اليدوي', 'قيمة التقييم'); if (amount == null) return;
        final basis = await _inputDialog('أساس التقييم', 'سبب/مرجع التقييم', multiline: true); if (basis == null) return;
        await api.post('violations/$id/assessment', data: {'assessed_amount': amount, 'basis_note': basis});
      } else if (action == 'correct') {
        final amount = await _inputDialog('تصحيح التقييم', 'القيمة المصححة'); if (amount == null) return;
        final reason = await _inputDialog('سبب التصحيح', 'السبب الموثق', multiline: true); if (reason == null) return;
        await api.post('violations/$id/assessment/corrections', data: {'corrected_amount': amount, 'reason': reason});
      } else if (action == 'attendance') {
        final status = await showDialog<String>(context: context, builder: (c) => AlertDialog(title: const Text('إثبات الحضور'), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')), TextButton(onPressed: () => Navigator.pop(c, 'absent'), child: const Text('غائب')), TextButton(onPressed: () => Navigator.pop(c, 'refused'), child: const Text('رفض')), FilledButton(onPressed: () => Navigator.pop(c, 'present'), child: const Text('حاضر'))]));
        if (status == null) return;
        final note = await _inputDialog('ملاحظة الحضور', 'ملاحظة (اختياري)', multiline: true); if (note == null) return;
        await api.patch('violations/$id/attendance', data: {'attendance_status': status, 'note': note});
      } else if (action == 'payment') {
        final amount = await _inputDialog('تسجيل دفعة', 'مبلغ الدفعة'); if (amount == null) return;
        final reference = await _inputDialog('مرجع الدفعة', 'مرجع فريد لا يقل عن 4 أحرف'); if (reference == null) return;
        await api.post('violations/$id/payments', data: {'amount': amount, 'reference': reference});
      }
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء وتسجيله في النظام.'))); await _load(); }
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      final message = code == 403 ? 'الإجراء غير مسموح: لا تتوفر الصلاحية المطلوبة.' : code == 409 ? 'تعذر تنفيذ الإجراء بسبب حالة البلاغ أو تعارض في البيانات.' : code == 422 ? 'البيانات المدخلة غير صحيحة.' : 'فشل الاتصال بالخادم؛ لم يتم تأكيد تنفيذ الإجراء.';
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('حدث خطأ غير متوقع.'))); }
  }

  String _status(String value) => {'submitted':'بانتظار المراجعة','approved':'معتمدة','rejected':'مرفوضة','returned':'معادة','present':'حاضر','absent':'غائب','refused':'رافض','unknown':'غير محدد'}[value] ?? value;

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(authProvider).permissions;
    final canRead = p.contains('violations.read'), canCreate = p.contains('violations.create');
    if (!canRead && !canCreate) return const Center(child: Text('لا تملك صلاحية الوصول إلى إدارة المخالفات.'));
    return Directionality(textDirection: TextDirection.rtl, child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 4), child: Column(children: [
        const Align(alignment: Alignment.centerRight, child: Text('إدارة المخالفات', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
        const TabBar(tabs: [Tab(text: 'سجل المخالفات'), Tab(text: 'إبلاغ ميداني')]),
      ])),
      Expanded(child: TabBarView(controller: _tabs, children: [
        if (canRead) _register(p) else const Center(child: Text('لا تملك صلاحية قراءة سجل المخالفات.')),
        if (canCreate) _reportForm() else const Center(child: Text('لا تملك صلاحية إنشاء بلاغات المخالفات.')),
      ])),
    ]));
  }

  Widget _register(List<String> p) => Column(children: [
    Padding(padding: const EdgeInsets.all(12), child: Column(children: [
      TextField(controller: searchController, onSubmitted: (_) => _load(), decoration: InputDecoration(labelText: 'بحث برقم العداد أو المشترك أو الوصف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search)))),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(value: filter, decoration: const InputDecoration(labelText: 'حالة البلاغ'), items: const [DropdownMenuItem(value: null, child: Text('كل الحالات')), DropdownMenuItem(value: 'submitted', child: Text('بانتظار المراجعة')), DropdownMenuItem(value: 'approved', child: Text('معتمدة')), DropdownMenuItem(value: 'rejected', child: Text('مرفوضة')), DropdownMenuItem(value: 'returned', child: Text('معادة'))], onChanged: (v) { setState(() => filter = v); _load(); }),
      Align(alignment: Alignment.centerRight, child: Text('إجمالي النتائج: $total')),
    ])),
    if (loading) const LinearProgressIndicator(),
    if (error != null) Padding(padding: const EdgeInsets.all(12), child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
    Expanded(child: RefreshIndicator(onRefresh: _load, child: items.isEmpty && !loading ? ListView(children: const [SizedBox(height: 70), Center(child: Text('لا توجد مخالفات مطابقة.'))]) : ListView.builder(itemCount: items.length, itemBuilder: (context, index) {
      final v = items[index], sub = Map<String, dynamic>.from(v['subscriber'] as Map), meter = Map<String, dynamic>.from(v['meter'] as Map), reporter = Map<String, dynamic>.from(v['reporter'] as Map);
      final actions = <Widget>[];
      if (v['status'] == 'submitted' && p.contains('violations.review')) actions.add(_actionButton('مراجعة', Icons.fact_check, () => _action(v, 'review')));
      if (v['status'] == 'approved' && v['assessed_amount'] == null && p.contains('violations.assess')) actions.add(_actionButton('تقييم', Icons.calculate, () => _action(v, 'assess')));
      if (v['assessed_amount'] != null && p.contains('violations.assessment.correct')) actions.add(_actionButton('تصحيح', Icons.edit_note, () => _action(v, 'correct')));
      if ((v['status'] == 'approved' || v['status'] == 'rejected') && p.contains('violations.attendance.update')) actions.add(_actionButton('حضور', Icons.how_to_reg, () => _action(v, 'attendance')));
      if (v['status'] == 'approved' && v['assessed_amount'] != null && (v['balance'] != '0.00' && v['balance'] != '0') && p.contains('payments.record')) actions.add(_actionButton('تحصيل', Icons.payments, () => _action(v, 'payment')));
      return Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text('${sub['full_name']} • ${meter['meter_no']}', style: const TextStyle(fontWeight: FontWeight.bold))), Chip(label: Text(_status(v['status'] as String)))]),
        Text('رقم المشترك: ${sub['subscriber_no']} • الحي: ${sub['neighborhood'] ?? '—'}'),
        Text('المبلّغ: ${reporter['full_name']} • الحضور: ${_status(v['attendance_status'] as String)}'),
        const SizedBox(height: 5), Text(v['description'] as String),
        if (v['assessed_amount'] != null) Text('التقييم: ${v['assessed_amount']} ر.ي • المحصل: ${v['paid_total']} • المتبقي: ${v['balance']}'),
        if (actions.isNotEmpty) const Divider(), Wrap(spacing: 6, runSpacing: 4, children: actions),
      ])));
    }))),
    if (hasMore) Padding(padding: const EdgeInsets.all(8), child: OutlinedButton(onPressed: loading ? null : () => _load(more: true), child: const Text('تحميل المزيد'))),
  ]);

  Widget _actionButton(String label, IconData icon, VoidCallback onPressed) => OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label));

  Widget _reportForm() => ListView(padding: const EdgeInsets.all(18), children: [
    const Text('إبلاغ عن مخالفة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
    const Text('يمكن حفظ البلاغ محلياً عند انقطاع الاتصال. لا يعني الحفظ المحلي أن الخادم اعتمد البلاغ.'),
    const SizedBox(height: 16),
    TextField(controller: meterController, decoration: const InputDecoration(labelText: 'معرّف العداد', border: OutlineInputBorder())),
    const SizedBox(height: 12),
    TextField(controller: descriptionController, minLines: 3, maxLines: 5, decoration: const InputDecoration(labelText: 'وصف المخالفة', alignLabelWithHint: true, border: OutlineInputBorder())),
    const SizedBox(height: 14),
    FilledButton.icon(onPressed: saving ? null : _saveOffline, icon: const Icon(Icons.save_alt), label: Text(saving ? 'جارٍ الحفظ...' : 'حفظ البلاغ على الجهاز')),
    if (feedback != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(feedback!)),
    OutlinedButton.icon(onPressed: () => _tabs.index = 0, icon: const Icon(Icons.sync), label: const Text('العودة إلى سجل المخالفات')),
  ]);
}
