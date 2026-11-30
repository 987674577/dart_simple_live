import 'dart:async';
import 'dart:convert';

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

/// 抖音扫码登录：可见的 WebView 运行抖音官方登录页，Flutter 只负责状态栏。
///
/// 抖音 passport 的二维码轮询需要浏览器指纹、msToken 与 a_bogus，
/// 直接用 HTTP 请求会被风控拦截（error_code=4031）。这里让抖音自己的
/// 登录页完成取码、轮询和风控；页面通过 CSS 只保留登录卡片，
/// 登录成功后读取 Cookie 自动保存。
class DouyinQrLoginController extends GetxController {
  InAppWebViewController? webViewController;
  final CookieManager cookieManager = CookieManager.instance();

  final status = DouyinQrLoginStatus.loading.obs;
  final statusText = "正在打开抖音登录页…".obs;

  /// 抖音登录页中二维码图片的 data URL（image/png;base64,...）。
  final qrImageBase64 = RxnString();

  /// 等待扫码时用 Flutter 只显示二维码；扫码后揭开 WebView 让用户完成确认/验证。
  final showOverlay = true.obs;

  /// 登录成功后先移除 WebView，再退出页面，避免 Windows 平台视图销毁时闪退。
  final showWebView = true.obs;

  /// 登录成功后展示的用户名。
  final savedName = "".obs;

  Timer? _qrTimer;
  Timer? _cookieTimer;
  bool _checking = false;
  bool _extractingQr = false;
  bool _activationRequested = false;
  int _activationAttempts = 0;
  DateTime? _lastActivationAt;
  bool _finished = false;
  bool _closing = false;
  bool _cookiesCleared = false;
  bool _scanned = false;
  DateTime? _scannedAt;
  DateTime? _qrMissingSince;
  bool _restarting = false;
  bool _loginDialogRequested = false;
  bool _pageLoaded = false;
  bool _refreshingQr = false;
  DateTime? _lastQrRefreshAt;
  int _qrEmptyTicks = 0;

  // 主站登录弹窗展示抖音 App 的扫码登录二维码。
  static const loginUrl = "https://www.douyin.com/";
  static const _cookieUrls = [
    "https://www.douyin.com",
    "https://live.douyin.com",
    "https://login.douyin.com",
    "https://passport.douyin.com",
    "https://creator.douyin.com",
  ];

  /// 在页面脚本执行前劫持 fetch/XHR，记录登录接口返回的昵称。
  /// 抖音部分用户信息接口需要页面生成的 a_bogus，直接用 Dio 请求可能拿不到。
  static const captureUserScript = """
(function () {
  if (window.__dyCaptureInstalled) return;
  window.__dyCaptureInstalled = true;
  window.__dyLoginInfo = null;
  function pick(obj) {
    if (!obj || typeof obj !== 'object') return null;
    var candidates = [obj, obj.data, obj.user, obj.user_info, obj.userInfo];
    if (obj.data && typeof obj.data === 'object') {
      candidates.push(obj.data.user, obj.data.user_info, obj.data.userInfo);
    }
    for (var i = 0; i < candidates.length; i++) {
      var u = candidates[i];
      if (!u || typeof u !== 'object') continue;
      var nickname = u.nickname || u.screen_name || u.name || u.nick_name;
      if (nickname) {
        var avatar = '';
        var thumb = u.avatar_thumb || u.avatar_medium || u.avatar_larger;
        if (thumb && thumb.url_list && thumb.url_list.length) {
          avatar = thumb.url_list[0] || '';
        }
        return { nickname: String(nickname), avatar: String(avatar) };
      }
    }
    return null;
  }
  function record(url, text) {
    try {
      if (!url || !/check_qrconnect|get_qrcode|profile\\/self|account\\/info|user\\/info/.test(url)) return;
      var json = JSON.parse(text);
      var info = pick(json);
      if (info) window.__dyLoginInfo = info;
    } catch (e) {}
  }
  var oldFetch = window.fetch;
  if (oldFetch) {
    window.fetch = function () {
      var promise = oldFetch.apply(this, arguments);
      try {
        promise.then(function (response) {
          try {
            response.clone().text().then(function (text) {
              record(response.url, text);
            });
          } catch (e) {}
        });
      } catch (e) {}
      return promise;
    };
  }
  var oldOpen = XMLHttpRequest.prototype.open;
  var oldSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (method, url) {
    this.__dyUrl = url;
    return oldOpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function () {
    var xhr = this;
    try {
      xhr.addEventListener('load', function () {
        record(xhr.__dyUrl, xhr.responseText);
      });
    } catch (e) {}
    return oldSend.apply(this, arguments);
  };
})();
""";

  static const _qrStateScript = """
(function () {
  var qr = '';
  var images = document.querySelectorAll('img');
  for (var i = 0; i < images.length; i++) {
    var image = images[i];
    var src = image.src || '';
    var width = image.width || 0;
    var height = image.height || 0;
    if (src.indexOf('data:image/png;base64,') === 0 &&
        width >= 140 && width <= 260 &&
        Math.abs(width - height) <= 2) {
      qr = src;
      break;
    }
  }
  if (!qr) {
    var canvases = document.querySelectorAll('canvas');
    for (var j = 0; j < canvases.length; j++) {
      var canvas = canvases[j];
      var cw = canvas.width || 0;
      var ch = canvas.height || 0;
      if (cw >= 140 && cw <= 600 && Math.abs(cw - ch) <= 2) {
        try { qr = canvas.toDataURL('image/png'); break; } catch (e) {}
      }
    }
  }
  var text = document.body ? document.body.innerText : '';
  var scanned = !!text &&
      (text.indexOf('扫描成功') >= 0 ||
       text.indexOf('扫码成功') >= 0 ||
       text.indexOf('请在手机') >= 0 ||
       text.indexOf('确认登录') >= 0);
  var expired = !!text &&
      (text.indexOf('二维码已失效') >= 0 ||
       text.indexOf('二维码失效') >= 0 ||
       text.indexOf('二维码已过期') >= 0);
  var captcha = !!text &&
      (text.indexOf('安全验证') >= 0 ||
       text.indexOf('完成验证') >= 0 ||
       text.indexOf('拖动滑块') >= 0 ||
       text.indexOf('身份验证') >= 0 ||
       text.indexOf('手机刷脸验证') >= 0 ||
       text.indexOf('接收短信验证') >= 0 ||
       text.indexOf('发送短信验证') >= 0);
  var frames = document.querySelectorAll('iframe');
  for (var k = 0; k < frames.length; k++) {
    var frame = frames[k];
    var fs = frame.src || '';
    if (fs.indexOf('captcha') < 0 && fs.indexOf('verifycenter') < 0) continue;
    var rect = frame.getBoundingClientRect();
    var style = window.getComputedStyle(frame);
    if (rect.width > 0 && rect.height > 0 &&
        style.display !== 'none' && style.visibility !== 'hidden') {
      captcha = true;
    }
  }
  return JSON.stringify({
    q: qr,
    s: scanned ? 1 : 0,
    e: expired ? 1 : 0,
    c: captcha ? 1 : 0
  });
})();
""";

  @override
  void onClose() {
    _closing = true;
    _qrTimer?.cancel();
    _cookieTimer?.cancel();
    super.onClose();
  }

  void onWebViewCreated(InAppWebViewController controller) {
    webViewController = controller;
    _loadLoginPage(controller);
  }

  Future<void> _loadLoginPage(InAppWebViewController controller) async {
    _qrTimer?.cancel();
    _cookieTimer?.cancel();
    _finished = false;
    _closing = false;
    _cookiesCleared = false;
    _scanned = false;
    _scannedAt = null;
    _qrMissingSince = null;
    _restarting = false;
    _loginDialogRequested = false;
    _pageLoaded = false;
    _refreshingQr = false;
    _lastQrRefreshAt = null;
    _qrEmptyTicks = 0;
    qrImageBase64.value = null;
    savedName.value = "";
    showOverlay.value = true;
    showWebView.value = true;
    status.value = DouyinQrLoginStatus.loading;
    statusText.value = "正在准备扫码登录…";
    var cookiesCleared = false;
    try {
      // 先清 WebView Cookie，避免上一次登录的会话直接进入刷脸/验证页。
      // Windows 插件的按域 deleteCookie 不可靠，这里使用全局清理；
      // App 自己的账号 Cookie 存在 LocalStorage/Service 中，不受影响。
      cookiesCleared = await cookieManager
          .deleteAllCookies()
          .timeout(const Duration(seconds: 3));
    } on TimeoutException catch (e) {
      Log.w("清理抖音 WebView Cookie 超时: $e");
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    }
    _cookiesCleared = cookiesCleared;
    if (!cookiesCleared) {
      statusText.value = "正在打开抖音登录页…";
    }
    try {
      await controller.loadUrl(
        urlRequest: URLRequest(url: WebUri(loginUrl)),
      );
    } catch (e, stack) {
      Log.e(e.toString(), stack);
      status.value = DouyinQrLoginStatus.failed;
      statusText.value = "抖音登录页加载失败，请点击刷新重试";
    }
  }

  void onLoadStart() {
    if (_finished ||
        _scanned ||
        _restarting ||
        status.value == DouyinQrLoginStatus.activating) {
      return;
    }
    _pageLoaded = false;
    _qrEmptyTicks = 0;
    status.value = DouyinQrLoginStatus.loading;
    statusText.value = _cookiesCleared ? "正在获取二维码…" : "正在打开抖音登录页…";
    _startQrPolling();
  }

  Future<void> onLoadStop() async {
    if (_finished || _restarting) {
      return;
    }
    if (status.value == DouyinQrLoginStatus.activating) {
      _startCookiePolling();
      return;
    }
    if (!_cookiesCleared) {
      _cookiesCleared = true;
      _restarting = true;
      _qrTimer?.cancel();
      status.value = DouyinQrLoginStatus.loading;
      statusText.value = "正在清理旧登录状态…";
      try {
        // 先清 Web Storage，再清 WebView Cookie；否则旧账号可能直接进入刷脸/验证页。
        await webViewController?.evaluateJavascript(
          source:
              "try { window.localStorage.clear(); window.sessionStorage.clear(); } catch (e) {}",
        );
      } catch (e) {
        Log.w("清理抖音 WebView Storage 失败: $e");
      }
      try {
        // Windows 插件没有可靠的按域清理；deleteAllCookies 会清空 WebView 的
        // Cookie，但 App 的账号 Cookie 存在 LocalStorage/Service 中，不受影响。
        await cookieManager
            .deleteAllCookies()
            .timeout(const Duration(seconds: 3));
      } on TimeoutException catch (e) {
        Log.w("清理抖音 WebView Cookie 超时，继续刷新二维码: $e");
      } catch (e, stack) {
        Log.e(e.toString(), stack);
      }
      if (_finished) {
        _restarting = false;
        return;
      }
      _restarting = false;
      try {
        await webViewController?.reload();
      } catch (e, stack) {
        Log.e(e.toString(), stack);
        status.value = DouyinQrLoginStatus.failed;
        statusText.value = "抖音登录页刷新失败，请点击重试";
      }
      return;
    }
    _pageLoaded = true;
    status.value = DouyinQrLoginStatus.waiting;
    statusText.value = "";
    _installCaptureScript();
    _ensureLoginDialog();
    _startQrPolling();
    _startCookiePolling();
  }

  static const _ensureLoginDialogScript = """
(function () {
  var images = document.querySelectorAll('img');
  for (var i = 0; i < images.length; i++) {
    var src = images[i].src || '';
    var width = images[i].width || 0;
    var height = images[i].height || 0;
    if (src.indexOf('data:image/png;base64,') === 0 &&
        width >= 140 && width <= 260 &&
        Math.abs(width - height) <= 2) {
      return 'qr';
    }
  }
  var nodes = document.querySelectorAll('button,div,span,a');
  for (var j = 0; j < nodes.length; j++) {
    var node = nodes[j];
    if ((node.innerText || '').trim() !== '登录') continue;
    var rect = node.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) continue;
    node.click();
    return 'clicked';
  }
  return 'not-found';
})();
""";

  Future<void> _ensureLoginDialog() async {
    if (_loginDialogRequested || webViewController == null) {
      return;
    }
    _loginDialogRequested = true;
    try {
      await webViewController!.evaluateJavascript(
        source: _ensureLoginDialogScript,
      );
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    }
  }

  Future<void> _installCaptureScript() async {
    try {
      await webViewController?.evaluateJavascript(
        source: captureUserScript,
      );
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    }
  }

  Future<String?> _readCapturedNickname() async {
    try {
      final raw = await webViewController?.evaluateJavascript(
        source: "JSON.stringify(window.__dyLoginInfo || null)",
      );
      final text = raw?.toString() ?? "";
      if (text.isEmpty || text == "null") {
        return null;
      }
      dynamic decoded = jsonDecode(text);
      if (decoded is String) {
        decoded = jsonDecode(decoded);
      }
      if (decoded is Map) {
        final nickname = decoded["nickname"]?.toString().trim();
        if (nickname != null && nickname.isNotEmpty) {
          return nickname;
        }
      }
    } catch (e) {
      Log.w("读取抖音登录昵称失败: $e");
    }
    return null;
  }

  void _startQrPolling() {
    _qrTimer?.cancel();
    _qrTimer = Timer.periodic(const Duration(milliseconds: 700), (_) {
      _extractQrImage();
    });
    _extractQrImage();
  }

  Future<void> _extractQrImage() async {
    if (_finished || _extractingQr || webViewController == null) {
      return;
    }
    _extractingQr = true;
    try {
      final result = await webViewController!.evaluateJavascript(
        source: _qrStateScript,
      );
      final raw = result?.toString() ?? "";
      if (raw.isEmpty) {
        return;
      }
      dynamic decoded = jsonDecode(raw);
      if (decoded is String) {
        decoded = jsonDecode(decoded);
      }
      if (decoded is! Map) {
        return;
      }
      final src = decoded["q"]?.toString() ?? "";
      final scanned = decoded["s"] == 1;
      final expired = decoded["e"] == 1;
      final captcha = decoded["c"] == 1;
      if (captcha) {
        if (!_scanned) {
          _scanned = true;
          _scannedAt = DateTime.now();
        }
        _qrTimer?.cancel();
        showOverlay.value = false;
        status.value = DouyinQrLoginStatus.waiting;
        statusText.value = "抖音要求身份验证，请在页面上完成";
        return;
      }
      if (scanned && !_scanned) {
        _scanned = true;
        _scannedAt = DateTime.now();
        status.value = DouyinQrLoginStatus.waiting;
        statusText.value = "已扫码，请在手机上确认登录";
        return;
      }
      if (_scanned) {
        final scannedAt = _scannedAt;
        if (scannedAt != null &&
            DateTime.now().difference(scannedAt) >
                const Duration(seconds: 90) &&
            status.value != DouyinQrLoginStatus.activating) {
          _scanned = false;
          _scannedAt = null;
          qrImageBase64.value = null;
          status.value = DouyinQrLoginStatus.waiting;
          statusText.value = "登录未完成，正在刷新二维码…";
          _requestQrRefresh();
        }
        return;
      }
      if (expired && !_scanned) {
        qrImageBase64.value = null;
        statusText.value = "二维码已失效，正在刷新…";
        _requestQrRefresh();
        return;
      }
      if (src.startsWith("data:image/png;base64,")) {
        _qrEmptyTicks = 0;
        _qrMissingSince = null;
        qrImageBase64.value = src;
        if (!_scanned && status.value != DouyinQrLoginStatus.activating) {
          status.value = DouyinQrLoginStatus.waiting;
          statusText.value = "";
        }
      } else {
        _qrEmptyTicks++;
        if (!_scanned && qrImageBase64.value != null) {
          _qrMissingSince ??= DateTime.now();
          final missingSince = _qrMissingSince!;
          if (DateTime.now().difference(missingSince) <
              const Duration(seconds: 8)) {
            statusText.value = "正在确认登录…";
            return;
          }
          qrImageBase64.value = null;
          statusText.value = "二维码已失效，正在刷新…";
          _requestQrRefresh();
          return;
        }
        if (!_scanned &&
            _pageLoaded &&
            qrImageBase64.value == null &&
            _qrEmptyTicks >= 20 &&
            status.value == DouyinQrLoginStatus.waiting) {
          statusText.value = "二维码加载失败，请点击刷新重试";
        }
      }
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    } finally {
      _extractingQr = false;
    }
  }

  static const _refreshQrScript = """
(function () {
  var nodes = document.querySelectorAll('button,div,span,a');
  for (var i = 0; i < nodes.length; i++) {
    var text = (nodes[i].innerText || '').trim();
    if (text === '刷新' || text === '点击刷新' ||
        text === '刷新二维码' || text === '重新获取') {
      nodes[i].click();
      return 'clicked';
    }
  }
  return 'none';
})();
""";

  Future<void> _requestQrRefresh() async {
    if (_refreshingQr || _finished || _scanned) {
      return;
    }
    final last = _lastQrRefreshAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 4)) {
      return;
    }
    _refreshingQr = true;
    _lastQrRefreshAt = DateTime.now();
    try {
      final result = await webViewController?.evaluateJavascript(
        source: _refreshQrScript,
      );
      final action = result?.toString() ?? "";
      if (action != "clicked") {
        _loginDialogRequested = false;
        await _ensureLoginDialog();
      }
    } catch (e, stack) {
      Log.e(e.toString(), stack);
    } finally {
      _refreshingQr = false;
      _qrEmptyTicks = 0;
    }
  }

  void _startCookiePolling() {
    _cookieTimer?.cancel();
    _cookieTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _checkCookie();
    });
    _checkCookie();
  }

  Future<void> _checkCookie() async {
    if (_checking || _finished || !_cookiesCleared) {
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
      showOverlay.value = false;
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
    // passport 确认后重新进入主站，让服务端种下 sessionid。
    await webViewController?.loadUrl(
      urlRequest: URLRequest(url: WebUri(loginUrl)),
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
    try {
      // Windows WebView2 的 CookieManager 偶尔读不到会话 Cookie，
      // 用 document.cookie 兜底（HttpOnly 的 sessionid 仍可能读不到）。
      final raw = await webViewController?.evaluateJavascript(
        source: "document.cookie",
      );
      final text = raw?.toString() ?? "";
      for (final part in text.split(";")) {
        final index = part.indexOf("=");
        if (index <= 0) {
          continue;
        }
        final name = part.substring(0, index).trim();
        final value = part.substring(index + 1).trim();
        if (name.isNotEmpty && value.isNotEmpty) {
          cookies.putIfAbsent(name, () => value);
        }
      }
    } catch (e) {
      Log.w("读取抖音 document.cookie 失败: $e");
    }
    return cookies;
  }

  Future<void> _save(Map<String, String> cookies) async {
    if (_finished) {
      return;
    }
    _finished = true;
    _qrTimer?.cancel();
    _cookieTimer?.cancel();
    final nickname = await _readCapturedNickname();
    final cookieStr =
        cookies.entries.map((e) => "${e.key}=${e.value}").join("; ");
    Log.i("抖音扫码登录 Cookie 长度 ${cookieStr.length}");
    DouyinAccountService.instance.setCookie(cookieStr, nickname: nickname);
    savedName.value = nickname?.isNotEmpty == true
        ? nickname!
        : DouyinAccountService.instance.name.value;
    qrImageBase64.value = null;
    status.value = DouyinQrLoginStatus.success;
    statusText.value = "登录成功";
    showOverlay.value = true;
    // 先把 WebView 从 widget 树里移除，再退出页面。Windows 平台视图
    // 与路由同时销毁时容易触发 0xC0000005。
    try {
      await webViewController?.stopLoading();
    } catch (e) {
      Log.w("停止抖音登录页加载失败: $e");
    }
    showWebView.value = false;
    await Future.delayed(const Duration(milliseconds: 900));
    finish();
    await Future.delayed(const Duration(milliseconds: 300));
    SmartDialog.showToast("抖音登录成功");
  }

  void finish() {
    if (_closing) {
      return;
    }
    _closing = true;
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
    final controller = webViewController;
    if (controller == null) {
      return;
    }
    _activationRequested = false;
    _activationAttempts = 0;
    _lastActivationAt = null;
    await _loadLoginPage(controller);
  }
}
