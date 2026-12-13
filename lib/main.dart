import 'package:flutter/material.dart' hide Page;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'shorts.dart';
import 'update.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  runApp(ValueListenableBuilder(
    valueListenable: settings,
    builder: (_, __, ___) => MaterialApp(
      key: ValueKey(isAr),
      title: 'NovaTube',
      debugShowCheckedModeBanner: false,
      locale: Locale(isAr ? 'ar' : 'en'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF6C4CF5)),
      darkTheme: ThemeData(colorSchemeSeed: const Color(0xFF6C4CF5), brightness: Brightness.dark),
      themeMode: ThemeMode.values[prefs.getInt('theme') ?? 0],
      home: const Root(),
    ),
  ));
}

class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  bool loading = true;
  int tab = 0;
  @override
  void initState() {
    super.initState();
    auth.onCurrentUserChanged.listen((_) { if (mounted) setState(() {}); });
    sign(() => auth.signInSilently());
    WidgetsBinding.instance.addPostFrameCallback((_) => checkUpdate(context));
  }

  Future<void> sign(Future Function() f) async {
    setState(() => loading = true);
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, '${t('تعذر تسجيل الدخول', 'Sign-in failed')}: $e');
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (auth.currentUser == null) {
      return Scaffold(body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.auto_awesome, size: 72),
        const Text('NovaTube', style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
        const SizedBox(height: 24),
        FilledButton.icon(onPressed: () => sign(() => auth.signIn()), icon: const Icon(Icons.login), label: Text(t('الدخول بحساب Google', 'Sign in with Google'))),
      ])));
    }
    final names = [t('الرئيسية', 'Home'), 'Shorts', t('الاشتراكات', 'Subscriptions'), t('المكتبة', 'Library'), t('البحث', 'Search')];
    const icons = [Icons.home, Icons.bolt, Icons.subscriptions, Icons.video_library, Icons.search];
    final wide = MediaQuery.sizeOf(context).width >= 800;
    final body = [
      const Home(),
      const Shorts(),
      const Subs(),
      const Library(),
      const Search(),
    ][tab];
    return Scaffold(
      appBar: AppBar(title: Text(names[tab]), actions: [
        IconButton(onPressed: () => go(context, const Settings()), icon: CircleAvatar(backgroundImage: auth.currentUser!.photoUrl == null ? null : NetworkImage(auth.currentUser!.photoUrl!), child: auth.currentUser!.photoUrl == null ? const Icon(Icons.person) : null)),
      ]),
      body: !wide ? body : Row(children: [
        NavigationRail(extended: true, selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i), destinations: [for (var i = 0; i < 5; i++) NavigationRailDestination(icon: Icon(icons[i]), label: Text(names[i]))]),
        Expanded(child: body),
      ]),
      bottomNavigationBar: wide ? null : NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i), destinations: [for (var i = 0; i < 5; i++) NavigationDestination(icon: Icon(icons[i]), label: names[i])]),
    );
  }
}

Widget chips(List<(String, String)> items, String selected, void Function(String) pick) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(children: [for (final (id, name) in items) Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: Text(name), selected: id == selected, onSelected: (_) => pick(id)))]),
    );

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String cat = '0';
  final channels = list('subscriptions', {'mine': 'true', 'order': 'relevance'});
  @override
  Widget build(BuildContext context) {
    final recent = history().take(10).toList();
    return Paged(
      key: ValueKey(cat),
      header: Column(children: [
        chips([('0', t('الرائج', 'Trending')), ('10', t('موسيقى', 'Music')), ('20', t('ألعاب', 'Gaming')), ('17', t('رياضة', 'Sports')), ('25', t('أخبار', 'News')), ('28', t('تقنية', 'Tech'))], cat, (v) => setState(() => cat = v)),
        FutureBuilder(future: channels, builder: (_, s) => SizedBox(height: s.hasData ? 90 : 0, child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final ch in s.data?.items ?? <V>[])
            InkWell(onTap: () => open(context, ch), child: SizedBox(width: 80, child: Column(children: [CircleAvatar(radius: 28, backgroundImage: NetworkImage(ch.thumb)), Text(ch.title, maxLines: 1, overflow: TextOverflow.ellipsis)]))),
        ]))),
        if (recent.isNotEmpty) SizedBox(height: 230, child: ListView(scrollDirection: Axis.horizontal, children: [for (final v in recent) SizedBox(width: 240, child: Tile(v))])),
      ]),
      load: (p) => list('videos', {'part': 'snippet,contentDetails,statistics', 'chart': 'mostPopular', 'videoCategoryId': cat, 'regionCode': WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? 'US'}, p),
    );
  }
}

class Subs extends StatefulWidget {
  const Subs({super.key});
  @override
  State<Subs> createState() => _SubsState();
}

class _SubsState extends State<Subs> {
  String sel = '';
  final channels = list('subscriptions', {'mine': 'true', 'maxResults': '50', 'order': 'alphabetical'});
  Future<Page> latest(String token) async {
    if (sel.isNotEmpty) return list('playlistItems', {'playlistId': 'UU${sel.substring(2)}'}, token);
    final subs = (await list('subscriptions', {'mine': 'true', 'order': 'unread', 'maxResults': '15'})).items;
    final results = await Future.wait(subs.map((s) async {
      try {
        final d = await call('playlistItems', {'part': 'snippet', 'playlistId': 'UU${s.id.substring(2)}', 'maxResults': '3'});
        return d['items'] as List;
      } catch (_) {
        return [];
      }
    }));
    final all = results.expand((e) => e).toList()..sort((a, b) => '${b['snippet']['publishedAt']}'.compareTo('${a['snippet']['publishedAt']}'));
    return Page([for (final j in all) V.api(j)]);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: channels,
        builder: (_, s) => Column(children: [
          chips([('', t('الكل', 'All')), for (final c in s.data?.items ?? <V>[]) (c.id, c.title)], sel, (v) => setState(() => sel = v)),
          TextButton(onPressed: () => go(context, Scaffold(appBar: AppBar(), body: Paged(load: (p) => list('subscriptions', {'mine': 'true'}, p)))), child: Text(t('كل القنوات', 'All channels'))),
          Expanded(child: Paged(key: ValueKey(sel), load: latest)),
        ]),
      );
}

class Library extends StatelessWidget {
  const Library({super.key});
  @override
  Widget build(BuildContext context) {
    Widget item(IconData i, String name, Widget Function() page) => Card(child: ListTile(leading: Icon(i), title: Text(name), onTap: () => go(context, page())));
    Widget paged(String name, Future<Page> Function(String) load) => Scaffold(appBar: AppBar(title: Text(name)), body: Paged(load: load));
    return ListView(padding: const EdgeInsets.all(12), children: [
      item(Icons.history, t('سجل المشاهدة', 'History'), () => const History()),
      item(Icons.playlist_play, t('قوائم التشغيل', 'Playlists'), () => paged(t('قوائم التشغيل', 'Playlists'), (p) => list('playlists', {'mine': 'true'}, p))),
      item(Icons.thumb_up, t('أعجبني', 'Liked videos'), () => paged(t('أعجبني', 'Liked videos'), (p) => list('videos', {'part': 'snippet,contentDetails,statistics', 'myRating': 'like'}, p))),
      item(Icons.upload, t('فيديوهاتي', 'My videos'), () => paged(t('فيديوهاتي', 'My videos'), (p) async => list('playlistItems', {'playlistId': (await myChannel())['contentDetails']['relatedPlaylists']['uploads']}, p))),
    ]);
  }
}

class History extends StatefulWidget {
  const History({super.key});
  @override
  State<History> createState() => _HistoryState();
}

class _HistoryState extends State<History> {
  String q = '';
  Future<void> update(List<V> l) async {
    await saveHistory(l);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final all = history();
    final shown = all.where((v) => '${v.title} ${v.by}'.toLowerCase().contains(q.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: TextField(onChanged: (v) => setState(() => q = v), decoration: InputDecoration(hintText: t('ابحث في السجل المحلي', 'Search local history'))), actions: [IconButton(onPressed: () => update([]), icon: const Icon(Icons.delete_sweep))]),
      body: ListView(children: [
        for (final v in shown)
          ListTile(
            leading: Image.network(v.thumb, width: 90, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.movie)),
            title: Text(v.title, maxLines: 2),
            subtitle: Text('${v.by} • ${v.pos ~/ 60}:${'${v.pos % 60}'.padLeft(2, '0')}'),
            onTap: () => open(context, v),
            trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => update(all.where((e) => e.id != v.id).toList())),
          ),
      ]),
    );
  }
}

class Search extends StatefulWidget {
  const Search({super.key});
  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  String q = '', type = 'video', order = 'relevance', length = 'any', days = '0';
  void submit(String v) {
    if (v.trim().isEmpty) return;
    final past = prefs.getStringList('searches') ?? [];
    prefs.setStringList('searches', [v, ...past.where((e) => e != v)].take(20).toList());
    setState(() => q = v.trim());
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Autocomplete<String>(
            optionsBuilder: (v) => (prefs.getStringList('searches') ?? []).where((e) => e.contains(v.text)),
            onSelected: submit,
            fieldViewBuilder: (_, c, f, __) => TextField(controller: c, focusNode: f, textInputAction: TextInputAction.search, onSubmitted: submit, decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('ابحث', 'Search'), border: const OutlineInputBorder())),
          ),
        ),
        chips([('video', t('فيديو', 'Videos')), ('channel', t('قنوات', 'Channels')), ('playlist', t('قوائم', 'Playlists'))], type, (v) => setState(() => type = v)),
        chips([('relevance', t('الصلة', 'Relevance')), ('date', t('الأحدث', 'Newest'))], order, (v) => setState(() => order = v)),
        chips([('0', t('أي وقت', 'Any time')), ('1', t('اليوم', 'Today')), ('7', t('أسبوع', 'Week')), ('30', t('شهر', 'Month'))], days, (v) => setState(() => days = v)),
        if (type == 'video') chips([('any', t('أي مدة', 'Any length')), ('short', t('قصير', 'Short')), ('medium', t('متوسط', 'Medium')), ('long', t('طويل', 'Long'))], length, (v) => setState(() => length = v)),
        if (q.isNotEmpty)
          Expanded(child: Paged(key: ValueKey('$q$type$order$length$days'), load: (p) => list('search', {
                'q': q, 'type': type, 'order': order,
                if (type == 'video') 'videoDuration': length,
                if (days != '0') 'publishedAfter': DateTime.now().toUtc().subtract(Duration(days: int.parse(days))).toIso8601String(),
              }, p))),
      ]);
}

class Settings extends StatelessWidget {
  const Settings({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('الملف والإعدادات', 'Profile & settings'))),
        body: ListView(children: [
          FutureBuilder(future: myChannel(), builder: (_, s) => ListTile(
                title: Text(s.data?['snippet']['title'] ?? auth.currentUser?.displayName ?? ''),
                subtitle: Text(s.hasData ? '${s.data!['statistics']['subscriberCount'] ?? 0} ${t('مشترك', 'subscribers')}' : auth.currentUser?.email ?? ''),
              )),
          SwitchListTile(title: const Text('العربية / Arabic'), value: isAr, onChanged: (v) async {
            await prefs.setString('lang', v ? 'ar' : 'en');
            settings.value++;
          }),
          for (final (i, n) in [t('حسب النظام', 'System'), t('فاتح', 'Light'), t('داكن', 'Dark')].indexed)
            ListTile(title: Text(n), trailing: (prefs.getInt('theme') ?? 0) == i ? const Icon(Icons.check) : null, onTap: () async {
              await prefs.setInt('theme', i);
              settings.value++;
            }),
          ListTile(leading: const Icon(Icons.system_update), title: Text(t('التحقق من التحديثات', 'Check for updates')), onTap: () => checkUpdate(context, manual: true)),
          ListTile(leading: const Icon(Icons.logout), title: Text(t('تسجيل الخروج', 'Sign out')), onTap: () async {
            await auth.signOut();
            if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
          }),
        ]),
      );
}
