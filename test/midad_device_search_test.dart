import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/midad/device.dart';

void main() {
  final hadith = FakeDevice.section('hadith');
  final fiqh = FakeDevice.section('fiqh');
  late FakeDevice device;
  late DeviceSearch search;

  setUp(() {
    device = FakeDevice();
    search = device.search;
    SearchSection.all = [hadith, fiqh];
  });
  tearDown(() => device.dispose());

  Future<String> firstText(SearchSection section) async {
    final results = await search.search(
      section,
      DeviceQuestion(FakeEncoder.question),
    );
    return results.first.metadata.preview;
  }

  const oldText = 'نص من الإصدار السابق';

  test('a new device downloads the model then a section', () async {
    expect(await search.versionOf(hadith), SectionVersion.none);
    await search.downloadModel();
    expect(await search.hasModel(), isTrue);
    await search.downloadSection(hadith);
    expect(await search.versionOf(hadith), SectionVersion.current);
    expect(await firstText(hadith), isNot(oldText));
  });

  group('a device with the previous version', () {
    setUp(() {
      device.old
        ..model = true
        ..sections.addAll(['hadith', 'fiqh']);
    });

    test('keeps searching it until its section is upgraded', () async {
      await search.downloadModel();
      expect(await firstText(hadith), oldText);
      await search.downloadSection(hadith);
      expect(await firstText(hadith), isNot(oldText));
      expect(await firstText(fiqh), oldText);
      expect(device.old.model, true);
      expect(device.old.sections, {'fiqh'});
    });

    test('loses the old model only with its last section', () async {
      await search.downloadModel();
      await search.downloadSection(hadith);
      await search.downloadSection(fiqh);
      expect(device.old.model, false);
      expect(device.old.sections, <String>{});
    });

    test('keeps it when the download stops', () async {
      device.offline.add('hadith.sqlite');
      await search.downloadModel();
      await expectLater(search.downloadSection(hadith), throwsException);
      expect(await search.versionOf(hadith), SectionVersion.old);
      expect(await firstText(hadith), oldText);
    });

    test('keeps it when the new model does not run here', () async {
      device.broken = true;
      await expectLater(search.downloadModel(), throwsException);
      expect(await search.hasModel(), isFalse);
      expect(await firstText(hadith), oldText);
    });

    test('keeps it when the new section does not open', () async {
      final broken = FakeDevice.section('hadith', content: [1, 2, 3]);
      await search.downloadModel();
      await expectLater(
        search.downloadSection(broken),
        throwsA(isA<FormatException>()),
      );
      expect(await search.versionOf(hadith), SectionVersion.old);
      expect(await firstText(hadith), oldText);
      expect(await device.store.isInstalled(broken.file!), isFalse);
    });

    test('finishes an upgrade that was stopped before the deletion', () async {
      await search.downloadModel();
      await device.store.install(hadith.file!);
      expect(await search.versionOf(hadith), SectionVersion.old);
      final before = device.downloads.length;
      await search.downloadSection(hadith);
      expect(device.downloads, hasLength(before));
      expect(await search.versionOf(hadith), SectionVersion.current);
    });

    test('a section with no new version stays as it is', () async {
      const tafsir = SearchSection(
        id: 'quran_tafsir',
        titleKey: 't',
        descriptionKey: 'd',
      );
      SearchSection.all = [tafsir, hadith];
      device.old.sections
        ..clear()
        ..addAll(['quran_tafsir', 'hadith']);
      await search.downloadModel();
      await search.downloadSection(hadith);
      expect(device.old.model, true);
      expect(device.old.sections, {'quran_tafsir'});
      expect(await firstText(tafsir), oldText);
    });
  });

  test('a question is encoded once for all sections', () async {
    await search.downloadModel();
    await search.downloadSection(hadith);
    final question = DeviceQuestion(FakeEncoder.question);
    await search.search(hadith, question);
    device.encoder!.broken = true;
    expect(await search.search(hadith, question), isNotEmpty);
  });

  test('a model failure is told apart from a section failure', () async {
    await search.downloadModel();
    await search.downloadSection(hadith);
    device.encoder!.broken = true;
    await expectLater(
      search.search(hadith, DeviceQuestion('سؤال')),
      throwsA(isA<SearchModelException>()),
    );
  });

  test('the user can delete a section and the model', () async {
    device.old
      ..model = true
      ..sections.add('hadith');
    await search.downloadModel();
    await search.downloadSection(fiqh);
    await search.deleteSection(hadith);
    await search.deleteSection(fiqh);
    expect(await search.versionOf(hadith), SectionVersion.none);
    expect(await search.versionOf(fiqh), SectionVersion.none);
    await search.deleteModel();
    expect(await search.hasModel(), isFalse);
    expect(device.encoder!.closed, 1);
  });
}
