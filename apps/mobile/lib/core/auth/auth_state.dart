import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/api_client.dart';

final secureStorageProvider = Provider((ref) => const FlutterSecureStorage());
final apiClientProvider = Provider((ref) => ApiClient(ref.watch(secureStorageProvider)));
final authProvider = StateNotifierProvider<AuthController, AuthState>((ref) => AuthController(ref.watch(apiClientProvider), ref.watch(secureStorageProvider)));

class AuthState {
  const AuthState({this.loading=false,this.authenticated=false,this.userName='',this.permissions=const [],this.error});
  final bool loading, authenticated;
  final String userName;
  final List<String> permissions;
  final String? error;
  AuthState copyWith({bool? loading,bool? authenticated,String? userName,List<String>? permissions,String? error}) => AuthState(loading:loading??this.loading,authenticated:authenticated??this.authenticated,userName:userName??this.userName,permissions:permissions??this.permissions,error:error);
}
class AuthController extends StateNotifier<AuthState> {
  AuthController(this._api,this._storage):super(const AuthState());
  final ApiClient _api; final FlutterSecureStorage _storage;
  Future<void> login(String username,String password) async {
    state=const AuthState(loading:true);
    try {
      final response=await _api.dio.post('auth/login',data:{'username':username,'password':password});
      await _storage.write(key:'access_token',value:response.data['access_token']);
      await _storage.write(key:'refresh_token',value:response.data['refresh_token']);
      final me=await _api.dio.get('auth/me');
      state=AuthState(authenticated:true,userName:me.data['full_name'] as String? ?? username,permissions:List<String>.from(me.data['permissions'] as List));
    } catch (_) { state=const AuthState(error:'تعذر تسجيل الدخول. تحقق من البيانات والاتصال.'); }
  }
  Future<void> logout() async { await _storage.deleteAll(); state=const AuthState(); }
}
