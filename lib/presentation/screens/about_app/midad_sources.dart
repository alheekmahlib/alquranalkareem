import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:get/get.dart';

import '../../../core/utils/helpers/app_text_styles.dart';

/// نموذج بحث مداد ومصادر نصوصه ورخصها.
///
/// ```dart
/// const MidadSourcesText()
/// ```
class MidadSourcesText extends StatelessWidget {
  const MidadSourcesText({super.key});

  static const _model = 'PIRED-Arabic-Retrieval (Abdulrhman Alwehaib)';
  static const _modelLicense = 'CC BY-NC 4.0';

  /// كما في `ORIGINS` في `tools/midad_index/section.py`.
  static const hadithTexts = [
    'برنامج جوامع الكلم (إسلام ويب)',
    'موقع sunnah.com',
    'مدونة OpenITI (CC BY-NC-SA 4.0)',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        for (final text in [
          'midadSourcesIntro'.tr,
          'midadSourcesHadith'.trParams({'names': hadithTexts.join(' · ')}),
          'midadSourcesBooks'.tr,
          'midadSourcesModel'.trParams({
            'name': _model,
            'license': _modelLicense,
          }),
        ])
          Text(text, style: AppTextStyles.titleMedium(fontSize: 16)),
        const Gap(4),
      ],
    );
  }
}
