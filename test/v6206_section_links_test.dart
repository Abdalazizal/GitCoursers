import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/home_section_links.dart';

/// V6.206 functional sweep: menu entries whose function exists elsewhere must
/// open that screen, not the generic records template. Each link is pinned to
/// the menu data by id AND title so a reordered menu cannot mis-link silently.
void main() {
  final seed =
      jsonDecode(File('assets/data/sections_seed.json').readAsStringSync())
          as Map<String, dynamic>;
  final titles = <String, String>{
    for (final section in seed['sections'] as List)
      for (final child in (section as Map)['children'] as List)
        (child as Map)['id'] as String: child['title'] as String,
  };

  test('every linked entry exists in the menu with the expected title', () {
    const expected = {
      'section_06_item_03': 'الاختبارات النهائية',
      'section_06_item_04': 'الأسئلة العشوائية',
      'section_06_item_05': 'مستويات الصعوبة',
      'section_06_item_07': 'تحليل الأخطاء',
      'section_06_item_08': 'إعادة المحاولة',
      'section_09_item_05': 'قنوات الإرسال',
      'section_09_item_06': 'البريد',
      'section_09_item_07': 'واتساب',
      'section_10_item_01': 'المحادثات',
      'section_10_item_02': 'شرح الدروس',
      'section_10_item_03': 'التلخيص',
      'section_10_item_04': 'توليد الأسئلة',
      'section_10_item_05': 'خطة المذاكرة',
      'section_10_item_06': 'البحث الدلالي',
      'section_10_item_07': 'المصادر',
      'section_10_item_08': 'الخصوصية',
      'section_10_item_09': 'مراجعة المخرجات',
      'section_11_item_01': 'نقاط الخبرة',
      'section_11_item_02': 'الشارات',
      'section_11_item_03': 'المستويات',
      'section_11_item_04': 'سلسلة الالتزام',
      'section_11_item_05': 'الشهادات',
      'section_11_item_06': 'لوحة الشرف',
      'section_11_item_07': 'سجل التعلم',
      'section_11_item_08': 'خارطة المهارات',
      'section_12_item_01': 'المنتديات',
      'section_12_item_02': 'المجموعات',
      'section_12_item_03': 'الرسائل',
      'section_12_item_04': 'الأسئلة والأجوبة',
      'section_12_item_05': 'الفعاليات',
      'section_12_item_06': 'التعاون',
      'section_12_item_07': 'الإبلاغ',
      'section_12_item_08': 'الإشراف',
      'section_13_item_03': 'الفرق',
      'section_13_item_04': 'ملفات التسليم',
      'section_13_item_05': 'مراجعة الأقران',
      'section_13_item_06': 'تقييم المشرف',
      'section_13_item_08': 'معرض الأعمال',
      'section_14_item_01': 'بيانات الحساب',
      'section_14_item_02': 'البريد',
      'section_14_item_03': 'الأجهزة',
      'section_14_item_04': 'الأمان',
      'section_14_item_05': 'البصمة',
      'section_14_item_06': 'الوجه',
      'section_14_item_07': 'الخصوصية',
      'section_14_item_08': 'الإنجازات',
      'section_14_item_09': 'التفضيلات',
      'section_15_item_01': 'المظهر',
      'section_15_item_03': 'إمكانية الوصول',
      'section_15_item_04': 'التخزين',
      'section_15_item_05': 'المزامنة',
      'section_15_item_06': 'النسخ الاحتياطي',
      'section_15_item_07': 'الاستعادة',
      'section_15_item_08': 'الإشعارات',
      'section_15_item_02': 'اللغة',
      'section_15_item_09': 'الدعم',
      'section_15_item_10': 'حول التطبيق',
    };
    expect(HomeSectionLinks.byChild.keys.toSet(), expected.keys.toSet());
    for (final entry in expected.entries) {
      expect(titles[entry.key], entry.value, reason: entry.key);
    }
  });

  test('settings entries open their real screens', () {
    expect(HomeSectionLinks.forChild('section_15_item_01'),
        LinkedScreen.appearance);
    expect(HomeSectionLinks.forChild('section_15_item_04'),
        LinkedScreen.libraryStorage);
    expect(HomeSectionLinks.forChild('section_15_item_05'),
        LinkedScreen.workspaceSync);
    expect(HomeSectionLinks.forChild('section_15_item_06'),
        LinkedScreen.workspaceBackup);
    expect(HomeSectionLinks.forChild('section_15_item_07'),
        LinkedScreen.workspaceRestore);
    expect(HomeSectionLinks.forChild('section_15_item_08'),
        LinkedScreen.notifications);
  });

  test('achievement entries open the institution achievement screens', () {
    for (final id in [
      'section_11_item_02',
      'section_11_item_03',
      'section_11_item_06'
    ]) {
      expect(HomeSectionLinks.forChild(id), LinkedScreen.recognition,
          reason: id);
    }
    expect(HomeSectionLinks.forChild('section_11_item_01'),
        LinkedScreen.participationWallet);
    expect(HomeSectionLinks.forChild('section_14_item_08'),
        LinkedScreen.participationWallet);
    expect(HomeSectionLinks.forChild('section_11_item_05'),
        LinkedScreen.certificates);
  });

  test('library storage tab matches the library menu order', () {
    expect(titles['section_07_item_0${HomeSectionLinks.libraryStorageTab + 1}'],
        'إدارة التخزين');
  });

  test('channel entries open the channels tab; others the notifications tab',
      () {
    expect(HomeSectionLinks.notificationTabFor('section_09_item_06'),
        HomeSectionLinks.channelsTab);
    expect(HomeSectionLinks.notificationTabFor('section_09_item_01'),
        HomeSectionLinks.notificationsTab);
  });

  test('every community entry has a focus', () {
    for (final id in HomeSectionLinks.byChild.entries
        .where((e) => e.value == LinkedScreen.community)
        .map((e) => e.key)) {
      expect(HomeSectionLinks.communityFocus.containsKey(id), isTrue,
          reason: id);
    }
    expect(HomeSectionLinks.communityFocus.length, 8);
  });
}
