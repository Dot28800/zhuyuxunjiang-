import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:json_annotation/json_annotation.dart';
import '../config/app_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/token_storage.dart';  // ← 新增：导入 TokenStorage

part 'dio_client.g.dart';

final dioClientProvider = Provider<DioClient>((ref) {
  return DioClient(Dio());
});

@JsonSerializable(genericArgumentFactories: true)
class ApiResponse<T> {
  final bool success;
  @JsonKey(name: 'data')
  final T? data;
  final String? message;

  ApiResponse({required this.success, this.data, this.message});

  factory ApiResponse.fromJson(
      Map<String, dynamic> json,
      T Function(Object? json) fromJsonT
      ) => _$ApiResponseFromJson(json, fromJsonT);

  Map<String, dynamic> toJson(Object? Function(T? value) toJsonT) =>
      _$ApiResponseToJson(this, toJsonT);
}

class DioClient {
  final Dio _dio;
  final TokenStorage _tokenStorage;  // ← 新增：TokenStorage 实例

  DioClient(this._dio) : _tokenStorage = TokenStorage() {  // ← 初始化 TokenStorage
    _dio.options.baseUrl = AppConfig.baseUrl;
    _dio.options.connectTimeout = const Duration(seconds: 30);
    _dio.options.receiveTimeout = const Duration(seconds: 60);

    // 【关键修复】添加请求拦截器，自动携带 Token
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _tokenStorage.getToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
          debugPrint('>>> [DioClient] 添加 Token: ${token.substring(0, 20)}...');
        } else {
          debugPrint('>>> [DioClient] 警告：Token 为空，请求可能失败');
        }
        return handler.next(options);
      },
      onError: (error, handler) {
        if (error.response?.statusCode == 401) {
          debugPrint('>>> [DioClient] 401 错误：Token 可能已过期');
          debugPrint('>>> [DioClient] 请求路径：${error.requestOptions.path}');
          debugPrint('>>> [DioClient] 响应内容：${error.response?.data}');
        }
        return handler.next(error);
      },
    ));

    _dio.interceptors.add(LogInterceptor(
      requestBody: true,
      responseBody: true,
      logPrint: (obj) => print('>>> [Dio] $obj'),  // 统一日志前缀
    ));
  }

  Future<ApiResponse<T>> post<T>(
      String path, {
        dynamic data,
        required T Function(Object? json) fromJsonT,
      }) async {
    try {
      final response = await _dio.post(path, data: data);
      return ApiResponse.fromJson(response.data, fromJsonT);
    } on DioException catch (e) {
      String errorMessage = e.message ?? 'A network error occurred.';
      if (e.response?.data != null && e.response!.data['message'] is String) {
        errorMessage = e.response!.data['message'];
      }
      return ApiResponse(
        success: false,
        message: errorMessage,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<ApiResponse<T>> get<T>(
      String path, {
        Map<String, dynamic>? queryParameters,
        required T Function(Object? json) fromJsonT,
      }) async {
    try {
      final response = await _dio.get(path, queryParameters: queryParameters);
      return ApiResponse.fromJson(response.data, fromJsonT);
    } on DioException catch (e) {
      String errorMessage = e.message ?? 'A network error occurred.';
      if (e.response?.data != null && e.response!.data['message'] is String) {
        errorMessage = e.response!.data['message'];
      }
      return ApiResponse(
        success: false,
        message: errorMessage,
      );
    } catch (e) {
      return ApiResponse(
        success: false,
        message: e.toString(),
      );
    }
  }

  Future<Response<ResponseBody>> postStream(
      String path, {
        required dynamic data,
        CancelToken? cancelToken,
      }) async {
    return _dio.post<ResponseBody>(
      path,
      data: data,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: {
          'Accept': 'text/event-stream',
          'Cache-Control': 'no-cache',
        },
      ),
    );
  }

  Future<Response<ResponseBody>> postStreamWithFile(
      String path, {
        required dynamic data,
        CancelToken? cancelToken,
      }) async {
    return _dio.post<ResponseBody>(
      path,
      data: data,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(minutes: 2),
      ),
    );
  }

  Future<ApiResponse<T>> postMultipart<T>(
      String path, {
        required FormData data,
        required T Function(Object? json) fromJsonT,
      }) async {
    try {
      final response = await _dio.post(
        path,
        data: data,
        options: Options(
          contentType: 'multipart/form-data',
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      return ApiResponse.fromJson(response.data, fromJsonT);
    } on DioException catch (e) {
      return ApiResponse(
        success: false,
        message: e.message ?? '上传识别失败',
      );
    } catch (e) {
      return ApiResponse(success: false, message: e.toString());
    }
  }
}