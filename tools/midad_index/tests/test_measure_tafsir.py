from measure import covers


def test_an_answer_is_any_text_about_its_ayah():
    assert covers('2:184', ['2:184', '2:185'])
    assert covers('27:17-19', ['27:18'])
    assert not covers('27:17-19', ['27:20'])
    assert not covers('2:18', ['27:18'])
