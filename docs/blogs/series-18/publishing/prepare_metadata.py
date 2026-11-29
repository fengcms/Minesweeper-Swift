"""Create local metadata once; refuse to overwrite existing delivery files."""
from pathlib import Path
import json,re,hashlib
B=Path(__file__).resolve().parent.parent
DATA=[
('以 Swift 原生扫雷项目为例，梳理规则核心与 macOS 桌面应用的职责边界。沿一次点击说明 Game、Session、SwiftUI 和 AppKit 如何协作，再用完整对局组织验收，明确经典模式、容易模式及可交付体验各自需要承担的责任。',['游戏开发','软件架构','需求分析']),
('从扫雷格子的一维编号与二维坐标转换入手，使用 Swift 集合表达地雷、旗帜和已揭区域。通过跨行邻域反例与空白展开过程，说明边界检查、待处理栈、去重和胜负判断如何共用一套规则，并通过小棋盘独立验证。',['数据结构','扫雷算法','状态建模']),
('对照已提交实现与本地未提交补丁，说明 Swift 扫雷如何从首击避开一格扩展到优先保护邻域。结合 9×9 棋盘的容量计算与高密度案例，分析候选位置不足时如何降级，在保证点击格安全的同时保持地雷总数正确。',['扫雷算法','首击保护','边界条件']),
('从旗帜数量正确却仍然触雷的最小反例出发，拆解 Swift 扫雷的插旗与双击展开。说明标记集合、展开资格和逐格执行的关系，以及容易模式为何不能把旗帜当作事实约束，避免快捷操作绕过真实规则与终局判断。',['游戏交互','扫雷算法','规则设计']),
('把扫雷未知格写成零一变量，将已揭数字、地雷总数和本次点击组织成约束。通过四变量手算案例对应 Swift Equation 模型，区分可能安全与必然安全，说明容易模式调整布局的依据，以及求解返回值能够支持的结论。',['约束求解','扫雷算法','布尔变量']),
('结合 Swift 扫雷求解器，推导剩余雷数与未知格数量的四种传播结果，再用搜索树说明分支、回退和矛盾剪枝。分析边界变量优先、自由区域补齐与随机顺序的作用，明确寻找可行布局与均匀采样、概率计算之间的区别。',['回溯算法','约束传播','剪枝算法']),
('分析动态布雷中固定编号顺序造成的顶部聚集，说明规则正确为何仍可能出现空间偏向。结合 Swift 实现介绍局部换雷、原布局偏好与候选打乱，并用固定种子和分区统计检查回归，保留局部稳定性与均匀随机之间的边界。',['随机算法','游戏优化','回归测试']),
('围绕 Swift 扫雷的后台布局计算，说明任务取消与结果写回资格为何需要分别处理。通过旧任务返回、新局已经开始的时序案例，分析 generation 代次、快照和统一失效入口，避免过期结果修改新棋盘、计时、音效与保存状态。',['Swift并发','任务取消','竞态条件']),
('以扫雷后台计算为例，拆分忙碌状态、延迟提示和结果动画。说明 300 毫秒提示阈值、任务醒来后的状态复查，以及输入阻断、有效计时和音乐各自的关系，用快慢任务时间线检查闪烁，避免动画延迟真实结果生效。',['异步交互','状态管理','动画设计']),
('使用 SwiftUI Canvas 绘制扫雷棋盘，从可用空间推导格子边长，并让绘制与输入命中共用几何信息。结合 TimelineView、揭格反馈与终局显示，说明按需推进动画和减少动态效果的处理，同时交代自绘界面的实现成本。',['SwiftUI','Canvas','动画开发']),
('结合 SwiftUI 与 AppKit 的混合实现，梳理扫雷鼠标坐标转换、双击和右键处理，以及方向键、空格与插旗命令。说明透明输入层如何与 Canvas 对齐，让不同输入汇合到同一会话，并明确焦点、暂停和辅助功能的完成范围。',['SwiftUI','AppKit','键盘交互']),
('从暂停、切出应用和后台计算等场景出发，分析扫雷有效用时的累计方式。结合 Swift Session 代码和时间账本，区分开始日期与游戏时长，说明对局 ID 去重、放弃记录及按配置分组的最佳成绩，检查状态转换中的统计边界。',['游戏计时','数据统计','状态管理']),
('沿 Swift Codable 存档的保存与恢复流程，分析 JSON 解码、棋盘状态校验和偏好容错各自解决的问题。说明原子写入的适用范围，并指出当前坏档复制失败后仍可能继续覆盖的缺口，避免把解码成功或尝试备份误当成恢复安全。',['Codable','数据持久化','异常处理']),
('结合 macOS 扫雷设置从独立窗口改为附属 sheet 的过程，说明全屏场景中的窗口归属与显示状态。分析设置打开、关闭时的暂停、音乐和保存处理，并区分默认配置、新局确认与五页设置组织，形成可逐项核对的交互流程。',['SwiftUI','窗口管理','设置面板']),
('以扫雷的 42 个颜色角色为例，使用 Swift 建立按用途命名的语义配色模型。说明亮暗方案独立保存、默认值与用户覆盖的合并及重置方式，再分析局部损坏的容错解码、棋盘预览和对比度提示，避免颜色错误拖累整份存档。',['主题设计','深色模式','Codable']),
('围绕 SwiftUI 内嵌选色器，将 RGB 模型、HSV 拖动和 HEX 文本统一到同一颜色状态。分析灰黑色的色相保留、非法输入草稿、即时预览和延迟保存，说明切换亮暗角色与关闭设置时如何同步数据，减少窗口依赖与重复落盘。',['SwiftUI','颜色转换','防抖保存']),
('用小规模穷举对照 Swift 扫雷求解器，检查有限测试系统内的可满足性与返回布局。说明对照器为何不应复制生产剪枝，再结合完整对局、会话时序和工具链适配记录，区分已通过断言与尚未覆盖的 GUI、安装及故障场景。',['软件测试','穷举算法','测试覆盖']),
('沿现有 Swift 项目脚本梳理扫雷从资源包到 App、DMG 的交付流程，说明音频来源、图标、版本信息、临时签名与文件摘要如何进入安装材料。区分脚本能力、历史发行记录和本轮验证范围，整理从下载者视角检查交付的要点。',['应用打包','DMG','软件发布']),
]
def write(p,v):p.write_text(json.dumps(v,ensure_ascii=False,indent=2)+'\n')
def main():
 assert len(DATA)==18
 assert not list(B.glob('MS*.publish.json')),'Refusing to overwrite configs'
 assert not (B/'publishing/content-baseline.json').exists(),'Refusing to overwrite baseline'
 files=sorted(B.glob('MS*.md'));assert len(files)==18
 baseline={str(p.relative_to(B)):hashlib.sha256(p.read_bytes()).hexdigest() for p in files+sorted((B/'images').iterdir())}
 write(B/'publishing/content-baseline.json',baseline)
 items=[];preview=['# Swift macOS 开发实战·扫雷篇 · 发布摘要与标签','','18 篇均按原创文章准备；字段以同名 `.publish.json` 为准。本页用于人工预览。','']
 for n,(p,(desc,tags)) in enumerate(zip(files,DATA),1):
  s=p.read_text();title=s.splitlines()[0][2:];images=re.findall(r'!\[[^\]]*\]\(([^)]+)\)',s)
  c=dict(schemaVersion=2,id=f'MS{n:02d}',platform='csdn',title=title,description=desc,tags=['Swift','macOS']+tags,categoryNames=['Swift','macOS 开发'],articleType='original',cover='./'+images[0],ready=True)
  out=p.with_suffix('.publish.json');write(out,c)
  items.append(dict(order=n,id=c['id'],article='../'+p.name,config='../'+out.name,images=['../'+x for x in images]))
  preview.extend([f'## {c["id"]}｜{title.split("｜",1)[1]}','',f'**摘要：** {desc}','',f'**标签：** {"、".join(c["tags"])}','','**分类：** Swift、macOS 开发','',f'[正文]({p.name}) · [发布配置]({out.name}) · [封面]({c["cover"]})',''])
 write(B/'publishing/release-manifest.json',dict(schemaVersion=1,purpose='local-release-inventory',series='Swift macOS 开发实战·扫雷篇',platform='csdn',pathBase='manifest-directory',publishOrder='MS01 → MS18',categoryNames=['Swift','macOS 开发'],items=items))
 (B/'发布摘要与标签.md').write_text('\n'.join(preview))
 print('Prepared 18 configurations and ordered release manifest')
if __name__=='__main__':main()
