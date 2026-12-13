import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences prefs;
final settings = ValueNotifier(0);
final auth = GoogleSignIn(scopes: ['https://www.googleapis.com/auth/youtube.force-ssl']);
bool get isAr => (prefs.getString('lang') ?? 'ar') == 'ar';
String t(String ar, String en) => isAr ? ar : en;

class V {
  final String id, kind, title, by, channelId, thumb, desc, duration, views;
  int pos;
  V(this.id, this.title, {this.kind = 'video', this.by = '', this.channelId = '', this.thumb = '', this.desc = '', this.duration = '', this.views = '', this.pos = 0});
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'by': by, 'channelId': channelId, 'thumb': thumb, 'desc': desc, 'duration': duration, 'views': views, 'pos': pos};
  factory V.local(Map j) => V(j['id'], j['title'], by: j['by'], channelId: j['channelId'], thumb: j['thumb'], desc: j['desc'], duration: j['duration'], views: j['views'], pos: j['pos']);
  factory V.api(Map j) {
    final s = j['snippet'] ?? {}, rid = s['resourceId'], raw = j['id'];
    var id = '', kind = 'video';
    if (raw is Map) {
      kind = (raw['kind'] as String).split('#').last;
      id = raw['${kind}Id'] ?? '';
    } else if (rid != null) {
      kind = (rid['kind'] as String).split('#').last;
      id = rid['${kind}Id'] ?? '';
    } else {
      id = raw ?? '';
      kind = (j['kind'] as String? ?? '#video').split('#').last;
    }
    final th = s['thumbnails'] ?? {};
    final d = RegExp(r'P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?').firstMatch(j['contentDetails']?['duration'] ?? '');
    var dur = '';
    if (d != null) {
      int n(int i) => int.parse(d[i] ?? '0');
      final h = n(1) * 24 + n(2);
      dur = '${h > 0 ? '$h:' : ''}${h > 0 ? '${n(3)}'.padLeft(2, '0') : n(3)}:${'${n(4)}'.padLeft(2, '0')}';
    }
    final vc = int.tryParse(j['statistics']?['viewCount'] ?? '');
    return V(id, s['title'] ?? '', kind: kind,
        by: s['videoOwnerChannelTitle'] ?? (rid != null && kind == 'channel' ? '' : s['channelTitle'] ?? ''),
        channelId: kind == 'channel' ? id : s['videoOwnerChannelId'] ?? s['channelId'] ?? '',
        thumb: (th['high'] ?? th['medium'] ?? th['default'])?['url'] ?? '',
        desc: s['description'] ?? '', duration: dur,
        views: vc == null ? '' : vc >= 1000000 ? '${(vc / 1e6).toStringAsFixed(1)}M' : vc >= 1000 ? '${(vc / 1e3).toStringAsFixed(1)}K' : '$vc');
  }
}

class Page {
  final List<V> items;
  final String? next;
  Page(this.items, [this.next]);
}

final _cache = <String, (DateTime, Map)>{};

Future<Map> call(String path, Map<String, String> q, {String method = 'GET', Object? body, bool fresh = false}) async {
  final uri = Uri.https('www.googleapis.com', '/youtube/v3/$path', q);
  final key = '${auth.currentUser?.id}$uri';
  final hit = _cache[key];
  if (method == 'GET' && !fresh && hit != null && DateTime.now().difference(hit.$1).inMinutes < 10) return hit.$2;
  try {
    final user = auth.currentUser;
    if (user == null) throw t('سجّل الدخول أولاً', 'Sign in first');
    final req = http.Request(method, uri)..headers.addAll(await user.authHeaders);
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    var res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 20)));
    if (res.statusCode == 401) {
      await user.clearAuthCache();
      req.headers.addAll(await user.authHeaders);
    }
    if (res.statusCode == 401) throw t('انتهت الجلسة، أعد المحاولة', 'Session expired, retry');
    final Map data = res.body.isEmpty ? {} : jsonDecode(res.body);
    if (res.statusCode >= 300) {
      final m = '${data['error']?['message']}';
      throw res.body.contains('quotaExceeded') ? t('انتهت حصة YouTube API اليومية', 'Daily YouTube API quota exceeded') : m;
    }
    if (method == 'GET') {
      _cache[key] = (DateTime.now(), data);
    } else {
      _cache.clear();
    }
    return data;
  } on SocketException {
    throw t('لا يوجد اتصال بالإنترنت', 'No internet connection');
  } on TimeoutException {
    throw t('انتهت مهلة الاتصال', 'Connection timed out');
  }
}

/// Lists a resource, adding duration and views to videos.
Future<Page> list(String path, Map<String, String> q, [String token = '']) async {
  final d = await call(path, {'part': 'snippet', 'maxResults': '20', ...q, if (token.isNotEmpty) 'pageToken': token});
  var items = [for (final j in d['items'] ?? []) V.api(j)];
  final ids = items.where((v) => v.kind == 'video').map((v) => v.id).join(',');
  if (path != 'videos' && ids.isNotEmpty) {
    final full = await call('videos', {'part': 'snippet,contentDetails,statistics', 'id': ids});
    final map = {for (final j in full['items']) j['id']: V.api(j)};
    items = [for (final v in items) if (v.kind != 'video') v else if (map[v.id] != null) map[v.id]!];
  }
  return Page(items, d['nextPageToken']);
}

Future<Map> myChannel() async => (await call('channels', {'part': 'snippet,contentDetails,statistics', 'mine': 'true'}))['items']?.first ?? (throw t('لا توجد قناة لهذا الحساب', 'This account has no channel'));

List<V> history() => [for (final s in prefs.getStringList('history') ?? []) V.local(jsonDecode(s))];
Future<void> saveHistory(List<V> l) => prefs.setStringList('history', [for (final v in l.take(200)) jsonEncode(v)]);
Future<void> remember(V v) => saveHistory([v, ...history().where((e) => e.id != v.id)]);
