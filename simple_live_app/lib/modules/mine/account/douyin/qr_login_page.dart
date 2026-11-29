import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/app_style.dart';
import 'package:simple_live_app/modules/mine/account/douyin/qr_login_controller.dart';

class DouyinQrLoginPage extends GetView<DouyinQrLoginController> {
  const DouyinQrLoginPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("抖音扫码登录"),
        actions: [
          IconButton(
            tooltip: "刷新二维码",
            onPressed: controller.reload,
            icon: const Icon(Icons.refresh),
          ),
          TextButton(
            onPressed: controller.saveManually,
            child: const Text("保存"),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: AppStyle.edgeInsetsA12,
            color: Colors.amber.withValues(alpha: 0.15),
            child: const Text(
              "使用抖音 App 扫描页面中的二维码。扫码确认后会自动保存登录 Cookie 并返回，"
              "无需手动点保存。",
              style: TextStyle(fontSize: 12),
            ),
          ),
          Expanded(
            child: InAppWebView(
              onWebViewCreated: controller.onWebViewCreated,
              onLoadStart: (_, __) => controller.onLoadStart(),
              onLoadStop: (_, __) => controller.onLoadStop(),
              initialSettings: InAppWebViewSettings(
                userAgent:
                    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                useShouldOverrideUrlLoading: true,
                thirdPartyCookiesEnabled: true,
                sharedCookiesEnabled: true,
                javaScriptEnabled: true,
                domStorageEnabled: true,
              ),
            ),
          ),
          Obx(
            () => Container(
              width: double.infinity,
              padding: AppStyle.edgeInsetsA12,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (controller.status.value == DouyinQrLoginStatus.loading)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  if (controller.status.value == DouyinQrLoginStatus.loading)
                    AppStyle.hGap8,
                  Flexible(
                    child: Text(
                      controller.statusText.value,
                      style: const TextStyle(fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
