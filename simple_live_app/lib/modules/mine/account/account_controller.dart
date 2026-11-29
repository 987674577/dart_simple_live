import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:simple_live_app/app/utils.dart';
import 'package:simple_live_app/routes/route_path.dart';
import 'package:simple_live_app/services/bilibili_account_service.dart';
import 'package:simple_live_app/services/douyin_account_service.dart';

class AccountController extends GetxController {
  void bilibiliTap() async {
    if (BiliBiliAccountService.instance.logined.value) {
      var result = await Utils.showAlertDialog("确定要退出哔哩哔哩账号吗？", title: "退出登录");
      if (result) {
        BiliBiliAccountService.instance.logout();
      }
    } else {
      //AppNavigator.toBiliBiliLogin();
      bilibiliLogin();
    }
  }

  void bilibiliLogin() {
    Utils.showBottomSheet(
      title: "登录哔哩哔哩",
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Visibility(
            visible: Platform.isAndroid || Platform.isIOS,
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: const Text("Web登录"),
              subtitle: const Text("填写用户名密码登录"),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Get.back();
                Get.toNamed(RoutePath.kBiliBiliWebLogin);
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code),
            title: const Text("扫码登录"),
            subtitle: const Text("使用哔哩哔哩APP扫描二维码登录"),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Get.back();
              Get.toNamed(RoutePath.kBiliBiliQRLogin);
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text("Cookie登录"),
            subtitle: const Text("手动输入Cookie登录"),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Get.back();
              doBiliBiliCookieLogin();
            },
          ),
        ],
      ),
    );
  }

  void doBiliBiliCookieLogin() async {
    var cookie = await Utils.showEditTextDialog(
      "",
      title: "请输入Cookie",
      hintText: "请输入Cookie",
    );
    if (cookie == null || cookie.isEmpty) {
      return;
    }
    BiliBiliAccountService.instance.setCookie(cookie);
    await BiliBiliAccountService.instance.loadUserInfo();
  }

  void douyinTap() async {
    if (DouyinAccountService.instance.hasLoginCookie) {
      var result = await Utils.showAlertDialog(
        "确定要退出抖音登录吗？",
        title: "退出登录",
      );
      if (result) {
        DouyinAccountService.instance.clearCookie();
        SmartDialog.showToast("已退出抖音登录");
      }
    } else {
      douyinLogin();
    }
  }

  void douyinLogin() {
    Utils.showBottomSheet(
      title: "登录抖音",
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Visibility(
            visible: !Platform.isLinux,
            child: ListTile(
              leading: const Icon(Icons.qr_code_2),
              title: const Text("扫码登录"),
              subtitle: const Text("打开抖音登录页扫码，登录后自动保存 Cookie"),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Get.back();
                Get.toNamed(RoutePath.kDouyinQrLogin);
              },
            ),
          ),
          Visibility(
            visible: Platform.isAndroid || Platform.isIOS,
            child: ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: const Text("Web登录"),
              subtitle: const Text("扫码或密码登录，自动保存完整 Cookie"),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Get.back();
                Get.toNamed(RoutePath.kDouyinWebLogin);
              },
            ),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text("手动输入 Cookie"),
            subtitle: const Text("从浏览器复制完整 Cookie（需包含 sessionid）"),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Get.back();
              doDouyinCookieConfig();
            },
          ),
        ],
      ),
    );
  }

  void doDouyinCookieConfig() {
    var savedCookie = DouyinAccountService.instance.cookie;
    var controller = TextEditingController(text: savedCookie);

    Get.dialog(
      AlertDialog(
        title: const Text("抖音 Cookie"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "抖音搜索需要登录态，请粘贴浏览器里的完整 Cookie，至少包含 sessionid。"
                "只填 ttwid 只能看直播，无法搜索。",
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 6,
                minLines: 3,
                decoration: const InputDecoration(
                  hintText: "sessionid=...; sessionid_ss=...; ttwid=...",
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text("取消"),
          ),
          TextButton(
            onPressed: () {
              Get.back();
              DouyinAccountService.instance.clearCookie();
              SmartDialog.showToast("已清除抖音 Cookie");
            },
            child: const Text("清除"),
          ),
          TextButton(
            onPressed: () {
              var cookie = controller.text.trim();
              Get.back();
              if (cookie.isEmpty) {
                SmartDialog.showToast("Cookie 不能为空");
                return;
              }
              if (!cookie.contains("sessionid")) {
                SmartDialog.showToast("Cookie 缺少 sessionid，搜索仍会失败");
              }
              DouyinAccountService.instance.setCookie(cookie);
              SmartDialog.showToast("抖音 Cookie 已保存");
            },
            child: const Text("保存"),
          ),
        ],
      ),
    );
  }
}
