"""Writes docs/API.md: every public function with the comment above it in the source. Run after changing a comment or a function."""
import re
from pathlib import Path
R = Path(__file__).resolve().parent.parent; S = R / 'source/GMCutoutPlayer_gml/scripts'
GROUPS = [('Loading', 'CutoutPlayer_load', 'cutout_load', 'cutout_set_filter'), ('Characters', 'CutoutPlayer', 'cutout_create', 'cutout_destroy'),
    ('Playing', 'CutoutPlayer', 'cutout_play', 'cutout_get_animation_info'), ('Skins, variants, hidden parts', 'CutoutPlayer', 'cutout_set_skin', 'cutout_part_set_visible'),
    ('Parts and places', 'CutoutPlayer', 'cutout_part_move', 'cutout_part_at'), ('Drawing', 'CutoutPlayer_draw', None, None)]
def functions(name):
    out, note = [], []
    for line in (S / name / (name + '.gml')).read_text(encoding='utf-8').split('\n'):
        m = re.match(r'function (cutout_\w+)\((.*)\) \{', line)
        if line.startswith('///'): note.append(line[3:].strip())
        else:
            if m: out.append((m[1], m[2].replace('xx', 'x').replace('yy', 'y').replace('delta_time / 1000000', 'real time'), note))
            note = []
    return out
def main():
    text = ['# Every function', '', 'Written from the comments in the source by `tools/gen_api.py`. `name = value` is what you get when you leave that argument out.',
        'The [guide](GUIDE.md) shows how they work together.', '', 'Functions that can fail return `false` or `undefined` and never stop the game; `cutout_get_error()` then gives the reason as a sentence.', '']
    seen = {'cutout_get_error'}
    for title, file, first, last in GROUPS:
        fs = functions(file); names = [f[0] for f in fs]
        a = names.index(first) if first else 0; b = names.index(last) + 1 if last else len(fs)
        text += ['## ' + title, '']
        for n, args, note in fs[a:b]:
            if not note: raise SystemExit('no comment: ' + n)
            seen.add(n); text += [f'### `{n}({args})`', '', '\n'.join(note), '']
    missing = {f[0] for p in S.glob('CutoutPlayer*') for f in functions(p.name)} - seen
    if missing: raise SystemExit('not in a group: ' + ', '.join(sorted(missing)))
    (R / 'docs/API.md').write_text('\n'.join(text), encoding='utf-8', newline='\n'); print(len(seen), 'functions')
main()
