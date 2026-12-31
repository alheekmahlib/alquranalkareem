"""يبني ملفي النموذج للتطبيق: model.onnx (4 بت، ناتجه 256) وtokenizer.json مصغّرًا.

يحتاج متجهات الأقسام كلها (embed.py)، فمنها تُحسب مصفوفة الإسقاط من 768 إلى 256.
الإسقاط والتطبيع داخل النموذج، فلا يحتاج التطبيق إلى حسابهما.

    python build_model.py <الصيغة المختارة لكل قسم: aqeedah=text hadith=title …>
"""
import json
import logging
import sys
import unicodedata

import numpy as np

import model
from embed import WORK, load_vectors
from section import DIM

OUT = WORK / 'out'
SAMPLE = 20_000


def projection(variants):
    """اتجاهات التباين الأكبر بلا توسيط. لكل قسم الوزن نفسه مهما كبر."""
    total = np.zeros((768, 768))
    for section, variant in sorted(variants.items()):
        x = load_vectors(section, variant)
        x = x[:: max(1, len(x) // SAMPLE)].astype(np.float64)
        total += x.T @ x / len(x)
    values, axes = np.linalg.eigh(total)
    axes = axes[:, ::-1][:, :DIM]
    # الإشارة اختيارية رياضيًا، فتُثبَّت ليخرج الملف نفسه كل مرة.
    axes = axes * np.sign(axes[np.abs(axes).argmax(axis=0), range(DIM)])
    print(f'تحفظ {DIM} بُعدًا {np.sort(values)[::-1][:DIM].sum() / values.sum():.1%} من التباين')
    return axes.astype(np.float32)


def project(vectors, axes):
    out = np.asarray(vectors, np.float32) @ axes
    return out / np.linalg.norm(out, axis=1, keepdims=True)


def export(folder, axes, path):
    import onnx
    import torch
    from onnxruntime.quantization import QuantFormat
    from onnxruntime.quantization.matmul_nbits_quantizer import DefaultWeightOnlyQuantConfig, MatMulNBitsQuantizer

    class Query(torch.nn.Module):
        def __init__(self):
            super().__init__()
            self.encoder = model.load_torch(folder, 'cpu', torch.float32)
            self.axes = torch.nn.Parameter(torch.tensor(axes), requires_grad=False)

        def forward(self, input_ids, attention_mask):
            hidden = self.encoder.embed(input_ids, attention_mask)
            return torch.nn.functional.normalize(torch.matmul(hidden, self.axes), dim=-1)

    full = WORK / 'full.onnx'
    ids = torch.randint(5, 60_000, (2, 9))
    mask = torch.ones_like(ids)
    mask[1, 6:] = 0
    # المصدّر القديم وopset 20: أداة التكميم ترفع ما دون 21 دون تحويل صيغه القديمة.
    torch.onnx.export(
        Query(), (ids, mask), full, input_names=['input_ids', 'attention_mask'], output_names=['embedding'],
        dynamic_axes={'input_ids': {0: 'batch', 1: 'length'}, 'attention_mask': {0: 'batch', 1: 'length'}, 'embedding': {0: 'batch'}},
        opset_version=20, dynamo=False,
    )
    quantizer = MatMulNBitsQuantizer(onnx.load(full), algo_config=DefaultWeightOnlyQuantConfig(
        block_size=32, is_symmetric=False, accuracy_level=4, quant_format=QuantFormat.QOperator,
        op_types_to_quantize=('MatMul', 'Gather'), quant_axes=(('MatMul', 0), ('Gather', 1)),
    ))
    logging.getLogger('onnxruntime.quantization.matmul_nbits_quantizer').setLevel(logging.WARNING)
    quantizer.process()
    quantizer.model.save_model_to_file(str(path), False)


def small_tokenizer(folder):
    """المفردات وقواعد الدمج وجدول NFKC لما قد يُكتب في سؤال، بلا بقية ملف HF."""
    source = json.loads((folder / 'tokenizer.json').read_text('utf8'))
    vocab = sorted(source['model']['vocab'], key=source['model']['vocab'].get)
    ids = source['model']['vocab']
    merges = [m.split(' ') if isinstance(m, str) else m for m in source['model']['merges']]
    replace = {
        n['pattern']['String']: n['content']
        for n in source['normalizer']['normalizers']
        if n['type'] == 'Replace' and 'String' in n['pattern']
    }
    ranges = [(0xA0, 0x100), (0x2000, 0x2150), (0xFB50, 0xFE00), (0xFE70, 0xFF00), (0xFF00, 0xFFF0)]
    nfkc = {
        chr(c): unicodedata.normalize('NFKC', chr(c))
        for a, b in ranges for c in range(a, b)
        if unicodedata.normalize('NFKC', chr(c)) != chr(c)
    }
    return {'vocab': vocab, 'merges': [[ids[a], ids[b]] for a, b in merges], 'sub': replace, 'nfkc': nfkc}


class Onnx:
    """النموذج كما يشغّله التطبيق."""

    def __init__(self, path=OUT / 'model.onnx', folder=WORK / 'pired'):
        import onnxruntime

        options = onnxruntime.SessionOptions()
        options.intra_op_num_threads = 2
        self.session = onnxruntime.InferenceSession(str(path), options)
        self.tokenizer = model.tokenizer(folder, model.MAX_QUERY)

    def __call__(self, question):
        ids = np.array([self.tokenizer.encode(model.QUERY + question).ids], np.int64)
        return self.session.run(None, {'input_ids': ids, 'attention_mask': np.ones_like(ids)})[0][0]


def main(pairs):
    variants = dict(p.split('=') for p in pairs)
    folder = model.fetch(WORK / 'pired')
    OUT.mkdir(exist_ok=True)
    axes = projection(variants)
    np.save(WORK / 'axes.npy', axes)
    (WORK / 'variants.json').write_text(json.dumps(variants))
    export(folder, axes, OUT / 'model.onnx')
    (OUT / 'tokenizer.json').write_text(json.dumps(small_tokenizer(folder), ensure_ascii=False, separators=(',', ':')), 'utf8')
    for name in ('model.onnx', 'tokenizer.json'):
        print(name, (OUT / name).stat().st_size, model.sha256(OUT / name))


if __name__ == '__main__':
    main(sys.argv[1:])
