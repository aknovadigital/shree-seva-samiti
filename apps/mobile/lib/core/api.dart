import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

typedef Json = Map<String, dynamic>;

const appEnv = String.fromEnvironment('APP_ENV', defaultValue: 'demo');
const isDemoBuild = appEnv != 'production';
const defaultServer = String.fromEnvironment('SERVER_URL', defaultValue: 'http://10.0.2.2:8787');

class ApiError implements Exception {
  ApiError(this.message, {this.status = 0, this.code = ''});
  final String message, code;
  final int status;
  bool get offline => status == 0 || code == 'NETWORK_DOWN' || status == 503;
  @override
  String toString() => message;
}

class Api {
  Api({required String server, this.token, this.onSignedOut, Dio? dio}) : _dio = dio ?? Dio() {
    _dio.options = BaseOptions(baseUrl: '$server/api', connectTimeout: const Duration(seconds: 6), receiveTimeout: const Duration(seconds: 70), headers: {'x-client': 'mobile'});
    _dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      if (token != null) o.headers['authorization'] = 'Bearer $token';
      if (device != null) o.headers['x-device'] = device;
      h.next(o);
    }));
  }
  final Dio _dio;
  String? token, device;
  void Function()? onSignedOut;

  Future<dynamic> _run(Future<Response> Function() f) async {
    try {
      return (await f()).data;
    } on DioException catch (e) {
      final r = e.response;
      if (r == null) throw ApiError('No connection to the server');
      final d = r.data is Map ? r.data as Map : const {};
      // A late answer to a request made before this login must not end it.
      if (r.statusCode == 401 && token != null && e.requestOptions.headers['authorization'] == 'Bearer $token') onSignedOut?.call();
      throw ApiError(d['message']?.toString() ?? 'Something went wrong', status: r.statusCode ?? 500, code: d['error']?.toString() ?? '');
    }
  }

  Future<dynamic> get(String p) => _run(() => _dio.get(p));
  Future<dynamic> post(String p, [Object? body]) => _run(() => _dio.post(p, data: body ?? const {}));
  Future<dynamic> patch(String p, Object body) => _run(() => _dio.patch(p, data: body));
  Future<dynamic> delete(String p) => _run(() => _dio.delete(p));

  Future<File> download(String p, String name) async {
    final f = File('${(await getTemporaryDirectory()).path}/$name');
    await _run(() => _dio.download(p, f.path));
    return f;
  }

  Future<List<int>> bytes(String p) async => (await _run(() => _dio.get<List<int>>(p, options: Options(responseType: ResponseType.bytes)))) as List<int>;
  Future<dynamic> upload(String p, List<int> data, String name) => _run(() => _dio.post(p, data: FormData.fromMap({'file': MultipartFile.fromBytes(data, filename: name)})));

  /// Topic names pushed by the server. Ends when the connection drops.
  Stream<String> events() async* {
    final r = await _dio.get<ResponseBody>('/events', options: Options(responseType: ResponseType.stream, receiveTimeout: const Duration(seconds: 70)));
    await for (final line in r.data!.stream.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.startsWith('data: ')) yield* Stream.fromIterable(line.substring(6).split(','));
    }
  }
}
