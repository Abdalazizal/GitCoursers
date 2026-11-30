#!/usr/bin/env python3
"""Trains the on-device intent model (V6.207): an Arabic sentence -> which of
the app's 134 systems the learner wants (or "none").

Model: multinomial logistic regression over hashed features (word unigrams,
word bigrams, and character 2-4 grams inside each word), trained with
mini-batch Adam and L2. Weights are quantized to int8 and written to
assets/ai/intent_model.json, which lib/core/ai/intent_model.dart reads.
Hashing is FNV-1a over UTF-8 computed with plain arithmetic, so Dart on
Android and on the web produces the same buckets.

Evaluation is on intent_data.TEST, sentences written separately and never
trained on. The metrics go into the model file and into
docs/execution/AI_MODEL_REPORT.md.

    python3 tool/ai/train_intent_model.py
"""
import base64
import datetime
import json
import os
import random
import re
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import intent_data as data  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
BUCKETS = 4096
NONE = '__none__'
SEED = 207


def normalize(text):
    text = re.sub(r'[ً-ٰٟ]', '', text)
    text = re.sub(r'[أإآ]', 'ا', text)
    text = text.replace('ى', 'ي').replace('ة', 'ه').replace('ـ', '').lower()
    # Letters, digits and _ stay; everything else separates words. Dart uses
    # [\p{L}\p{N}_] for the same set (its \w is ASCII only).
    text = ''.join(c if (c.isalnum() or c == '_') else ' ' for c in text)
    return ' '.join(text.split())


def fnv1a(s):
    h = 2166136261
    for b in s.encode('utf-8'):
        low = h % 256
        h = h - low + (low ^ b)
        h = (h * 403 + (h % 256) * 16777216) % 4294967296
    return h


def features(text):
    words = normalize(text).split(' ')
    words = [w for w in words if w]
    keys = set()
    for w in words:
        keys.add('w:' + w)
        padded = '<' + w + '>'
        for n in (2, 3, 4):
            for i in range(len(padded) - n + 1):
                keys.add('c:' + padded[i:i + n])
    for a, b in zip(words, words[1:]):
        keys.add('b:' + a + '_' + b)
    return sorted({fnv1a(k) % BUCKETS for k in keys})


def dataset():
    rng = random.Random(SEED)
    examples = []
    for label, phrases in data.TRAIN.items():
        for p in phrases:
            for t in data.TEMPLATES:
                examples.append((t.format(p=p), label))
            for _ in range(4):
                filler = rng.choice(data.FILLERS)
                text = rng.choice(data.TEMPLATES).format(p=p)
                examples.append((f'{text} {filler}' if rng.random() < .5 else f'{filler} {text}', label))
    for p in data.NONE:
        for t in rng.sample(data.TEMPLATES, 4) + ['{p}']:
            examples.append((t.format(p=p), NONE))
    rng.shuffle(examples)
    return examples


def matrix(rows):
    x = np.zeros((len(rows), BUCKETS), dtype=np.float32)
    for i, idx in enumerate(rows):
        if idx:
            x[i, idx] = 1.0 / np.sqrt(len(idx))
    return x


def softmax(z):
    z = z - z.max(axis=1, keepdims=True)
    e = np.exp(z)
    return e / e.sum(axis=1, keepdims=True)


def train(examples, classes, epochs=int(os.environ.get('EPOCHS', 30)), batch=256, lr=0.02,
          l2=float(os.environ.get('L2', 1e-5))):
    rng = np.random.default_rng(SEED)
    index = {c: i for i, c in enumerate(classes)}
    feats = [features(t) for t, _ in examples]
    y = np.array([index[l] for _, l in examples])
    w = np.zeros((BUCKETS, len(classes)), dtype=np.float32)
    b = np.zeros(len(classes), dtype=np.float32)
    mw, vw, mb, vb = np.zeros_like(w), np.zeros_like(w), np.zeros_like(b), np.zeros_like(b)
    step = 0
    for _ in range(epochs):
        order = rng.permutation(len(examples))
        for start in range(0, len(order), batch):
            ids = order[start:start + batch]
            x = matrix([feats[i] for i in ids])
            p = softmax(x @ w + b)
            p[np.arange(len(ids)), y[ids]] -= 1
            p /= len(ids)
            gw = x.T @ p + l2 * w
            gb = p.sum(axis=0)
            step += 1
            for g, m, v, prm in ((gw, mw, vw, w), (gb, mb, vb, b)):
                m *= 0.9
                m += 0.1 * g
                v *= 0.999
                v += 0.001 * g * g
                prm -= lr * (m / (1 - 0.9 ** step)) / (np.sqrt(v / (1 - 0.999 ** step)) + 1e-8)
    return w, b


def evaluate(w, b, classes, threshold, sentences):
    rows = []
    for label, text in sentences:
        probs = softmax(matrix([features(text)]) @ w + b)[0]
        order = np.argsort(-probs)
        top = [classes[i] for i in order[:3]]
        best, conf = top[0], float(probs[order[0]])
        answered = best if best != NONE and conf >= threshold else None
        rows.append({'text': text, 'label': label, 'top3': top, 'confidence': round(conf, 3), 'answer': answered})
    in_scope = [r for r in rows if r['label']]
    out_scope = [r for r in rows if not r['label']]
    return rows, {
        'test_sentences': len(rows),
        'in_scope': len(in_scope),
        'top1_accuracy': round(sum(r['top3'][0] == r['label'] for r in in_scope) / len(in_scope), 3),
        'top3_accuracy': round(sum(r['label'] in r['top3'] for r in in_scope) / len(in_scope), 3),
        'answered_correctly': round(sum(r['answer'] == r['label'] for r in in_scope) / len(in_scope), 3),
        'answered_wrongly': round(sum(r['answer'] not in (None, r['label']) for r in in_scope) / len(in_scope), 3),
        'out_of_scope': len(out_scope),
        'out_of_scope_rejected': round(sum(r['answer'] is None for r in out_scope) / max(1, len(out_scope)), 3),
    }


def write_report(m, rows, n_examples, n_classes):
    pct = lambda x: f'{round(x * 100)}%'
    misses = [r for r in rows if r['label'] and r['top3'][0] != r['label']]
    lines = [
        '# تقرير نموذج الذكاء الاصطناعي على الجهاز (فهم الطلب)', '',
        '> مولَّد بواسطة `tool/ai/train_intent_model.py`. أي إعادة تدريب تعيد كتابة هذا الملف.', '',
        '## ما هو',
        'نموذج تعلم آلي مُدرَّب يفهم جملة عربية يكتبها المستخدم في البحث الشامل، مثل «بدي أشوف علاماتي» أو «لخص لي الدرس»، ويقترح النظام المقصود من أنظمة التطبيق الـ134.',
        '- يعمل كاملًا على الجهاز: لا يُرسل ما يكتبه المستخدم، ولا يحتاج مفتاحًا ولا اتصالًا.',
        '- لا يقترح إلا الأنظمة الظاهرة للمستخدم؛ المخفي والمعطل لا يظهران أبدًا.',
        '- إذا لم يكن واثقًا، أو كان الطلب خارج نطاق التطبيق، لا يقترح شيئًا مؤكدًا.', '',
        '## كيف دُرِّب',
        f'- **النوع:** انحدار لوجستي متعدد الفئات ({n_classes} فئة = 134 نظامًا + «خارج النطاق»).',
        '- **الخصائص:** كلمات، وأزواج كلمات، ومقاطع حروف من 2 إلى 4، مُجزّأة في 4096 خانة (FNV-1a).',
        '- **التدريب:** Adam مع تنظيم L2، والأوزان مضغوطة إلى int8 (نحو 740 ك.ب).',
        f'- **البيانات:** عبارات كُتبت يدويًا لكل نظام بالفصحى ولهجات يمنية وخليجية وشامية ومصرية («اشتي»، «بدي»، «أبغى»، «عايز»)، تُلف في قوالب طلب، وتُضاف إليها كلمات حشو يتعلم النموذج تجاهلها. المجموع {n_examples} مثالًا.',
        '- **التحقق من التطابق:** اختبار `test/v6207_intent_model_test.dart` يثبت أن التطبيق (Dart) يحسب التطبيع والتجزئة وأفضل ثلاثة اقتراحات مطابقة تمامًا لما يحسبه سكربت التدريب (Python)، على الهاتف والويب.', '',
        '## الدقة (على جمل لم يرها النموذج)',
        '`FINAL_TEST` جمل طبيعية كُتبت قبل أي ضبط للنموذج، ولم تُستخدم في التدريب ولا في الضبط. الضبط تم على مجموعة منفصلة (`TEST`)، ونتيجتها في الجدول للمقارنة فقط؛ وهي متفائلة لأن الضبط استند إليها.', '',
        '| المقياس | الاختبار النهائي | مجموعة الضبط |', '|---|---:|---:|',
        f"| جمل داخل النطاق | {m['in_scope']} | {m['tuning_set']['in_scope']} |",
        f"| الاقتراح الأول صحيح | {pct(m['top1_accuracy'])} | {pct(m['tuning_set']['top1_accuracy'])} |",
        f"| الصحيح ضمن أول ثلاثة | {pct(m['top3_accuracy'])} | {pct(m['tuning_set']['top3_accuracy'])} |",
        f"| أجاب بثقة وأصاب | {pct(m['answered_correctly'])} | {pct(m['tuning_set']['answered_correctly'])} |",
        f"| أجاب بثقة وأخطأ | {pct(m['answered_wrongly'])} | {pct(m['tuning_set']['answered_wrongly'])} |",
        f"| جمل خارج النطاق رُفضت | {pct(m['out_of_scope_rejected'])} من {m['out_of_scope']} | {pct(m['tuning_set']['out_of_scope_rejected'])} من {m['tuning_set']['out_of_scope']} |",
        '', f"عتبة الثقة {m['threshold']}. تحتها يعرض البحث الاقتراحات دون تأكيد، ونتائج البحث بالعنوان تبقى ظاهرة دائمًا.", '',
        '## أخطاء الاختبار النهائي كما هي', '', '| الجملة | المقصود | أول ثلاثة اقتراحات |', '|---|---|---|',
    ] + [f"| {r['text']} | {r['label']} | {'، '.join(r['top3'])} |" for r in misses] + [
        '', '## حدوده (بصراحة)',
        '- مجموعة الاختبار صغيرة (عشرات الجمل)، فالأرقام تقديرية. القياس الحقيقي يأتي من استخدام فعلي.',
        '- لا يفهم بيانات المستخدم ولا يجيب عن أسئلة المحتوى؛ وظيفته التوجيه إلى النظام الصحيح.',
        '- الإجابة عن أسئلة الدروس وتلخيصها وتوليد الأسئلة يتولاها مساعد الدرس على الخادم بمزود خارجي عند تهيئته، أو ملخص استخراجي محلي دونه.',
        '- لتحسينه: أضف عبارات حقيقية إلى `tool/ai/intent_data.py` ثم شغّل السكربت، وسيُحدَّث النموذج والتقرير والاختبار.',
    ]
    open(os.path.join(ROOT, 'docs', 'execution', 'AI_MODEL_REPORT.md'), 'w', encoding='utf-8').write('\n'.join(lines) + '\n')


def main():
    examples = dataset()
    classes = sorted(data.TRAIN) + [NONE]
    w, b = train(examples, classes)
    scale = float(np.abs(w).max()) / 127.0
    wq = np.clip(np.round(w / scale), -127, 127).astype(np.int8)
    wd = wq.astype(np.float32) * scale
    threshold = 0.35
    _, dev = evaluate(wd, b, classes, threshold, data.TEST)
    rows, metrics = evaluate(wd, b, classes, threshold, data.FINAL_TEST)
    metrics['tuning_set'] = dev
    train_acc = float(np.mean([classes[int(np.argmax(matrix([features(t)]) @ wd + b))] == l
                               for t, l in random.Random(1).sample(examples, 600)]))
    metrics['train_accuracy_sample'] = round(train_acc, 3)
    metrics['threshold'] = threshold
    model = {
        'kind': 'shca_intent_logreg_v1', 'buckets': BUCKETS, 'ngrams': [2, 4],
        'classes': classes, 'none': NONE, 'threshold': threshold,
        'scale': scale, 'bias': [round(float(x), 6) for x in b],
        'weights': base64.b64encode(wq.tobytes()).decode(),
        'trained': datetime.date.today().isoformat(),
        'examples': len(examples), 'metrics': metrics,
    }
    os.makedirs(os.path.join(ROOT, 'assets', 'ai'), exist_ok=True)
    json.dump(model, open(os.path.join(ROOT, 'assets', 'ai', 'intent_model.json'), 'w'), separators=(',', ':'))
    json.dump({'metrics': metrics, 'rows': rows}, open(os.path.join(ROOT, 'tool', 'ai', 'evaluation.json'), 'w'),
              ensure_ascii=False, indent=1)
    # Reference vectors so the Dart test can prove identical hashing.
    probe = ['اشتي ادخل على الدرس', 'كم جبت في الاختبار', 'وضع ليلي', 'Python كود']
    json.dump({'probes': [{'text': t, 'normalized': normalize(t), 'buckets': features(t)} for t in probe]},
              open(os.path.join(ROOT, 'test', 'fixtures', 'intent_hash_probes.json'), 'w'), ensure_ascii=False, indent=1)
    write_report(metrics, rows, len(examples), len(classes))
    print(json.dumps(metrics, ensure_ascii=False))
    for r in rows:
        if r['label'] and r['top3'][0] != r['label']:
            print('MISS', r['label'], r['text'], r['top3'], r['confidence'])


if __name__ == '__main__':
    main()
