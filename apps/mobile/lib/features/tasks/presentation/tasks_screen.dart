import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_state.dart';
class TasksScreen extends ConsumerStatefulWidget { const TasksScreen({super.key}); @override ConsumerState<TasksScreen> createState()=>_TasksScreenState(); }
class _TasksScreenState extends ConsumerState<TasksScreen>{List<dynamic> _tasks=[];String? _error;@override void initState(){super.initState();Future.microtask(_load);}Future<void> _load()async{try{final r=await ref.read(apiClientProvider).dio.get('tasks');if(mounted)setState(()=>_tasks=r.data as List<dynamic>);}catch(_){if(mounted)setState(()=>_error='تعذر تحميل المهام أو لا تتوفر صلاحية العرض.');}}@override Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:RefreshIndicator(onRefresh:_load,child:_error!=null?Center(child:Text(_error!)):ListView(padding:const EdgeInsets.all(16),children:_tasks.map((t)=>Card(child:ListTile(leading:const Icon(Icons.assignment),title:Text(t['title'] as String),subtitle:Text(t['status'] as String)))).toList())));}
