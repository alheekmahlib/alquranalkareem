part of '../ai_search.dart';

/// ملفات الإصدار الثالث من بحث مداد على الجهاز.
///
/// يكتبه `tools/midad_index/release.py`، فلا يُعدَّل يدويًا.
abstract final class SearchFiles {
  static const model = SearchFile(
    name: 'model.onnx',
    tag: 'semantic_shared_v3',
    bytes: 86428370,
    downloadBytes: 81263205,
    sha256: 'c967f36bbc2594d18257bb437b9d675e854bf0a073f36e123092e983ea4a2cd5',
  );
  static const tokenizer = SearchFile(
    name: 'tokenizer.json',
    tag: 'semantic_shared_v3',
    bytes: 1752831,
    downloadBytes: 548371,
    sha256: '1e92f9ef57925a0d04969834afca1eaf97b7d72e884cf8b1ad83f197199e0d1c',
  );
  static const sections = {
    'quran_tafsir': SearchFile(
      name: 'quran_tafsir.sqlite',
      tag: 'semantic_quran_tafsir_v3',
      bytes: 178733056,
      downloadBytes: 64266422,
      sha256:
          '7c55b2364a3763d3cb240e3d7e5fd607ea7221284fc3f57e0746cb8211fd0571',
    ),
    'hadith': SearchFile(
      name: 'hadith.sqlite',
      tag: 'semantic_hadith_v3',
      bytes: 61366272,
      downloadBytes: 15848556,
      sha256:
          'd8e5d959f3b46538d8bf7757b0119bf81aa4c97a800dff1abb851bf7e718c8bd',
    ),
    'aqeedah': SearchFile(
      name: 'aqeedah.sqlite',
      tag: 'semantic_aqeedah_v3',
      bytes: 5578752,
      downloadBytes: 1823331,
      sha256:
          'b4a66c42176877cec2064d15bf2cb64b5eccc1237b41804831f46b7e16abeba0',
    ),
    'fiqh': SearchFile(
      name: 'fiqh.sqlite',
      tag: 'semantic_fiqh_v3',
      bytes: 89473024,
      downloadBytes: 27994168,
      sha256:
          '028e1a75ef7d4759f25593896907b34a10d168219f8ba2c4ec19d5890c509804',
    ),
    'seerah': SearchFile(
      name: 'seerah.sqlite',
      tag: 'semantic_seerah_v3',
      bytes: 143687680,
      downloadBytes: 44848874,
      sha256:
          'b79c001cf4238da0a7d9cdd843fd54c4cd99bd5bfd812011ed42ce56e5308644',
    ),
  };
}
