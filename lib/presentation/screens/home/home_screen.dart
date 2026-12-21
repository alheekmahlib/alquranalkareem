import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gap/gap.dart';
import 'package:get/get.dart';

import '../../../core/utils/helpers/ui_style.dart';
import '/core/utils/constants/extensions/extensions.dart';
import '/presentation/controllers/general/general_controller.dart';
import '../../../core/tour/home_tour_script.dart';
import '/core/widgets/tab_bar_widget.dart';
import '../../controllers/home_tour_controller.dart';
import '../../controllers/theme_controller.dart';
import 'widgets/ai_section.dart';
import 'widgets/books_section.dart';
import 'widgets/daily_zeker.dart';
import 'widgets/hijri_widget.dart';
import 'widgets/quran_section.dart';

class HomeScreen extends StatelessWidget {
  HomeScreen({super.key});

  /// يشغّل جولة الصفحة الرئيسية تلقائياً أول مرة بعد جاهزية المحتوى
  /// اليومي — المنطق كله في HomeTourController.
  final homeTourCtrl = HomeTourController.instance;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return GetBuilder<ThemeController>(
      builder: (_) {
        return ScreenUtilInit(
          child: Scaffold(
            backgroundColor: Theme.of(context).colorScheme.primary,
            body: SafeArea(
              child: Container(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Stack(
                  children: [
                    context.customOrientation(
                      ListView(
                        controller: GeneralController
                            .instance
                            .state
                            .homeScrollController,
                        padding: EdgeInsets.only(
                          top: ui.showSideLines ? 80 : 60,
                        ),
                        children: [
                          HijriWidget(),
                          const Gap(16),
                          AiSection(),
                          QuranSection(),
                          const Gap(16),
                          DailyZeker(),
                          const Gap(16),
                          const BooksSection(),
                          const Gap(16),
                        ],
                      ),
                      SingleChildScrollView(
                        controller: GeneralController
                            .instance
                            .state
                            .homeScrollController,
                        padding: EdgeInsets.only(
                          top: ui.showSideLines ? 80 : 60,
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    children: [
                                      HijriWidget(),
                                      const Gap(8),
                                      DailyZeker(),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    children: [
                                      AiSection(),
                                      const Gap(8),
                                      QuranSection(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const Gap(16),
                            const BooksSection(),
                            const Gap(16),
                          ],
                        ),
                      ),
                    ),
                    TopBarWidget(
                      isHomeChild: false,
                      isQuranSetting: false,
                      isNotification: true,
                      notificationButtonKey: HomeTourKeys.notifications,
                      tabBarController:
                          GeneralController.instance.state.tabBarController,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
