import 'dart:async';
import 'package:flutter/material.dart' hide Page;
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'api.dart';
import 'ui.dart';

class PlayerScreen extends StatefulWidget {
  final List<V> queue;
  final int start;
  const PlayerScreen(this.queue, this.start, {super.key});
  @override
  State<PlayerScreen> createState() => _PlayerState();
}

class _PlayerState extends State<PlayerScreen> {
  late int i = widget.start;
  V get v => widget.queue[i];
  late final YoutubePlayerController c;
  late final Timer timer;
  List? comments;
  String? commentError;
  String rating = 'none';

  @override
  void initState() {
    super.initState();
    c = YoutubePlayerController(params: const YoutubePlayerParams(showFullscreenButton: true, enableCaption: true, origin: 'https://www.youtube-nocookie.com'));
    play();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => save());
  }

  Future<void> save() async {
    final video = v;
    final pos = (await c.currentTime).toInt();
    if (pos > 0 && video.id == v.id) await remember(video..pos = pos);
  }

  Future<void> play() async {
    final old = history().where((e) => e.id == v.id);
    v.pos = old.isEmpty ? 0 : old.first.pos;
    await remember(v);
    c.loadVideoById(videoId: v.id, startSeconds: v.pos.toDouble());
    setState(() { comments = null; commentError = null; rating = 'none'; });
    final id = v.id;
    try {
      final r = await call('videos/getRating', {'id': id}, fresh: true);
      if (mounted && id == v.id) setState(() => rating = r['items'][0]['rating']);
    } catch (_) {}
    try {
      final r = await call('commentThreads', {'part': 'snippet', 'videoId': id, 'maxResults': '30', 'order': 'relevance', 'textFormat': 'plainText'});
      if (mounted && id == v.id) setState(() => comments = r['items']);
    } catch (e) {
      if (mounted && id == v.id) setState(() => commentError = '$e');
    }
  }

  Future<void> rate(String r) async {
    final value = rating == r ? 'none' : r;
    try {
      await call('videos/rate', {'id': v.id, 'rating': value}, method: 'POST');
      if (mounted) setState(() => rating = value);
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  Future<void> addToPlaylist() async {
    try {
      final lists = await list('playlists', {'mine': 'true', 'maxResults': '50'});
      if (!mounted) return;
      final p = await showModalBottomSheet<V>(context: context, builder: (x) => ListView(children: [
            if (lists.items.isEmpty) ListTile(title: Text(t('لا توجد قوائم تشغيل', 'No playlists'))),
            for (final p in lists.items) ListTile(title: Text(p.title), onTap: () => Navigator.pop(x, p)),
          ]));
      if (p == null) return;
      await call('playlistItems', {'part': 'snippet'}, method: 'POST', body: {'snippet': {'playlistId': p.id, 'resourceId': {'kind': 'youtube#video', 'videoId': v.id}}});
      if (mounted) toast(context, t('تم الحفظ', 'Saved'));
    } catch (e) {
      if (mounted) toast(context, e);
    }
  }

  void skip(int d) {
    save();
    i += d;
    play();
  }

  @override
  void dispose() {
    timer.cancel();
    c.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => YoutubePlayerScaffold(
        controller: c,
        builder: (context, player) => Scaffold(
          appBar: AppBar(),
          body: Column(children: [
            ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .55), child: player),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(12), children: [
                Text(v.title, style: Theme.of(context).textTheme.titleLarge),
                TextButton(onPressed: () => go(context, ChannelScreen(V(v.channelId, v.by, channelId: v.channelId))), child: Text(v.by)),
                Wrap(alignment: WrapAlignment.center, children: [
                  IconButton(onPressed: i > 0 ? () => skip(-1) : null, icon: const Icon(Icons.skip_previous)),
                  IconButton(onPressed: i < widget.queue.length - 1 ? () => skip(1) : null, icon: const Icon(Icons.skip_next)),
                  IconButton(onPressed: () => rate('like'), icon: Icon(rating == 'like' ? Icons.thumb_up : Icons.thumb_up_outlined)),
                  IconButton(onPressed: () => rate('dislike'), icon: Icon(rating == 'dislike' ? Icons.thumb_down : Icons.thumb_down_outlined)),
                  IconButton(onPressed: addToPlaylist, icon: const Icon(Icons.playlist_add)),
                  PopupMenuButton<double>(icon: const Icon(Icons.speed), onSelected: c.setPlaybackRate, itemBuilder: (_) => [for (final s in [0.5, 1.0, 1.25, 1.5, 2.0]) PopupMenuItem(value: s, child: Text('${s}x'))]),
                ]),
                if (v.desc.isNotEmpty) ExpansionTile(title: Text(t('الوصف', 'Description')), children: [SelectableText(v.desc)]),
                Text(t('التعليقات', 'Comments'), style: Theme.of(context).textTheme.titleMedium),
                if (commentError != null) Text(commentError!) else if (comments == null) const LinearProgressIndicator(),
                for (final m in comments ?? [])
                  ListTile(title: Text(m['snippet']['topLevelComment']['snippet']['authorDisplayName']), subtitle: Text(m['snippet']['topLevelComment']['snippet']['textDisplay'])),
              ]),
            ),
          ]),
        ),
      );
}
