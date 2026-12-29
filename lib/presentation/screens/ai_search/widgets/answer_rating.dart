part of '../ai_search.dart';

/// سؤال «هل كانت الإجابة مفيدة؟» وزرّاه أسفل الإجابة.
///
/// الضغط يرسل التقييم وأسماء أدوات البحث فقط. ونص السؤال لا يُرسل إلا إن وافق
/// المستخدم في الحوار الذي يظهر مع التقييم السلبي.
///
/// ```dart
/// AnswerRating(message: message, question: 'ما مبطلات الصيام؟')
/// ```
class AnswerRating extends StatelessWidget {
  const AnswerRating({
    super.key,
    required this.message,
    this.question,
    this.color,
  });

  final ChatMessage message;
  final String? question;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = (color ?? context.theme.canvasColor).withValues(
      alpha: 0.7,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (message.isHelpful == null)
          Flexible(
            child: Text(
              'midadFeedbackQuestion'.tr,
              textAlign: TextAlign.end,
              style: AppTextStyles.titleMedium(fontSize: 12, color: foreground),
            ),
          ),
        _button(true, foreground),
        _button(false, foreground),
      ],
    );
  }

  Widget _button(bool isHelpful, Color foreground) {
    final isChosen = message.isHelpful == isHelpful;
    return IconButton(
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      iconSize: 18,
      color: foreground,
      disabledColor: foreground.withValues(alpha: isChosen ? 1 : 0.25),
      tooltip: (isHelpful ? 'midadFeedbackYes' : 'midadFeedbackNo').tr,
      isSelected: isChosen,
      selectedIcon: Icon(isHelpful ? Icons.thumb_up : Icons.thumb_down),
      icon: Icon(
        isHelpful ? Icons.thumb_up_outlined : Icons.thumb_down_outlined,
      ),
      onPressed: message.isHelpful == null ? () => _rate(isHelpful) : null,
    );
  }

  Future<void> _rate(bool isHelpful) async {
    final ctrl = AiSearchController.instance;
    final text = question?.trim() ?? '';
    if (isHelpful || text.isEmpty) {
      return ctrl.rateAnswer(message, isHelpful: isHelpful);
    }
    final sendQuestion = await Get.dialog<bool>(_SendQuestionDialog(text));
    // أغلق الحوار دون اختيار: لا يُرسل شيء.
    if (sendQuestion == null) return;
    await ctrl.rateAnswer(
      message,
      isHelpful: false,
      question: sendQuestion ? text : null,
    );
  }
}

/// يعرض السؤال الذي سيُرسل ويطلب الموافقة عليه. يعيد true لإرساله مع
/// التقييم، وfalse للتقييم وحده، وnull للإلغاء.
class _SendQuestionDialog extends StatelessWidget {
  const _SendQuestionDialog(this.question);

  final String question;

  @override
  Widget build(BuildContext context) {
    final scheme = context.theme.colorScheme;
    TextStyle style(double alpha) => AppTextStyles.titleMedium(
      fontSize: 14,
      height: 1.6,
      color: scheme.inversePrimary.withValues(alpha: alpha),
    );
    return Dialog(
      backgroundColor: scheme.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TitleWidget(
              title: 'midadFeedbackDialogTitle'.tr,
              horizontalPadding: 0,
            ),
            const Gap(12),
            Text('midadFeedbackDialogBody'.tr, style: style(0.8)),
            const Gap(12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                question,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: style(1),
              ),
            ),
            const Gap(16),
            ContainerButton(
              onPressed: () => Get.back(result: true),
              height: 44,
              width: Get.width,
              verticalPadding: 0,
              horizontalPadding: 0,
              isTitleCentered: true,
              backgroundColor: scheme.surface,
              // لا `title`: نصه لا يلتف، وبعض الترجمات أطول من الزر.
              child: Flexible(
                child: Text(
                  'midadFeedbackSendQuestion'.tr,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium(
                    fontSize: 14,
                    color: scheme.inversePrimary,
                  ),
                ),
              ),
            ),
            const Gap(8),
            TextButton(
              onPressed: () => Get.back(result: false),
              child: Text(
                'midadFeedbackRatingOnly'.tr,
                style: AppTextStyles.titleSmall(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
