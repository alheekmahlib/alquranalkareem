part of '../ai_search.dart';

/// نص من نتائج البحث ومصدره.
///
/// ```dart
/// SearchResultCard(result: result, cardKey: 'hadith_0', query: 'النية')
/// ```
class SearchResultCard extends StatelessWidget {
  const SearchResultCard({
    super.key,
    required this.result,
    required this.cardKey,
    this.query = '',
  });

  final SearchResult result;

  /// موضع البطاقة بين النتائج، لتظهر واحدة بعد واحدة.
  final String cardKey;

  /// تُميَّز كلماته في النص.
  final String query;

  @override
  Widget build(BuildContext context) {
    final ctrl = AiSearchController.instance;
    final meta = result.metadata;
    final color = context.theme.colorScheme.surface;
    final isQuran = meta.type == 'quran';
    final baseStyle = AppTextStyles.titleMedium(
      fontFamily: isQuran ? 'uthmanic2' : null,
      fontSize: isQuran ? 20 : 14,
      height: isQuran ? 2.0 : 1.5,
      color: context.theme.canvasColor,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: Obx(() {
        final isCompleted = ctrl.state.isCardCompleted(cardKey);
        final isStreaming = ctrl.state.isCardStreaming(cardKey);
        final isPending = !isCompleted && !isStreaming;

        Widget textWidget;

        if (isCompleted) {
          final spans = _highlighted(meta.preview, baseStyle, color);
          final text = ReadMoreLess(
            text: spans,
            maxLines: _lines,
            collapsedHeight: MediaQuery.textScalerOf(
              context,
            ).scale(baseStyle.fontSize! * baseStyle.height! * _lines),
            textStyle: baseStyle,
            textAlign: TextAlign.start,
            readMoreText: 'showFullText'.tr,
            readLessText: 'readLess'.tr,
            buttonTextStyle: AppTextStyles.titleMedium(
              color: color,
              fontSize: 12,
            ),
            iconColor: color,
          );
          textWidget = PassageContext(
            before: meta.before,
            after: meta.after,
            style: baseStyle,
            color: color,
            full: Text.rich(TextSpan(children: spans), style: baseStyle),
            child: text,
          );
        } else if (isStreaming) {
          textWidget = StreamingTextMarkdown(
            text: meta.preview,
            chunkSize: 1,
            wordByWord: true,
            latexEnabled: true,
            markdownEnabled: true,
            // fadeInEnabled: true,
            styleSheet: baseStyle,
            latexStyle: baseStyle,
            textDirection: TextDirection.rtl,
            onComplete: () {
              ctrl.state.markCardCompleted(cardKey);
            },
          );
        } else {
          textWidget = Text(
            meta.preview,
            maxLines: _lines,
            overflow: TextOverflow.ellipsis,
            style: baseStyle.copyWith(color: Colors.transparent),
          );
        }

        return AnimatedOpacity(
          opacity: isPending ? 0.3 : 1.0,
          duration: const Duration(milliseconds: 300),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 2.0),
            decoration: BoxDecoration(
              color: context.theme.colorScheme.surface.withValues(alpha: 0.03),
              border: Border(
                right: BorderSide(
                  color: color.withValues(alpha: 0.4),
                  width: 3,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 10.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  textWidget,
                  const Gap(6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Icon(
                          Icons.bookmark_outline,
                          size: 12,
                          color: color.withValues(alpha: 0.6),
                        ),
                      ),
                      const Gap(4),
                      Expanded(child: _source(meta.citation, color)),
                    ],
                  ),
                  if (meta.origin case final origin?) ...[
                    const Gap(2),
                    _source(
                      'midadProvidedBy'.trParams({'source': origin}),
                      color,
                    ),
                  ],
                  if (!isPending)
                    if (_destination(meta) case final title?)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: CustomButton(
                          onPressed: () => _navigateToSource(meta),
                          height: 25,
                          width: 130,
                          isCustomSvgColor: true,
                          svgPath: SvgPath.svgBooksOpenBook,
                          svgColor: color,
                          title: title.tr,
                          textStyle: AppTextStyles.titleMedium(
                            color: color,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  static final _arabicWord = RegExp(
    '[\u0620-\u065F\u0670-\u06D3\u06D6-\u06ED]+',
  );

  /// الحديث يبدأ بإسناده، فيُعرض منه ما يبلغ المتن غالبًا.
  int get _lines => (result.metadata.details['matn'] ?? 0) == 0 ? 5 : 10;

  static Widget _source(String text, Color color) => Text(
    text,
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
    style: AppTextStyles.titleMedium(
      color: color.withValues(alpha: 0.6),
      fontSize: 11,
      height: 1.5,
    ),
  );

  /// عنوان زر الانتقال، أو null إن لم يكن للنص موضع يُفتح في التطبيق.
  static String? _destination(SearchMetadata meta) {
    if (meta.details['ayah'] != null || meta.type == 'quran') {
      return 'midadGoToAyah';
    }
    return _bookPlace(meta) == null ? null : 'navigateToBook';
  }

  static BookPlace? _bookPlace(SearchMetadata meta) =>
      AiSearchController.instance.bookPlace(
        meta.source,
        page: meta.details['page_number'] as int?,
        hadithId: meta.type == 'hadith' ? meta.id : null,
        reference: meta.reference,
      );

  /// كلمات السؤال المهمة وما يقوم مقامها، كما يجدها البحث، بلون مميز.
  List<TextSpan> _highlighted(String text, TextStyle baseStyle, Color color) {
    final asked = ArabicStemmer.queryTerms(
      query,
    ).expand(ArabicStemmer.expand).toSet();
    if (asked.isEmpty) return [TextSpan(text: text)];
    final marked = baseStyle.copyWith(
      color: color,
      fontWeight: FontWeight.bold,
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final word in _arabicWord.allMatches(text)) {
      if (!ArabicStemmer.tokens(word[0]!).any(asked.contains)) continue;
      if (word.start > at) {
        spans.add(TextSpan(text: text.substring(at, word.start)));
      }
      spans.add(TextSpan(text: word[0], style: marked));
      at = word.end;
    }
    return [...spans, if (at < text.length) TextSpan(text: text.substring(at))];
  }

  Future<void> _navigateToSource(SearchMetadata meta) async {
    final quranCtrl = QuranController.instance;
    quranCtrl.state.tabBarController.close();

    final ayah = meta.details['ayah'];
    if (ayah is int || meta.type == 'quran') {
      final page = ayah is int
          ? QuranCtrl.instance.getPageNumberByAyahAndSurahNumber(
              ayah,
              meta.details['surah'] as int,
            )
          : meta.details['page'] as int? ?? 1;
      Get.to(QuranHome(), transition: Transition.downToUp);
      Future.delayed(const Duration(milliseconds: 500), () {
        quranCtrl.changeSurahListOnTap(page);
      });
      return;
    }

    if (_bookPlace(meta) case final place?) {
      await AiSearchController.instance.openBookPlace(place);
    }
  }
}
