part of '../ai_search.dart';

/// بطاقة لعرض نصٍّ منقولٍ حرفياً من مصدر موثوق (كتاب/تفسير/حديث).
///
/// تُميّز هذه البطاقة النصوص المنقولة بصرياً عن كلام المساعد، فلا يلتبس على
/// المستخدم أيّ النص أصله من المصدر وأيّه صياغة المساعد. التصميم يختلف حسب
/// [QuotationType]: الآيات والأحاديث تأخذ خطاً أكبر وتمييزاً أوضح، بينما التفاسير
/// وكلام العلماء تأخذ تصميقاً محايداً.
///
/// **النص هنا يُعرض كما جاء من MCP حرفياً — لا تحريف ولا إعادة صياغة.**
class QuotationCard extends StatelessWidget {
  const QuotationCard({
    super.key,
    required this.quotation,
    this.textColor,
    this.canLoadNextPart = false,
  });

  /// النص المنقول من المصدر.
  final Quotation quotation;

  /// لون النص الخارجي (يُورَّث من MessageBubble لدعم الوضع الليلي/الفاتح).
  final Color? textColor;

  /// هل يُعرض زر الجزء التالي؟ يخفيه العارض إن كان الجزء معروضاً بعده.
  final bool canLoadNextPart;

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final accent = _accentColor(theme);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // شريط النوع + المصدر في الأعلى.
          _buildHeader(theme, accent),
          const Gap(8),
          // النص المنقول حرفياً (snippet أو النص الكامل بعد الجلب من الـ controller).
          _buildQuotedText(theme),
          // أزرار "النص الكامل" و"الانتقال للكتاب".
          const Gap(6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (quotation.passageId != null &&
                  quotation.passageSource != null)
                _buildFullTextButton(theme),
              if (canLoadNextPart) _buildNextPartButton(theme),
              const Spacer(),
              if (quotation.bookSourceName case final book?)
                _buildNavigateToBookButton(theme, book),
            ],
          ),
          // النسبة التفصيلية في الأسفل إن وُجدت.
          if (quotation.attribution != null &&
              quotation.attribution!.isNotEmpty) ...[
            const Gap(8),
            _buildAttribution(theme, accent),
          ],
          // نسبة المصدر العام (مركز تفسير / مكتبة الحكمة) في الأسفل.
          if (quotation.sourceLabel != null &&
              quotation.sourceLabel!.isNotEmpty) ...[
            const Gap(4),
            _buildSourceLabel(theme, accent),
          ],
          // حواشي الكتاب (فروق النسخ، التخريج) — تُعرض كقائمة مرقمة في الأسفل.
          if (quotation.footnotes.isNotEmpty) ...[
            const Gap(8),
            _buildFootnotes(theme, accent),
          ],
        ],
      ),
    );
  }

  /// لون التمييز حسب نوع النص (يساعد المستخدم على التمييز السريع).
  Color _accentColor(ThemeData theme) {
    final base = textColor ?? theme.canvasColor;
    // استخدم primary من الثيم كأساس، مع تلميح نوعي خفيف.
    switch (quotation.type) {
      case QuotationType.ayah:
        // الآيات: لون مميز (ذهبي/أخضر حسب الثيم).
        return const Color(0xFFC9A86A);
      case QuotationType.hadith:
        // الأحاديث: لون دافئ.
        return const Color(0xFF6A9F6A);
      case QuotationType.tafsir:
      case QuotationType.scholar:
        // التفاسير وأقوال العلماء: لون محايد.
        return base.withValues(alpha: 0.6);
      case QuotationType.fiqh:
      case QuotationType.aqeedah:
      case QuotationType.seerah:
      case QuotationType.quranScience:
      case QuotationType.other:
        return base.withValues(alpha: 0.5);
    }
  }

  /// شريط علوي يوضّح نوع النص (آية، حديث، تفسير...) بأيقونة مختصرة.
  Widget _buildHeader(ThemeData theme, Color accent) {
    final (label, icon) = _typeLabel();
    final headerColor = accent.withValues(alpha: 0.85);
    return Row(
      children: [
        Icon(icon, size: 14, color: headerColor),
        const Gap(5),
        Text(
          label,
          style: AppTextStyles.titleMedium(
            color: headerColor,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  /// يعيد (التسمية، الأيقونة) حسب نوع النص.
  (String, IconData) _typeLabel() {
    // تراجم الرواة: تسمية مخصصة بدل «قول لعالم».
    if (quotation.toolName == 'search_narrator') {
      return (MidadSection.narrators.labelKey.tr, Icons.person_search);
    }
    final icon = switch (quotation.type) {
      QuotationType.ayah => Icons.menu_book,
      QuotationType.hadith => Icons.auto_stories,
      QuotationType.tafsir => Icons.library_books,
      QuotationType.scholar => Icons.format_quote,
      QuotationType.fiqh => Icons.gavel,
      QuotationType.aqeedah => Icons.shield,
      QuotationType.seerah => Icons.history_edu,
      QuotationType.quranScience => Icons.school_outlined,
      QuotationType.other => Icons.bookmark_outline,
    };
    final label = quotation.type.labelKey.tr;
    if (quotation.totalParts == 1) return (label, icon);
    final part = 'midadPartOf'.trParams({
      'part': '${quotation.part}',
      'total': '${quotation.totalParts}',
    });
    return ('$label ($part)', icon);
  }

  /// سطر النسبة في الأسفل (اسم الكتاب + المؤلف + المرجع).
  Widget _buildAttribution(ThemeData theme, Color accent) {
    final baseColor = textColor ?? theme.canvasColor;
    return Row(
      children: [
        Icon(
          Icons.bookmark_outline,
          size: 11,
          color: accent.withValues(alpha: 0.7),
        ),
        const Gap(4),
        Expanded(
          child: Text(
            quotation.attribution!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.titleMedium(
              color: baseColor.withValues(alpha: 0.65),
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  /// نسبة المصدر العام (مركز تفسير / مكتبة الحكمة) — في أسفل البطاقة.
  Widget _buildSourceLabel(ThemeData theme, Color accent) {
    final baseColor = textColor ?? theme.canvasColor;
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        'midadProvidedBy'.trParams({'source': quotation.sourceLabel!}),
        textAlign: TextAlign.left,
        style: AppTextStyles.titleMedium(
          color: baseColor.withValues(alpha: 0.4),
          fontSize: 10,
          height: 1.3,
        ).copyWith(fontStyle: FontStyle.italic),
      ),
    );
  }

  /// يبني قسم الحواشي (فروق النسخ، التخريج) في أسفل البطاقة.
  /// يُعرض كقائمة مرقمة بخط أصغر ومميّز، مثل حواشي الكتب المحققة.
  Widget _buildFootnotes(ThemeData theme, Color accent) {
    final baseColor = textColor ?? theme.canvasColor;
    final fnColor = baseColor.withValues(alpha: 0.55);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: accent.withValues(alpha: 0.2), width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final fn in quotation.footnotes)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                fn,
                textAlign: TextAlign.start,
                textDirection: TextDirection.rtl,
                style: AppTextStyles.titleMedium(
                  color: fnColor,
                  fontSize: 11,
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// النص المنقول — يقرأ من الـ controller: النص الكامل إن جُلب، وإلا snippet الأصلي.
  /// يُعاد بناؤه تلقائياً عند تغيّر حالة الجلب (عبر Obx).
  Widget _buildQuotedText(ThemeData theme) {
    final baseColor = textColor ?? theme.canvasColor;
    final isAyah = quotation.type == QuotationType.ayah;
    final isHadith = quotation.type == QuotationType.hadith;
    final ctrl = AiSearchController.instance;

    // النص المعروض: النص الكامل إن جُلب، وإلا snippet الأصلي.
    final fullText =
        quotation.passageId != null && quotation.passageSource != null
        ? ctrl.state.getFullText(quotation.passageSource!, quotation.passageId!)
        : null;
    // انزع علامات التوكيد Markdown (**) من نص العرض: مصادر MCP (خاصة تراجم
    // الرواة) تُرجع تسميات الحقول كـ «**الاسم:**»، وGptMarkdown يفشل في عرض
    // العريض في سياق عربي/RTL فيُظهر العلامات حرفياً. النصوص المنقولة عربية
    // خالصة فلا تحتاج تنسيقاً أصلاً.
    final displayText = (fullText ?? quotation.text).replaceAll('**', '');
    if (isAyah) {
      final style = AppTextStyles.titleMedium(
        fontFamily: 'uthmanic2',
        fontSize: 24,
        height: 1.9,
        color: baseColor,
      );
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          displayText,
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: style,
        ),
      );
    }
    if (isHadith) {
      final style = AppTextStyles.titleMedium(
        fontSize: 19,
        height: 1.8,
        color: baseColor,
      );
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          '«$displayText»',
          textAlign: TextAlign.start,
          textDirection: TextDirection.rtl,
          style: style,
        ),
      );
    }
    final style = AppTextStyles.titleMedium(
      fontSize: 17,
      height: 1.8,
      color: baseColor,
    );
    return Container(
      width: double.infinity,
      child: Text(
        displayText,
        textAlign: TextAlign.justify,
        textDirection: TextDirection.rtl,
        style: style,
      ),
    );
  }

  Widget _buildFullTextButton(ThemeData theme) {
    final ctrl = AiSearchController.instance;
    final id = quotation.passageId!;
    final source = quotation.passageSource!;
    return _buildFetchButton(
      theme,
      stateKey: ctrl.state.passageKey(source, id),
      label: 'showFullText'.tr,
      onPressed: () => ctrl.fetchFullPassage(source, id),
    );
  }

  Widget _buildNextPartButton(ThemeData theme) => _buildFetchButton(
    theme,
    stateKey: quotation.identity,
    label: 'midadNextPart'.trParams({
      'part': '${quotation.part + 1}',
      'total': '${quotation.totalParts}',
    }),
    onPressed: () => AiSearchController.instance.fetchNextPart(quotation),
  );

  /// زر يجلب نصاً ويعرض حالة الجلب المحفوظة تحت [stateKey].
  Widget _buildFetchButton(
    ThemeData theme, {
    required String stateKey,
    required String label,
    required VoidCallback onPressed,
  }) {
    final color = (textColor ?? theme.canvasColor).withValues(alpha: 0.7);
    return Obx(() {
      final status = AiSearchController.instance.state.fullTextCache[stateKey];
      final isLoading = status == 'loading';
      final failed = status == 'failed';
      // جُلب النص: لا حاجة للزر.
      if (status != null && !isLoading && !failed) {
        return const SizedBox.shrink();
      }
      return TextButton.icon(
        onPressed: isLoading ? null : onPressed,
        icon: isLoading
            ? SizedBox.square(
                dimension: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: color,
                ),
              )
            : Icon(
                failed ? Icons.refresh : Icons.expand_more,
                size: 16,
                color: color,
              ),
        label: Text(
          isLoading
              ? 'fetchingFullText'.tr
              : failed
              ? 'retry'.tr
              : label,
          style: AppTextStyles.titleMedium(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 40),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );
    });
  }

  /// زر "الانتقال للكتاب"، ولا يظهر لكتاب ليس في المكتبة.
  Widget _buildNavigateToBookButton(ThemeData theme, String book) {
    final ctrl = AiSearchController.instance;
    return Obx(() {
      final place = ctrl.bookPlace(
        book,
        page: quotation.pageNumber,
        hadithId: quotation.hadithId,
        reference: quotation.attribution ?? '',
      );
      if (place == null) return const SizedBox.shrink();
      return CustomButton(
        onPressed: () => ctrl.openBookPlace(place),
        height: 25,
        width: 130,
        isCustomSvgColor: true,
        svgPath: SvgPath.svgBooksOpenBook,
        svgColor: theme.colorScheme.surface,
        title: 'navigateToBook'.tr,
        textStyle: AppTextStyles.titleMedium(
          color: theme.colorScheme.surface,
          fontSize: 12,
          height: 1.4,
        ),
      );
    });
  }
}
