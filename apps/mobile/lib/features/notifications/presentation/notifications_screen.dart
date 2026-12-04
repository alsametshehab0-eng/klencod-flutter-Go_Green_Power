import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_state.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});
  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  bool _hasMore = true;
  bool _unreadOnly = false;
  int _offset = 0;
  int _unreadCount = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _offset = 0;
        _hasMore = true;
        _items.clear();
      }
    });
    try {
      final response = await ref.read(apiClientProvider).dio.get('notifications', queryParameters: {
        'unread_only': _unreadOnly,
        'limit': 30,
        'offset': _offset,
      });
      final data = Map<String, dynamic>.from(response.data as Map);
      final incoming = (data['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (!mounted) return;
      setState(() {
        _items.addAll(incoming);
        _offset += incoming.length;
        _hasMore = _offset < (data['total'] as int? ?? 0);
        _unreadCount = data['unread_count'] as int? ?? 0;
      });
    } on DioException catch (e) {
      if (mounted) setState(() => _error = e.response?.statusCode == 401
          ? 'انتهت جلسة الدخول. أعد تسجيل الدخول.'
          : 'تعذر تحميل الإشعارات. تحقق من الاتصال ثم أعد المحاولة.');
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر قراءة بيانات الإشعارات.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(Map<String, dynamic> item) async {
    if (item['is_read'] == true) return;
    try {
      await ref.read(apiClientProvider).dio.patch('notifications/${item['id']}/read');
      if (!mounted) return;
      setState(() {
        item['is_read'] = true;
        if (_unreadCount > 0) _unreadCount--;
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديث حالة الإشعار.')));
    }
  }

  Future<void> _markAllRead() async {
    if (_unreadCount == 0) return;
    try {
      await ref.read(apiClientProvider).dio.post('notifications/read-all');
      if (!mounted) return;
      setState(() {
        _unreadCount = 0;
        for (final item in _items) { item['is_read'] = true; }
      });
      if (_unreadOnly) await _load(reset: true);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديد الإشعارات كمقروءة.')));
    }
  }

  String _dateLabel(dynamic raw) {
    final value = DateTime.tryParse(raw?.toString() ?? '');
    if (value == null) return 'تاريخ غير متاح';
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}/${two(local.month)}/${two(local.day)} - ${two(local.hour)}:${two(local.minute)}';
  }

  IconData _icon(String category) {
    if (category.contains('payment')) return Icons.payments_outlined;
    if (category.contains('assessment')) return Icons.calculate_outlined;
    if (category.contains('review')) return Icons.fact_check_outlined;
    if (category.contains('task')) return Icons.assignment_outlined;
    return Icons.notifications_active_outlined;
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        title: Text('الإشعارات${_unreadCount > 0 ? ' ($_unreadCount)' : ''}'),
        actions: [IconButton(tooltip: 'تحديد الكل كمقروء', onPressed: _unreadCount == 0 ? null : _markAllRead, icon: const Icon(Icons.done_all))],
      ),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('الكل'), icon: Icon(Icons.inbox_outlined)),
            ButtonSegment(value: true, label: Text('غير المقروء'), icon: Icon(Icons.mark_email_unread_outlined)),
          ],
          selected: {_unreadOnly},
          onSelectionChanged: (selection) { setState(() => _unreadOnly = selection.first); _load(reset: true); },
        )),
        Expanded(child: RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: _error != null && _items.isEmpty
            ? ListView(children: [const SizedBox(height: 100), Center(child: Text(_error!)), Center(child: TextButton.icon(onPressed: () => _load(reset: true), icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')))])
            : _items.isEmpty && !_loading
              ? ListView(children: const [SizedBox(height: 120), Icon(Icons.notifications_none, size: 52), Center(child: Text('لا توجد إشعارات حالياً.'))])
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _items.length + (_hasMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    if (index == _items.length) {
                      return Center(child: Padding(padding: const EdgeInsets.all(16), child: _loading
                        ? const CircularProgressIndicator()
                        : TextButton(onPressed: () => _load(), child: const Text('تحميل المزيد'))));
                    }
                    final item = _items[index];
                    final read = item['is_read'] == true;
                    return Card(child: ListTile(
                      leading: CircleAvatar(child: Icon(_icon(item['category']?.toString() ?? ''))),
                      title: Text(item['title']?.toString() ?? 'إشعار', style: TextStyle(fontWeight: read ? FontWeight.normal : FontWeight.bold)),
                      subtitle: Padding(padding: const EdgeInsets.only(top: 5), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(item['body']?.toString() ?? ''),
                        const SizedBox(height: 5),
                        Text(_dateLabel(item['created_at']), style: Theme.of(context).textTheme.bodySmall),
                      ])),
                      trailing: read ? const Icon(Icons.done, color: Colors.grey) : const Icon(Icons.fiber_new, color: Colors.blue),
                      onTap: () => _markRead(item),
                    ));
                  },
                ),
        )),
      ]),
    ),
  );
}
