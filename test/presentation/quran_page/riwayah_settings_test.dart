import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_library/quran_library.dart';

import 'package:alquranalkareem/core/widgets/option_tile.dart';
import 'package:alquranalkareem/presentation/screens/quran_page/quran.dart';

void main() {
  final locales = {
    for (final file in Directory('assets/locales').listSync().whereType<File>())
      if (file.path.endsWith('.json'))
        file.path: jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
  };

  test('لكل رواية وطريقة تشغيل نص في كل اللغات', () {
    final keys = [
      for (final r in QuranRecitation.values) r.titleKey,
      for (final m in AyahPlaybackMode.values) ...[
        m.titleKey,
        m.descriptionKey,
      ],
      'ayahPlaybackMode',
      'saveAyahsOnMobileData',
      'surahAyahsNotDownloaded',
      'playNowWithoutDownload',
      'riwayahDownloadFailed',
      'tasmeeHafsOnly',
    ];
    expect(locales, isNotEmpty);
    locales.forEach((path, texts) {
      for (final key in keys) {
        expect(texts[key], isNotEmpty, reason: '$path: $key');
      }
      expect(texts['sizeInMb'], contains('@size'), reason: path);
    });
  });

  test('كل قارئ من قرّاء الروايات له اسم مترجم، ويبقى رابطه كما هو', () {
    // ما يُبنى منه الرابط والتخزين.
    List<Object?> sources() => [
      for (final l in ReadersConstants.riwayahAyahReaders.values)
        for (final r in l) ...[r.url, r.readerNamePath, r.ayahUrlBuilder],
    ];
    final before = sources();

    localizeRiwayahReaders();
    localizeRiwayahReaders();

    final readers = [
      for (final l in ReadersConstants.riwayahAyahReaders.values) ...l,
      for (final l in ReadersConstants.riwayahSurahReaders.values) ...l,
    ];
    for (final reader in readers) {
      locales.forEach(
        (path, texts) =>
            expect(texts[reader.name], isNotNull, reason: reader.name),
      );
    }
    expect(sources(), before);
  });

  testWidgets('OptionTile يعرض الشرح والتقدّم ويستجيب للنقر', (tester) async {
    var taps = 0;
    Widget tile({double? progress}) => MaterialApp(
      home: Scaffold(
        body: OptionTile(
          title: 'ورش',
          subtitle: '60 MB',
          isSelected: false,
          progress: progress,
          onTap: () => taps++,
        ),
      ),
    );

    await tester.pumpWidget(tile());
    expect(find.text('60 MB'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('ورش'));
    expect(taps, 1);

    await tester.pumpWidget(tile(progress: .4));
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .4,
    );
    // مؤقّت GetStorage الذي ينشئه ThemeController عند أول قراءة للخط.
    await tester.pump(const Duration(milliseconds: 1));
  });
}
