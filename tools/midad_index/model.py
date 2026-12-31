"""PIRED: تنزيله بنسخة مثبّتة، وتضمين النصوص به.

https://huggingface.co/Abdulrhman-Alwehaib/PIRED-Arabic-Retrieval (CC BY-NC 4.0)
كود النموذج المرفق (trust_remote_code) رُوجع في هذه النسخة: طبقات نموذج فقط، بلا
شبكة ولا ملفات. تغيير REVISION يستلزم مراجعته من جديد.
"""
import hashlib
import pathlib
import urllib.request

import numpy as np

REPO = 'Abdulrhman-Alwehaib/PIRED-Arabic-Retrieval'
REVISION = '57f1999253d7d9b4aa262a48eb683cccf46470db'
FILES = {
    'config.json': '827c207efedc1857dd357a71b66ba1f47de26b8b365af4cbf9709f1ae2531d1b',
    'configuration_pired.py': 'ef91e74e30be6645ff4eaef4c831834954682f42671bde8cb65b59616275514d',
    'model.safetensors': '15efe1f757e7a9d74d2d3b2e27e2766a04b95ec841518b09f9d73f014f3090df',
    'modeling_pired.py': 'e6dc76bce882e21bb4551e81a07b3c55a30a6baf6d45f806399dbeb48caaffa1',
    'tokenizer.json': '4aeaceb8048b8dd81c59ed83d69503f1272ef926e159e8f6b374d79f92ffe854',
    'tokenizer_config.json': 'c785d211dbd5f267ef30b4fe9fdb5cc73fb86438713d9e5e7d8729784adc7b16',
}
QUERY = 'استعلام: '
PASSAGE = 'نص: '
MAX_QUERY = 64
MAX_PASSAGE = 256


def sha256(path):
    with open(path, 'rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def fetch(folder):
    folder = pathlib.Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    for name, digest in FILES.items():
        path = folder / name
        if not path.exists():
            part = path.with_suffix(path.suffix + '.part')
            urllib.request.urlretrieve(f'https://huggingface.co/{REPO}/resolve/{REVISION}/{name}', part)
            part.rename(path)
        if sha256(path) != digest:
            raise SystemExit(f'بصمة {name} لا تطابق النسخة المراجَعة')
    return folder


def load_torch(folder, device, dtype):
    from transformers import AutoModel

    return AutoModel.from_pretrained(folder, trust_remote_code=True, dtype=dtype).to(device).eval()


def tokenizer(folder, limit):
    from tokenizers import Tokenizer

    out = Tokenizer.from_file(str(pathlib.Path(folder) / 'tokenizer.json'))
    out.enable_truncation(limit)
    out.enable_padding(pad_id=0)
    return out


def embed_passages(folder, texts, batch=64, log=None):
    """متجهات 768 بدقة float16، على معالج الرسوم إن وُجد."""
    import torch

    device = 'mps' if torch.backends.mps.is_available() else 'cuda' if torch.cuda.is_available() else 'cpu'
    model = load_torch(folder, device, torch.float32 if device == 'cpu' else torch.float16)
    tok = tokenizer(folder, MAX_PASSAGE)
    out = np.zeros((len(texts), 768), np.float16)
    # المتقارب في الطول معًا، فيقل الحشو.
    order = sorted(range(len(texts)), key=lambda i: -len(texts[i]))
    with torch.no_grad():
        for at in range(0, len(order), batch):
            pick = order[at:at + batch]
            enc = tok.encode_batch([PASSAGE + texts[i] for i in pick])
            ids = torch.tensor([e.ids for e in enc], device=device)
            mask = torch.tensor([e.attention_mask for e in enc], device=device)
            out[pick] = model.embed(ids, mask).cpu().numpy().astype(np.float16)
            if log and at // batch % 50 == 0:
                log(at + len(pick), len(texts))
    return out
