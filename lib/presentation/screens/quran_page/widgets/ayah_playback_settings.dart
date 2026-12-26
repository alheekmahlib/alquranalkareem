part of '../quran.dart';

/// طريقة التشغيل المتتالي لآيات السورة، والحفظ عبر بيانات الجوال.
class AyahPlaybackSettings extends StatelessWidget {
  const AyahPlaybackSettings({super.key});

  @override
  Widget build(BuildContext context) {
    // التنزيل غير متاح على الويب، فالتشغيل فيه من الشبكة دائمًا.
    if (kIsWeb) return const SizedBox.shrink();
    final audioCtrl = AudioCtrl.instance;
    return Obx(() {
      final current = audioCtrl.state.ayahPlaybackMode.value;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ayahPlaybackMode'.tr,
            style: AppTextStyles.bodySmall().copyWith(
              color: context.theme.colorScheme.inversePrimary,
            ),
          ),
          const Gap(3),
          for (final mode in AyahPlaybackMode.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: OptionTile(
                title: mode.titleKey.tr,
                subtitle: mode.descriptionKey.tr,
                isSelected: current == mode,
                onTap: () => audioCtrl.setAyahPlaybackMode(mode),
              ),
            ),
          if (current == AyahPlaybackMode.streamAndSave)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: CustomSwitchListTile(
                title: 'saveAyahsOnMobileData'.tr,
                value: audioCtrl.state.saveAyahsOnMobileData.value,
                onChanged: audioCtrl.setSaveAyahsOnMobileData,
              ),
            ),
        ],
      );
    });
  }
}

extension AyahPlaybackModeText on AyahPlaybackMode {
  String get titleKey => switch (this) {
    AyahPlaybackMode.downloadFirst => 'downloadFirstMode',
    AyahPlaybackMode.streamAndSave => 'streamAndSaveMode',
    AyahPlaybackMode.streamOnly => 'streamOnlyMode',
  };

  String get descriptionKey => '${titleKey}Description';
}
