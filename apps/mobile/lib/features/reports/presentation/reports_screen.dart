import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_state.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  DateTime? _from, _to;
  String _kind = 'violations';
  String? _status, _error;
  bool _loading = false, _truncated = false, _exporting = false;
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _items = [];
  String _date(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
  Map<String, dynamic> get _filters => {
    if (_from != null) 'date_from': _date(_from!),
    if (_to != null) 'date_to': _date(_to!),
    if (_status != null) 'status': _status,
  };

  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final value = await showDatePicker(context: context,
      initialDate: (start ? _from : _to) ?? now,
      firstDate: DateTime(2020), lastDate: DateTime(now.year + 2),
      helpText: start ? 'اختر تاريخ البداية' : 'اختر تاريخ النهاية');
    if (value != null && mounted) setState(() { if (start) { _from = value; } else { _to = value; } });
  }

  Future<void> _load() async {
    if (_from != null && _to != null && _from!.isAfter(_to!)) {
      setState(() => _error = 'تاريخ البداية يجب ألا يتجاوز تاريخ النهاية.'); return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final dio = ref.read(apiClientProvider).dio;
      final responses = await Future.wait<Response<dynamic>>([
        dio.get('reports/operations/summary', queryParameters: _filters),
        dio.get('reports/$_kind', queryParameters: _filters),
      ]);
      final summary = Map<String, dynamic>.from(responses[0].data as Map);
      final report = Map<String, dynamic>.from(responses[1].data as Map);
      final rows = (report['items'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() { _summary = summary; _items = rows; _truncated = report['truncated'] == true; });
    } on DioException catch (e) {
      if (mounted) setState(() => _error = e.response?.statusCode == 403
        ? 'لا تملك صلاحية عرض التقارير.' : e.response?.statusCode == 422
        ? 'نطاق التاريخ غير صالح.' : 'تعذر تحميل التقرير. تحقق من الاتصال والصلاحيات.');
    } catch (_) { if (mounted) setState(() => _error = 'تعذر قراءة بيانات التقرير.'); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _export() async {
    if (_from != null && _to != null && _from!.isAfter(_to!)) {
      setState(() => _error = 'تاريخ البداية يجب ألا يتجاوز تاريخ النهاية.');
      return;
    }
    setState(() { _exporting = true; _error = null; });
    try {
      final dio = ref.read(apiClientProvider).dio;
      final response = await dio.get<List<int>>(
        'reports/$_kind/export',
        queryParameters: _filters,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) throw StateError('Empty export response');
      final directory = await getApplicationDocumentsDirectory();
      final fileName = '${_kind == 'violations' ? 'violations' : 'field-tasks'}-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.xlsx';
      final file = File(p.join(directory.path, fileName));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await Share.shareXFiles([XFile(file.path,
        mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
        text: 'تقرير ${_kind == 'violations' ? 'المخالفات' : 'المهام الميدانية'} - Go Green Power');
      if (mounted) setState(() => _error = 'تم إنشاء ملف Excel وحفظه محلياً.');
    } on DioException catch (e) {
      if (mounted) setState(() => _error = e.response?.statusCode == 403
        ? 'لا تملك صلاحية تصدير التقارير (reports.export).'
        : e.response?.statusCode == 422 ? 'نطاق التاريخ غير صالح.'
        : 'تعذر تصدير التقرير. تحقق من الاتصال والصلاحيات.');
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر إنشاء ملف Excel أو مشاركته.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_items.isEmpty) {
      setState(() => _error = 'أنشئ التقرير أولاً، ولا توجد بيانات متاحة لتصديرها.');
      return;
    }
    if (_from != null && _to != null && _from!.isAfter(_to!)) {
      setState(() => _error = 'تاريخ البداية يجب ألا يتجاوز تاريخ النهاية.');
      return;
    }
    setState(() { _exporting = true; _error = null; });
    try {
      final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
      final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
      final pdf = pw.Document(theme: pw.ThemeData.withFont(base: regular, bold: bold));
      final isViolation = _kind == 'violations';
      final headers = isViolation
          ? ['رقم العداد', 'اسم المشترك', 'رقم المشترك', 'المنطقة', 'المحول', 'الحالة', 'التقييم', 'المسدد']
          : ['عنوان المهمة', 'الوصف', 'المستخدم المكلف', 'الحالة', 'تاريخ الإنشاء', 'خط العرض', 'خط الطول'];
      final rows = _items.map((row) {
        if (isViolation) {
          return [
            '${row['meter_no'] ?? '—'}', '${row['subscriber_name'] ?? '—'}',
            '${row['subscriber_no'] ?? '—'}', '${row['neighborhood'] ?? '—'}',
            '${row['transformer'] ?? '—'}', _statusLabel(row['status']?.toString()),
            '${row['assessed_amount'] ?? 'غير مسجل'}', '${row['paid_amount'] ?? '0'}',
          ];
        }
        final created = DateTime.tryParse('${row['created_at'] ?? ''}');
        return [
          '${row['title'] ?? 'مهمة ميدانية'}', '${row['description'] ?? '—'}',
          '${row['assigned_user_id'] ?? '—'}', _statusLabel(row['status']?.toString()),
          created == null ? '—' : DateFormat('yyyy/MM/dd HH:mm').format(created.toLocal()),
          '${row['latitude'] ?? '—'}', '${row['longitude'] ?? '—'}',
        ];
      }).toList();
      pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        margin: const pw.EdgeInsets.all(24),
        header: (_) => pw.Container(
          alignment: pw.Alignment.centerRight,
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Text('Go Green Power | نظام إدارة العمليات', style: pw.TextStyle(font: bold, fontSize: 10)),
        ),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.center,
          child: pw.Text('صفحة ${context.pageNumber} من ${context.pagesCount}', style: const pw.TextStyle(fontSize: 9)),
        ),
        build: (_) => [
          pw.Text(isViolation ? 'تقرير المخالفات' : 'تقرير المهام الميدانية',
              style: pw.TextStyle(font: bold, fontSize: 20)),
          pw.SizedBox(height: 6),
          pw.Text('الفترة: ${_from == null ? 'بداية غير محددة' : _date(_from!)} — ${_to == null ? 'نهاية غير محددة' : _date(_to!)}'),
          pw.Text('الحالة: ${_status == null ? 'كل الحالات' : _statusLabel(_status)} | عدد السجلات: ${_items.length}'),
          if (_truncated) pw.Text('تنبيه: التقرير يعرض أول ١٠٬٠٠٠ سجل فقط.', style: pw.TextStyle(font: bold)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF176B55)),
            cellStyle: const pw.TextStyle(fontSize: 8),
            cellAlignment: pw.Alignment.centerRight,
            headerAlignment: pw.Alignment.centerRight,
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.4),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          ),
        ],
      ));
      final bytes = await pdf.save();
      final directory = await getApplicationDocumentsDirectory();
      final fileName = '${isViolation ? 'violations' : 'field-tasks'}-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.pdf';
      final file = File(p.join(directory.path, fileName));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await Share.shareXFiles([XFile(file.path, mimeType: 'application/pdf')],
          text: 'تقرير ${isViolation ? 'المخالفات' : 'المهام الميدانية'} - Go Green Power');
      if (mounted) setState(() => _error = 'تم إنشاء ملف PDF وحفظه محلياً.');
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر إنشاء ملف PDF. تحقق من الخطوط ومساحة التخزين.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _statusLabel(String? value) => switch (value) {
    'submitted' => 'مقدمة', 'approved' => 'معتمدة', 'rejected' => 'مرفوضة',
    'assigned' => 'مسندة', 'completed' => 'مكتملة', 'in_progress' => 'قيد التنفيذ',
    'blocked' => 'متعذرة', _ => value ?? 'غير محدد',
  };

  @override
  Widget build(BuildContext context) => Directionality(textDirection: ui.TextDirection.rtl,
    child: ListView(padding: const EdgeInsets.all(16), children: [
      Text('التقارير التشغيلية', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 6), const Text('تقارير المخالفات والمهام وفق البيانات المسجلة في النظام.'),
      const SizedBox(height: 16),
      SegmentedButton<String>(segments: const [
        ButtonSegment(value: 'violations', label: Text('المخالفات'), icon: Icon(Icons.report_outlined)),
        ButtonSegment(value: 'tasks', label: Text('المهام'), icon: Icon(Icons.assignment_outlined)),
      ], selected: {_kind}, onSelectionChanged: (v) => setState(() { _kind = v.first; _items = []; _status = null; })),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: () => _pick(true), icon: const Icon(Icons.calendar_month), label: Text(_from == null ? 'من تاريخ' : _date(_from!)))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton.icon(onPressed: () => _pick(false), icon: const Icon(Icons.event), label: Text(_to == null ? 'إلى تاريخ' : _date(_to!)))),
      ]),
      const SizedBox(height: 8),
      DropdownButtonFormField<String?>(initialValue: _status,
        decoration: const InputDecoration(labelText: 'حالة السجل', border: OutlineInputBorder()),
        items: [const DropdownMenuItem<String?>(value: null, child: Text('كل الحالات')),
          ...(_kind == 'violations' ? ['submitted','approved','rejected'] : ['assigned','in_progress','completed','blocked'])
            .map((s) => DropdownMenuItem<String?>(value: s, child: Text(_statusLabel(s))))],
        onChanged: (v) => setState(() => _status = v)),
      const SizedBox(height: 10),
      FilledButton.icon(onPressed: _loading ? null : _load, icon: const Icon(Icons.analytics_outlined), label: const Text('إنشاء التقرير')),
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: _exporting ? null : _export, icon: _exporting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.file_download_outlined), label: Text(_exporting ? 'جارٍ تجهيز ملف Excel...' : 'تصدير التقرير إلى Excel')), 
      const SizedBox(height: 8),
      OutlinedButton.icon(onPressed: _exporting ? null : _exportPdf,
        icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('تصدير التقرير إلى PDF عربي')),
      if (_loading) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      if (_summary != null) ...[
        const SizedBox(height: 18), Text('ملخص العمليات', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _metric('إجمالي المخالفات', '${(_summary!['violations'] as Map)['total'] ?? 0}', Icons.report),
          _metric('إجمالي المهام', '${(_summary!['tasks'] as Map)['total'] ?? 0}', Icons.assignment),
          _metric('عدد عمليات السداد', '${(_summary!['payments'] as Map)['count'] ?? 0}', Icons.payments),
          _metric('إجمالي المبالغ المسددة', '${(_summary!['payments'] as Map)['total_amount'] ?? '0.00'}', Icons.account_balance_wallet),
        ]),
        const SizedBox(height: 18), Text('تفاصيل ${_kind == 'violations' ? 'المخالفات' : 'المهام'} (${_items.length})', style: Theme.of(context).textTheme.titleLarge),
        if (_truncated) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('تنبيه: النتائج محدودة بأول ١٠٬٠٠٠ سجل.')),
        if (_items.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('لا توجد سجلات ضمن معايير البحث.'))),
        ..._items.map(_tile),
      ],
    ]));

  Widget _metric(String title, String value, IconData icon) => SizedBox(width: 160,
    child: Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [Icon(icon), const SizedBox(height: 8), Text(title, style: Theme.of(context).textTheme.bodySmall), Text(value, style: Theme.of(context).textTheme.titleLarge)]))));

  Widget _tile(Map<String, dynamic> row) {
    final violation = _kind == 'violations';
    final date = DateTime.tryParse('${row['created_at'] ?? ''}');
    final title = violation ? 'عداد ${row['meter_no'] ?? '—'} • ${row['subscriber_name'] ?? '—'}' : (row['title']?.toString() ?? 'مهمة ميدانية');
    final details = violation
      ? 'المشترك: ${row['subscriber_no'] ?? '—'} • المنطقة: ${row['neighborhood'] ?? '—'}\nالمحول: ${row['transformer'] ?? '—'} • الحالة: ${_statusLabel(row['status']?.toString())}\nالتقييم: ${row['assessed_amount'] ?? 'غير مسجل'} • المسدد: ${row['paid_amount'] ?? '0'}'
      : '${row['description'] ?? ''}\nالحالة: ${_statusLabel(row['status']?.toString())}';
    return Card(child: ListTile(leading: Icon(violation ? Icons.electric_meter : Icons.assignment), title: Text(title),
      subtitle: Text('${date == null ? 'تاريخ غير متاح' : DateFormat('yyyy/MM/dd HH:mm').format(date.toLocal())}\n$details'), isThreeLine: true));
  }
}
