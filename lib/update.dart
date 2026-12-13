import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'api.dart';
import 'ui.dart';

const repo = String.fromEnvironment('UPDATE_REPO');

Future<void> checkUpdate(BuildContext context, {bool manual = false}) async {
  try {
    final res = await http.get(Uri.https('api.github.com', '/repos/$repo/releases/latest')).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw 'GitHub ${res.statusCode}';
    final data = jsonDecode(res.body);
    final latest = int.parse('${data['tag_name']}'.substring(1));
    final mine = int.parse((await PackageInfo.fromPlatform()).buildNumber);
    if (!context.mounted) return;
    if (latest <= mine) {
      if (manual) toast(context, t('لديك أحدث إصدار', 'You are up to date'));
      return;
    }
    final ok = await showDialog<bool>(context: context, builder: (x) => AlertDialog(
          title: Text(t('يتوفر تحديث جديد', 'Update available')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(x, false), child: Text(t('لاحقًا', 'Later'))),
            FilledButton(onPressed: () => Navigator.pop(x, true), child: Text(t('تحديث', 'Update'))),
          ],
        ));
    if (ok != true || !context.mounted) return;
    toast(context, t('جارٍ تنزيل التحديث...', 'Downloading update...'));
    final url = (data['assets'] as List).firstWhere((a) => a['name'] == 'NovaTube.apk')['browser_download_url'];
    final file = File('${(await getTemporaryDirectory()).path}/NovaTube.apk');
    final client = http.Client();
    try {
      final download = await client.send(http.Request('GET', Uri.parse(url)));
      if (download.statusCode != 200) throw 'HTTP ${download.statusCode}';
      await download.stream.timeout(const Duration(seconds: 30)).pipe(file.openWrite());
    } finally {
      client.close();
    }
    final opened = await OpenFilex.open(file.path);
    if (opened.type != ResultType.done && context.mounted) toast(context, opened.message);
  } catch (e) {
    if (manual && context.mounted) toast(context, '${t('تعذر التحديث', 'Update failed')}: $e');
  }
}
