part of '../../quran.dart';

class AudioWidget extends StatelessWidget {
  AudioWidget({Key? key}) : super(key: key);
  final quranCtrl = QuranController.instance;
  final audioCtrl = AudioCtrl.instance;
  final generalCtrl = GeneralController.instance;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Obx(
        () => AnimatedCrossFade(
          duration: const Duration(milliseconds: 200),
          firstChild: SizedBox(
            height: 50,
            width: Get.width,
            child: Container(
              // المبسّط: زر التشغيل والقارئ داخل كبسولة واحدة.
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              margin: context.ui.isSimplified
                  ? const EdgeInsets.symmetric(vertical: 5.0)
                  : EdgeInsets.zero,
              decoration: context.ui.isSimplified
                  ? BoxDecoration(
                      color: context.theme.primaryColorLight.withValues(
                        alpha: .12,
                      ),
                      borderRadius: BorderRadius.circular(24),
                    )
                  : null,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Center(child: PlayAyah()),
                  Center(
                    child: AyahChangeReader(
                      downloadManagerStyle: audioCtrl.ayahDownloadManagerStyle,
                      style: audioCtrl.ayahAudioStyle,
                      isDark: themeCtrl.isDarkMode,
                    ),
                  ),
                ],
              ),
            ),
          ),
          secondChild: GetBuilder<AudioCtrl>(
            id: 'audio_seekBar_id',
            builder: (c) {
              return Container(
                height: 170,
                width: Get.width,
                margin: context.ui.isSimplified
                    ? const EdgeInsets.symmetric(vertical: 5.0)
                    : EdgeInsets.zero,
                decoration: context.ui.isSimplified
                    ? BoxDecoration(
                        color: context.theme.primaryColorLight.withValues(
                          alpha: .12,
                        ),
                        borderRadius: BorderRadius.circular(24),
                      )
                    : null,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (!context.ui.isSimplified) ...[
                      const Gap(6),
                      context.customArrowDown(
                        close: () =>
                            quranCtrl.state.isPlayExpanded.value = false,
                      ),
                    ],
                    const Gap(6),
                    AyahChangeReader(
                      downloadManagerStyle: audioCtrl.ayahDownloadManagerStyle,
                      style: audioCtrl.ayahAudioStyle,
                      isDark: themeCtrl.isDarkMode,
                    ),
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Obx(
                        () => c.state.isDownloading.value
                            ? Obx(() {
                                log(
                                  'file size: ${audioCtrl.state.fileSize.value} => download progress  ${audioCtrl.state.downloadProgress.value}',
                                );
                                return SliderWidget.downloading(
                                  currentPosition:
                                      (audioCtrl.state.downloadProgress.value)
                                          .toInt(),
                                  filesCount: audioCtrl.state.fileSize.value,
                                  horizontalPadding: 0,
                                );
                              })
                            : StreamBuilder<PackagePositionData>(
                                stream: audioCtrl.positionDataStream,
                                builder: (context, snapshot) {
                                  if (snapshot.hasData) {
                                    final positionData = snapshot.data;
                                    return SliderWidget.player(
                                      horizontalPadding: 0.0,
                                      duration:
                                          positionData?.duration ??
                                          Duration.zero,
                                      position:
                                          positionData?.position ??
                                          Duration.zero,
                                      // bufferedPosition:
                                      //     positionData?.bufferedPosition ??
                                      //         Duration.zero,
                                      activeTrackColor: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      onChangeEnd: AudioCtrl
                                          .instance
                                          .state
                                          .audioPlayer
                                          .seek,
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          SkipToPrevious(),
                          const PlayAyah(),
                          SkipToNext(),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          crossFadeState: quranCtrl.state.isPlayExpanded.value
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
        ),
      ),
    );
  }
}
