import 'package:flutter/material.dart' hide Page;
import 'api.dart';
import 'player.dart';

void go(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void toast(BuildContext c, Object m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('$m')));

void open(BuildContext c, V v, [List<V> queue = const []]) {
  if (v.kind == 'channel') {
    go(c, ChannelScreen(v));
  } else if (v.kind == 'playlist') {
    go(c, Scaffold(appBar: AppBar(title: Text(v.title)), body: Paged(load: (p) => list('playlistItems', {'playlistId': v.id}, p))));
  } else {
    final q = queue.where((e) => e.kind == 'video').toList();
    go(c, PlayerScreen(q.isEmpty ? [v] : q, q.isEmpty ? 0 : q.indexWhere((e) => e.id == v.id)));
  }
}

class Tile extends StatelessWidget {
  final V v;
  final List<V> queue;
  final Widget? action;
  const Tile(this.v, {super.key, this.queue = const [], this.action});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => open(context, v, queue),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(fit: StackFit.expand, children: [
                ColoredBox(color: Theme.of(context).colorScheme.surfaceContainerHighest),
                Image.network(v.thumb, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.video_library, size: 48)),
                if (v.duration.isNotEmpty)
                  PositionedDirectional(end: 8, bottom: 8, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(6)), child: Text(v.duration, textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white, fontSize: 12)))),
              ]),
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: v.by.isEmpty ? null : CircleAvatar(child: Text(v.by.characters.first)),
            title: Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.25)),
            subtitle: Text('${v.by}${v.views.isEmpty ? '' : ' • ${v.views} ${t('مشاهدة', 'views')}'}', maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: action,
          ),
        ]),
      );
}

class Paged extends StatefulWidget {
  final Future<Page> Function(String token) load;
  final Widget? header;
  const Paged({super.key, required this.load, this.header});
  @override
  State<Paged> createState() => _PagedState();
}

class _PagedState extends State<Paged> {
  final items = <V>[];
  String? next = '';
  Object? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    more();
  }

  Future<void> more() async {
    if (busy || next == null) return;
    setState(() { busy = true; error = null; });
    try {
      final p = await widget.load(next!);
      items.addAll(p.items);
      next = p.next;
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: () async {
          if (busy) return;
          items.clear();
          next = '';
          await more();
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400 && error == null) more();
            return false;
          },
          child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
            if (widget.header != null) SliverToBoxAdapter(child: widget.header),
            SliverPadding(
              padding: const EdgeInsets.all(8),
              sliver: SliverLayoutBuilder(builder: (_, box) {
                final n = (box.crossAxisExtent / 360).ceil();
                final w = (box.crossAxisExtent - (n - 1) * 8) / n;
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: n, mainAxisSpacing: 8, crossAxisSpacing: 8, mainAxisExtent: w * 9 / 16 + 100),
                  itemCount: items.length,
                  itemBuilder: (_, i) => Tile(items[i], queue: items),
                );
              }),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: busy
                      ? const CircularProgressIndicator()
                      : error != null
                          ? Column(children: [Text('$error', textAlign: TextAlign.center), FilledButton(onPressed: more, child: Text(t('إعادة المحاولة', 'Retry')))])
                          : items.isEmpty
                              ? Text(t('لا يوجد محتوى', 'Nothing here'))
                              : next != null ? TextButton(onPressed: more, child: Text(t('المزيد', 'More'))) : null,
                ),
              ),
            ),
          ]),
        ),
      );
}

class ChannelScreen extends StatelessWidget {
  final V c;
  const ChannelScreen(this.c, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(c.title.isEmpty ? c.by : c.title)),
        body: Paged(
          header: ListTile(leading: CircleAvatar(backgroundImage: c.kind == 'channel' ? NetworkImage(c.thumb) : null), title: Text(c.desc, maxLines: 3, overflow: TextOverflow.ellipsis)),
          load: (p) => list('search', {'channelId': c.channelId, 'order': 'date', 'type': 'video'}, p),
        ),
      );
}
