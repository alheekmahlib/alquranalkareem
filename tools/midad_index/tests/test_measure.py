from measure import answers, threshold


def test_answer_is_matched_without_marks_or_spelling_variants():
    question = {'answer': 'السواك|يستاك'}
    assert answers(question, 'لأمرتهم بالسِّوَاكِ', strict=False)
    assert not answers(question, 'باب الوضوء', strict=False)
    assert answers({'answer': 'صدقة جارية|فأر'}, 'إلا من صَدَقَةٍ جَارِيَةٍ', strict=False)


def test_strict_rule_is_used_only_when_asked():
    question = {'answer': 'بدر', 'strict': 'بدر.{0,20}هزم'}
    assert answers(question, 'رجل من أهل بدر', strict=False)
    assert not answers(question, 'رجل من أهل بدر', strict=True)
    assert answers({'answer': 'بدر'}, 'يوم بدر', strict=True)


def test_threshold_keeps_the_wanted_share_of_questions():
    assert threshold([0.5, 0.6, 0.7, 0.8], keep=0.75) == 0.6
    assert threshold([0.5, 0.6, 0.7, 0.8], keep=1) == 0.5
