import 'package:simple_live_core/src/common/http_client.dart';
import 'package:simple_live_core/src/interface/live_danmaku.dart';
import 'package:simple_live_core/src/interface/live_site.dart';
import 'package:simple_live_core/src/model/live_anchor_item.dart';
import 'package:simple_live_core/src/model/live_category.dart';
import 'package:simple_live_core/src/model/live_category_result.dart';
import 'package:simple_live_core/src/model/live_message.dart';
import 'package:simple_live_core/src/model/live_play_quality.dart';
import 'package:simple_live_core/src/model/live_play_url.dart';
import 'package:simple_live_core/src/model/live_room_detail.dart';
import 'package:simple_live_core/src/model/live_room_item.dart';
import 'package:simple_live_core/src/model/live_search_result.dart';

/// 快手直播。
///
/// 分类、推荐和分类房间都直接使用网页端 live_api。列表接口返回的房间数据
/// 已经包含 playUrls，因此进入房间时优先复用列表缓存，避免再请求一次
/// livedetail（该接口对未登录的网页请求经常返回 result=2）。
class KuaishouSite implements LiveSite {
  @override
  String id = "kuaishou";

  @override
  String name = "快手直播";

  static const String _userAgent =
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

  static const String _cookie =
      "did=web_2b6efebcdfbedf97d4ea7bf4ba7760dc; clientid=3; kpn=GAME_ZONE";

  static const Map<String, String> _nonGameRoots = {
    "type6": "娱乐",
    "type7": "综合",
    "type8": "文化",
  };

  final Map<String, Map> _roomCache = {};
  final Map<String, Map> _streamRoomCache = {};
  final Map<String, Map> _authorRoomCache = {};
  final Map<String, Map> _anchorCache = {};
  Map<String, Map> _homeLiveIndex = {};
  DateTime? _homeLiveIndexAt;
  Future<Map<String, Map>>? _homeLiveIndexFuture;

  Map<String, String> get _headers => {
    "user-agent": _userAgent,
    "referer": "https://live.kuaishou.com/",
    "cookie": _cookie,
  };

  @override
  LiveDanmaku getDanmaku() => LiveDanmaku();

  @override
  Future<List<LiveCategory>> getCategores() async {
    final lists = await Future.wait([
      for (var type = 1; type <= 8; type++) _fetchCategoryList(type),
    ]);

    final categories = <LiveCategory>[];
    void addRoot(String id, String name, List items, {bool otherOnly = false}) {
      final children = <LiveSubCategory>[];
      for (final item in items) {
        if (item is! Map) {
          continue;
        }
        if (otherOnly && item["categoryName"]?.toString() != "其他游戏") {
          continue;
        }
        final categoryId = item["id"]?.toString() ?? "";
        final categoryName = item["name"]?.toString() ?? "";
        if (categoryId.isEmpty || categoryName.isEmpty) {
          continue;
        }
        children.add(
          LiveSubCategory(
            id: categoryId,
            name: categoryName,
            parentId: id,
            pic: item["poster"]?.toString(),
          ),
        );
      }
      if (children.isNotEmpty) {
        categories.add(LiveCategory(id: id, name: name, children: children));
      }
    }

    addRoot("type2", "网游竞技", lists[1]);
    addRoot("type3", "单机热游", lists[2]);
    addRoot("type4", "手游休闲", lists[3]);
    addRoot("type5", "棋牌游戏", lists[4]);
    addRoot("type6", "娱乐", lists[5]);
    addRoot("type7", "综合", lists[6]);
    addRoot("type8", "文化", lists[7]);
    addRoot("type1", "其他游戏", lists[0], otherOnly: true);
    return categories;
  }

  Future<List<dynamic>> _fetchCategoryList(int type) async {
    try {
      final result = await HttpClient.instance.getJson(
        "https://live.kuaishou.com/live_api/category/data",
        queryParameters: {"type": type, "page": 1, "size": 100},
        header: _headers,
      );
      return _asList(_asMap(result)["data"]?["list"]);
    } catch (_) {
      return [];
    }
  }

  @override
  Future<LiveCategoryResult> getCategoryRooms(
    LiveSubCategory category, {
    int page = 1,
  }) async {
    final isNonGame = _nonGameRoots.containsKey(category.parentId);
    final url = isNonGame
        ? "https://live.kuaishou.com/live_api/non-gameboard/list"
        : "https://live.kuaishou.com/live_api/gameboard/list";
    final result = await HttpClient.instance.getJson(
      url,
      queryParameters: {
        "filterType": 0,
        "pageSize": 20,
        "gameId": category.id,
        "page": page,
      },
      header: _headers,
    );
    final list = _asList(_asMap(result)["data"]?["list"]);
    final items = <LiveRoomItem>[];
    for (final raw in list) {
      final item = _toRoomItem(raw);
      if (item != null) {
        items.add(item);
      }
    }
    return LiveCategoryResult(hasMore: list.length >= 20, items: items);
  }

  Future<List<dynamic>> _fetchHomeGroups() async {
    final result = await HttpClient.instance.getJson(
      "https://live.kuaishou.com/live_api/home/list",
      header: _headers,
    );
    return _asList(_asMap(result)["data"]?["list"]);
  }

  /// 首页分组结构偶尔会从 map 变成双层 list（gameLiveInfo/liveInfo 被
  /// 拍平），固定层级解析会得到空列表。这里按“带 id、author、playUrls 的
  /// map 就是直播间”递归收集，兼容两种返回结构。
  List<Map> _homeItems(List<dynamic> groups) {
    final result = <Map>[];
    final seen = <String>{};
    void visit(dynamic value) {
      if (value is List) {
        for (final child in value) {
          visit(child);
        }
        return;
      }
      final map = _asMap(value);
      if (map.isEmpty) {
        return;
      }
      if (map["id"] != null &&
          map["author"] is Map &&
          map.containsKey("playUrls")) {
        final id = map["id"].toString();
        if (id.isNotEmpty && seen.add(id)) {
          result.add(map);
        }
        return;
      }
      for (final child in map.values) {
        visit(child);
      }
    }

    visit(groups);
    return result;
  }

  void _indexHomeGroups(List<dynamic> groups) {
    final index = <String, Map>{};
    for (final item in _homeItems(groups)) {
      final streamId = item["id"]?.toString() ?? "";
      final authorId = _authorIdOf(item);
      if (streamId.isNotEmpty) {
        index[streamId] = item;
      }
      if (authorId.isNotEmpty) {
        index[authorId] = item;
      }
      _cacheRoom(item);
    }
    _homeLiveIndex = index;
    _homeLiveIndexAt = DateTime.now();
  }

  Future<Map<String, Map>> _getHomeLiveIndex() async {
    final fetchedAt = _homeLiveIndexAt;
    if (fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < const Duration(seconds: 20)) {
      return _homeLiveIndex;
    }
    final existing = _homeLiveIndexFuture;
    if (existing != null) {
      return existing;
    }
    final future = _refreshHomeLiveIndex();
    _homeLiveIndexFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_homeLiveIndexFuture, future)) {
        _homeLiveIndexFuture = null;
      }
    }
  }

  Future<Map<String, Map>> _refreshHomeLiveIndex() async {
    try {
      _indexHomeGroups(await _fetchHomeGroups());
    } catch (_) {}
    return _homeLiveIndex;
  }

  @override
  Future<LiveCategoryResult> getRecommendRooms({int page = 1}) async {
    if (page > 1) {
      return LiveCategoryResult(hasMore: false, items: []);
    }
    final groups = await _fetchHomeGroups();
    _indexHomeGroups(groups);
    final items = <LiveRoomItem>[];
    final seen = <String>{};
    for (final raw in _homeItems(groups)) {
      final item = _toRoomItem(raw);
      if (item != null && seen.add(item.roomId)) {
        items.add(item);
      }
    }
    return LiveCategoryResult(hasMore: false, items: items);
  }

  @override
  Future<LiveSearchRoomResult> searchRooms(
    String keyword, {
    int page = 1,
  }) async {
    final items = <LiveRoomItem>[];
    final seen = <String>{};

    void addRoom(dynamic raw) {
      final item = _toRoomItem(raw);
      if (item != null && seen.add(item.roomId)) {
        items.add(item);
      }
    }

    final streams = await _searchLiveStream(keyword, page);
    for (final raw in streams) {
      addRoom(raw);
    }
    if (items.isNotEmpty) {
      return LiveSearchRoomResult(hasMore: streams.length >= 20, items: items);
    }

    // liveStream 接口经常返回 result=10。overview 即使不返回直播间，
    // 也会返回匹配的游戏分类，可据此进入该分类的房间列表。
    final overview = await _searchOverview(keyword, page);
    for (final raw in _overviewGroup(overview, "liveStreams")) {
      addRoom(raw);
    }

    final authors = <dynamic>[
      ..._overviewGroup(overview, "authors"),
      ...await _searchAuthors(keyword, page),
    ];
    final seenAuthors = <String>{};
    for (final raw in authors) {
      final author = _asMap(raw);
      final authorId = author["id"]?.toString() ?? "";
      if (authorId.isEmpty ||
          !seenAuthors.add(authorId) ||
          author["living"] != true) {
        continue;
      }
      _anchorCache[authorId] = author;
      final cachedRoom = _authorRoomCache[authorId];
      if (cachedRoom != null) {
        addRoom(cachedRoom);
        continue;
      }
      if (seen.add(authorId)) {
        items.add(
          LiveRoomItem(
            roomId: authorId,
            title: author["description"]?.toString() ?? "",
            cover: author["avatar"]?.toString() ?? "",
            userName: author["name"]?.toString() ?? "",
            online: _parseCount(author["counts"]?["fan"]),
          ),
        );
      }
    }
    if (items.isNotEmpty) {
      return LiveSearchRoomResult(hasMore: authors.length >= 20, items: items);
    }

    final categories = _overviewGroup(overview, "categories");
    if (categories.isNotEmpty) {
      final category = _asMap(categories.first);
      final categoryId = category["categoryId"]?.toString() ?? "";
      if (categoryId.isNotEmpty) {
        final categoryName = category["category"]?.toString() ?? "";
        final categoryRooms = await _searchCategoryRooms(
          categoryId,
          page,
          isNonGame: _nonGameRoots.containsValue(categoryName),
        );
        for (final raw in categoryRooms) {
          addRoom(raw);
        }
        if (items.isNotEmpty) {
          return LiveSearchRoomResult(
            hasMore: categoryRooms.length >= 20,
            items: items,
          );
        }
      }
    }
    return LiveSearchRoomResult(hasMore: false, items: items);
  }

  @override
  Future<LiveSearchAnchorResult> searchAnchors(
    String keyword, {
    int page = 1,
  }) async {
    final authors = await _searchAuthors(keyword, page);
    final items = <LiveAnchorItem>[];
    for (final raw in authors) {
      final author = _asMap(raw);
      final authorId = author["id"]?.toString() ?? "";
      if (authorId.isEmpty) {
        continue;
      }
      _anchorCache[authorId] = author;
      items.add(
        LiveAnchorItem(
          roomId: authorId,
          avatar: author["avatar"]?.toString() ?? "",
          userName: author["name"]?.toString() ?? "",
          liveStatus: author["living"] == true,
        ),
      );
    }
    return LiveSearchAnchorResult(hasMore: authors.length >= 20, items: items);
  }

  Future<Map> _searchOverview(String keyword, int page) async {
    try {
      final result = await HttpClient.instance.getJson(
        "https://live.kuaishou.com/live_api/search/overview",
        queryParameters: {"keyword": keyword, "page": page},
        header: _headers,
      );
      final data = _asMap(_asMap(result)["data"]);
      if (data["result"] == 1) {
        return data;
      }
    } catch (_) {}
    return const {};
  }

  List<dynamic> _overviewGroup(Map overview, String type) {
    for (final raw in _asList(overview["list"])) {
      final group = _asMap(raw);
      if (group["type"] == type) {
        return _asList(group["list"]);
      }
    }
    return const [];
  }

  Future<List<dynamic>> _searchCategoryRooms(
    String categoryId,
    int page, {
    required bool isNonGame,
  }) async {
    try {
      final url = isNonGame
          ? "https://live.kuaishou.com/live_api/non-gameboard/list"
          : "https://live.kuaishou.com/live_api/gameboard/list";
      final result = await HttpClient.instance.getJson(
        url,
        queryParameters: {
          "filterType": 0,
          "pageSize": 20,
          "gameId": categoryId,
          "page": page,
        },
        header: _headers,
      );
      return _asList(_asMap(result)["data"]?["list"]);
    } catch (_) {
      return const [];
    }
  }

  Future<List<dynamic>> _searchLiveStream(String keyword, int page) async {
    try {
      final result = await HttpClient.instance.getJson(
        "https://live.kuaishou.com/live_api/search/liveStream",
        queryParameters: {"keyword": keyword, "page": page},
        header: _headers,
      );
      final data = _asMap(result)["data"];
      if (_asMap(data)["result"] == 1) {
        return _asList(_asMap(data)["list"]);
      }
    } catch (_) {}
    return [];
  }

  Future<List<dynamic>> _searchAuthors(String keyword, int page) async {
    try {
      final result = await HttpClient.instance.getJson(
        "https://live.kuaishou.com/live_api/search/author",
        queryParameters: {"keyword": keyword, "page": page},
        header: _headers,
      );
      return _asList(_asMap(result)["data"]?["list"]);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<LiveRoomDetail> getRoomDetail({required String roomId}) async {
    final cached =
        _roomCache[roomId] ??
        _streamRoomCache[roomId] ??
        _authorRoomCache[roomId];
    if (cached != null) {
      final authorId = _authorIdOf(cached);
      return _detailFromItem(cached, authorId.isNotEmpty ? authorId : roomId);
    }
    final anchor = _anchorCache[roomId];
    final liveDetail = await _fetchLiveDetail(
      roomId,
    ).timeout(const Duration(seconds: 6), onTimeout: () => null);
    if (liveDetail != null) {
      return liveDetail;
    }
    final author = anchor ?? {};
    return LiveRoomDetail(
      roomId: roomId,
      title: author["description"]?.toString() ?? "主播未开播",
      cover: "",
      userName: author["name"]?.toString() ?? "未知主播",
      userAvatar: author["avatar"]?.toString() ?? "",
      online: 0,
      status: false,
      url: "https://live.kuaishou.com/u/$roomId",
      introduction: author["description"]?.toString(),
      data: {"authorId": roomId, "playUrls": const [], "author": author},
    );
  }

  LiveRoomDetail _detailFromItem(Map raw, String roomId) {
    final author = _asMap(raw["author"]);
    final game = _asMap(raw["gameInfo"]);
    final playUrls = raw["playUrls"];
    final reps = _representations(playUrls);
    var title = raw["caption"]?.toString() ?? "";
    if (title.isEmpty) {
      title = game["name"]?.toString() ?? "";
    }
    if (title.isEmpty) {
      title = author["name"]?.toString() ?? "快手直播";
    }
    final authorId = _authorIdOf(raw);
    final canonicalId = authorId.isNotEmpty ? authorId : roomId;
    return LiveRoomDetail(
      roomId: canonicalId,
      title: title,
      cover: raw["poster"]?.toString() ?? "",
      userName: author["name"]?.toString() ?? "",
      userAvatar: author["avatar"]?.toString() ?? "",
      online: _asInt(raw["watchingCount"]),
      status: reps.isNotEmpty,
      url: "https://live.kuaishou.com/u/$canonicalId",
      introduction: author["description"]?.toString(),
      data: {
        "streamId": raw["id"]?.toString() ?? roomId,
        "authorId": canonicalId,
        "playUrls": playUrls,
        "author": author,
        "gameInfo": game,
      },
    );
  }

  Future<bool?> _fetchLiveStatus(String authorId) async {
    try {
      final result = await HttpClient.instance.postJson(
        "https://live.kuaishou.com/live_api/liveroom/status",
        data: {"authorId": authorId},
        header: _headers,
        formUrlEncoded: true,
      );
      final data = _asMap(_asMap(result)["data"]);
      if (data.isEmpty) {
        return null;
      }
      for (final key in ["living", "isLiving"]) {
        final value = data[key];
        if (value is bool) {
          return value;
        }
        if (value is num) {
          return value == 1;
        }
      }
      final stream = _asMap(data["liveStream"]);
      if (_representations(stream["playUrls"]).isNotEmpty) {
        return true;
      }
      final author = _asMap(data["author"]);
      final living = author["living"];
      if (living is bool) {
        return living;
      }
    } catch (_) {}
    return null;
  }

  Future<LiveRoomDetail?> _fetchLiveDetail(String roomId) async {
    try {
      final result = await HttpClient.instance.getJson(
        "https://live.kuaishou.com/live_api/liveroom/livedetail",
        queryParameters: {"authorId": roomId},
        header: _headers,
      );
      final data = _asMap(result)["data"];
      if (data is! Map) {
        return null;
      }
      final stream = _asMap(data["liveStream"]);
      final playUrls = stream["playUrls"];
      final reps = _representations(playUrls);
      final url = stream["url"]?.toString() ?? "";
      if (reps.isEmpty && (url.isEmpty || url.contains("undefined"))) {
        return null;
      }
      final author = _asMap(data["author"]);
      final authorId = _authorIdOf(data);
      final canonicalId = authorId.isNotEmpty ? authorId : roomId;
      return LiveRoomDetail(
        roomId: canonicalId,
        title: author["description"]?.toString() ?? "快手直播",
        cover: "",
        userName: author["name"]?.toString() ?? "未知主播",
        userAvatar: author["avatar"]?.toString() ?? "",
        online: 0,
        status: true,
        url: "https://live.kuaishou.com/u/$canonicalId",
        introduction: author["description"]?.toString(),
        data: {
          "streamId": stream["id"]?.toString() ?? roomId,
          "authorId": canonicalId,
          "playUrls": playUrls,
          "url": url,
          "author": author,
        },
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<LivePlayQuality>> getPlayQualites({
    required LiveRoomDetail detail,
  }) async {
    final data = _asMap(detail.data);
    final reps = _representations(data["playUrls"]);
    final grouped = <String, _KsPlayData>{};
    final levels = <String, int>{};
    for (final rep in reps) {
      final url = rep["url"]?.toString() ?? "";
      if (url.isEmpty) {
        continue;
      }
      final label =
          rep["shortName"]?.toString() ??
          rep["name"]?.toString() ??
          "清晰度${rep["level"] ?? ""}";
      grouped.putIfAbsent(label, () => _KsPlayData([])).urls.add(url);
      final level = _asInt(rep["level"]);
      if (level > (levels[label] ?? 0)) {
        levels[label] = level;
      }
    }
    final qualities = <LivePlayQuality>[];
    for (final entry in grouped.entries) {
      qualities.add(
        LivePlayQuality(
          quality: entry.key,
          data: entry.value,
          sort: levels[entry.key] ?? 0,
        ),
      );
    }
    qualities.sort((a, b) => b.sort.compareTo(a.sort));
    final fallback = data["url"]?.toString() ?? "";
    if (qualities.isEmpty &&
        fallback.isNotEmpty &&
        !fallback.contains("undefined")) {
      qualities.add(
        LivePlayQuality(quality: "默认", data: _KsPlayData([fallback])),
      );
    }
    return qualities;
  }

  @override
  Future<LivePlayUrl> getPlayUrls({
    required LiveRoomDetail detail,
    required LivePlayQuality quality,
  }) async {
    final data = quality.data;
    if (data is _KsPlayData) {
      return LivePlayUrl(urls: data.urls, headers: _headers);
    }
    return LivePlayUrl(urls: const [], headers: _headers);
  }

  @override
  Future<bool> getLiveStatus({required String roomId}) async {
    final cached =
        _roomCache[roomId] ??
        _streamRoomCache[roomId] ??
        _authorRoomCache[roomId];
    final authorId = cached == null ? roomId : _authorIdOf(cached);
    // livedetail 匿名请求经常返回 result=2；优先用首页正在直播列表按
    // 主播 id/直播流 id 兜底，避免关注页把正在直播的主播误判为未开播。
    final index = await _getHomeLiveIndex().timeout(
      const Duration(seconds: 6),
      onTimeout: () => _homeLiveIndex,
    );
    final hit = index[authorId] ?? index[roomId];
    if (hit != null && _representations(hit["playUrls"]).isNotEmpty) {
      _cacheRoom(hit);
      return true;
    }
    // status 接口偶尔可用；放在最后，避免它超时拖慢整个关注列表刷新。
    final status = await _fetchLiveStatus(
      authorId.isEmpty ? roomId : authorId,
    ).timeout(const Duration(seconds: 6), onTimeout: () => null);
    if (status == true) {
      return true;
    }
    return false;
  }

  LiveRoomItem? _toRoomItem(dynamic raw) {
    final item = _asMap(raw);
    final streamId = item["id"]?.toString() ?? "";
    if (streamId.isEmpty) {
      return null;
    }
    final author = _asMap(item["author"]);
    final game = _asMap(item["gameInfo"]);
    var title = item["caption"]?.toString() ?? "";
    if (title.isEmpty) {
      title = game["name"]?.toString() ?? "";
    }
    if (title.isEmpty) {
      title = author["name"]?.toString() ?? "快手直播";
    }
    _cacheRoom(item);
    final authorId = _authorIdOf(item);
    final roomId = authorId.isNotEmpty ? authorId : streamId;
    return LiveRoomItem(
      roomId: roomId,
      title: title,
      cover: item["poster"]?.toString() ?? "",
      userName: author["name"]?.toString() ?? "",
      online: _asInt(item["watchingCount"]),
    );
  }

  String _authorIdOf(Map raw) {
    final author = _asMap(raw["author"]);
    return author["id"]?.toString() ?? "";
  }

  void _cacheRoom(Map item) {
    final streamId = item["id"]?.toString() ?? "";
    final authorId = _authorIdOf(item);
    final canonicalId = authorId.isNotEmpty ? authorId : streamId;
    if (canonicalId.isEmpty) {
      return;
    }
    _roomCache[canonicalId] = item;
    if (streamId.isNotEmpty) {
      _streamRoomCache[streamId] = item;
    }
    if (authorId.isNotEmpty) {
      _authorRoomCache[authorId] = item;
    }
  }

  List<Map> _representations(dynamic playUrls) {
    final result = <Map>[];
    void visit(dynamic value) {
      if (value is List) {
        for (final child in value) {
          visit(child);
        }
        return;
      }
      final map = _asMap(value);
      if (map.isEmpty) {
        return;
      }
      final adaptation = map["adaptationSet"];
      if (adaptation is Map) {
        for (final rep in _asList(adaptation["representation"])) {
          final item = _asMap(rep);
          if (item["url"]?.toString().isNotEmpty == true) {
            result.add(item);
          }
        }
        return;
      }
      if (map["url"]?.toString().isNotEmpty == true) {
        result.add(map);
        return;
      }
      for (final child in map.values) {
        visit(child);
      }
    }

    visit(playUrls);
    final seen = <String>{};
    final unique = <Map>[];
    for (final item in result) {
      final url = item["url"]?.toString() ?? "";
      if (seen.add(url)) {
        unique.add(item);
      }
    }
    return unique;
  }

  Map _asMap(dynamic value) {
    if (value is Map) {
      return value;
    }
    return const {};
  }

  List<dynamic> _asList(dynamic value) {
    if (value is List) {
      return value;
    }
    return const [];
  }

  int _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? "") ?? 0;
  }

  @override
  Future<List<LiveSuperChatMessage>> getSuperChatMessage({
    required String roomId,
  }) async {
    return [];
  }

  int _parseCount(dynamic value) {
    final text = value?.toString() ?? "";
    if (text.isEmpty) {
      return 0;
    }
    if (text.endsWith("w") || text.endsWith("W")) {
      final number = double.tryParse(text.substring(0, text.length - 1)) ?? 0;
      return (number * 10000).toInt();
    }
    return _asInt(text);
  }
}

class _KsPlayData {
  final List<String> urls;
  _KsPlayData(this.urls);
}
