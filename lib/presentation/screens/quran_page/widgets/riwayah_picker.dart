part of '../quran.dart';

/// اختيار رواية المصحف. كل رواية بلون بنر سورها في المصحف.
class RiwayahPicker extends StatelessWidget {
  RiwayahPicker({super.key});

  final riwayahCtrl = RiwayahController.instance;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final recitation in QuranRecitation.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: _RiwayahTile(recitation: recitation, ctrl: riwayahCtrl),
          ),
      ],
    );
  }
}

class _RiwayahTile extends StatelessWidget {
  const _RiwayahTile({required this.recitation, required this.ctrl});

  final QuranRecitation recitation;
  final RiwayahController ctrl;

  @override
  Widget build(BuildContext context) {
    final quran = QuranCtrl.instance;
    final colors = context.theme.colorScheme;
    return Obx(() {
      final isSelected =
          quran.state.fontsSelected.value == recitation.recitationIndex;
      final isDownloaded = quran.state.downloadedRecitations.contains(
        recitation,
      );
      final isDownloading =
          quran.state.downloadingRecitation.value == recitation;
      final progress = quran.state.recitationDownloadProgress.value;
      final size = ctrl.sizesInMb[recitation];

      return OptionTile(
        title: recitation.titleKey.tr,
        subtitle: isDownloading
            ? '${(progress * 100).toInt()}%'.convertNumbersToCurrentLang()
            : !isDownloaded && size != null
            ? 'sizeInMb'.trParams({
                'size': '$size',
              }).convertNumbersToCurrentLang()
            : null,
        isSelected: isSelected,
        progress: isDownloading ? progress : null,
        onTap: () => ctrl.onRiwayahPressed(recitation),
        leading: Container(
          width: 8,
          height: 28,
          decoration: BoxDecoration(
            color: recitation.bannerColor ?? colors.primary,
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isDownloaded && !isSelected && !recitation.isHafs)
              IconButton(
                onPressed: () => quran.deleteRecitation(recitation),
                tooltip: 'delete'.tr,
                icon: Icon(Icons.delete_outline, color: colors.surface),
              ),
            Icon(
              isDownloading
                  ? Icons.close
                  : !isDownloaded
                  ? Icons.file_download_outlined
                  : isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: colors.surface,
            ),
          ],
        ),
      );
    });
  }
}
