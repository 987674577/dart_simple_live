import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';

class DouyinWebLoginController extends GetxController {
  InAppWebViewController? webViewController;
  final CookieManager cookieManager = CookieManager.instance();
  var saving = false.obs;

  void onWebViewCreated(InAppWebViewController controller) {
    webViewController = controller;
    webViewController!.loadUrl(
      urlRequest: URLRequest(
        url: WebUri("https://www.douyin.com/"),
      ),
    );
  }

  Future<bool> saveCookie() async {
    if (saving.value) {
      return false;
    }
    saving.value = true;
    try {
      final cookies = <String, String>{};
      for (final url in [
        "https://www.douyin.com",
        "https://live.douyin.com",
      ]) {
        final list = await cookieManager.getCookies(url: WebUri(url));
        for (final cookie in list) {
          cookies[cookie.name] = cookie.value;
        }
      }
      if (cookies.isEmpty) {
        return false;
      }
      if (!cookies.containsKey("sessionid") &&
          !cookies.containsKey("sessionid_ss")) {
        SmartDialog.showToast("未检测到 sessionid，请完成登录后再保存");
        return false;
      }
      final cookieStr =
          cookies.entries.map((e) => "${e.key}=${e.value}").join("; ");
      Log.i("抖音 Cookie 已读取，长度 ${cookieStr.length}");
      DouyinAccountService.instance.setCookie(cookieStr);
      return true;
    } catch (e, stack) {
      Log.e(e.toString(), stack);
      return false;
    } finally {
      saving.value = false;
    }
  }

  Future<void> saveAndClose() async {
    final ok = await saveCookie();
    if (ok) {
      Get.back();
    }
  }
}
