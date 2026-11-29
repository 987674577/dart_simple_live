import 'dart:async';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';

enum DouyinQrLoginStatus {
  loading,
  waiting,
  activating,
  success,
  failed,
}

/// 抖音扫码登录：在 WebView 中打开抖音登录页，轮询 Cookie 自动完成登录。
///
/// 抖音 passport 的二维码轮询需要浏览器指纹、msToken 与 a_bogus，
/// 直接用 HTTP 请求会被风控拦截（error_code=4031）。这里让抖音自己的
/// 登录页完成取码、轮询和风控，Flutter 只负责检测登录 Cookie。
class DouyinQrLoginController extends GetxController {
  InAppWebViewController? webViewController;
  final CookieManager cookieManager = CookieManager.instance();

  final status = DouyinQrLoginStatus.loading.obs;
  final statusText = "正在打开抖音登录页…".obs;

  Timer? _timer;
  bool _checking = false;
  bool _activationRequested = false;
  int _activationAttempts = 0;
  DateTime? _lastActivationAt;
  bool _finished = false;
  bool _qrTabClicked = false;

  // 创作者中心默认展示抖音账号二维码，passport 回调会写入 .douyin.com 的登录 Cookie。
  static const _loginUrl = "https://creator.douyin.com/";
  static const _cookieUrls = [
    "https://www.douyin.com",
    "https://live.douyin.com",
    "https://login.douyin.com",
    "https://creator.douyin.com",
  ];

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }

  void onWebViewCreated(InAppWebViewController controller) {
    webViewController = controller;
    _resetAndLoad(controller);
  }

  Future<void> _resetAndLoad(InAppWebViewController controller) async {
    statusText.value = "正在准备扫码登录…";
    await _clearDouyinCookies();
    await controller.loadUrl(
      urlRequest: URLRequest(url: WebUri(_loginUrl)),
    );
  }

  Future<void> _clearDouyinCookies() async {
    // WebView 会保留上一次登录的 Cookie；先清掉抖音域的旧会话，避免扫码页
    // 直接复用旧账号，或把旧 sessionid 当成刚扫码的结果保存。
    try {
      final cookies = await cookieManager.getAllCookies();
      for (final cookie in cookies) {
        final domain = cookie.domain ?? "";
        final host = domain.startsWith(".") ? domain.substring(1) : domain;
        if (host != "douyin.com" && !host.endsWith(".douyin.com")) {
          continue;
        }
        try {
          await cookieManager.deleteCookie(
            url: WebUri("https://$host/"),
            name: cookie.name,
            path: cookie.path ?? "/",
            domain: cookie.domain,
          );
        } catch (e, stack) {
          Log.e(e.toString(), stack);
        }
      }
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    }
    // 兜底：按 URL 再删一次，覆盖部分平台拿不到 Cookie 元数据的情况。
    for (final url in _cookieUrls) {
      try {
        await cookieManager.deleteCookies(url: WebUri(url));
      } catch (e, stack) {
        Log.e(e.toString(), stack);
      }
    }
  }

  void onLoadStart() {
    if (_finished || status.value == DouyinQrLoginStatus.activating) {
      return;
    }
    status.value = DouyinQrLoginStatus.loading;
    statusText.value = "正在打开抖音登录页…";
  }

  void onLoadStop() {
    if (_finished) {
      return;
    }
    if (status.value == DouyinQrLoginStatus.activating) {
      _startPolling();
      return;
    }
    status.value = DouyinQrLoginStatus.waiting;
    statusText.value = "请使用抖音 App 扫描页面中的二维码";
    _clickQrTab();
    _startPolling();
  }

  Future<void> _clickQrTab() async {
    if (_qrTabClicked || webViewController == null) {
      return;
    }
    _qrTabClicked = true;
    try {
      await webViewController!.evaluateJavascript(source: """
(function () {
  var nodes = document.querySelectorAll('div,span,a,button,li,p');
  for (var i = 0; i < nodes.length; i++) {
    var node = nodes[i];
    if (node.children.length !== 0) continue;
    var text = (node.textContent || '').trim();
    if (text === '扫码登录' || text === '二维码登录') {
      node.click();
      return 'clicked';
    }
  }
  return 'not-found';
})();
""");
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    }
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      _checkCookie();
    });
  }

  Future<void> _checkCookie() async {
    if (_checking || _finished) {
      return;
    }
    _checking = true;
    try {
      final cookies = await _readCookies();
      if (cookies.isEmpty) {
        return;
      }
      final hasSession = _hasSession(cookies);
      if (hasSession) {
        await _save(cookies);
        return;
      }
      if (!_hasPartialSession(cookies)) {
        return;
      }
      if (_activationAttempts >= 3) {
        status.value = DouyinQrLoginStatus.waiting;
        statusText.value = "登录状态未完整，请刷新二维码重新扫码";
        return;
      }
      if (_activationRequested) {
        return;
      }
      final last = _lastActivationAt;
      if (last != null &&
          DateTime.now().difference(last) < const Duration(seconds: 8)) {
        return;
      }
      status.value = DouyinQrLoginStatus.activating;
      statusText.value = "已扫码，正在激活登录状态…";
      _activationRequested = true;
      _activationAttempts++;
      try {
        await _activateSession();
      } finally {
        _activationRequested = false;
      }
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    } finally {
      _checking = false;
    }
  }

  bool _hasSession(Map<String, String> cookies) {
    for (final name in ["sessionid", "sessionid_ss"]) {
      final value = cookies[name];
      if (value != null && value.isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  bool _hasPartialSession(Map<String, String> cookies) {
    for (final name in ["sid_guard", "sid_tt", "passport_auth_id"]) {
      final value = cookies[name];
      if (value != null && value.isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  Future<void> _activateSession() async {
    // passport 确认后先回创作者中心，再访问主站，让服务端种下 sessionid。
    await webViewController?.loadUrl(
      urlRequest: URLRequest(url: WebUri("https://creator.douyin.com/")),
    );
    await Future.delayed(const Duration(seconds: 2));
    if (_finished) {
      return;
    }
    await webViewController?.loadUrl(
      urlRequest: URLRequest(url: WebUri("https://www.douyin.com/")),
    );
    _lastActivationAt = DateTime.now();
  }

  Future<Map<String, String>> _readCookies() async {
    final cookies = <String, String>{};
    for (final url in _cookieUrls) {
      final list = await cookieManager.getCookies(url: WebUri(url));
      for (final cookie in list) {
        if (cookie.value.isEmpty) {
          continue;
        }
        cookies.putIfAbsent(cookie.name, () => cookie.value);
      }
    }
    return cookies;
  }

  Future<void> _save(Map<String, String> cookies) async {
    if (_finished) {
      return;
    }
    _finished = true;
    _timer?.cancel();
    status.value = DouyinQrLoginStatus.success;
    statusText.value = "登录成功，正在保存…";
    final cookieStr =
        cookies.entries.map((e) => "${e.key}=${e.value}").join("; ");
    Log.i("抖音扫码登录 Cookie 长度 ${cookieStr.length}");
    DouyinAccountService.instance.setCookie(cookieStr);
    SmartDialog.showToast("抖音登录成功");
    await Future.delayed(const Duration(milliseconds: 600));
    Get.back();
  }

  Future<void> saveManually() async {
    final cookies = await _readCookies();
    if (cookies.isEmpty) {
      SmartDialog.showToast("还没有读取到抖音 Cookie，请先完成登录");
      return;
    }
    if (!_hasSession(cookies)) {
      SmartDialog.showToast("尚未完成扫码登录，请先在页面中确认");
      return;
    }
    await _save(cookies);
  }

  Future<void> reload() async {
    _finished = false;
    _qrTabClicked = false;
    _activationRequested = false;
    _activationAttempts = 0;
    _lastActivationAt = null;
    status.value = DouyinQrLoginStatus.loading;
    statusText.value = "正在刷新二维码…";
    await webViewController?.reload();
  }
}
