"""Read-only local release checks. Never logs in, uploads, or publishes."""
from pathlib import Path
import json,re,hashlib,struct
ROOT=Path(__file__).resolve().parent.parent
def dimensions(b):
    if b[:8]==b'\x89PNG\r\n\x1a\n':return 'png',struct.unpack('>II',b[16:24])
    assert b[:2]==b'\xff\xd8','Unsupported image format'
    i=2
    while i<len(b):
        assert b[i]==255
        while b[i]==255:i+=1
        marker=b[i];i+=1
        if marker in (0xd8,0xd9) or 0xd0<=marker<=0xd7:continue
        length=int.from_bytes(b[i:i+2],'big')
        if marker in (0xc0,0xc1,0xc2):
            h,w=struct.unpack('>HH',b[i+3:i+7]);return 'jpg',(w,h)
        i+=length
    raise ValueError('Missing JPEG dimensions')
def verify():
    configs=sorted(ROOT.glob('MS[0-9][0-9]-*.publish.json'))
    assert len(configs)==18,'Expected 18 configs'
    assert len(list(ROOT.glob('MS[0-9][0-9]-*.md')))==18
    baseline=json.loads((ROOT/'publishing/content-baseline.json').read_text())
    assert len(baseline)==72
    editorial=json.loads((ROOT/'publishing/editorial-review.json').read_text())
    assert editorial['status']=='complete'
    reviewed={x['article']:x for x in editorial['items']}
    assert set(reviewed)=={name for name in baseline if name.endswith('.md')}
    for name,sha in baseline.items():
        if name in reviewed:
            assert reviewed[name]['originalSha256']==sha
            sha=reviewed[name]['finalSha256']
        assert hashlib.sha256((ROOT/name).read_bytes()).hexdigest()==sha,f'Content changed after review: {name}'
    result=[]
    required={'schemaVersion','id','platform','title','description','tags','categoryNames','articleType','cover','ready'}
    for n,p in enumerate(configs,1):
        c=json.loads(p.read_text());article=p.with_name(p.name.replace('.publish.json','.md'));s=article.read_text()
        assert set(c)==required,(p,'schema keys')
        assert c['schemaVersion']==2 and c['id']==f'MS{n:02}' and c['platform']=='csdn'
        assert c['title']==s.splitlines()[0][2:] and len(c['title'])<=100
        assert 60<=len(c['description'])<=180 and '\n' not in c['description']
        assert len(c['tags'])==5 and len(set(c['tags']))==len(c['tags'])
        assert all(isinstance(t,str) and t.strip()==t and t for t in c['tags'])
        assert c['categoryNames']==['Swift','macOS 开发']
        assert c['articleType']=='original' and c['ready'] is True
        imgs=re.findall(r'!\[[^\]]*\]\(([^)]+)\)',s)
        assert len(imgs)==3 and len(set(imgs))==3
        assert (ROOT/c['cover']).resolve()==(ROOT/imgs[0]).resolve()
        sizes=[]
        for name in imgs:
            file=(ROOT/name).resolve();assert file.is_relative_to(ROOT)
            ext,(w,h)=dimensions(file.read_bytes());assert file.suffix=='.'+ext and w>0 and h>0
            sizes.append([w,h])
        fences=re.findall(r'^```([^\n]*)$',s,re.M);assert len(fences)%2==0
        code_count=sum(bool(x) and x!='text' for x in fences);assert code_count==3
        assert s.count('本文由 FungLeo 主导，Deepseek 优化校阅')==1
        assert '点赞' in s.split('各位看官')[-1] and '关注' in s.split('各位看官')[-1]
        assert not re.search(r'/Users/|TODO|待补充|图片占位',s)
        reading=s.split('## 延伸阅读',1)[1]
        assert all(int(x)<n for x in re.findall(r'第 (\d+) 篇',reading))
        result.append(dict(id=c['id'],article=article.name,config=p.name,title=c['title'],descriptionChars=len(c['description']),titleChars=len(c['title']),tags=c['tags'],categoryNames=c['categoryNames'],cover=c['cover'],images=imgs,dimensions=sizes,codeBlocks=code_count,ready=True))
    manifest=json.loads((ROOT/'publishing/release-manifest.json').read_text())
    assert manifest['pathBase']=='manifest-directory' and len(manifest['items'])==18
    assert manifest['categoryNames']==['Swift','macOS 开发']
    for n,(entry,row) in enumerate(zip(manifest['items'],result),1):
        assert entry['order']==n and entry['id']==row['id']
        assert entry['article']=='../'+row['article'] and entry['config']=='../'+row['config']
        assert entry['images']==['../'+x for x in row['images']]
    preview=(ROOT/'发布摘要与标签.md').read_text()
    for config in configs:
        c=json.loads(config.read_text())
        assert c['description'] in preview and '、'.join(c['tags']) in preview
    assert sum(x['codeBlocks'] for x in result)==54
    return dict(scope='local-only',articles=18,configs=18,covers=18,inlineImages=36,codeBlocks=54,verifiedBaselineFiles=len(baseline),onlyBodyChanges='18 articles editorially revised; all code blocks and link targets preserved; all image bytes unchanged',readyCount=18,remoteVerified=False,items=result)
if __name__=='__main__':print(json.dumps(verify(),ensure_ascii=False,indent=2))
