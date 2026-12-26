part of '../quran.dart';

/// أرقام الآيات تختلف من رواية إلى أخرى، فكل ما يُحفظ أو يُشارك (الإشارات
/// وقوائم التشغيل وآية اليوم والروابط) يُكتب بعدّ حفص، ويُحوَّل عند العرض إلى
/// آية الرواية المعروضة.
extension RiwayahAyahExtension on AyahModel {
  /// هل تقابل هذه الآية آية حفص [hafsUq] (1–6236)؟
  bool matchesHafsUq(int hafsUq) =>
      (hafsFirstUQ <= hafsUq && hafsUq <= hafsLastUQ) ||
      // بسملة الفاتحة آية في حفص؛ تقابلها أول آية في غيره.
      (hafsUq == 1 && ayahUQNumber == 1);
}

/// آيات [ayahs] المقابلة لنطاق من حفص [fromHafsUq]–[toHafsUq]، أو null إن لم
/// يقابله شيء.
({AyahModel first, AyahModel last})? ayahRangeOfHafs(
  List<AyahModel> ayahs,
  int fromHafsUq,
  int toHafsUq,
) {
  final first = ayahs.firstWhereOrNull((a) => a.matchesHafsUq(fromHafsUq));
  // قد تُقسم آية من حفص آيتين، فالنطاق ينتهي بآخرهما.
  final last = ayahs.reversed.toList().firstWhereOrNull(
    (a) => a.matchesHafsUq(toHafsUq),
  );
  if (first == null || last == null) return null;
  return (first: first, last: last);
}
