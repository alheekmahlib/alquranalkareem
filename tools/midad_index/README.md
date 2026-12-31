# فهرس بحث مداد دون إنترنت (الصيغة 3)

يبني ملفات البحث التي ينزّلها التطبيق: نموذجًا يحوّل السؤال إلى متجه، وملف SQLite لكل قسم.
لا يكتب النموذج نصًّا ولا جوابًا، والنصوص تُحفظ وتُعرض كما هي في كتبها.

## التشغيل

```bash
uv venv --python 3.12 .work/venv && uv pip install --python .work/venv/bin/python -r requirements.txt
export MIDAD_SOURCE=…    # مجلد books.db وseerah.db وhadith.db من خادم البحث
export MIDAD_LIBRARY=…   # مجلد كتب المكتبة ‎<رقم>.json من إصدارات Islamic_database
```

| الخطوة | الأمر | المدة على Apple M4 |
|---|---|---|
| الاختبارات | `python -m pytest tests` | ثانية |
| المتجهات | `python embed.py hadith text` ومثله لكل قسم | نحو ساعة ونصف للأقسام كلها بالصيغتين |
| النموذج | `python build_model.py aqeedah=… hadith=… fiqh=… seerah=…` | دقيقة |
| الأقسام | `python build_section.py aqeedah hadith fiqh seerah` | دقيقتان |
| الفحص | `python verify.py ../../assets/json/collections_v2.json` | دقيقة |
| القياس | `python measure.py --gate` | دقيقة |
| ملفات الإصدار | `python release.py` ثم `dart format` على الملف المكتوب | دقيقة |
| بيانات اختبار التطبيق | `python fixture.py ../../test/fixtures/midad` ثم `python fixture.py --full .work/parity` | نصف دقيقة |

الصيغة لكل قسم `text` (النص وحده) أو `title` (العنوان ثم النص) أو `both` (وسط المتجهين)، ويقارنها `choose.py` بأسئلة الضبط وحدها. المخرجات في `.work/out`، ولا تُحفظ في git.

## الملفات

- `stem.py`: كلمات البحث. تطابق خادم البحث، ويختبرها التطبيق بـ `tests/data/stem_cases.json`.
- `library.py` و`source.py`: قراءة الكتب والأحاديث. `chunking.py`: التقطيع عند العناوين والجمل.
- `section.py`: صيغة الملف والبحث المرجعي فيه. نسخة Dart يجب أن تعطي النتائج نفسها.
- `fixture.py`: قسم صغير بنتائجه لاختبارات Dart، ونتائج الأسئلة كلها لاختبار المطابقة الكامل `test/midad_offline_parity_test.dart`.
- `release.py`: يضغط المخرجات، ويكتب أسماءها ووسومها وأحجامها وبصماتها في `services/search_files.dart`. لا يرفع شيئًا.
- `questions/`: أسئلة القياس. كُتبت آليًا وراجعها صاحب التطبيق، وكذلك المرادفات في `stem.py`.

## تجربة التنزيل محليًا

اعرض الملفات بترتيب `<الوسم>/<الاسم>.gz` من خادم محلي، ثم شغّل التطبيق عليه:

```bash
flutter run --dart-define=MIDAD_FILES=http://127.0.0.1:8765
```

## المصادر والرخص

- النموذج: [PIRED-Arabic-Retrieval](https://huggingface.co/Abdulrhman-Alwehaib/PIRED-Arabic-Retrieval)، CC BY-NC 4.0. **غير تجاري**، ويجب ذكر مصدره وأنه عُدّل: صُغّر إلى 4 بت وأُضيف إليه إسقاط إلى 256 بُعدًا.
- الأحاديث: مصدر النص الرقمي محفوظ مع كل حديث، ويجب أن يظهر معه.
- الكتب: نصوص مكتبة التطبيق. لا تُفهرس مقدمات المحققين ولا حواشيهم، وتبقى في الكتاب كاملًا داخل المكتبة.
