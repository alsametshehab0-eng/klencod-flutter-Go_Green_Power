import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_state.dart';

class SubscriberManagementScreen extends ConsumerStatefulWidget {
  const SubscriberManagementScreen({super.key});
  @override
  ConsumerState<SubscriberManagementScreen> createState() => _SubscriberManagementScreenState();
}

class _SubscriberManagementScreenState extends ConsumerState<SubscriberManagementScreen> {
  final _query = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _busy = false;
  String? _error;

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.isEmpty) { setState(() => _error = 'أدخل رقم المشترك أو الاسم أو رقم العداد.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final response = await ref.read(apiClientProvider).dio.get('subscribers', queryParameters: {'q': q});
      if (!mounted) return;
      setState(() => _items = List<Map<String, dynamic>>.from((response.data as List).map((e) => Map<String, dynamic>.from(e as Map))));
    } on DioException catch (e) {
      if (mounted) setState(() => _error = e.response?.statusCode == 403 ? 'لا تملك صلاحية قراءة بيانات المشتركين.' : 'تعذر الاتصال بالخادم أو تحميل البيانات.');
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _editSubscriber(Map<String, dynamic> s) async {
    final name = TextEditingController(text: '${s['full_name'] ?? ''}');
    final phone = TextEditingController(text: '${s['phone'] ?? ''}');
    final neighborhood = TextEditingController(text: '${s['neighborhood'] ?? ''}');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تعديل بيانات المشترك'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المشترك')),
        TextField(controller: phone, decoration: const InputDecoration(labelText: 'رقم الهاتف'), keyboardType: TextInputType.phone),
        TextField(controller: neighborhood, decoration: const InputDecoration(labelText: 'المنطقة')),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ'))]));
    if (ok == true) {
      try {
        await ref.read(apiClientProvider).dio.patch('admin/subscribers/${s['id']}', data: {'full_name': name.text.trim(), 'phone': phone.text.trim().isEmpty ? null : phone.text.trim(), 'neighborhood': neighborhood.text.trim().isEmpty ? null : neighborhood.text.trim()});
        await _search();
      } on DioException catch (e) { _showError(e); }
    }
    name.dispose(); phone.dispose(); neighborhood.dispose();
  }

  Future<void> _createSubscriber() async {
    final no = TextEditingController(), name = TextEditingController(), phone = TextEditingController(), neighborhood = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('إضافة مشترك'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: no, decoration: const InputDecoration(labelText: 'رقم المشترك')),
        TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم المشترك')),
        TextField(controller: phone, decoration: const InputDecoration(labelText: 'الهاتف'), keyboardType: TextInputType.phone),
        TextField(controller: neighborhood, decoration: const InputDecoration(labelText: 'المنطقة')),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنشاء'))]));
    if (ok == true) {
      try {
        await ref.read(apiClientProvider).dio.post('admin/subscribers', data: {'subscriber_no': no.text.trim(), 'full_name': name.text.trim(), 'phone': phone.text.trim().isEmpty ? null : phone.text.trim(), 'neighborhood': neighborhood.text.trim().isEmpty ? null : neighborhood.text.trim()});
        _query.text = no.text.trim(); await _search();
      } on DioException catch (e) { _showError(e); }
    }
    no.dispose(); name.dispose(); phone.dispose(); neighborhood.dispose();
  }

  Future<void> _createMeter(String subscriberId) async {
    final no = TextEditingController(), transformer = TextEditingController(), type = TextEditingController();
    final subscribed = TextEditingController(), latitude = TextEditingController(), longitude = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('إضافة عداد'), content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: no, decoration: const InputDecoration(labelText: 'رقم العداد')),
        TextField(controller: transformer, decoration: const InputDecoration(labelText: 'المحول')),
        TextField(controller: type, decoration: const InputDecoration(labelText: 'نوع العداد')),
        TextField(controller: subscribed, decoration: const InputDecoration(labelText: 'تاريخ الاشتراك (YYYY-MM-DD)')),
        TextField(controller: latitude, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'خط العرض (اختياري)')),
        TextField(controller: longitude, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'خط الطول (اختياري)')),
        const Padding(padding: EdgeInsets.only(top: 8), child: Text('يجب إدخال الإحداثيين معاً أو تركهما فارغين.')),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إضافة'))]));
    if (ok == true) {
      final latText = latitude.text.trim(), lonText = longitude.text.trim();
      final lat = latText.isEmpty ? null : double.tryParse(latText), lon = lonText.isEmpty ? null : double.tryParse(lonText);
      if (no.text.trim().isEmpty || (latText.isEmpty != lonText.isEmpty) || (latText.isNotEmpty && (lat == null || lon == null || lat < -90 || lat > 90 || lon < -180 || lon > 180))) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تحقق من رقم العداد والإحداثيات؛ يجب أن تكون صحيحة ومزدوجة.')));
      } else {
        try {
          await ref.read(apiClientProvider).dio.post('admin/meters', data: {
            'meter_no': no.text.trim(), 'subscriber_id': subscriberId,
            'transformer': transformer.text.trim().isEmpty ? null : transformer.text.trim(),
            'meter_type': type.text.trim().isEmpty ? null : type.text.trim(),
            'subscribed_at': subscribed.text.trim().isEmpty ? null : subscribed.text.trim(),
            'latitude': lat, 'longitude': lon,
          });
          await _search();
        } on DioException catch (e) { _showError(e); }
      }
    }
    for (final c in [no, transformer, type, subscribed, latitude, longitude]) { c.dispose(); }
  }

  Future<void> _editMeter(Map<String, dynamic> meter) async {
    final transformer = TextEditingController(text: '${meter['transformer'] ?? ''}');
    final type = TextEditingController(text: '${meter['meter_type'] ?? ''}');
    final subscribed = TextEditingController(text: '${meter['subscribed_at'] ?? ''}');
    final latitude = TextEditingController(text: meter['latitude']?.toString() ?? '');
    final longitude = TextEditingController(text: meter['longitude']?.toString() ?? '');
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text('تعديل العداد ${meter['meter_no']}'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: transformer, decoration: const InputDecoration(labelText: 'المحول')),
        TextField(controller: type, decoration: const InputDecoration(labelText: 'نوع العداد')),
        TextField(controller: subscribed, decoration: const InputDecoration(labelText: 'تاريخ الاشتراك (YYYY-MM-DD)')),
        TextField(controller: latitude, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'خط العرض')),
        TextField(controller: longitude, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'خط الطول')),
        const Text('اترك الإحداثيين فارغين لإزالة الموقع، أو أدخل الاثنين معاً.'),
      ])), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ'))]));
    if (ok == true) {
      final latText = latitude.text.trim(), lonText = longitude.text.trim();
      final lat = latText.isEmpty ? null : double.tryParse(latText), lon = lonText.isEmpty ? null : double.tryParse(lonText);
      if ((latText.isEmpty != lonText.isEmpty) || (latText.isNotEmpty && (lat == null || lon == null || lat < -90 || lat > 90 || lon < -180 || lon > 180))) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('الإحداثيات غير صحيحة. أدخل خطي العرض والطول معاً ضمن النطاق المسموح.')));
      } else {
        try {
          await ref.read(apiClientProvider).dio.patch('admin/meters/${meter['id']}', data: {
            'transformer': transformer.text.trim().isEmpty ? null : transformer.text.trim(),
            'meter_type': type.text.trim().isEmpty ? null : type.text.trim(),
            'subscribed_at': subscribed.text.trim().isEmpty ? null : subscribed.text.trim(),
            'latitude': lat, 'longitude': lon,
          });
          await _search();
        } on DioException catch (e) { _showError(e); }
      }
    }
    for (final c in [transformer, type, subscribed, latitude, longitude]) { c.dispose(); }
  }

  void _showError(DioException e) {
    final status = e.response?.statusCode;
    final message = status == 403 ? 'ليس لديك صلاحية تنفيذ هذا الإجراء.' : status == 409 ? 'الرقم مستخدم مسبقاً أو يوجد تعارض في البيانات.' : status == 422 ? 'تحقق من صحة البيانات المدخلة.' : 'تعذر تنفيذ العملية؛ تحقق من الاتصال وحاول مجدداً.';
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Padding(
    padding: const EdgeInsets.all(16), child: Column(children: [
      Row(children: [Expanded(child: TextField(controller: _query, onSubmitted: (_) => _search(), decoration: const InputDecoration(labelText: 'ابحث برقم المشترك أو الاسم أو العداد', prefixIcon: Icon(Icons.search)))), const SizedBox(width: 8), IconButton(onPressed: _busy ? null : _search, icon: const Icon(Icons.arrow_forward))]),
      const SizedBox(height: 10), Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _createSubscriber, icon: const Icon(Icons.person_add_alt_1), label: const Text('إضافة مشترك'))),
      if (_busy) const LinearProgressIndicator(),
      if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      Expanded(child: _items.isEmpty ? const Center(child: Text('ابحث لعرض السجلات أو أضف مشتركاً جديداً.')) : ListView.builder(itemCount: _items.length, itemBuilder: (context, i) {
        final s = _items[i]; final meters = List<Map<String, dynamic>>.from((s['meters'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)));
        return Card(child: ExpansionTile(title: Text('${s['full_name']}'), subtitle: Text('المشترك ${s['subscriber_no']} • ${s['neighborhood'] ?? 'منطقة غير محددة'}'), trailing: IconButton(tooltip: 'تعديل المشترك', onPressed: () => _editSubscriber(s), icon: const Icon(Icons.edit)), children: [
          ...meters.map((m) => ListTile(
            leading: const Icon(Icons.electric_meter),
            title: Text('العداد ${m['meter_no']}'),
            subtitle: Text('المحول: ${m['transformer'] ?? 'غير محدد'} • ${m['meter_type'] ?? 'النوع غير محدد'}\nالموقع: ${m['latitude'] == null || m['longitude'] == null ? 'لا توجد إحداثيات' : '${m['latitude']}, ${m['longitude']}'}'),
            isThreeLine: true,
            trailing: IconButton(tooltip: 'تعديل بيانات العداد', onPressed: () => _editMeter(m), icon: const Icon(Icons.edit_outlined)),
          )),
          Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => _createMeter('${s['id']}'), icon: const Icon(Icons.add), label: const Text('إضافة عداد لهذا المشترك'))),
        ]));
      })),
    ]),
  ));

  @override
  void dispose() { _query.dispose(); super.dispose(); }
}
