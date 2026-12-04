import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/auth_state.dart';

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});
  @override ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _reference = TextEditingController();
  DateTime? _from;
  DateTime? _to;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _ledger = const {};
  Map<String, dynamic> _summary = const {};
  int _offset = 0;

  @override
  void initState() { super.initState(); _tabs = TabController(length: 2, vsync: this); _load(); }
  @override
  void dispose() { _tabs.dispose(); _reference.dispose(); super.dispose(); }

  Map<String, dynamic> _dateParams() => {
    if (_from != null) 'date_from': _from!.toIso8601String().substring(0, 10),
    if (_to != null) 'date_to': _to!.toIso8601String().substring(0, 10),
  };

  Future<void> _load({bool nextPage = false}) async {
    final permissions = ref.read(authProvider).permissions;
    final canLedger = permissions.contains('payments.read');
    final canSummary = permissions.contains('payments.reconcile');
    if (!canLedger && !canSummary) return;
    if (_from != null && _to != null && _from!.isAfter(_to!)) {
      setState(() => _error = 'تاريخ البداية يجب ألا يتجاوز تاريخ النهاية.');
      return;
    }
    setState(() { _busy = true; _error = null; if (!nextPage) _offset = 0; });
    try {
      final api = ref.read(apiClientProvider).dio;
      final params = _dateParams();
      if (canLedger) {
        final response = await api.get('payments/ledger', queryParameters: {
          ...params, if (_reference.text.trim().isNotEmpty) 'reference': _reference.text.trim(),
          'limit': 100, 'offset': nextPage ? _offset : 0,
        });
        final data = Map<String, dynamic>.from(response.data as Map);
        final old = nextPage ? List<dynamic>.from(_ledger['items'] as List? ?? const []) : <dynamic>[];
        data['items'] = [...old, ...List<dynamic>.from(data['items'] as List? ?? const [])];
        _ledger = data;
        _offset = List<dynamic>.from(data['items'] as List).length;
      }
      if (canSummary) {
        final response = await api.get('payments/collections/summary', queryParameters: params);
        _summary = Map<String, dynamic>.from(response.data as Map);
      }
      if (mounted) setState(() {});
    } on DioException catch (e) {
      if (mounted) setState(() => _error = e.response?.statusCode == 403
          ? 'ليس لديك صلاحية الوصول إلى هذا الجزء من التحصيلات.'
          : 'تعذر تحميل البيانات المالية. تحقق من الاتصال ثم أعد المحاولة.');
    } catch (_) { if (mounted) setState(() => _error = 'استجابة الخادم غير متوافقة مع نموذج البيانات المتوقع.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _pickDate(bool start) async {
    final picked = await showDatePicker(context: context, initialDate: (start ? _from : _to) ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2035));
    if (picked == null || !mounted) return;
    setState(() { if (start) { _from = picked; } else { _to = picked; } });
  }

  @override
  Widget build(BuildContext context) {
    final permissions = ref.watch(authProvider).permissions;
    final canLedger = permissions.contains('payments.read');
    final canSummary = permissions.contains('payments.reconcile');
    if (!canLedger && !canSummary) return const Center(child: Text('لا تملك صلاحية عرض بيانات التحصيلات.'));
    return Directionality(textDirection: TextDirection.rtl, child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Column(children: [
        const Align(alignment: Alignment.centerRight, child: Text('إدارة التحصيلات', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(onPressed: () => _pickDate(true), icon: const Icon(Icons.calendar_today), label: Text(_from == null ? 'من تاريخ' : _from!.toIso8601String().substring(0,10))),
          OutlinedButton.icon(onPressed: () => _pickDate(false), icon: const Icon(Icons.event), label: Text(_to == null ? 'إلى تاريخ' : _to!.toIso8601String().substring(0,10))),
          TextButton(onPressed: () { setState(() { _from = null; _to = null; _reference.clear(); }); _load(); }, child: const Text('مسح الفلاتر')),
        ]),
        if (canLedger) Row(children: [Expanded(child: TextField(controller: _reference, onSubmitted: (_) => _load(), decoration: const InputDecoration(labelText: 'مرجع الدفعة', isDense: true, prefixIcon: Icon(Icons.search)))), IconButton(onPressed: _busy ? null : () => _load(), icon: const Icon(Icons.search))]),
        if (_from != null && _to != null && _from!.isAfter(_to!)) const Align(alignment: Alignment.centerRight, child: Text('تاريخ البداية يجب ألا يتجاوز تاريخ النهاية.', style: TextStyle(color: Colors.red))),
        const SizedBox(height: 6),
        if (canLedger && canSummary) TabBar(controller: _tabs, tabs: const [Tab(text: 'دفتر التحصيلات'), Tab(text: 'ملخص المتابعة')]),
      ])),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) Padding(padding: const EdgeInsets.all(12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Expanded(child: canLedger && canSummary ? TabBarView(controller: _tabs, children: [_ledgerView(), _summaryView()]) : canLedger ? _ledgerView() : _summaryView()),
    ]));
  }

  Widget _totals(String amount, String count, {String title = 'إجمالي التحصيل'}) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [Column(children: [const Text('الإجمالي'), Text('$amount ر.ي', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))]), Column(children: [const Text('عدد الدفعات'), Text(count, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))])])));

  Widget _ledgerView() {
    final rows = List<dynamic>.from(_ledger['items'] as List? ?? const []);
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
      _totals((_ledger['total_amount'] ?? '0').toString(), (_ledger['count'] ?? 0).toString()),
      if (rows.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('لا توجد دفعات ضمن الفلاتر المحددة.'))),
      ...rows.map((raw) { final p = Map<String, dynamic>.from(raw as Map); return Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
        title: Text('${p['subscriber_name'] ?? 'مشترك'} • ${p['amount'] ?? '0'} ر.ي'),
        subtitle: Text('المرجع: ${p['reference'] ?? '—'}\nالعداد: ${p['meter_no'] ?? '—'} • المحصل: ${p['recorder_name'] ?? '—'}\n${p['created_at'] ?? ''}'),
        isThreeLine: true,
      )); }),
      if (_ledger['has_more'] == true) Center(child: OutlinedButton(onPressed: _busy ? null : () => _load(nextPage: true), child: const Text('تحميل المزيد'))),
    ]));
  }

  Widget _summaryView() {
    final rows = List<dynamic>.from(_summary['items'] as List? ?? const []);
    return RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
      _totals((_summary['total_amount'] ?? '0').toString(), (_summary['count'] ?? 0).toString()),
      Card(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Padding(padding: EdgeInsets.all(12), child: Text('هذا ملخص متابعة فقط، وليس إقفالاً مالياً أو تسوية معتمدة. لا يتيح تعديل الدفعات.'))),
      ...rows.map((raw) { final r = Map<String, dynamic>.from(raw as Map); return Card(child: ListTile(leading: const Icon(Icons.today), title: Text('${r['date']} • ${r['recorder_name']}'), subtitle: Text('عدد الدفعات: ${r['payment_count']}'), trailing: Text('${r['total_amount']} ر.ي', style: const TextStyle(fontWeight: FontWeight.bold)))); }),
    ]));
  }
}
