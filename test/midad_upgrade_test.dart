import 'package:alquranalkareem/presentation/screens/ai_search/ai_search.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';

import 'fixtures/midad/device.dart';

void main() {
  final hadith = FakeDevice.section('hadith');
  final fiqh = FakeDevice.section('fiqh');
  late FakeDevice device;

  setUpAll(initMidadStorage);

  setUp(() async {
    await GetStorage().erase();
    SearchSection.all = [hadith, fiqh];
    device = FakeDevice()
      ..old.model = true
      ..old.sections.addAll(['hadith', 'fiqh']);
  });
  tearDown(() => device.dispose());

  Future<AiSearchController> open() async {
    final ctrl = AiSearchController(device: device.search);
    await ctrl.ensureInitialized();
    return ctrl;
  }

  test('the card offers what will be downloaded and deleted', () async {
    final state = (await open()).state;
    expect(state.isUpgradeOffered, isTrue);
    expect(state.outdatedSections, [hadith, fiqh]);
    expect(state.oldBytes.value, 180);
    expect(state.isSectionLoaded('hadith').value, isTrue);
  });

  test('a device without the previous version sees no card', () async {
    device.old
      ..model = false
      ..sections.clear();
    final state = (await open()).state;
    expect(state.outdatedSections, isEmpty);
    expect(state.isUpgradeOffered, isFalse);
  });

  test('skipping hides the card for good but keeps the upgrade', () async {
    (await open()).skipUpgrade();
    final state = (await open()).state;
    expect(state.isUpgradeOffered, isFalse);
    expect(state.outdatedSections, [hadith, fiqh]);
  });

  test('upgrading moves every section and keeps the chosen ones', () async {
    final ctrl = await open();
    ctrl.state.toggleSection('fiqh');
    await ctrl.upgrade();
    final state = ctrl.state;
    expect(state.outdatedSections, isEmpty);
    expect(state.isUpgradeOffered, isFalse);
    expect(state.isSharedLoaded.value, isTrue);
    expect(state.isSectionEnabled('hadith'), isTrue);
    expect(state.isSectionEnabled('fiqh'), isFalse);
    expect(state.isSectionLoaded('fiqh').value, isTrue);
    expect(device.old.model, false);
    expect(device.old.sections, <String>{});
    expect(state.downloadError.value, isEmpty);
    expect(state.isUpgrading.value, isFalse);
  });

  test('a stopped upgrade says so and can go on', () async {
    device.offline.add('fiqh.sqlite');
    final ctrl = await open();
    await ctrl.upgrade();
    expect(ctrl.state.outdatedSections, [fiqh]);
    expect(ctrl.state.isSectionLoaded('fiqh').value, isTrue);
    expect(ctrl.state.downloadError.value, isNotEmpty);
    expect(ctrl.state.isUpgrading.value, isFalse);

    device.offline.clear();
    await ctrl.upgrade();
    expect(ctrl.state.outdatedSections, isEmpty);
    expect(ctrl.state.downloadError.value, isEmpty);
    expect(
      device.downloads.where((name) => name == 'model.onnx'),
      hasLength(1),
    );
  });

  test('nothing is replaced when the new model does not run', () async {
    device.broken = true;
    final ctrl = await open();
    await ctrl.upgrade();
    expect(ctrl.state.outdatedSections, [hadith, fiqh]);
    expect(ctrl.state.isSharedLoaded.value, isFalse);
    expect(ctrl.state.downloadError.value, isNotEmpty);
    expect(device.downloads, ['model.onnx']);
  });

  test('searching works before and after the upgrade', () async {
    final ctrl = await open();
    await ctrl.search(FakeEncoder.question);
    expect(ctrl.state.allResultsForSection('hadith').single.metadata.id, 0);
    await ctrl.upgrade();
    await ctrl.search(FakeEncoder.question);
    expect(ctrl.state.allResultsForSection('hadith').length, greaterThan(1));
    expect(ctrl.state.errorMessage.value, isEmpty);
  });

  test('deleting an old section removes it from the upgrade', () async {
    final ctrl = await open();
    await ctrl.deleteSection(hadith);
    expect(ctrl.state.outdatedSections, [fiqh]);
    expect(ctrl.state.isSectionLoaded('hadith').value, isFalse);
  });

  test('sizes read well', () {
    expect(formatMegabytes(1823331), '1.8 MB');
    expect(formatMegabytes(15848556), '16 MB');
    expect(formatMegabytes(0), '0 MB');
  });
}
