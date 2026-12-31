import numpy as np
import pytest

import embed


def test_stopped_work_goes_on_from_the_last_part(tmp_path, monkeypatch):
    monkeypatch.setattr(embed, 'PART', 2)
    seen = []

    def fake(texts, done):
        if done == 2 and len(seen) == 1:
            seen.append(None)
            raise KeyboardInterrupt
        seen.append((tuple(texts), done))
        return np.array([[len(t)] for t in texts], np.float16)

    texts = ['a', 'bb', 'ccc', 'dddd', 'eeeee']
    with pytest.raises(KeyboardInterrupt):
        embed.embed_in_parts(texts, tmp_path, fake)
    out = embed.embed_in_parts(texts, tmp_path, fake)
    assert out.ravel().tolist() == [1, 2, 3, 4, 5]
    assert [s for s in seen if s] == [(('a', 'bb'), 0), (('ccc', 'dddd'), 2), (('eeeee',), 4)]
    assert embed.embed_in_parts(['x', 'yy'], tmp_path, lambda t, _: np.zeros((2, 1))).ravel().tolist() == [0, 0]


def test_ayahs_are_embedded_as_typed_and_tafsirs_with_their_ayah():
    ayah = {'text': 'حَتَّىٰ', 'search': 'حتى إذا أتوا', 'context': 'سورة النمل', 'title': 'سورة النمل ‹ الآية 18', 'matn': 0}
    assert embed.passage_text(ayah, False) == 'حتى إذا أتوا'
    assert embed.passage_text(ayah, True) == 'سورة النمل. حتى إذا أتوا'
