#!/usr/bin/env python3
"""Render source-grounded diagrams from primitives; never retouch screenshots or covers."""
from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import math, json, argparse
parser=argparse.ArgumentParser()
parser.add_argument("--only", help="Export one diagram, for example MS03-inline-01")
only=parser.parse_args().only
BASE=Path(__file__).resolve().parents[2]; OUT=BASE/'images'; OUT.mkdir(exist_ok=True)
FONT='/System/Library/Fonts/STHeiti Medium.ttc'
BG='#071827'; PANEL='#10273a'; LINE='#29485e'; WHITE='#f0f6fb'; MUTED='#a8bdcb'; CYAN='#43d9e4'; ORANGE='#ff913f'; GREEN='#78d8aa'; RED='#ff7882'
records=[]
class Fig:
 def __init__(self,n,k,title,subtitle):
  self.n=n;self.k=k;self.title=title;self.im=Image.new('RGB',(1600,900),BG);self.d=ImageDraw.Draw(self.im)
  for x in range(0,1600,40):self.d.line((x,0,x,900),fill='#0b2031',width=1)
  for y in range(0,900,40):self.d.line((0,y,1600,y),fill='#0b2031',width=1)
  self.text(64,36,'SWIFT / macOS / MINESWEEPER',22,CYAN)
  self.text(64,88,title,46,WHITE)
  self.text(64,155,subtitle,25,MUTED)
  self.d.line((64,210,1536,210),fill=LINE,width=2)
  self.d.line((64,843,1536,843),fill=LINE,width=2)
  self.text(64,861,f'扫雷篇 {n:02d}  /  图 {k}  ·  技术示意',20,MUTED)
  self.text(1410,861,'FungLeo',20,MUTED)
 def text(self,x,y,s,size=28,color=WHITE,maxw=None):
  f=ImageFont.truetype(FONT,size)
  if maxw:
   while self.d.textbbox((0,0),s,font=f)[2]>maxw and size>16:size-=1;f=ImageFont.truetype(FONT,size)
  box=self.d.textbbox((x,y),s,font=f)
  assert box[2]<=1580 and box[3]<=900,(self.title,s,box)
  self.d.text((x,y),s,font=f,fill=color)
 def lines(self,x,y,ss,size=27,color=MUTED,gap=43,maxw=None):
  for i,s in enumerate(ss):self.text(x,y+i*gap,s,size,color,maxw)
 def panel(self,x,y,w,h,title=None,accent=CYAN):
  self.d.rounded_rectangle((x,y,x+w,y+h),radius=18,fill=PANEL,outline=LINE,width=2)
  if title:self.d.rounded_rectangle((x+24,y+28,x+29,y+58),radius=2,fill=accent);self.text(x+46,y+26,title,30,WHITE,maxw=w-70)
 def node(self,x,y,w,h,title,sub=None,c=CYAN):
  self.d.rounded_rectangle((x,y,x+w,y+h),radius=14,fill=PANEL,outline=c,width=2)
  self.text(x+20,y+17,title,30,WHITE,maxw=w-40)
  if sub:self.text(x+20,y+61,sub,23,MUTED,maxw=w-40)
 def arrow(self,x1,y1,x2,y2,c=CYAN):
  self.d.line((x1,y1,x2,y2),fill=c,width=3);a=math.atan2(y2-y1,x2-x1);length=13
  self.d.polygon([(x2,y2),(x2-length*math.cos(a-.45),y2-length*math.sin(a-.45)),(x2-length*math.cos(a+.45),y2-length*math.sin(a+.45))],fill=c)
 def note(self,s,y=784,c=ORANGE):self.text(74,y,s,27,c,maxw=1450)
 def grid(self,x,y,cols,rows,cell,values=None,colors=None,outline=None):
  values=values or {};colors=colors or {}
  for r in range(rows):
   for col in range(cols):
    i=r*cols+col;xx=x+col*cell;yy=y+r*cell
    self.d.rounded_rectangle((xx,yy,xx+cell-4,yy+cell-4),radius=5,fill=colors.get(i,'#193448'),outline=outline or LINE,width=2)
    if i in values:
     v=str(values[i]);font=ImageFont.truetype(FONT,int(cell*.40));b=self.d.textbbox((0,0),v,font=font);tw=b[2];th=b[3]-b[1]
     self.d.text((xx+(cell-4-tw)/2,yy+(cell-4-th)/2-b[1]),v,font=font,fill=WHITE)
 def save(self):
  name=f'MS{self.n:02d}-inline-{self.k:02d}.png'
  if only is None or Path(name).stem == only:self.im.save(OUT/name)
  records.append({'article':self.n,'slot':self.k,'filename':name,'kind':'diagram','title':self.title,'dimensions':[1600,900]})

def simple_flow(n,k,title,subtitle,nodes,notes,foot):
 f=Fig(n,k,title,subtitle);count=len(nodes);w=(1472-52*(count-1))/count
 for i,(a,b) in enumerate(nodes):
  x=64+i*(w+52);f.node(x,290,w,126,a,b)
  if i<count-1:f.arrow(x+w+8,353,x+w+44,353)
 for i,(a,lines) in enumerate(notes):
  w2=(1472-24*(len(notes)-1))/len(notes);x=64+i*(w2+24);f.panel(x,477,w2,242,a)
  f.lines(x+26,552,lines,26,gap=42,maxw=w2-52)
 f.note(foot);f.save()

# MS01: module boundaries and an operation through the layers.
f=Fig(1,1,'两层代码，分别负责规则与桌面体验','依赖方向：MinesweeperApp → MinesweeperCore')
f.panel(64,256,690,450,'MinesweeperApp',ORANGE);f.panel(846,256,690,450,'MinesweeperCore')
f.lines(96,339,['SwiftUI / Canvas：呈现棋盘','AppKit：鼠标、键盘与窗口','Session：任务、计时、历史、存档','AudioController：音乐与操作反馈'],30,gap=72,maxw=625)
f.lines(878,339,['Configuration：棋盘参数','Game：揭格、插旗、胜负','MineSolver：安全布局可满足性','Move：本次变化，交回会话'],30,gap=72,maxw=625)
f.arrow(770,480,830,480);f.note('规则不播放音效；视图不决定一格是否有雷。');f.save()
simple_flow(1,2,'一次点击，沿同一条路径完成','输入、规则结果与副作用各有入口', [('输入','坐标 → 格子编号'),('Session','检查阻断状态'),('Game','快照上执行规则'),('回写','核对 generation')], [('结果保存',['更新棋盘与结局','按对局 ID 记录成绩']),('界面反馈',['读取 Move 的揭格差量','音效、动画与保存按结果触发'])],'动画可以关闭，规则结果不因此改变。')
# MS02 neighbors and flood.
f=Fig(2,1,'编号相邻，不一定是空间邻居','9 列棋盘：x = i % 9，y = i / 9')
f.grid(80,300,9,3,70,{i:i for i in range(27)},{8:'#975b2d',9:'#23596a',0:'#27634f',1:'#27634f',10:'#27634f'})
f.panel(800,260,736,450,'先移动坐标，再检查范围');f.lines(830,345,['编号 8：第一行最右侧','编号 9：第二行最左侧','8 与 9 不构成左右邻居','','左上角 0 的邻域：{1, 9, 10}','角落 / 边缘 / 内部：3 / 5 / 8 格'],30,gap=52,maxw=670)
f.note('排除 dx = 0 且 dy = 0，再排除越界坐标。');f.save()
f=Fig(2,2,'空白展开：结果集合同时负责去重','局部示例：0、1、9、10 使用整盘 9 列编号')
for x,t,sub,c in [(80,'pending = [0]','0 是零格',CYAN),(590,'加入 1、9、10','9 为零格；10 有旗',ORANGE),(1100,'继续展开 9','重复项由 revealed 跳过',GREEN)]:f.node(x,280,420,126,t,sub,c)
f.arrow(516,342,570,342);f.arrow(1026,342,1080,342)
f.panel(80,465,690,260,'每次弹出前检查');f.lines(110,544,['已揭 → 跳过；有旗 → 跳过','地雷 → 跳过；安全 → 加入 revealed','只有数字为 0 才追加邻域'],28,gap=48,maxw=620)
f.panel(830,465,690,260,'胜利条件');f.lines(860,544,['已揭数 = 总格数 − 雷数','不以“插够旗”作为胜利依据','Move.revealed 只记录本次变化'],28,gap=48,maxw=620);f.note('撤旗只改变标记；不会自动触发补充展开。');f.save()
# MS03 first click capacity and dense board.
f=Fig(3,1,'首击中心：先保护 9 格，再向外布雷','首击邻域保护实现示意 · 9×9 棋盘，中心编号 40')
protected={r*9+c for r in range(3,6) for c in range(3,6)}
f.grid(110,250,9,9,54,{40:'点'},{i:('#9b5c2d' if i==40 else '#256b62') for i in protected})
f.panel(720,270,810,430,'候选范围与容量');f.lines(754,350,['总格数 81','首击格 1 + 邻域 8 = 保护区 9','外部候选 81 − 9 = 72','M ≤ 72：首击数字可保证为 0','M > 72：不足的雷放回邻域'],31,gap=62,maxw=740)
f.note('点击格始终安全；邻域保护受棋盘容量限制。');f.save()
f=Fig(3,2,'高密度开局：雷数必须保持正确','9×9，首击中心；数字 = max(0, M − 72)')
for j,(m,v) in enumerate([(72,0),(73,1),(79,7),(80,8)]):
 x=64+j*374;f.panel(x,270,350,430,f'{m} 颗雷',ORANGE if m>72 else CYAN);f.text(x+40,365,str(v),106,CYAN);f.text(x+40,498,'首击显示数字',26,MUTED);f.lines(x+30,570,[f'外部布雷：72',f'邻域补雷：{v}'],27,gap=47)
f.note('80 雷时全盘仅首击格安全，揭开它即可满足胜利条件。');f.save()
# MS04 flags and chord conditions.
f=Fig(4,1,'旗数对了，位置仍可能错','经典模式局部反例：数字 1 只剩 A、B 两个未知邻居')
f.node(130,300,340,160,'已揭数字：1','A + B = 1',CYAN);f.node(630,300,360,160,'A：未插旗','真实状态：地雷',RED);f.node(1130,300,360,160,'B：已插旗','真实状态：安全',ORANGE)
f.arrow(490,380,610,380);f.arrow(1006,380,1110,380)
f.panel(130,530,1360,190,'双击展开的实际动作',RED);f.lines(162,605,['旗数 1 = 数字 1 → 操作允许；跳过已插旗的 B → 揭开 A → 触雷'],30,maxw=1290)
f.note('旗帜是玩家判断，不能当成已经验证的雷。');f.save()
simple_flow(4,2,'快速展开：先有资格，再逐格执行','canChord 不承诺候选格安全', [('进行中','已揭数字 > 0'),('旗数匹配','邻域旗数 = 数字'),('存在候选','未揭且未插旗'),('逐格 reveal','触雷或胜利即停止')], [('每步使用新状态',['容易模式也要逐步加入新数字','各格可能安全 ≠ 同时都安全']),('汇总而非回滚',['保留已经揭开的安全格','取消与旧结果隔离由会话衔接'])],'快捷操作减少点击次数，不改变规则。')
# MS05 equations and existential safety.
f=Fig(5,1,'把数字、总数与点击写成约束','四变量手算例：0 表示安全，1 表示地雷')
f.panel(64,262,690,465,'输入条件');f.lines(100,345,['A + B = 1','B + C = 1','A + B + C + D = 2','本次点击要求：A = 0'],36,gap=72)
f.panel(846,262,690,465,'逐项推导',GREEN);f.lines(882,345,['A = 0  →  B = 1','B = 1  →  C = 0','总雷数为 2  →  D = 1','合法地雷集合：{B, D}'],35,gap=72);f.arrow(775,480,825,480)
f.note('旗帜不入方程；原布局偏好不能覆盖硬约束。');f.save()
f=Fig(5,2,'可能安全，与必然安全不同','同一条方程 A + B = 1，可以有两份合法布局')
f.panel(64,270,690,380,'要求 A 安全');f.lines(100,360,['A = 0，B = 1','存在合法解 → 容易模式可采用','但另一份解里 A 可以是雷'],33,gap=75)
f.panel(846,270,690,380,'要求 B 安全');f.lines(882,360,['A = 1，B = 0','存在合法解 → B 也可能安全','不存在 A、B 同时为 0 的解'],33,gap=75)
f.note('若约束直接要求 A = 1，再要求 A = 0 就产生矛盾。',730);f.save()
# MS06 propagation and search tree.
f=Fig(6,1,'传播的四种结果，只看剩余数量','r = 目标雷数 − 已确定雷数；u = 未知格数')
for x,y,t,sub,c in [(64,270,'r < 0','雷已经放多 → 分支失败',RED),(846,270,'r > u','空位不够 → 分支失败',RED),(64,510,'r = 0','所有未知格赋 0',GREEN),(846,510,'r = u','所有未知格赋 1',ORANGE)]:f.node(x,y,690,168,t,sub,c)
f.note('传播重复到不再变化；仍未确定的前沿变量才需要分支。');f.save()
f=Fig(6,2,'一次回退：首选失败后仍要试另一支','A + B = 1；B + C = 1；总雷数 = 1')
f.node(580,245,440,105,'选择变量 B','两种取值都要覆盖')
f.node(130,440,590,125,'先试 B = 0','推出 A = 1、C = 1',RED);f.node(880,440,590,125,'再试 B = 1','推出 A = 0、C = 0',GREEN)
f.arrow(650,365,420,425,RED);f.arrow(950,365,1170,425,GREEN)
f.node(130,630,590,100,'已有两颗雷 > 总数一颗','矛盾，返回失败',RED);f.node(880,630,590,100,'恰好一颗雷：{B}','返回合法布局',GREEN)
f.arrow(420,575,420,615,RED);f.arrow(1170,575,1170,615,GREEN);f.note('偏好改变先试哪支，不能省略另一支。');f.save()
# MS07 local swap bipartite and region chart.
f=Fig(7,1,'两格换雷：邻接同一组已揭数字','A 有雷、B 安全；二者都只接触已揭数字 P、Q')
f.node(90,330,350,130,'A：雷 → 安全','从布局移除 A',ORANGE);f.node(1160,330,350,130,'B：安全 → 雷','向布局加入 B',GREEN)
f.node(610,265,380,100,'已揭数字 P','计数 −1 +1 = 不变');f.node(610,525,380,100,'已揭数字 Q','计数 −1 +1 = 不变')
for yy in [315,575]:f.arrow(455,395,595,yy,ORANGE);f.arrow(1145,395,1005,yy,GREEN)
f.note('比较的是已揭数字的编号集合，不是数字值恰好相等。');f.save()
f=Fig(7,2,'分区回归：检查明显顶部聚集','480 格 / 99 雷 / 64 个固定种子 / 无局部数字约束')
vals=[1576,1629,1563,1568]
for i,v in enumerate(vals):
 x=230+i*310;h=v/2100*360;f.d.rounded_rectangle((x,690-h,x+160,690),radius=8,fill=CYAN if i%2==0 else '#389bbf');f.text(x+5,690-h-50,str(v),32,WHITE);f.text(x-6,717,f'第 {i+1} 区',28,MUTED)
f.d.line((160,690,1440,690),fill=LINE,width=2);f.text(94,248,'累计雷数',25,MUTED);f.note('合计 6336 = 64 × 99；通过宽范围回归，不等于均匀采样证明。');f.save()
# MS08 lifecycle and write gate.
f=Fig(8,1,'旧任务返回，不代表还能写入','对局代次改变后，旧结果没有写回资格')
f.text(75,260,'时间',26,MUTED);f.arrow(220,282,1490,282)
for y,label,c in [(375,'任务 A',ORANGE),(545,'当前会话',CYAN),(685,'任务 B',GREEN)]:f.text(75,y-16,label,29,c);f.d.line((220,y,1490,y),fill=LINE,width=2)
f.node(240,320,280,100,'A 开始','携带 token A',ORANGE);f.node(610,490,320,100,'新局 B','generation 改为 B');f.node(1070,320,390,100,'A 返回：丢弃','A ≠ B，禁止一切回写',RED);f.node(1020,630,440,100,'B 返回：接收','只有 token B 可以更新',GREEN)
f.arrow(770,590,1010,680,GREEN);f.note('cancel 减少无用计算；generation 决定结果归属。');f.save()
simple_flow(8,2,'写回之前，先守住整段副作用','检查必须早于清理任务、更新计时和播放音效', [('await task.value','收到棋盘与 Move'),('核对 token','不匹配立即 return'),('更新会话','game / busy / lastTick'),('完成操作','历史 / 音效 / 保存')], [('新局负责清理旧状态',['取消 work、hint、animation','立即复位 busy 与提示']),('旧任务不能帮忙清理',['否则可能清掉新任务句柄','或关闭新局自己的忙碌提示'])],'旧任务不只不能改棋盘，也不能修改新局的其他状态。')
# MS09 busy and visual time.
f=Fig(9,1,'忙碌立即生效，文字晚一点出现','示例：600 ms 规则计算；提示阈值为 300 ms')
for y,label in [(320,'busy'),(465,'提示文字'),(610,'结果动画')]:f.text(75,y+12,label,30,WHITE)
for x,t in [(300,'0'),(840,'300 ms'),(1380,'600 ms')]:f.text(x-28,250,t,24,MUTED);f.d.line((x,295,x,722),fill=LINE,width=2)
f.d.rounded_rectangle((300,320,1380,395),radius=12,fill='#246475');f.text(500,342,'阻断输入，并排除成绩计时',29,WHITE)
f.d.rounded_rectangle((840,465,1380,540),radius=12,fill='#8c532e');f.text(925,487,'仍忙碌才显示',29,WHITE)
f.d.rounded_rectangle((1380,610,1525,685),radius=12,fill='#27634f');f.text(1388,634,'开始',27,WHITE)
f.note('40 ms 完成的操作：busy 同样保护输入，但提示不会出现。');f.save()
f=Fig(9,2,'三个开关，分别回答三个问题','不要用一个 loading 布尔值控制所有体验')
for i,(title,items,c) in enumerate([('busy',['规则是否仍在计算？','阻断操作','排除有效计时'],CYAN),('showWorkHint',['是否需要提示等待？','延迟 300 ms','结束 / 新局时清理'],ORANGE),('animationRunning',['反馈是否仍在播放？','仅驱动时间线','不延迟胜负与保存'],GREEN)]):
 x=64+i*500;f.panel(x,275,472,425,title,c);f.lines(x+28,365,items,29,gap=80,maxw=416)
f.note('syncAudio 不直接依赖 busy，短计算不会主动打断背景音乐。');f.save()
# MS10 board geometry + screenshot at slot2.
f=Fig(10,1,'绘制与命中，共用一个格子边长','cell = max(18, min(44, floor(min(宽度比, 高度比))))')
f.panel(64,270,690,440,'620 × 400 可用区域');f.lines(97,355,['棋盘：30 列 × 16 行','宽度比：(620 − 32) / 30 ≈ 19.6','高度比：(400 − 32) / 16 = 23','最终 cell = 19；棋盘 570 × 304'],29,gap=75,maxw=625)
f.panel(846,270,690,440,'同一 frame，同一 cell');f.lines(880,355,['Canvas：画在哪一格','BoardInput：点到哪一格','外框 / 留白：留在棋盘之外','极小容器受 18 点下限约束'],30,gap=75,maxw=625);f.note('时长为 0 或无动画时暂停 TimelineView；状态更新仍可重绘。');f.save()
# MS11 input coordinate and keyboard.
simple_flow(11,1,'一次鼠标事件，先变成局部坐标','InputView 使用 isFlipped，棋盘从左上角开始编号', [('窗口坐标','event.locationInWindow'),('局部坐标','convert(..., from: nil)'),('检查 bounds','拒绝棋盘外部位置'),('计算编号','row × columns + col')], [('行列计算',['col = Int(x / cell)','row = Int(y / cell)']),('统一会话入口',['右键 / Control 点击 → flag','普通点击 / 双击 → reveal'])],'先取得 first responder，再由会话检查暂停与忙碌。')
f=Fig(11,2,'鼠标与键盘，汇合到同一组命令','只有会话的 focused 保存键盘位置')
f.panel(64,260,690,470,'键盘命令');f.lines(100,340,['← →：索引 ±1，可跨行','↑ ↓：索引 ±columns','空格：揭格；F：插旗','回车：已揭格尝试快速展开','终局可移动焦点，但不能改棋盘'],29,gap=66,maxw=620)
f.panel(846,260,690,470,'暂停要同时处理四层');f.lines(882,340,['画面：遮住真实棋盘','会话：blocked 拒绝操作','计时：不累计有效用时','辅助描述：改为“已暂停”','当前不是逐格完整 AX 元素树'],29,gap=66,maxw=620);f.note('Canvas 的图形不自动等于原生控件；焦点与语义需要主动补齐。');f.save()
# MS12 time ledger and score identities.
f=Fig(12,1,'有效用时账本：暂停时间不补回来','示例忽略正常采样误差；每次转换先结算上一段')
for i,(a,b,c) in enumerate([('起点','10.0 s',CYAN),('思考 0.8 s','10.8 s',GREEN),('暂停 20 s','10.8 s',ORANGE),('恢复 0.6 s','11.4 s',GREEN)]):
 x=64+i*374;f.node(x,285,350,145,a,b,c)
 if i<3:f.arrow(x+356,357,x+368,357)
f.panel(64,505,1472,213,'累计条件');f.lines(95,583,['playing 且未暂停、应用活跃、非 busy，且 0 ≤ delta < 2','delta ≥ 2 时整段跳过，不是“截断为两秒”；可能少计。'],30,gap=57,maxw=1390)
f.note('startedAt 保存开始日期；elapsed 保存有效秒数。');f.save()
f=Fig(12,2,'成绩比较前，先确定属于哪一局、哪一组','同局去重与最佳成绩分组，是两个不同的键')
f.panel(64,270,690,430,'对局 ID：防重复');f.lines(100,355,['Game UUID → Record ID','有 startedAt 才能记录','同一 ID 已存在 → 不重复插入','进行中换局 → 记录“放弃”'],31,gap=67,maxw=620)
f.panel(846,270,690,430,'配置 key：选可比较的胜局');f.lines(882,355,['列 × 行 − 雷数 − easy','经典与容易分开统计','只比较结果为“胜利”的记录','严格更快才算新纪录；追平不算'],31,gap=67,maxw=620)
f.note('清空历史会改变本地去重集合；这不是跨设备永久幂等服务。');f.save()
# MS13 restoration and backup gap.
simple_flow(13,1,'恢复存档：解码以后还要检查状态','SavedState：version / preferences / game / elapsed / history', [('读取文件','state-v1.json'),('Codable 解码','字段与类型'),('业务校验','版本、结构、秒数、结果'),('恢复会话','playing → paused')], [('原子保存',['编码完整会话快照','成功替换后更新 lastSave']),('需要分别确认',['可解码 ≠ 棋盘结构合法','结构合法 ≠ 已证明历史真实'])],'当前 save 在 MainActor 同步执行，没有独立写入 actor。')
f=Fig(13,2,'坏档备份：当前实现还有失败缺口','try? copyItem 没有把复制失败变成写入阻断')
f.node(90,270,380,110,'原存档读取失败','准备恢复为默认新局',ORANGE);f.node(610,270,380,110,'尝试复制坏档','复制错误被 try? 忽略',RED);f.node(1130,270,380,110,'后续仍可保存','定时写入可能替换原档',RED)
f.arrow(485,325,595,325);f.arrow(1005,325,1115,325,RED)
f.panel(90,480,1420,240,'事实边界与改进方向',RED);f.lines(125,562,['当前：不能保证复制失败时原文件不被覆盖。','改进建议：确认备份成功才允许覆盖，失败时保留只读或写入新路径。','“已保留”的文案必须来自实际复制结果，而不是尝试动作。'],28,gap=48,maxw=1340)
f.note('上方是现状与建议的区分；本轮没有修改游戏实现。');f.save()
# MS14 lifecycle + screenshot.
simple_flow(14,1,'设置随主窗口展示，关闭后仍保持暂停','settingsRequested 驱动 sheet；settingsVisible 表达实际显示', [('请求设置','必要时先打开主窗口'),('onAppear','结算时间，暂停对局'),('编辑五页','按字段策略实时或显式保存'),('onDisappear','保存，等待主动继续')], [('游戏配置草稿',['保存为下一局默认值','不会直接重建当前棋盘']),('新局确认独立处理',['pendingNew 保存待确认请求','取消不记录放弃；确认才换局'])],'关闭设置不等于撤回所有修改；不要把“完成”当成事务提交。')
# MS15 theme layers + screenshot.
f=Fig(15,1,'默认值 + 用户覆盖，亮暗分别保存','42 个语义角色；配置存不透明 sRGB 分量')
f.panel(64,270,690,440,'亮色方案 light');f.lines(98,350,['覆盖存在且合法 → 使用覆盖','否则 → 读取亮色默认值','单个坏键 → 只回退这一项','整套坏结构 → 回退亮色方案'],30,gap=69,maxw=625)
f.panel(846,270,690,440,'暗色方案 dark');f.lines(880,350,['独立字典，不随 light 覆盖','默认颜色不做简单反色','dark 损坏不拖累 light','未知角色键忽略，不承诺无损保留'],30,gap=69,maxw=625)
f.note('主题局部容错应保留当前棋盘、时间与历史。');f.save()
# MS16 picker dataflow + screenshot.
simple_flow(16,1,'三种输入，一份 RGB 事实','即时预览与延迟保存分别处理', [('HSV 拖动','选择色相、饱和度、明度'),('RGB 模型','合法分量 0...1'),('界面同步','RGB / HEX / 预览'),('延迟落盘','停更 250 ms 后保存')], [('HEX 先保留编辑草稿',['非法输入不覆盖当前颜色','成功应用后规范化为六位 HEX']),('颜色与保存的边界',['灰黑色同步时保留原色相','关闭设置时显式 save 收束最新值'])],'单项 / 当前方案 / 全部方案重置，不应影响棋盘与历史。')
# MS17 oracle and evidence.
simple_flow(17,1,'穷举对照器：验证“有没有解”','八变量、三颗雷；候选位掩码范围为 0...255', [('枚举候选','筛雷数、点击安全、方程'),('得到参考集合','空集为无解，非空为有解'),('运行求解器','普通与 preferred 两种'),('分别核对','有解性一致 + 每份解合法')], [('防止漏解',['枚举非空而 solve 为 nil → 失败','不能只检查返回解的雷数']),('测试范围',['穷举候选，不是全部方程组合','有限样本不是任意规模形式化证明'])],'偏好可改变返回哪份布局，但不能改变约束是否可满足。')
f=Fig(17,2,'测试结论，要与实际执行范围对应','本轮：2026-11-29 · 规则与隔离会话检查')
for i,(t,ls,c) in enumerate([('规则检查',['10804 项断言通过','小系统对照与完整胜负','包含本地首击补丁'],GREEN),('会话检查',['原脚本模块路径失败','按实际构建路径适配','独立临时目录通过'],ORANGE),('未覆盖的范围',['完整 GUI 与 VoiceOver','最低系统和跨机器安装','坏档复制失败写入阻断'],MUTED)]):
 x=64+i*500;f.panel(x,275,472,445,t,c);f.lines(x+26,372,ls,28,gap=84,maxw=420)
f.note('断言数量可记录，但不能代替输入范围与失败场景说明。');f.save()
# MS18 packaging + screenshot audio.
simple_flow(18,1,'交付链：程序、资源与说明一起进入 App','脚本表达的流程，不等于本轮重新构建或发布成功', [('Swift 构建','arm64 / 指定配置'),('组装 App','二进制、资源、图标、说明'),('临时签名','ad hoc，未公证'),('生成 DMG','verify + SHA-256')], [('需要核对的材料',['Info.plist 版本与资源包位置','第三方音频来源及应用文件摘要']),('结论边界',['可解码 ≠ 实际听感验收','摘要一致 ≠ 独立证明发布者身份'])],'macOS 14 是配置下限；本轮没有重做 DMG 或跨机器安装。')
(OUT.parent/'materials/visuals/diagram-manifest.json').write_text(json.dumps(records,ensure_ascii=False,indent=2)+'\n')
print(f'Rendered {len(records)} diagrams')
