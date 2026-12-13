# مصفوفة تدقيق المكونات (Component Audit Matrix)

> مولَّدة من `lib/app/widgets`. «ملفات تستخدمه» عدد ملفات `lib` التي تذكر أحد أصناف المكوّن؛ «مختبر» وجود اسمه في `test/`.

- المكونات المشتركة: **41** ملفًا، منها **31** مذكورة في الاختبارات.
- مكونات غير مستخدمة خارج ملفها: **1**.

| الملف | الأصناف/الدوال | ملفات تستخدمه | مختبر |
|---|---|---|---|
| academy_action_toolbar.dart | AcademyActionToolbar | 2 | نعم |
| academy_app_bar.dart | AcademyAppBar | 202 | نعم |
| academy_card.dart | AcademyCard | 13 | نعم |
| academy_date_field.dart | AcademyDateField، AcademyDateValueField | 20 | نعم |
| academy_design_metrics.dart | AcademyDesignMetrics | 75 | نعم |
| academy_dropdown.dart | AcademyDropdownFormField، AcademyDropdown | 80 | نعم |
| academy_file_transfer.dart | AcademyFileTransfer | 6 | نعم |
| academy_filter_menu.dart | AcademyFilterMenu | 2 | نعم |
| academy_premium_menu.dart | AcademyPremiumMenu | 21 | نعم |
| academy_scroll_behavior.dart | AcademyScrollBehavior | 1 | — |
| academy_search_select_dialog.dart | AcademySearchSelectDialog | 2 | نعم |
| academy_select_field.dart | AcademySelectField | 40 | نعم |
| academy_ui_kit.dart | AcademySectionHeader، AcademyTableViewport، AcademyStatusBadge | 3 | نعم |
| cloud_required.dart | CloudRequired، InstitutionScoped | 79 | نعم |
| component_studio.dart | ComponentStudio | 1 | نعم |
| dashboard_visual_scope.dart | DashboardVisualOptions، DashboardVisualPrefs، DashboardVisualScope | 10 | نعم |
| discard_changes_guard.dart | DiscardChangesGuard | 55 | نعم |
| friendly_error_widget.dart | FriendlyErrorWidget | 1 | نعم |
| horizon_auto_hide_fab.dart | HorizonAutoHideFab | 0 | نعم |
| horizon_charts.dart | HorizonBarItem، HorizonBarChart | 4 | نعم |
| horizon_color_picker.dart | HorizonColorPicker، horizonPickColor | 1 | نعم |
| horizon_controls.dart | HorizonMenuFace، HorizonMoreFiltersButton | 1 | — |
| horizon_datetime_control.dart | HorizonDateTimeControl | 3 | — |
| horizon_flow.dart | HorizonFlow، RenderHorizonFlow | 116 | نعم |
| horizon_info_chip.dart | HorizonInfoChip | 43 | نعم |
| horizon_motion_list.dart | MotionScope، HorizonPageTransitionsBuilder، HorizonGridView، HorizonStaggerIn… | 59 | نعم |
| horizon_motion_surface.dart | HorizonMotionSurface | 3 | نعم |
| horizon_mountain_art.dart | HorizonMountainPainter | 5 | — |
| horizon_surfaces.dart | HorizonIconBadge، HorizonHero، HorizonPanel، HorizonSectionHeader… | 144 | نعم |
| institution_visual_control_preview.dart | InstitutionVisualControlPreview | 1 | — |
| institution_visual_merge_dialog.dart | InstitutionVisualMergeDialog | 2 | نعم |
| institution_visual_options_card.dart | InstitutionVisualOptionsCard | 1 | — |
| institution_visual_portable_card.dart | InstitutionVisualPortableCard | 1 | — |
| institution_visual_preview.dart | InstitutionVisualPreview | 2 | — |
| institution_visual_sync_card.dart | InstitutionVisualSyncCard | 1 | — |
| performance_diagnostics_screen.dart | FramePerformanceStats، FramePerformanceMonitor، PerformanceDiagnosticsScreen | 2 | نعم |
| premium_analytics.dart | PremiumLearningAnalytics، PremiumQuizAnalytics | 2 | نعم |
| premium_stat_grid.dart | PremiumStat، PremiumStatGrid، PremiumCategoryCount، PremiumDistributionChart | 13 | نعم |
| reference_analytics.dart | ReferenceMetric، ReferenceTrendPoint، ReferenceAnalyticsGrid، ReferenceDonutChart… | 5 | نعم |
| reference_design_shell.dart | ReferenceQuickAction، ReferenceHeroDeck، ReferenceActionTiles، ReferenceSplitLayout… | 13 | نعم |
| timed_tooltip.dart | TimedTooltip | 4 | — |
