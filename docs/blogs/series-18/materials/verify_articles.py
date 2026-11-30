#!/usr/bin/env python3
"""Read-only checks for the 18 authored articles and their source provenance."""
from pathlib import Path
import hashlib, json, re, subprocess, textwrap

materials = Path(__file__).resolve().parent
series = materials.parent
root = series.parents[2]
archive = Path('/Users/fungleo/Documents/Blogs/csdn-archive')
baseline = json.loads((materials / 'source-baseline.json').read_text())
head = baseline['head']
# Verify the cited commit, independently of later repository commits.
subprocess.check_output(['git', 'cat-file', '-e', head + '^{commit}'], cwd=root)
historical_document_changes = []
for name, digest in baseline['original_worktree_files_sha256'].items():
    if name.endswith('.md'):
        if hashlib.sha256((root / name).read_bytes()).hexdigest() != digest:
            historical_document_changes.append(name)
        continue
    assert hashlib.sha256((root / name).read_bytes()).hexdigest() == digest, f'Cited local source changed: {name}'
items = [json.loads(p.read_text()) for p in sorted(materials.glob('MS*-sources.json'))]
assert [d['number'] for d in items] == list(range(1, 19))
assert len(list(series.glob('MS*.md'))) == 18
rows = []
for item in items:
    number = item['number']
    article = series / item['file']
    text = article.read_text()
    assert text.startswith(f'# Swift macOS 游戏开发实战｜扫雷 {number:02d}｜')
    code = re.findall(r'```\w+\n(.*?)\n```', text, re.S)
    assert len(code) == len(item['snippets']) == 3, article.name
    for actual, source in zip(code, item['snippets']):
        local = source['local_uncommitted']
        original = (root / source['path']).read_text() if local else subprocess.check_output(['git', 'show', f"{source.get('commit', head)}:{source['path']}"], cwd=root, text=True)
        raw = '\n'.join(original.splitlines()[source['start']-1:source['end']])
        assert hashlib.sha256(raw.encode()).hexdigest() == source['sha256'], (number, source)
        assert textwrap.dedent(raw) == actual, (number, source)
        if local:
            assert number == 3 and '本地未提交代码节选' in text and source['url'] is None
        else:
            assert source['url'] in text
    for ref in item['related_reading']:
        source = (archive / f"articles/{ref['id']}/article.md").read_text()
        url = f"https://blog.csdn.net/fungleo/article/details/{ref['id']}"
        assert url in source and url in text
        assert ref['title'] in (archive / 'README.md').read_text()
    for back, title in re.findall(r'^- 第 (\d+) 篇《(.+)》。$', text, re.M):
        back = int(back)
        assert back < number and items[back-1]['title'] == title
    signature = '本文由 FungLeo 主导，Deepseek 优化校阅，归档在 https://fungleo.com ，转发请注明首发地址，谢谢大家！'
    assert text.count(signature) == 1 and '欢迎点赞、收藏' in text and '关注我的博客' in text
    assert '大家好，我是 FungLeo' not in text
    assert '{{CODE' not in text and not re.search(r'TODO|待补图|占位图', text)
    images = re.findall(r'!\[[^\]]*\]\(([^)]+)\)', text)
    assert len(images) == 3 and len(set(images)) == 3, (number, images)
    assert images[0] == f'images/MS{number:02d}-cover.png'
    for image in images:
        assert (series / image).is_file(), image
    prose = re.sub(r'```.*?```', '', text, flags=re.S).split('## 延伸阅读')[0]
    han = len(re.findall(r'[\u4e00-\u9fff]', prose))
    assert han >= 2200, (number, han)
    rows.append({'number': number, 'file': item['file'], 'han_without_code_footer': han, 'code_blocks': len(code), 'images': len(images), 'related_articles': len(item['related_reading']), 'sha256': hashlib.sha256(text.encode()).hexdigest()})
print(json.dumps({'status': 'passed', 'source_commit': head, 'historical_document_changes': historical_document_changes, 'article_count': 18, 'code_blocks': 54, 'total_han_without_code_footer': sum(r['han_without_code_footer'] for r in rows), 'articles': rows}, ensure_ascii=False, indent=2))
