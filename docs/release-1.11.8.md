# 1.11.8 更新说明

## 修复

- 修复抖音分类页解析失败的问题。抖音网页把分类数据嵌在转义 JSON 中，旧的正则会在 `$undefined` 处截断并抛出 `FormatException`；现在改为按字符串/转义感知配对括号后解码。
- 完善抖音账号登录。账号管理支持 Web 登录（Android/iOS）和手动粘贴完整 Cookie（全平台），并识别 `sessionid`、`sessionid_ss`、`sid_tt`。抖音搜索需要登录，未登录时会给出明确提示。

## 新增

- 新增快手直播站点：分类、推荐、分类房间、房间详情、清晰度/播放地址、搜索主播。
- 快手房间列表接口已经返回 `playUrls`，进入房间时优先复用列表缓存，避免 `liveroom/livedetail` 对未登录请求返回 `result=2` 导致无法播放。
- 快手搜索直播间接口当前返回 `result=10`（服务器繁忙），因此搜索房间会退回主播搜索，仅展示正在直播的主播；搜索主播的播放地址依赖该主播出现在推荐/分类列表中时的缓存，否则可能显示离线。

## 构建

- 版本号：1.11.8+11108。
- Flutter 3.47.1 / Dart 3.13.1。
- 本地构建：`scripts/build_local.sh windows`、`scripts/build_local.sh android`。
