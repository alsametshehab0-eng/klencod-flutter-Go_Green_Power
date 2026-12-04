import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ApiClient {
  ApiClient(this.storage) {
    final configuredBaseUrl = const String.fromEnvironment('API_BASE_URL',defaultValue:'https://api.invalid/api/v1/');
    dio=Dio(BaseOptions(baseUrl: configuredBaseUrl.endsWith('/') ? configuredBaseUrl : '$configuredBaseUrl/',connectTimeout:const Duration(seconds:12),receiveTimeout:const Duration(seconds:20)));
    dio.interceptors.add(InterceptorsWrapper(onRequest:(options,handler) async {
      final token=await storage.read(key:'access_token');
      if(token!=null) options.headers['Authorization']='Bearer $token';
      handler.next(options);
    }));
  }
  final FlutterSecureStorage storage; late final Dio dio;
}
