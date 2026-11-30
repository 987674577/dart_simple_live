import 'dart:async';

import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/constant.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/sites.dart';
import 'package:simple_live_app/requests/http_client.dart';
import 'package:simple_live_app/services/local_storage_service.dart';
import 'package:simple_live_core/simple_live_core.dart';

class DouyinAccountService extends GetxService {
  static DouyinAccountService get instance => Get.find<DouyinAccountService>();

  var cookie = "";
  var hasCookie = false.obs;
  var isLogin = false.obs;
  var name = "未登录".obs;

  Timer? _tokenTimer;
  bool _checking = false;
  bool _invalidNotified = false;
  DateTime? _lastLoginAt;

  static const _profileUrl =
      "https://www.douyin.com/aweme/v1/web/user/profile/self/";
  static const _accountInfoUrl =
      "https://www.douyin.com/passport/web/account/info/";
  static const _userAgent =
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

  bool get hasLoginCookie => isLogin.value;

  @override
  void onInit() {
    cookie = LocalStorageService.instance
        .getValue(LocalStorageService.kDouyinCookie, "");
    name.value = cookie.isEmpty
        ? "未登录"
        : LocalStorageService.instance
            .getValue(LocalStorageService.kDouyinName, "已登录");
    _refreshState();
    setSite();
    if (isLogin.value) {
      loadUserInfo(notify: true);
      _startTokenCheck();
    }
    super.onInit();
  }

  @override
  void onClose() {
    _tokenTimer?.cancel();
    super.onClose();
  }

  void _refreshState() {
    hasCookie.value = cookie.isNotEmpty;
    isLogin.value =
        RegExp(r'(^|;\s*)(sessionid|sessionid_ss)=').hasMatch(cookie);
  }

  void setSite() {
    var site = (Sites.allSites[Constant.kDouyin]!.liveSite as DouyinSite);
    site.cookie = cookie;
  }

  void setCookie(String cookie, {String? nickname}) {
    this.cookie = cookie;
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyinCookie, cookie);
    _refreshState();
    setSite();
    _lastLoginAt = DateTime.now();
    _invalidNotified = false;
    final savedName = nickname?.trim() ?? "";
    name.value = savedName.isNotEmpty ? savedName : "已登录";
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyinName, name.value);
    if (isLogin.value) {
      loadUserInfo();
      _startTokenCheck();
    } else {
      _tokenTimer?.cancel();
    }
  }

  Future<void> loadUserInfo({bool notify = false}) async {
    if (cookie.isEmpty || _checking) {
      return;
    }
    _checking = true;
    try {
      final valid = await _fetchUserInfo();
      if (valid == true) {
        _invalidNotified = false;
        return;
      }
      if (valid == false) {
        _invalidate(notify: notify);
      }
    } catch (e, stack) {
      // 网络错误不能当作登录失效，避免离线时清掉账号。
      Log.w("获取抖音用户信息失败: $e");
      Log.e(e.toString(), stack);
    } finally {
      _checking = false;
    }
  }

  Future<void> checkToken() async {
    if (cookie.isEmpty) {
      return;
    }
    await loadUserInfo(notify: true);
  }

  /// true=已登录，false=服务端明确返回未登录，null=无法判断。
  Future<bool?> _fetchUserInfo() async {
    final account = await _fetchAccountInfo();
    if (account == false) {
      return false;
    }
    final profile = await _fetchProfile();
    if (profile == true || account == true) {
      return true;
    }
    return profile;
  }

  Future<bool?> _fetchAccountInfo() async {
    try {
      final result = await HttpClient.instance.getJson(
        _accountInfoUrl,
        queryParameters: {
          "aid": "6383",
          "app_name": "douyin_web",
          "device_platform": "web",
        },
        header: _headers,
      );
      if (result is! Map) {
        return null;
      }
      final data = result["data"];
      if (data is! Map) {
        return null;
      }
      final code = data["error_code"];
      if (code == 0) {
        final nickname =
            (data["screen_name"] ?? data["nickname"] ?? data["user_name"])
                ?.toString()
                .trim();
        if (nickname != null && nickname.isNotEmpty) {
          _setName(nickname);
        }
        return true;
      }
      if (code == 1) {
        // 会话不存在，请重新登录。
        return false;
      }
      return null;
    } catch (e) {
      Log.w("抖音 account/info 请求失败: $e");
      return null;
    }
  }

  Future<bool?> _fetchProfile() async {
    try {
      final result = await HttpClient.instance.getJson(
        _profileUrl,
        queryParameters: {
          "device_platform": "webapp",
          "aid": "6383",
          "channel": "channel_pc_web",
          "pc_client_type": "1",
          "version_code": "190500",
          "version_name": "19.5.0",
          "cookie_enabled": "true",
          "platform": "PC",
        },
        header: _headers,
      );
      if (result is! Map) {
        return null;
      }
      final code = result["status_code"];
      final user = result["user"];
      if (code == 0 && user is Map) {
        final nickname =
            (user["nickname"] ?? user["screen_name"] ?? user["name"])
                ?.toString()
                .trim();
        if (nickname != null && nickname.isNotEmpty) {
          _setName(nickname);
        }
        return true;
      }
      if (code == 8) {
        // profile/self 在缺少 a_bogus 时也可能返回 8，不能单独据此清账号。
        return null;
      }
      return null;
    } catch (e) {
      Log.w("抖音 profile/self 请求失败: $e");
      return null;
    }
  }

  Map<String, dynamic> get _headers => {
        "Cookie": cookie,
        "User-Agent": _userAgent,
        "Referer": "https://www.douyin.com/",
        "Accept": "application/json, text/plain, */*",
      };

  void _setName(String nickname) {
    name.value = nickname;
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyinName, nickname);
  }

  void _invalidate({bool notify = false}) {
    if (cookie.isEmpty) {
      return;
    }
    // 刚登录的两分钟内不做失效处理，给服务端种完整 Cookie 留时间。
    final lastLoginAt = _lastLoginAt;
    if (lastLoginAt != null &&
        DateTime.now().difference(lastLoginAt) < const Duration(minutes: 2)) {
      return;
    }
    if (_invalidNotified) {
      return;
    }
    _invalidNotified = true;
    logout();
    if (notify) {
      SmartDialog.showToast("抖音登录已过期，请重新登录");
    }
  }

  void logout() {
    cookie = "";
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyinCookie, "");
    LocalStorageService.instance
        .setValue(LocalStorageService.kDouyinName, "未登录");
    name.value = "未登录";
    _refreshState();
    setSite();
    _tokenTimer?.cancel();
  }

  void clearCookie() {
    logout();
  }

  void _startTokenCheck() {
    _tokenTimer?.cancel();
    _tokenTimer = Timer.periodic(const Duration(minutes: 10), (_) {
      checkToken();
    });
  }
}
