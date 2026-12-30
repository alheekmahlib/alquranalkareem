part of '../ai_search.dart';

/// Single result card
class _StreamingResultCard extends StatelessWidget {
  final SearchResult result;
  final Color color;
  final String query;
  final String cardKey;

  const _StreamingResultCard({
    super.key,
    required this.result,
    required this.color,
    required this.query,
    required this.cardKey,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = AiSearchController.instance;
    final meta = result.metadata;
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
          if (query.isNotEmpty) {
            textWidget = _buildHighlightedText(
              meta.preview,
              baseStyle,
              isQuran,
            );
          } else {
            textWidget = Text(
              meta.preview,
              maxLines: isQuran ? 3 : 5,
              overflow: TextOverflow.ellipsis,
              style: baseStyle,
            );
          }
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
            maxLines: isQuran ? 3 : 5,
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
                    children: [
                      Icon(
                        Icons.bookmark_outline,
                        size: 12,
                        color: color.withValues(alpha: 0.6),
                      ),
                      const Gap(4),
                      Expanded(
                        child: Text(
                          meta.reference,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.titleMedium(
                            color: context.theme.colorScheme.surface.withValues(
                              alpha: 0.6,
                            ),
                            fontSize: 11,
                          ),
                        ),
                      ),
                      // زر "الانتقال للكتاب" منفصل (لا يستخدم الضغط المباشر على النص).
                      if (!isPending && meta.details['book_number'] != null)
                        CustomButton(
                          onPressed: () => _navigateToSource(meta),
                          height: 25,
                          width: 130,
                          isCustomSvgColor: true,
                          svgPath: SvgPath.svgBooksOpenBook,
                          svgColor: context.theme.colorScheme.surface,
                          title: 'navigateToBook'.tr,
                          textStyle: AppTextStyles.titleMedium(
                            color: context.theme.colorScheme.surface,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildHighlightedText(String text, TextStyle baseStyle, bool isQuran) {
    final queryWords = query
        .replaceAll(
          RegExp(r'[^\u0600-\u06FF\u0750-\u077F\u08A0-\u08FFa-zA-Z0-9\s]'),
          '',
        )
        .split(' ')
        .where((w) => w.length > 1)
        .toList();

    final spans = <TextSpan>[];
    final lowerText = text.toLowerCase();
    int currentPos = 0;

    while (currentPos < text.length) {
      int? earliestMatch;
      int? matchLength;

      for (final word in queryWords) {
        final idx = lowerText.indexOf(word.toLowerCase(), currentPos);
        if (idx >= 0 && (earliestMatch == null || idx < earliestMatch)) {
          earliestMatch = idx;
          matchLength = word.length;
        }
      }

      if (earliestMatch == null) {
        spans.add(TextSpan(text: text.substring(currentPos), style: baseStyle));
        break;
      }

      if (earliestMatch > currentPos) {
        spans.add(
          TextSpan(
            text: text.substring(currentPos, earliestMatch),
            style: baseStyle,
          ),
        );
      }

      spans.add(
        TextSpan(
          text: text.substring(earliestMatch, earliestMatch + matchLength!),
          style: AppTextStyles.titleMedium(
            color: color,
            fontWeight: FontWeight.bold,
            // backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
      );

      currentPos = earliestMatch + matchLength;
    }

    return RichText(
      maxLines: isQuran ? 3 : 5,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(children: spans, style: baseStyle),
    );
  }

  Future<void> _navigateToSource(SearchMetadata meta) async {
    final quranCtrl = QuranController.instance;
    quranCtrl.state.tabBarController.close();

    if (meta.type == 'quran') {
      Get.to(QuranHome(), transition: Transition.downToUp);
      Future.delayed(const Duration(milliseconds: 500), () {
        final page = meta.details['page'] as int? ?? 1;
        quranCtrl.changeSurahListOnTap(page);
      });
      return;
    }

    final pageNumber = meta.details['page_number'];
    await AiSearchController.instance.openBookPage(
      meta.source,
      pageNumber is int ? pageNumber : null,
    );
  }
}
