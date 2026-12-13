import 'package:flutter/material.dart' hide Page;
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'api.dart';
import 'ui.dart';

class Shorts extends StatefulWidget {
  const Shorts({super.key});
  @override
  State<Shorts> createState() => _ShortsState();
}

class _ShortsState extends State<Shorts> {
  final items = <V>[];
  String? next = '';
  Object? error;
  bool busy = false;
  int current = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy || next == null) return;
    setState(() { busy = true; error = null; });
    try {
      final p = await list('search', {'q': '#shorts', 'type': 'video', 'videoDuration': 'short', 'videoEmbeddable': 'true', 'relevanceLanguage': isAr ? 'ar' : 'en'}, next!);
      items.addAll(p.items);
      next = p.next;
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(child: busy
          ? const CircularProgressIndicator()
          : Column(mainAxisSize: MainAxisSize.min, children: [Text('${error ?? t('لا يوجد محتوى', 'Nothing here')}'), FilledButton(onPressed: load, child: Text(t('إعادة المحاولة', 'Retry')))]));
    }
    return ColoredBox(
      color: Colors.black,
      child: PageView.builder(
        scrollDirection: Axis.vertical,
        itemCount: items.length,
        onPageChanged: (i) {
          setState(() => current = i);
          if (i >= items.length - 3) load();
        },
        itemBuilder: (_, i) {
          final v = items[i];
          return Column(children: [
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: i == current ? ShortPlayer(v, key: ValueKey(v.id)) : Image.network(v.thumb, fit: BoxFit.cover),
                ),
              ),
            ),
            ListTile(
              textColor: Colors.white,
              iconColor: Colors.white,
              title: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(v.by),
              onTap: () => go(context, ChannelScreen(V(v.channelId, v.by, channelId: v.channelId))),
              trailing: IconButton(icon: const Icon(Icons.thumb_up_outlined), onPressed: () async {
                try {
                  await call('videos/rate', {'id': v.id, 'rating': 'like'}, method: 'POST');
                  if (context.mounted) toast(context, t('أعجبني', 'Liked'));
                } catch (e) {
                  if (context.mounted) toast(context, e);
                }
              }),
            ),
          ]);
        },
      ),
    );
  }
}

class ShortPlayer extends StatefulWidget {
  final V v;
  const ShortPlayer(this.v, {super.key});
  @override
  State<ShortPlayer> createState() => _ShortPlayerState();
}

class _ShortPlayerState extends State<ShortPlayer> {
  late final c = YoutubePlayerController.fromVideoId(videoId: widget.v.id, autoPlay: true, params: const YoutubePlayerParams(enableCaption: true, origin: 'https://www.youtube-nocookie.com'));
  @override
  void dispose() {
    c.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => YoutubePlayer(controller: c, aspectRatio: 9 / 16);
}
