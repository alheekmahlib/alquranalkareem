part of '../surah_audio.dart';

class BackDropWidget extends StatelessWidget {
  const BackDropWidget({super.key});

  // final surahCtrl = AudioCtrl.instance;

  @override
  Widget build(BuildContext context) {
    return context.customOrientation(
      Column(
        children: [
          const Gap(80),
          SizedBox(
            height: 200,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.center,
                  child: AnimatedDrawingWidget(
                    opacity: 1,
                    svgPath: SvgPath.svgAudioAudioQuran,
                    width: 130,
                    height: 90,
                    customColor: context.theme.colorScheme.surface,
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.bottomStart,
                  child: Obx(
                    () => AudioCtrl.instance.state.isPlaying.value == true
                        ? const PlayBanner()
                        : const SizedBox.shrink(),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Container(
                    key: AudioTourKeys.fullScreenButton,
                    height: 45,
                    width: 100,
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: context.theme.primaryColorLight.withValues(
                        alpha: .2,
                      ),
                      borderRadius: const BorderRadiusDirectional.only(
                        topStart: Radius.circular(8),
                        bottomStart: Radius.circular(8),
                      ),
                    ),
                    child: CustomButton(
                      onPressed: () => Get.to(
                        () => const AudioSurahWithAyahs(),
                        transition: Transition.fadeIn,
                        binding: BindingsBuilder(() {
                          Get.put(AudioSurahWithAyahsController());
                        }),
                      ),
                      height: 40,
                      width: 35,
                      isCustomSvgColor: true,
                      svgPath: SvgPath.svgAudioFullAudioScreen,
                      svgColor: context.theme.colorScheme.primary,
                      backgroundColor: context.theme.canvasColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          LastListen(key: AudioTourKeys.lastListen),
          const Gap(4),
          if (context.ui.showSideLines) ...[
            Container(
              height: 8,
              width: Get.width,
              margin: const EdgeInsets.symmetric(horizontal: 62.0),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Theme.of(context).primaryColorLight,
              ),
            ),
          ],
          Flexible(
            child: QuranSurahList(
              listKey: AudioTourKeys.surahList,
              marginBottom: 110.0,
              onTap: (index) async {
                print('Surah tapped with index: $index');
                await AudioCtrl.instance.selectSurahFromList(
                  context,
                  index,
                  autoPlay: true,
                );
              },
              leadingChild: (context, index) => SurahDownloadButton(
                // هدف الجولة زر واحد: مفاتيح الصفوف كلها تجعل الإضاءة تقع
                // على آخر نسخة مبنية في cacheExtent تحت حافة القائمة، خلف
                // شريط التشغيل فلا يراها المستخدم.
                key: index == 0 ? AudioTourKeys.download : null,
                surahNumber: index + 1,
                style: SurahAudioStyle.defaults(
                  isDark: themeCtrl.isDarkMode,
                  context: context,
                ),
              ),
              isSelected: (i) =>
                  AudioCtrl.instance.isSelectedSurahIndex(i).value,
              controller: AudioCtrl.instance.state.surahListController,
            ),
          ),
        ],
      ),
      Row(
        children: [
          Expanded(
            flex: 4,
            child: QuranSurahList(
              listKey: AudioTourKeys.surahList,
              marginBottom: 110.0,
              onTap: (index) async {
                print('Surah tapped with index: $index');
                await AudioCtrl.instance.selectSurahFromList(
                  context,
                  index,
                  autoPlay: true,
                );
              },
              leadingChild: (context, index) => SurahDownloadButton(
                // هدف الجولة زر واحد: مفاتيح الصفوف كلها تجعل الإضاءة تقع
                // على آخر نسخة مبنية في cacheExtent تحت حافة القائمة، خلف
                // شريط التشغيل فلا يراها المستخدم.
                key: index == 0 ? AudioTourKeys.download : null,
                surahNumber: index + 1,
                style: SurahAudioStyle.defaults(
                  isDark: themeCtrl.isDarkMode,
                  context: context,
                ),
              ),
              isSelected: (i) =>
                  AudioCtrl.instance.isSelectedSurahIndex(i).value,
              controller: AudioCtrl.instance.state.surahListController,
            ),
          ),
          Expanded(
            flex: 4,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      const Gap(80),
                      LastListen(key: AudioTourKeys.lastListen),
                      Align(
                        alignment: Alignment.center,
                        child: AnimatedDrawingWidget(
                          opacity: 1,
                          svgPath: SvgPath.svgAudioAudioQuran,
                          width: 150,
                          height: 100,
                          customColor: context.theme.colorScheme.surface,
                        ),
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Obx(
                    () => AudioCtrl.instance.state.isPlaying.value == true
                        ? const PlayBanner()
                        : const SizedBox.shrink(),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Container(
                    key: AudioTourKeys.fullScreenButton,
                    height: 45,
                    width: 100,
                    alignment: AlignmentDirectional.centerStart,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: context.theme.primaryColorLight.withValues(
                        alpha: .2,
                      ),
                      borderRadius: const BorderRadiusDirectional.only(
                        topStart: Radius.circular(8),
                        bottomStart: Radius.circular(8),
                      ),
                    ),
                    child: CustomButton(
                      onPressed: () => Get.to(
                        () => const AudioSurahWithAyahs(),
                        transition: Transition.fadeIn,
                        binding: BindingsBuilder(() {
                          Get.put(AudioSurahWithAyahsController());
                        }),
                      ),
                      height: 40,
                      width: 35,
                      isCustomSvgColor: true,
                      svgPath: SvgPath.svgAudioFullAudioScreen,
                      svgColor: context.theme.colorScheme.primary,
                      backgroundColor: context.theme.canvasColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
