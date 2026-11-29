#!/usr/bin/env python3
"""Copy finished assets byte-for-byte, embed and inventory; never retouch images."""
from pathlib import Path
from PIL import Image
import json, shutil, re, hashlib, html

V = Path(__file__).resolve().parent
B = V.parents[1]
I = B / 'images'
def save(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False, indent=2)+'\n')
def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()
covers = json.loads((V/'cover-files.json').read_text())
generation = json.loads((V/'cover-generation.json').read_text())
generation['files'] = covers
save(V/'cover-generation.json', generation)
records = json.loads((V/'diagram-manifest.json').read_text())
for r in records:
    r['source'] = 'materials/visuals/render_diagrams.py'
    r['caption'] = '技术示意：'+r['title']+'。'
for n, (source, title) in {
    10: ('03-settings-animation.jpg', '外观与动画设置中的速度和减少动态效果说明'),
    14: ('02-settings-game.jpg', '设置面板按游戏、外观与动画、颜色、声音、关于分组'),
    15: ('04-colors-dark.jpg', '暗色外观下的语义配色与棋盘预览'),
    16: ('05-inline-picker.jpg', '内嵌选色器中的 HSV、RGB 与 HEX 输入'),
    18: ('06-settings-sound.jpg', '声音设置展示背景音乐署名与操作音效入口'),
}.items():
    name = f'MS{n:02d}-inline-02.jpg'
    shutil.copy2(V/'screenshots'/source, I/name)
    records.append(dict(article=n, slot=2, filename=name, kind='raw_screenshot', title=title, source='materials/visuals/screenshots/'+source, caption='应用实拍：'+title+'。截图来自项目现有 1.1.0 构建，在独立验证目录中操作。'))
for n in range(1,19):
    name = f'MS{n:02d}-cover.png'
    shutil.copy2(covers[str(n)], I/name)
    records.append(dict(article=n, slot=0, filename=name, kind='ai_cover', title=f'扫雷篇 {n:02d} · '+generation['subtitles'][n-1], source=covers[str(n)], caption='封面为深色技术风主题示意，棋盘用于装饰。'))
records.sort(key=lambda r:(r['article'],r['slot']))
for r in records:
    p=I/r['filename']
    with Image.open(p) as im:
        r['dimensions']=list(im.size);r['format']=im.format;im.verify()
    r['sha256']=sha(p);r['path']='images/'+r['filename']
    r['role']='cover' if r['slot']==0 else 'inline'
assert len(records)==54 and len(list(I.iterdir()))==54

# Insert at the relevant section heading, using original heading indices.
anchors={1:(1,3),2:(0,2),3:(1,4),4:(0,3),5:(0,3),6:(1,4),7:(1,4),8:(1,5),9:(0,2),10:(0,5),11:(1,3),12:(0,3),13:(1,4),14:(1,2),15:(2,5),16:(0,1),17:(0,5),18:(0,1)}
articles=[]
for n in range(1,19):
    p=next(B.glob(f'MS{n:02d}-*.md'));text=p.read_text()
    assert not re.search(r'!\[.*?\]\(',text), 'Already integrated: '+p.name
    original=text
    headings=re.findall(r'^## .+$',text,re.M)
    rr=[r for r in records if r['article']==n]
    def block(r):
        return f"![{r['title']}]({r['path']})\n\n*{r['caption']}*\n\n"
    first,rest=text.split('\n',1)
    text=first+'\n\n'+block(rr[0])+rest.lstrip('\n')
    for r,idx in zip(rr[1:],anchors[n]):
        h=headings[idx]
        text=text.replace(h+'\n', h+'\n\n'+block(r),1)
    assert re.findall(r'```.*?```',text,re.S)==re.findall(r'```.*?```',original,re.S)
    p.write_text(text)
    articles.append(dict(number=n,file=p.name,title=first[2:],before_sha256=hashlib.sha256(original.encode()).hexdigest(),after_sha256=sha(p)))
save(V/'image-manifest.json',dict(status='complete',date='2026-11-29',counts={'cover':18,'diagram':31,'raw_screenshot':5,'total':54},articles=articles,images=records))
production=json.loads((V/'visual-production.json').read_text())
production.update(status='complete',counts={'cover':18,'diagram':31,'raw_screenshot':5,'total':54},screenshot_note='原始截图直接复制，未重绘或修饰；现有构建不用于证明未提交补丁已打包。',diagram_note='由绘图原语生成，技术内容依据各篇源码与核对记录。')
save(V/'visual-production.json',production)

css='body{margin:0;background:#071827;color:#edf5fa;font:16px/1.6 system-ui}main{max-width:1600px;margin:auto;padding:32px}h1{font-size:32px}h2{font-size:21px}a{color:#48dce8}section{border-top:1px solid #29485e;padding:24px 0}.grid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:20px}figure{margin:0;background:#10273a;border-radius:10px;overflow:hidden}img{width:100%;height:300px;object-fit:contain;background:#09141e}figcaption{padding:16px;color:#b5c9d6}nav{display:flex;flex-wrap:wrap;gap:14px}small{color:#a8bdcb}@media(max-width:850px){.grid{grid-template-columns:1fr}img{height:auto}}'
parts=['<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>扫雷篇 · 54 张配图总览</title><style>'+css+'</style><main><h1>Swift macOS 开发实战 · 扫雷篇</h1><p>18 张封面 · 31 张技术示意 · 5 张应用实拍。点击图片查看原图。</p><p>统一采用 C 深色技术风。封面棋盘是装饰性示意；技术图与真实截图已分别标注。</p><nav>'+''.join(f'<a href="#ms{n:02d}">MS{n:02d}</a>' for n in range(1,19))+'</nav>']
md=['# 扫雷篇配图清单','', '2026-11-29 完成：每篇 1 张封面、2 张内图，共 54 张，已嵌入正文。','', '[打开完整配图总览](配图总览.html)。封面 1672×941；技术图 1600×900；实拍设置界面 1120×1100。','', '封面采用作者确认的 C 模板；MS01 直接复用模板，MS02～18 用内置 image_gen 逐张修改副标题。技术示意由绘图原语生成。5 张真实界面截图原样复制，来源为项目现有 1.1.0 构建及独立验证目录，不代表未提交补丁已打包，也不替代完整 GUI 验收。','', '提示词、图片哈希、来源和制作脚本保存在 `materials/visuals/`。','', '| 文章 | 封面 | 内图一 | 内图二 |','| --- | --- | --- | --- |']
for a in articles:
    rr=[r for r in records if r['article']==a['number']]
    parts.append(f'<section id="ms{a["number"]:02d}"><h2>{html.escape(a["title"])}</h2><div class="grid">')
    for r in rr:
        parts.append(f'<figure><a href="{r["path"]}" target="_blank"><img src="{r["path"]}" alt="{html.escape(r["title"])}" loading="lazy"></a><figcaption>{html.escape(r["caption"])}<br><small>{r["filename"]} · {r["dimensions"][0]} × {r["dimensions"][1]}</small></figcaption></figure>')
    parts.append('</div></section>')
    md.append(f'| MS{a["number"]:02d} | '+' | '.join(f'[{r["title"]}]({r["path"]})' for r in rr)+' |')
parts.append('</main></html>')
(B/'配图总览.html').write_text('\n'.join(parts))
(B/'配图清单.md').write_text('\n'.join(md)+'\n')
print('Integrated 54 images into 18 articles; gallery and provenance saved.')
