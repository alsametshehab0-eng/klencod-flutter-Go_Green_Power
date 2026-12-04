import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_state.dart';
import '../../../core/storage/local_store.dart';
import '../../../core/sync/sync_service.dart';

final localStoreProvider = FutureProvider<LocalStore>((ref) => LocalStore.open());
final syncServiceProvider = FutureProvider<SyncService>((ref) async => SyncService(
  await ref.watch(localStoreProvider.future), ref.watch(apiClientProvider)));

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});
  @override ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  StreamSubscription<List<ConnectivityResult>>? connectivitySubscription;
  bool busy = false;
  String? message;

  @override
  void initState() {
    super.initState();
    connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      if (!results.contains(ConnectivityResult.none) && mounted) runSync();
    });
  }

  @override
  void dispose() {
    connectivitySubscription?.cancel();
    super.dispose();
  }

  Future<void> runSync() async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      final service = await ref.read(syncServiceProvider.future);
      final result = await service.syncNow();
      if (!mounted) return;
      setState(() => message = 'تمت مزامنة ${result.sent}، مؤجل ${result.retried}، تعارض ${result.conflicts}، مرفوض ${result.failed}.');
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تشغيل المزامنة. تحقق من إعداد عنوان API وتسجيل الدخول.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> downloadSubscriberCatalog() async {
    if (busy) return;
    setState(() { busy = true; message = null; });
    try {
      final service = await ref.read(syncServiceProvider.future);
      final count = await service.syncSubscriberCatalog();
      if (mounted) setState(() => message = 'تم تحديث البيانات المحلية لـ $count مشترك.');
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر تحديث بيانات المشتركين. تحقق من الاتصال والصلاحية ثم أعد المحاولة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(title: const Text('مزامنة البيانات')),
      body: FutureBuilder<LocalStore>(
        future: ref.watch(localStoreProvider.future),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final store = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              const Text('حالة العمليات المحفوظة على الجهاز', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              FutureBuilder<Map<String, int>>(
                future: store.counts(),
                builder: (context, counts) {
                  final values = counts.data ?? const <String, int>{};
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    _CountCard('بانتظار الإرسال', values['pending'] ?? 0, Icons.cloud_upload_outlined),
                    _CountCard('قيد المعالجة', values['processing'] ?? 0, Icons.sync),
                    _CountCard('مكتملة', values['synced'] ?? 0, Icons.cloud_done_outlined),
                    _CountCard('تعارضات', values['conflict'] ?? 0, Icons.warning_amber),
                    _CountCard('مرفوضة', values['failed'] ?? 0, Icons.error_outline),
                  ]);
                },
              ),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: busy ? null : runSync,
                icon: busy ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.sync),
                label: Text(busy ? 'جارٍ تنفيذ المزامنة...' : 'مزامنة الآن')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : downloadSubscriberCatalog,
                icon: const Icon(Icons.download_for_offline_outlined),
                label: const Text('تحديث قاعدة المشتركين على الجهاز'),
              ),
              FutureBuilder<int>(
                future: store.cachedSubscriberCount(),
                builder: (context, cached) => ListTile(
                  leading: const Icon(Icons.storage),
                  title: const Text('المشتركون المحفوظون محلياً'),
                  trailing: Text('${cached.data ?? 0}'),
                ),
              ),
              if (message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(message!)),
              const SizedBox(height: 20),
              const Text('آخر العمليات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              FutureBuilder<List<Map<String, Object?>>>(
                future: store.recent(),
                builder: (context, recent) {
                  if (!recent.hasData || recent.data!.isEmpty) return const ListTile(title: Text('لا توجد عمليات محفوظة حالياً.'));
                  return Column(children: recent.data!.map((row) => Card(child: ListTile(
                    leading: Icon(_icon(row['state'] as String)),
                    title: Text(_label(row['operation_type'] as String)),
                    subtitle: Text('${_state(row['state'] as String)}${row['last_error'] == null ? '' : '\n${row['last_error']}'}'),
                    isThreeLine: row['last_error'] != null,
                    onTap: () => _showOperationDetails(context, row),
                    trailing: Wrap(children: [
                      IconButton(tooltip: 'تفاصيل العملية', icon: const Icon(Icons.info_outline), onPressed: () => _showOperationDetails(context, row)),
                      if (row['state'] == 'failed') IconButton(
                        tooltip: 'إعادة المحاولة', icon: const Icon(Icons.replay),
                        onPressed: () => _confirmRetry(context, store, row['id'] as String),
                      ),
                      if (row['state'] == 'conflict') IconButton(
                        tooltip: 'التحقق من نتيجة العملية', icon: const Icon(Icons.fact_check_outlined),
                        onPressed: busy ? null : () => _reconcileConflict(context, row),
                      ),
                    ]),
                  ))).toList());
                },
              ),
              const SizedBox(height: 12),
              const Text('تُحفظ العمليات محلياً حتى عودة الاتصال. إعادة المحاولة تستخدم مفتاح العملية الأصلي لمنع التكرار. التعارضات لا تُرسل تلقائياً مرة أخرى قبل مراجعتها.', style: TextStyle(color: Colors.grey)),
            ]),
          );
        },
      ),
    ),
  );

  Future<void> _reconcileConflict(BuildContext context, Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('التحقق من نتيجة العملية'),
        content: const Text('سيتحقق التطبيق من سجل منع التكرار في الخادم باستخدام المفتاح والبيانات الأصليين. لن ينشئ هذا الإجراء مخالفة جديدة.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('تحقق الآن')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var shouldSyncAfterResolution = false;
    setState(() { busy = true; message = null; });
    try {
      final service = await ref.read(syncServiceProvider.future);
      final result = await service.reconcileConflict(row);
      if (!mounted) return;
      if (result == 'confirmed') {
        setState(() => message = 'تأكد تنفيذ العملية سابقاً؛ تم تحديث حالتها إلى مكتملة دون إعادة إرسالها.');
      } else if (result == 'not_found') {
        setState(() => message = 'لم يجد الخادم إيصالاً مطابقاً. أُعيدت العملية إلى قائمة الانتظار بالمفتاح الأصلي.');
        shouldSyncAfterResolution = true;
      } else {
        setState(() => message = 'المفتاح مرتبط بطلب مختلف على الخادم. بقيت العملية متوقفة وتحتاج مراجعة إدارية.');
      }
    } catch (_) {
      if (mounted) setState(() => message = 'تعذر التحقق من الخادم. بقيت العملية متوقفة دون إعادة إرسال.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (shouldSyncAfterResolution && mounted) await runSync();
  }

  Future<void> _confirmRetry(BuildContext context, LocalStore store, String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إعادة محاولة العملية'),
        content: const Text('ستُعاد المحاولة بالبيانات ومفتاح منع التكرار نفسيهما. هل تريد المتابعة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('إعادة المحاولة')),
        ],
      ),
    );
    if (confirmed == true) {
      await store.retryTerminal(id);
      if (mounted) {
        setState(() {});
        await runSync();
      }
    }
  }

  void _showOperationDetails(BuildContext context, Map<String, Object?> row) {
    String prettyPayload = 'تعذر قراءة بيانات العملية.';
    try {
      final decoded = jsonDecode(row['payload_json'] as String);
      prettyPayload = const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {}
    final createdAt = DateTime.tryParse(row['created_at'] as String? ?? '')?.toLocal();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تفاصيل العملية المحفوظة'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('النوع: ${_label(row['operation_type'] as String? ?? 'غير معروف')}'),
              Text('الحالة: ${_state(row['state'] as String? ?? '')}'),
              Text('تاريخ الإنشاء: ${createdAt?.toString() ?? 'غير متاح'}'),
              Text('عدد المحاولات: ${row['attempts'] ?? 0}'),
              if (row['last_error'] != null) ...[
                const SizedBox(height: 8),
                const Text('سبب التعثر', style: TextStyle(fontWeight: FontWeight.bold)),
                SelectableText(row['last_error'].toString()),
              ],
              const SizedBox(height: 12),
              const Text('البيانات المرسلة', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              SelectableText(prettyPayload, textDirection: TextDirection.ltr),
              if (row['server_result_json'] != null) ...[
                const SizedBox(height: 12),
                const Text('استجابة الخادم', style: TextStyle(fontWeight: FontWeight.bold)),
                SelectableText(row['server_result_json'].toString(), textDirection: TextDirection.ltr),
              ],
              if (row['state'] == 'conflict') const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('أوقفت هذه العملية لحماية منع التكرار. لا يمكن تغيير مفتاحها. استخدم زر التحقق من نتيجة العملية؛ لن يعاد إرسالها إلا إذا أكد الخادم عدم وجود إيصال للمفتاح.', style: TextStyle(color: Colors.orange)),
              ),
            ],
          )),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق'))],
      ),
    );
  }

  IconData _icon(String state) => switch (state) {'synced' => Icons.check_circle, 'conflict' => Icons.warning, 'failed' => Icons.error, _ => Icons.schedule};
  String _state(String state) => switch (state) {'synced' => 'تمت المزامنة', 'conflict' => 'يتطلب معالجة تعارض', 'failed' => 'مرفوض ويحتاج مراجعة', _ => 'بانتظار المزامنة'};
  String _label(String type) => type == 'violation.create' ? 'إبلاغ مخالفة' : type;
}

class _CountCard extends StatelessWidget {
  const _CountCard(this.title, this.value, this.icon);
  final String title; final int value; final IconData icon;
  @override Widget build(BuildContext context) => SizedBox(width: 155, child: Card(child: Padding(
    padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon), const SizedBox(height: 8), Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)), Text(title),
    ]))));
}

