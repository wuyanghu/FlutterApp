import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:dio_http_cache/dio_http_cache.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_app/my_app/circle_of_friends/circle_model.dart';
import 'package:flutter_app/my_app/help/network/util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:date_format/date_format.dart';

// 接口URL
abstract class API {
  static const authpsw = '/api/user/auth/password';
  static const circlefriend = '/api/tweet/tweets';
}

// 所有Widget继承的抽象类。声明成 mixin class 是因为 refresh.dart 里用 with 混入它，
// 而 Dart 3 起普通 class 不能再被 with；这里只有静态常量，混入不涉及实例状态。
mixin class DYBase {
  static final baseSchema = 'https';
  static final baseHost = 'bling-dev-api.percent.cn';
  static final baseUrl = '${DYBase.baseSchema}://${DYBase.baseHost}';
  static final ossUrl = 'https://bling-dev-api.percent.cn';
  static final thinkingUrl =
      'http://172.22.253.139:8080/Thinking/QueryAllServlet';
}

// http请求
final dioManager = DioCacheManager(CacheConfig(skipDiskCache: true));
final httpClient = Dio(BaseOptions(
  baseUrl: DYBase.baseUrl,
  responseType: ResponseType.json,
  connectTimeout: Duration(seconds: 5),
  receiveTimeout: Duration(seconds: 5),
))
  ..interceptors.add(
    dioManager.interceptor,
  );

class LoginRequest {
  static Future<Map> loginAuthPsw(String phone, String psw) async {
    Map res = await Util.mock(action: "user");
    var map = res['data'];

    SharedPreferences perferences = await SharedPreferences.getInstance();
    await perferences.setString("token", map["token"]);
    await perferences.setString("accountId", map["accountId"]);
    await perferences.setString("phoneNumber", phone);
    await perferences.setString("accountName", map["accountName"]);
    await perferences.setString("tmpToken", map["tmpToken"]);
    return map;
  }
}

class Tweets {
  static Future<CircleModel> tweet(int startId, int limit) async {
    Map res = await Util.mock(action: "circle1");
    var map = res['data'];
    CircleModel model = CircleModel.fromJson(map);
    return model;
  }
}

class ThinkingNetwork {
  static Future allThinking(Map<String,dynamic> params) async {
    String dateStr = formatDate(
        DateTime.now(), [yyyy, "-", mm, "-", dd, " ", HH, ":", nn, ":", ss]);
    String md5 = Util.generateMd5(dateStr);
    // options.headers 的运行时类型是 Map<String, dynamic>，若用裸 Map 接收再传
    // 无类型参数的 map 字面量，字面量会被推断成 _Map<dynamic, dynamic>，在
    // addAll 的协变参数检查处抛出 TypeError。这里显式声明泛型避免该问题。
    Map<String, dynamic> headers = httpClient.options.headers;
    headers.addAll(<String, dynamic>{
      "Action": "query_thinking_topic",
      "RSIEncryptKey": await Util.RSAEncrypted(md5)
    });

    var res = await httpClient.get(
      DYBase.thinkingUrl,
      queryParameters: params,
    );

    res.data['data'];
  }
}
