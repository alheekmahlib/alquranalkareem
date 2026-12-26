part of '../../quran.dart';

/// زر تبديل «القراءات» في شريط المصحف العلوي، بأسلوب بطاقة «شكل الواجهة»
/// مع دائرة التحديد وبلا صورة المعاينة. مفعّل = القراءات العشر، غير مفعّل = المصحف.
class QuranRecitationsButton extends StatelessWidget {
  QuranRecitationsButton({super.key});

  final quranCtrl = QuranCtrl.instance;

  void _onTap(BuildContext context) {
    final wordInfoCtrl = WordInfoCtrl.instance;
    if (wordInfoCtrl.isTenRecitations) {
      wordInfoCtrl.tabController.animateTo(0);
      return;
    }
    if (wordInfoCtrl.isKindAvailable(WordInfoKind.recitations)) {
      wordInfoCtrl.tabController.animateTo(1);
      return;
    }

    // بيانات القراءات غير محمّلة: نفتح قائمة الآية ليحمّلها المستخدم.
    final pageNumber = quranCtrl.state.currentPageNumber.value;
    final surah = quranCtrl.getCurrentSurahByPageNumber(pageNumber);
    final ayah = quranCtrl.getPageAyahsByIndex(pageNumber - 1);
    AyahMenuHelper.show(
      context,
      surah: surah,
      ayah: ayah.first,
      pageIndex: pageNumber,
    );
    log(
      'Surah: ${surah.arabicName}, Ayah: ${ayah.first.ayahNumber}, Page: $pageNumber',
    );
  }

  @override
  Widget build(BuildContext context) {
    // بيانات القراءات العشر مبنية على كلمات حفص.
    if (quranCtrl.state.isTajweedEnabled.value || !quranCtrl.isHafs) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final accent = theme.colorScheme.inverseSurface;
    final tabController = WordInfoCtrl.instance.tabController;

    return ListenableBuilder(
      listenable: tabController,
      builder: (context, _) {
        final isSelected = tabController.index == 1;
        return InkWell(
          onTap: () => _onTap(context),
          child: Container(
            height: 35,
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            decoration: BoxDecoration(
              color: theme.primaryColorLight.withValues(
                alpha: isSelected ? .2 : .08,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected ? accent : Colors.transparent,
                width: 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 20,
                  color: isSelected
                      ? accent
                      : theme.colorScheme.inversePrimary.withValues(alpha: .4),
                ),
                const Gap(6),
                // Flexible + scaleDown: يصغر النص الطويل (مثل Recitations) ليناسب العرض المتاح.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'recitations'.tr,
                      style: AppTextStyles.titleMedium(
                        color: isSelected
                            ? accent
                            : theme.colorScheme.inversePrimary,
                        fontWeight: isSelected ? FontWeight.w600 : null,
                      ),
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
