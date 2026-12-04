import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_state.dart';
import '../../../core/storage/local_store.dart';

class SubscribersScreen extends ConsumerStatefulWidget {
  const SubscribersScreen({super.key});
  @override
  ConsumerState<SubscribersScreen> createState() => _SubscribersScreenState();
}

class _SubscribersScreenState extends ConsumerState<SubscribersScreen> {
  final _query = TextEditingController();
  late final Future<LocalStore> _storeFuture = LocalStore.open();
  bool _loading = false;
  bool _showingCached = false;
  String? _error;
  List<dynamic> _items = [];

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    setState(() { _loading = true; _error = null; _showingCached = false; });
    try {
      final response = await ref.read(apiClientProvider).dio.get(
        'subscribers', queryParameters: {'q': query});
      final items = List<dynamic>.from(response.data as List);
      final store = await _storeFuture;
      await store.cacheSubscriberCatalogPage(items);
      if (mounted) setState(() => _items = items);
    } on DioException {
      try {
        final store = await _storeFuture;
        final cached = await store.searchCachedSubscribers(query);
        if (!mounted) return;
        setState(() {
          _items = cached;
          _showingCached = true;
          _error = cached.isEmpty ? 'لا توجد نتائج محفوظة لهذا البحث على الجهاز.' : null;
        });
      } catch (_) {
        if (mounted) setState(() => _error = 'تعذر البحث عبر الخادم أو قاعدة البيانات المحلية.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل النتائج أو حفظها محلياً.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        TextField(
          controller: _query,
          onSubmitted: (_) => _search(),
          decoration: InputDecoration(
            labelText: 'رقم المشترك أو الاسم أو العداد أو الهاتف',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(onPressed: _loading ? null : _search, icon: const Icon(Icons.arrow_forward)),
          ),
        ),
        const SizedBox(height: 8),
        if (_showingCached) const Align(
          alignment: Alignment.centerRight,
          child: Chip(avatar: Icon(Icons.offline_pin, size: 18), label: Text('نتائج من البيانات المحفوظة على الجهاز')),
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) Padding(
          padding: const EdgeInsets.all(8),
          child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ),
        Expanded(
          child: _items.isEmpty
            ? const Center(child: Text('ابحث عن مشترك لعرض بياناته'))
            : ListView.builder(
                itemCount: _items.length,
                itemBuilder: (context, index) {
                  final subscriber = Map<String, dynamic>.from(_items[index] as Map);
                  final meters = List<dynamic>.from(subscriber['meters'] as List? ?? const []);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ExpansionTile(
                      title: Text(subscriber['full_name']?.toString() ?? 'اسم غير متوفر'),
                      subtitle: Text('مشترك: ${subscriber['subscriber_no'] ?? '—'} • ${subscriber['neighborhood'] ?? '—'}'),
                      children: meters.map((raw) {
                        final meter = Map<String, dynamic>.from(raw as Map);
                        final valid = meter['has_valid_coordinates'] == true;
                        return ListTile(
                          leading: const Icon(Icons.electric_meter),
                          title: Text('عداد ${meter['meter_no'] ?? '—'}'),
                          subtitle: Text('${meter['transformer'] ?? 'محول غير محدد'} • ${valid ? 'إحداثيات متاحة' : 'لا توجد إحداثيات موقع لهذا العداد'}'),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
        ),
      ]),
    ),
  );

  @override
  void dispose() {
    _query.dispose();
    _storeFuture.then((store) => store.close());
    super.dispose();
  }
}
