import 'dart:async';
import 'dart:convert';
import 'package:uuid/uuid.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import '../api/api_client.dart';
import '../storage/local_store.dart';

class SyncSummary {
  const SyncSummary({this.sent = 0, this.retried = 0, this.conflicts = 0, this.failed = 0});
  final int sent, retried, conflicts, failed;
}

class SyncService {
  SyncService(this.store, this.api);
  final LocalStore store;
  final ApiClient api;
  bool _running = false;

  Future<SyncSummary> syncNow() async {
    if (_running) return const SyncSummary();
    _running = true;
    var sent = 0, retried = 0, conflicts = 0, failed = 0;
    try {
      final connectivity = await Connectivity().checkConnectivity();
      if (connectivity.contains(ConnectivityResult.none)) return const SyncSummary();
      final rows = await store.claimDuePending();
      for (final row in rows) {
        final id = row['id'] as String;
        final attempts = (row['attempts'] as int? ?? 0) + 1;
        try {
          final response = await api.dio.post(
            'sync/operations',
            data: jsonDecode(row['payload_json'] as String),
            options: Options(headers: {'Idempotency-Key': row['idempotency_key']}),
          );
          await store.markSynced(id, jsonEncode(response.data));
          sent++;
        } on DioException catch (error) {
          final status = error.response?.statusCode;
          final message = _safeMessage(error);
          if (status == 409) {
            await store.markTerminal(id, 'conflict', message);
            conflicts++;
          } else if (status == 401) {
            await store.scheduleRetry(id, attempts, message);
            retried++;
          } else if (status != null && status >= 400 && status < 500 &&
              status != 401 && status != 408 && status != 429) {
            // Authentication expiry is recoverable: keep the original operation
            // queued so a fresh login can resume it without a manual terminal retry.
            await store.markTerminal(id, 'failed', message);
            failed++;
          } else {
            await store.scheduleRetry(id, attempts, message);
            retried++;
          }
        } catch (error) {
          await store.scheduleRetry(id, attempts, 'تعذر معالجة العملية محلياً: ${error.runtimeType}');
          retried++;
        }
      }
      return SyncSummary(sent: sent, retried: retried, conflicts: conflicts, failed: failed);
    } finally {
      _running = false;
    }
  }

  Future<String> reconcileConflict(Map<String, Object?> row) async {
    final response = await api.dio.post(
      'sync/operations/resolve',
      data: jsonDecode(row['payload_json'] as String),
      options: Options(headers: {'Idempotency-Key': row['idempotency_key']}),
    );
    final data = Map<String, dynamic>.from(response.data as Map);
    final status = data['status'] as String?;
    if (status == 'confirmed') {
      await store.markSynced(row['id'] as String, jsonEncode(data['result']));
      return 'confirmed';
    }
    if (status == 'not_found') {
      await store.requeueConfirmedAbsentConflict(row['id'] as String);
      return 'not_found';
    }
    if (status == 'key_mismatch') return 'key_mismatch';
    throw StateError('استجابة غير معروفة من خدمة التحقق.');
  }

  Future<int> syncSubscriberCatalog({int pageSize = 200}) async {
    final connectivity = await Connectivity().checkConnectivity();
    if (connectivity.contains(ConnectivityResult.none)) {
      throw StateError('لا يوجد اتصال بالإنترنت لتنزيل بيانات المشتركين.');
    }
    var offset = 0;
    var downloaded = 0;
    int? expectedTotal;
    final snapshotId = const Uuid().v4();
    while (true) {
      final response = await api.dio.get('subscribers/catalog', queryParameters: {
        'limit': pageSize.clamp(1, 500), 'offset': offset,
      });
      final data = Map<String, dynamic>.from(response.data as Map);
      final items = List<dynamic>.from(data['items'] as List);
      expectedTotal ??= data['total'] as int;
      await store.cacheSubscriberCatalogPage(items, snapshotId: snapshotId);
      downloaded += items.length;
      offset += items.length;
      if (items.isEmpty || data['has_more'] != true) break;
    }
    if (expectedTotal != null && downloaded != expectedTotal) {
      throw StateError('اكتمل التنزيل جزئياً فقط ($downloaded من $expectedTotal). أعد المزامنة لإكمال البيانات.');
    }
    await store.completeSubscriberCatalogSnapshot(snapshotId);
    return downloaded;
  }

  String _safeMessage(DioException error) {
    final status = error.response?.statusCode;
    if (status == 409) return 'تعارض: مفتاح العملية مستخدم مع بيانات مختلفة.';
    if (status == 401) return 'انتهت جلسة الدخول. سجّل الدخول ثم أعد المزامنة.';
    if (status == 403) return 'لا تملك صلاحية تنفيذ هذه العملية.';
    if (status == 404) return 'تعذر العثور على السجل المرجعي في الخادم.';
    if (status != null) return 'رفض الخادم العملية (HTTP $status).';
    return 'تعذر الاتصال بالخادم؛ ستتم إعادة المحاولة.';
  }
}
