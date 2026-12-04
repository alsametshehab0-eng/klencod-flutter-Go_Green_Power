import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/auth_state.dart';

class AccessManagementScreen extends ConsumerStatefulWidget {
  const AccessManagementScreen({super.key});
  @override ConsumerState<AccessManagementScreen> createState() => _AccessManagementScreenState();
}

class _AccessManagementScreenState extends ConsumerState<AccessManagementScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = false;
  String? _error;
  List<Map<String,dynamic>> _users = [];
  List<Map<String,dynamic>> _roles = [];
  List<Map<String,dynamic>> _permissions = [];
  @override void initState() { super.initState(); _tabs = TabController(length: 2, vsync: this); _load(); }
  @override void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _load() async {
    if (!ref.read(authProvider).permissions.contains('admin.access.manage')) return;
    setState(() { _loading = true; _error = null; });
    try {
      final api = ref.read(apiClientProvider).dio;
      final values = await Future.wait([api.get('admin/access/users'), api.get('admin/access/roles'), api.get('admin/access/permissions')]);
      _users = List<Map<String,dynamic>>.from((values[0].data as List).map((e)=>Map<String,dynamic>.from(e as Map)));
      _roles = List<Map<String,dynamic>>.from((values[1].data as List).map((e)=>Map<String,dynamic>.from(e as Map)));
      _permissions = List<Map<String,dynamic>>.from((values[2].data as List).map((e)=>Map<String,dynamic>.from(e as Map)));
    } on DioException catch (e) { _error = e.response?.statusCode == 403 ? 'رفض الخادم الوصول إلى إدارة الصلاحيات.' : 'تعذر تحميل بيانات إدارة الوصول.'; }
    catch (_) { _error = 'تعذر قراءة بيانات إدارة الوصول.'; }
    finally { if (mounted) setState(()=>_loading=false); }
  }

  Future<void> _createUser() async {
    final username = TextEditingController(), name = TextEditingController(), password = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (ctx)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('إنشاء مستخدم'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:username,decoration:const InputDecoration(labelText:'اسم المستخدم')),TextField(controller:name,decoration:const InputDecoration(labelText:'الاسم الكامل')),TextField(controller:password,obscureText:true,decoration:const InputDecoration(labelText:'كلمة المرور (14 حرفاً على الأقل)'))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('إنشاء'))])));
    if (ok == true) { try { await ref.read(apiClientProvider).dio.post('admin/access/users',data:{'username':username.text.trim(),'full_name':name.text.trim(),'password':password.text}); if(mounted) _toast('تم إنشاء المستخدم دون إسناد أدوار تلقائياً.'); await _load(); } on DioException catch(e) { if(mounted) _toast(e.response?.statusCode==409?'اسم المستخدم مستخدم مسبقاً.':'تعذر إنشاء المستخدم؛ تحقق من الحقول والصلاحية.'); } }
    username.dispose(); name.dispose(); password.dispose();
  }

  Future<void> _createRole() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(context:context,builder:(ctx)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:const Text('إنشاء دور'),content:TextField(controller:name,decoration:const InputDecoration(labelText:'اسم الدور (أحرف إنجليزية وأرقام)')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('إنشاء'))])));
    if(ok==true){try{await ref.read(apiClientProvider).dio.post('admin/access/roles',data:{'name':name.text.trim()});await _load();}on DioException catch(e){if(mounted)_toast(e.response?.statusCode==409?'اسم الدور موجود مسبقاً.':'تعذر إنشاء الدور.');}}
    name.dispose();
  }

  Future<void> _assignRoles(Map<String,dynamic> user) async {
    final selected = _roles.where((r)=>(user['roles'] as List? ?? const []).contains(r['name'])).map((r)=>r['id'].toString()).toSet();
    final result = await showDialog<Set<String>>(context:context,builder:(ctx){final draft=Set<String>.from(selected);return StatefulBuilder(builder:(ctx,setDialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:Text('أدوار ${user['full_name']}'),content:SizedBox(width:360,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:_roles.map((r)=>CheckboxListTile(value:draft.contains(r['id']),title:Text(r['name'].toString()),onChanged:(v)=>setDialog(()=>v==true?draft.add(r['id'].toString()):draft.remove(r['id'].toString())))).toList()))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,draft),child:const Text('حفظ'))])));});
    if(result!=null){try{await ref.read(apiClientProvider).dio.put('admin/access/users/${user['id']}/roles',data:{'role_ids':result.toList()});await _load();}on DioException catch(e){if(mounted)_toast(e.response?.statusCode==409?'تعذر إزالة آخر صلاحية لإدارة الوصول.':'تعذر تحديث أدوار المستخدم.');}}
  }

  Future<void> _editPermissions(Map<String,dynamic> role) async {
    final draft=Set<String>.from(List<String>.from(role['permissions'] as List? ?? const []));
    final result=await showDialog<Set<String>>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setDialog)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:Text('صلاحيات الدور: ${role['name']}'),content:SizedBox(width:420,height:480,child:ListView(children:_permissions.map((p){final code=p['code'].toString();return CheckboxListTile(value:draft.contains(code),title:Text(code),subtitle:Text(p['description']?.toString()??''),onChanged:(v)=>setDialog(()=>v==true?draft.add(code):draft.remove(code)));}).toList())),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,draft),child:const Text('حفظ الصلاحيات'))]))));
    if(result!=null){try{await ref.read(apiClientProvider).dio.put('admin/access/roles/${role['id']}/permissions',data:{'permission_codes':result.toList()});await _load();}on DioException catch(e){if(mounted)_toast(e.response?.statusCode==409?'لا يمكن إزالة آخر صلاحية لإدارة الوصول.':'تعذر تحديث الصلاحيات.');}}
  }

  Future<void> _toggleUser(Map<String,dynamic> user) async {
    final active=user['is_active']==true;
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>Directionality(textDirection:TextDirection.rtl,child:AlertDialog(title:Text(active?'تعطيل المستخدم':'تفعيل المستخدم'),content:Text('هل تريد ${active?'تعطيل':'تفعيل'} الحساب ${user['username']}؟'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('تأكيد'))])));
    if(ok==true){try{await ref.read(apiClientProvider).dio.patch('admin/access/users/${user['id']}/active',data:{'is_active':!active});await _load();}on DioException catch(e){if(mounted)_toast(e.response?.statusCode==409?'لا يمكن تعطيل حسابك أو آخر مسؤول وصول نشط.':'تعذر تغيير حالة الحساب.');}}
  }
  void _toast(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}

  @override Widget build(BuildContext context){if(!ref.watch(authProvider).permissions.contains('admin.access.manage'))return const Center(child:Text('لا تملك صلاحية إدارة المستخدمين والأدوار.'));return Directionality(textDirection:TextDirection.rtl,child:Column(children:[Padding(padding:const EdgeInsets.all(14),child:Row(children:[const Expanded(child:Text('إدارة المستخدمين والأدوار والصلاحيات',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold))),IconButton(onPressed:_loading?null:_load,icon:const Icon(Icons.refresh)),PopupMenuButton<String>(onSelected:(v)=>v=='user'?_createUser():_createRole(),itemBuilder:(_)=>const [PopupMenuItem(value:'user',child:Text('مستخدم جديد')),PopupMenuItem(value:'role',child:Text('دور جديد'))])])),TabBar(controller:_tabs,tabs:const[Tab(text:'المستخدمون'),Tab(text:'الأدوار والصلاحيات')]),if(_loading)const LinearProgressIndicator(),if(_error!=null)Padding(padding:const EdgeInsets.all(10),child:Text(_error!)),Expanded(child:TabBarView(controller:_tabs,children:[_usersView(),_rolesView()]))]));}
  Widget _usersView()=>RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(10),children:_users.map((u)=>Card(child:ListTile(leading:CircleAvatar(child:Icon(u['is_active']==true?Icons.person:Icons.person_off)),title:Text(u['full_name'].toString()),subtitle:Text('${u['username']} • ${List<String>.from(u['roles'] as List? ?? const []).join('، ')}'),isThreeLine:true,trailing:PopupMenuButton<String>(onSelected:(v)=>v=='roles'?_assignRoles(u):_toggleUser(u),itemBuilder:(_)=>[const PopupMenuItem(value:'roles',child:Text('إسناد الأدوار')),PopupMenuItem(value:'active',child:Text(u['is_active']==true?'تعطيل':'تفعيل'))])))).toList()));
  Widget _rolesView()=>RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(10),children:_roles.map((r)=>Card(child:ListTile(leading:const Icon(Icons.admin_panel_settings),title:Text(r['name'].toString()),subtitle:Text('${List<String>.from(r['permissions'] as List? ?? const []).length} صلاحية'),trailing:IconButton(tooltip:'تعديل الصلاحيات',onPressed:()=>_editPermissions(r),icon:const Icon(Icons.tune))))).toList()));
}
