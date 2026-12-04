import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../auth/auth_state.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/subscribers/presentation/subscribers_screen.dart';
import '../../features/violations/presentation/violations_screen.dart';
import '../../features/tasks/presentation/tasks_screen.dart';
import '../../features/sync/presentation/sync_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/map/presentation/satellite_map_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/finance/presentation/finance_screen.dart';
import '../../features/access/presentation/access_management_screen.dart';
import '../../features/subscriber_admin/presentation/subscriber_management_screen.dart';

class RouterRefresh extends ChangeNotifier {
  bool authenticated = false;
  List<String> permissions = const [];
  void update(AuthState state) { authenticated = state.authenticated; permissions = state.permissions; notifyListeners(); }
}
final routerRefreshProvider=Provider<RouterRefresh>((ref) {
  final notifier=RouterRefresh()..update(ref.read(authProvider));
  ref.listen(authProvider,(previous,next)=>notifier.update(next));
  ref.onDispose(notifier.dispose);
  return notifier;
});
final appRouterProvider=Provider<GoRouter>((ref) {
  final refresh=ref.watch(routerRefreshProvider);
  return GoRouter(initialLocation:'/login',refreshListenable:refresh,redirect:(context,state){
    final atLogin=state.matchedLocation=='/login';
    if(!refresh.authenticated&&!atLogin) return '/login';
    if(refresh.authenticated&&atLogin) return '/';
    if((state.matchedLocation=='/subscribers' || state.matchedLocation=='/map') && !refresh.permissions.contains('subscribers.read')) return '/';
    if(state.matchedLocation=='/subscriber-management' && !refresh.permissions.contains('subscribers.manage')) return '/';
    if(state.matchedLocation=='/tasks' && !refresh.permissions.contains('tasks.read')) return '/';
    if(state.matchedLocation=='/reports' && !refresh.permissions.contains('reports.read')) return '/';
    if(state.matchedLocation=='/finance' && !refresh.permissions.any((p)=>p=='payments.read'||p=='payments.reconcile')) return '/';
    if(state.matchedLocation=='/access' && !refresh.permissions.contains('admin.access.manage')) return '/';
    if(state.matchedLocation=='/violations' && !refresh.permissions.any((p)=>['violations.read','violations.create','violations.review','violations.assess','violations.assessment.correct','violations.attendance.update','payments.record'].contains(p))) return '/';
    return null;
  },routes:[
    GoRoute(path:'/login',builder:(c,s)=>const LoginScreen()),
    ShellRoute(builder:(c,s,child)=>HomeShell(child:child),routes:[
      GoRoute(path:'/',builder:(c,s)=>const HomeScreen()),
      GoRoute(path:'/subscribers',builder:(c,s)=>const SubscribersScreen()),
      GoRoute(path:'/subscriber-management',builder:(c,s)=>const SubscriberManagementScreen()),
      GoRoute(path:'/map',builder:(c,s)=>const SatelliteMapScreen()),
      GoRoute(path:'/violations',builder:(c,s)=>const ViolationsScreen()),
      GoRoute(path:'/tasks',builder:(c,s)=>const TasksScreen()),
      GoRoute(path:'/sync',builder:(c,s)=>const SyncScreen()),
      GoRoute(path:'/notifications',builder:(c,s)=>const NotificationsScreen()),
      GoRoute(path:'/reports',builder:(c,s)=>const ReportsScreen()),
      GoRoute(path:'/finance',builder:(c,s)=>const FinanceScreen()),
      GoRoute(path:'/access',builder:(c,s)=>const AccessManagementScreen()),
    ]),
  ]);
});
