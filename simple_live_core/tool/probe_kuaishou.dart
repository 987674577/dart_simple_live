// ignore_for_file: prefer_interpolation_to_compose_strings

import 'package:simple_live_core/simple_live_core.dart';
import 'package:simple_live_core/src/common/http_client.dart';

Future<void> main() async {
  final site = KuaishouSite();
  final categories = await site.getCategores();
  print("CATEGORIES=" + categories.length.toString());
  for (final c in categories) {
    print(
      "  " +
          c.name +
          " (" +
          c.id +
          ") children=" +
          c.children.length.toString() +
          " first=" +
          (c.children.isEmpty ? "-" : c.children.first.name),
    );
  }

  final recommend = await site.getRecommendRooms();
  print(
    "RECOMMEND=" +
        recommend.items.length.toString() +
        " hasMore=" +
        recommend.hasMore.toString(),
  );
  if (recommend.items.isNotEmpty) {
    final r = recommend.items.first;
    print("  ROOM " + r.roomId + " " + r.userName + " " + r.title);
    final detail = await site.getRoomDetail(roomId: r.roomId);
    print(
      "  DETAIL status=" + detail.status.toString() + " title=" + detail.title,
    );
    final qualities = await site.getPlayQualites(detail: detail);
    print("  QUALITIES=" + qualities.map((e) => e.quality).join(","));
    if (qualities.isNotEmpty) {
      final urls = await site.getPlayUrls(
        detail: detail,
        quality: qualities.last,
      );
      print(
        "  URLS=" +
            urls.urls.length.toString() +
            " first=" +
            (urls.urls.isEmpty ? "-" : urls.urls.first.substring(0, 100)),
      );
      if (urls.urls.isNotEmpty) {
        final head = await HttpClient.instance.head(
          urls.urls.first,
          header: urls.headers,
        );
        print(
          "  HEAD=" +
              head.statusCode.toString() +
              " type=" +
              (head.headers.value("content-type") ?? "-"),
        );
      }
    }
  }

  if (categories.isNotEmpty) {
    final sub = categories.first.children.first;
    final rooms = await site.getCategoryRooms(sub);
    print(
      "CATEGORY " +
          sub.name +
          " ROOMS=" +
          rooms.items.length.toString() +
          " first=" +
          (rooms.items.isEmpty ? "-" : rooms.items.first.userName),
    );
    if (rooms.items.isNotEmpty) {
      final detail = await site.getRoomDetail(roomId: rooms.items.first.roomId);
      final qualities = await site.getPlayQualites(detail: detail);
      print(
        "  DETAIL status=" +
            detail.status.toString() +
            " qualities=" +
            qualities.length.toString(),
      );
    }
  }

  final anchors = await site.searchAnchors("王者荣耀");
  print(
    "ANCHORS=" +
        anchors.items.length.toString() +
        " live=" +
        anchors.items.where((e) => e.liveStatus).length.toString(),
  );
  for (final a in anchors.items.take(3)) {
    print(
      "  ANCHOR " +
          a.roomId +
          " " +
          a.userName +
          " live=" +
          a.liveStatus.toString(),
    );
  }
  final rooms = await site.searchRooms("王者荣耀");
  print("SEARCH_ROOMS=" + rooms.items.length.toString());
  for (final r in rooms.items.take(3)) {
    print("  SROOM " + r.roomId + " " + r.userName);
    final detail = await site.getRoomDetail(roomId: r.roomId);
    final qualities = await site.getPlayQualites(detail: detail);
    print(
      "    SDETAIL status=" +
          detail.status.toString() +
          " qualities=" +
          qualities.length.toString(),
    );
  }
}
