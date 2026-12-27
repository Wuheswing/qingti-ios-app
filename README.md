# 轻题 (QingTi) — 面向 iPhone 与 iPad 的护眼背题刷题、资料导入与联网检索应用

**轻题 (QingTi)** 是一款专为 **iPhone 与 iPad** 深度打磨的原生通用（Universal iOS / iPadOS）轻量学习应用。采用长时阅读不疲劳的**暖米白护眼纸感配色（`#F9F8F3`）+ 深翠绿（`#1D6B52`）+ 薄荷绿参考答案卡（`#E3EFEA`）**，支持**背题 / 答题双模式无缝切换**、多格式本地资料导入、PDF 讲义 AI / 免 Key 智能制卡，以及题目内一键联网搜题与网页抓取建库。

---

## 一、核心功能亮点

### 1. 1:1 护眼背题 & 答题双模式
- **背题模式**：客观题自动高亮正确选项，主观题（思考题 / 简答题 / 名词解释 / 填空题）自动拆解为**加粗要点小标题 + 分段详解**的薄荷绿参考答案卡；支持**「遮挡背题（挖空回忆）」**开关，轻触卡片即可揭晓答案。
- **答题模式**：单选/判断即点即判（支持答对自动下一题），多选选完提交判分，主观题支持先写思路再对照参考答案进行**「没记住（记入错题）/ 有点模糊 / 已掌握」**三档掌握度自评。
- **答题卡、错题本与收藏夹**：按章节展示掌握状态色块（已掌握 / 错题 / 模糊 / 未学），支持按章节筛选、乱序刷题，以及在「错题·收藏」页一键发起专项重刷。
- **护眼细节**：支持日间护眼米白 / 夜间深色双主题，提供 4 档全局字号无级缩放与个人随手笔记。

### 2. 原生 iPhone & iPad 全尺寸通用适配
- **真 Universal 原生工程（`TARGETED_DEVICE_FAMILY = "1,2"`）**：绝非手机应用在 iPad 上的黑边放大模式，原生适配所有 iPhone 与 iPad 分辨率及 120Hz ProMotion 高刷屏。
- **iPad 横竖屏与多任务分屏**：完整支持 **iPadOS Split View（分屏浏览）与 Slide Over（侧拉悬浮）**，一边看教材/网课 PDF 一边用「轻题」背诵刷题。
- **iPad 宽屏分栏与外接键盘快捷键**：iPad 端自动切换为左侧 `NavigationRail` 侧边栏 + 多列题库网格，做题页可一键展开**右侧常驻联网解析分栏**；连接妙控键盘或蓝牙键盘时，支持 **`←` / `→` 左右方向键切题**、**`Space` 空格键揭晓答案**。

### 3. 多格式题库导入（含 Word / JSON 全兼容）与 PDF / 讲义智能出题
- **iPhone / iPad「文件 (Files) / iCloud Drive / 微信另存文件」直读导入**：支持一键选择或直接粘贴 **Word (`.docx` / `.doc`)、JSON (`.json` / `.jsonl`，兼容任意中英文键名、嵌套章节、题型字典、Pandas 列式及 GBK 编码)、TXT、Markdown (`.md`)、CSV (`.csv`)、PDF** 题库文件，智能识别章节、Word 自动编号、Word 表格题库、7 大题型与分点参考答案，粘贴或选文件后即时预览识别结果。
- **Word / PDF / 复习讲义自动出题（AI + 免 Key 双引擎）**：
  - 纯本地离线提取 `.docx` / `.doc` / `.pdf` / `.md` / `.txt` 讲义全文；
  - **✨ AI 智能提炼出题**：兼容 DeepSeek、Google Gemini、硅基流动、OpenAI 等接口，按指定题量与题型偏好自动生成带分点答案的高质量题卡；
  - **⚡ 本地规则免 Key 快速制卡**：无需填写任何 API Key、无需联网，自动扫描讲义标题层级、编号要点与定义句式生成背诵题卡。
- **跨设备无损备份**：支持将任意题库一键导出为 JSON 或 Markdown，轻松在 iPhone 与 iPad 之间同步迁移。

### 4. 三大联网检索与网页建库能力
- **题目内一键联网搜题 / 查延伸解析**：背题遇到陌生概念时，点开「联网搜题」即可实时检索中文维基百科、OpenAlex 学术文献摘要与多引擎直达（百度 / Bing / 百度百科 / 知乎 / 学术），支持 AI 生成考点剖析与助记口诀，并**一键采纳写入本题个人笔记**。
- **按科目 / 知识点关键词联网搜资料建库**：输入如 `制药过程安全`、`热失控反应`、`药理学青霉素` 等关键词，勾选检索到的公开词条与文献摘要，一键转为可背诵题库。
- **输入网页 URL 自动抓取正文建库**：粘贴任意复习文章或知识网页链接，自动净化提取正文并一键生成复习题卡（保留原文溯源链接）。

---

## 二、手把手安装到 iPhone 与 iPad 教程

你可以根据手头设备任选以下三种方式之一安装使用（**即使没有 Mac 电脑、没有付费 Apple 开发者账号也能免费安装到真机**）：

### 方式 A：上传 GitHub 免费云端编译 `.ipa` + 自签安装（推荐，无需 Mac！）

本项目已内置 `.github/workflows/build-ios-ipa.yml` 云端打包工作流，推送到 GitHub 即可由 GitHub 官方 macOS 服务器自动编译生成 iPhone & iPad 通用 `.ipa` 安装包。

#### 第 1 步：获取云端编译好的 `.ipa` 文件
1. 在 GitHub 新建一个仓库（公开或私有均可），将本项目代码推送到 `main` 分支：
   ```bash
   git init
   git add .
   git commit -m "feat: 初始化轻题 iOS & iPadOS 通用工程"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
2. 打开 GitHub 仓库顶部菜单的 **`Actions`** 标签页，可以看到 **`Build Universal iOS & iPadOS IPA (Unsigned) & Web PWA`** 正在自动运行（也可随时点击 `Run workflow` 手动触发）。
3. 等待约 3~5 分钟编译变绿完成后，点进该次运行记录页面，在底部 **`Artifacts`** 区域点击下载 **`QingTi-iOS-iPadOS-unsigned-ipa`**，解压后即可得到 **`QingTi-iOS-iPadOS-unsigned.ipa`**！
   > 小贴士：如果你推送 `v1.0.0` 格式标签（`git tag v1.0.0 && git push origin v1.0.0`），工作流还会自动在仓库右侧 **`Releases`** 发布可直接下载的 `.ipa` 安装包！

#### 第 2 步：将 `.ipa` 自签安装到你的 iPhone 或 iPad（任选一款免费工具）

由于未签名 `.ipa` 需要绑定你自己的普通免费 Apple ID 才能安装到非越狱设备，推荐使用以下任一工具（全程免费）：

##### 方案 1：使用 Sideloadly（Windows / macOS 最简单首选）
1. 在电脑上前往 [Sideloadly 官网 (sideloadly.io)](https://sideloadly.io/) 下载并安装 Sideloadly（Windows 用户请确保同时安装了网页版非商店版 iTunes 与 iCloud 驱动）。
2. 用数据线将 **iPhone 或 iPad** 连接到电脑，在设备弹窗点击 **「信任此电脑」** 并输入锁屏密码。
3. 打开 Sideloadly：
   - 确认 `iDevice` 下拉框已识别到你的 iPhone / iPad；
   - 将 **`QingTi-iOS-iPadOS-unsigned.ipa`** 拖入左侧 `IPA` 图标框；
   - 在 `Apple Account` 栏输入你自己的 **普通免费 Apple ID 邮箱**；
   - 点击 **`Start`**，首次使用会提示输入 Apple ID 密码及手机收到的双重认证验证码（仅用于向苹果官方申请免费个人签名证书）。
4. 进度条显示 `Done.` 后，「轻题」图标即已出现在你的 iPhone / iPad 主屏幕上！
5. **首次打开必做信任设置**：
   - 打开 iPhone / iPad **「设置 -> 通用 -> VPN 与设备管理」**，在「开发者 App」下点击你的 Apple ID 邮箱，点击 **「信任」**；
   - 若系统为 **iOS 16 / iPadOS 16 ~ 18+**，请再前往 **「设置 -> 隐私与安全性 -> 拉到最底部『开发者模式』」**，开启开关并按提示重启设备，确认开启后即可畅快打开「轻题」！

##### 方案 2：使用 AltStore / SideStore（支持手机端每 7 天自动无线续签）
1. 电脑端安装 [AltServer](https://altstore.io/)（或安装一次后即可脱离电脑无线续签的 [SideStore](https://sidestore.io/)），先将 AltStore / SideStore 安装到 iPhone 或 iPad。
2. 将下载好的 `QingTi-iOS-iPadOS-unsigned.ipa` 通过隔空投送（AirDrop）、微信文件传输助手或 iCloud 云盘发到你的 iPhone / iPad「文件」App 中。
3. 在 iPhone / iPad 上打开 **AltStore / SideStore -> 底部 `My Apps` -> 左上角 `+` 号**，选择刚才保存的 `QingTi-iOS-iPadOS-unsigned.ipa`，等待自动签名安装完成即可（每 7 天在同一 Wi-Fi 或 WireGuard 下会自动续期，本地题库数据永久保留）。

##### 方案 3：使用爱思助手（Windows 中文界面一键签名）
1. 电脑打开 **爱思助手 (i4Tools)** 并用数据线连接 iPhone / iPad。
2. 点击顶部 **「工具箱 -> IPA 签名」**：
   - 添加 `QingTi-iOS-iPadOS-unsigned.ipa`；
   - 选择 **「使用 Apple ID 签名 -> 添加 Apple ID」** 输入你的免费 Apple ID 完成签名；
   - 点击「打开已签名 IPA 位置」。
3. 切回 **「我的设备 -> 应用游戏 -> 导入安装」**，选择刚刚签名生成的 `.ipa` 文件即可一键装入手机或 iPad（装完同样在手机「设置 -> 通用 -> VPN 与设备管理」信任证书即可）。

> **附注**：如果你的设备已安装 **TrollStore（巨魔商店）**，只需直接将 `QingTi-iOS-iPadOS-unsigned.ipa` 发送到手机并用 TrollStore 打开即可永久免签安装！

---

### 方式 B：Mac 电脑 Xcode 真机直连编译安装

如果你拥有一台 Mac 电脑，可直接通过数据线或无线调试编译到真机：

1. 确保已安装 Flutter SDK（`>= 3.24`）与 Xcode（`>= 15.0`）：
   ```bash
   flutter pub get
   open ios/Runner.xcworkspace
   ```
2. 在 Xcode 左侧点击 **`Runner`** 工程 -> 选择 **`Runner`** Target -> 切换到 **`Signing & Capabilities`** 标签页：
   - 勾选 **`Automatically manage signing`**；
   - 在 **`Team`** 下拉框登录并选择你的 Apple ID（`Personal Team`）；
   - 将 **`Bundle Identifier`** 修改为全球唯一标识（例如 `com.你的名字.qingtiApp`）。
3. 连接你的 iPhone 或 iPad，在顶部设备栏选中真机，在终端运行：
   ```bash
   flutter run --release
   ```

---

### 方式 C：免签名 Web / PWA 部署，Safari「添加到主屏幕」全屏离线使用

如果暂时不想插线签名，本项目已针对 **iPhone & iPad Safari 主屏幕独立运行（Standalone PWA）** 做深度定制：

1. 从 GitHub Actions 下载 **`QingTi-Web-PWA-bundle`**（解压 `QingTi-Web-PWA.zip`），或在本地执行：
   ```bash
   flutter build web --release
   ```
2. 将生成的静态网页目录一键免费托管至 **Cloudflare Pages / Vercel / Netlify / GitHub Pages**（若部署在 GitHub Pages 子路径下，编译时加 `--base-href "/仓库名/"`）。
3. 用 iPhone 或 iPad 自带的 **Safari 浏览器** 打开你的网页地址：
   - 点击屏幕底部（iPad 为右上角）的 **「分享」图标（方框向上箭头）**；
   - 向下滑动菜单，点击 **「添加到主屏幕 (Add to Home Screen)」** -> 点击右上角 **「添加」**。
4. 返回桌面点击高清翠绿 **「轻题」** 图标启动，即可隐藏全部浏览器地址栏与工具栏，获得与原生 App 一致的全屏护眼刷题体验（导入的题库、背题进度、错题与笔记均持久化保存在设备本地 IndexedDB/LocalStorage 中）。

---

## 三、多格式题库导入模板（可直接复制粘贴测试）

打开应用底栏/侧栏 **「导入」->「导入现成题库」**，既可点击「选择本地文件」从 iPhone/iPad「文件 / iCloud Drive」选取 `.txt` / `.md` / `.csv` / `.json` 文件，也可直接复制下方任意模板粘贴解析：

### 1. TXT / Markdown 智能格式模板（推荐，最易手写与整理）
支持自动识别 `第X章` / `# 标题` 章节、`[题型]` 标签、客观题选项以及主观题**「要点标题：详细内容」**分点参考答案卡片：

```markdown
第 1 章  绪论

1. [思考题] 制药过程事故可体现出哪些特点？
参考答案：
诱因多：多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。
发展快：反应失控可导致温压骤升，继而引发泄漏、火灾或爆炸。
影响广：毒物和污染物可随空气、水体扩散，危及人员和周边环境。
解析：建议结合“源头诱因—失控演化—环境后果”三步法串联记忆。

2. [单选题] 下列哪项指标常用于评估放热化学反应失控的严重程度？
A. 绝热温升 (ΔTad)
B. 溶液折射率
C. 相对分子质量
D. 表观黏度
答案：A
解析：绝热温升直接反映反应体系在散热完全失效时可能达到的最高温升幅度。

3. [多选题] 预防间歇反应釜热失控的常见工程控制措施包括哪些？
A. 控制滴加进料速率与联锁切断
B. 配置紧急冷却与急冷抑制系统
C. 设置安全泄放装置（安全阀/爆破片）
D. 取消温度与压力报警监控
答案：ABC

4. [判断题] 粉尘爆炸只需要可燃粉尘与氧气两个条件即可发生。
答案：错
解析：粉尘爆炸需同时满足可燃粉尘、助燃物（氧气）、点火源、粉尘悬浮形成达到爆炸极限的粉尘云以及受限空间（五要素）。

5. [名词解释] 最大反应速率到达时间 (TMRad)
参考答案：
定义核心：在绝热条件下，失控反应从当前起始温度发展到最大放热速率所需的时间。
工程意义：TMRad 越长，留给操作人员与应急联锁系统采取干预措施的安全时间窗口越充裕（通常以 TMRad ≥ 24h 作为工艺安全判据之一）。
```

### 2. CSV 表格格式模板（适合 Excel / Numbers / WPS 批量整理）
在 Excel / Numbers / WPS 表格中按以下表头整理，另存为 **`CSV UTF-8 (逗号分隔) (.csv)`** 即可直接导入：

```csv
章节,题型,题干,选项A,选项B,选项C,选项D,答案,解析
第 1 章 绪论,单选题,反应失控评估中 ΔTad 代表什么物理量？,绝热温升,活化能,反应焓,闪点,A,ΔTad 越大代表失控潜在后果越严重
第 1 章 绪论,多选题,化工过程本质安全化的基本策略包括哪些？,最小化 (Minimize),替代 (Substitute),缓和 (Moderate),简化 (Simplify),ABCD,Kletz 提出的本质安全四大核心原则
第 1 章 绪论,判断题,氮气惰化可以有效降低可燃蒸汽混合物的氧含量从而防止燃爆。,,,,,对,将氧浓度控制在极限氧浓度 (LOC) 以下即可抑爆
第 2 章 工艺安全,思考题,简述变更管理 (MOC) 的核心步骤。,,,,,"风险辨识：评估工艺、设备或原料变更引入的新增危害。
审批授权：经跨专业安全评审批准后方可实施。
培训交底：在开车前更新操作规程并完成一线人员培训。",切忌未经安全评估擅自改动工艺参数
```

### 3. JSON 结构化模板（支持完整分点 `answerPoints` 与备份还原）

```json
[
  {
    "chapter": "第 1 章  绪论",
    "type": "思考题",
    "stem": "制药过程事故可体现出哪些特点？",
    "answerPoints": [
      {
        "title": "诱因多",
        "detail": "多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。"
      },
      {
        "title": "发展快",
        "detail": "反应失控可导致温压骤升，继而引发泄漏、火灾或爆炸。"
      },
      {
        "title": "影响广",
        "detail": "毒物和污染物可随空气、水体扩散，危及人员和周边环境。"
      }
    ],
    "explanation": "可按事故发生前（诱因）、发生中（速度）、发生后（波及范围）三阶段记忆。"
  },
  {
    "chapter": "第 1 章  绪论",
    "type": "单选题",
    "stem": "当失控反应体系无法向外散热时，反应放热全部用于升高物料温度所引起的温升称为？",
    "options": [
      { "label": "A", "text": "绝热温升 (ΔTad)" },
      { "label": "B", "text": "最高合成温度 (MTSR)" },
      { "label": "C", "text": "技术最高温度 (MTT)" },
      { "label": "D", "text": "起始放热温度 (Tonset)" }
    ],
    "correctOptionLabels": ["A"],
    "explanation": "ΔTad = (-ΔHr · C0) / (ρ · Cp)。"
  }
]
```

---

## 四、AI 大模型接口配置说明（可选，不填也可全程免 Key 使用）

「轻题」内置了**本地免 Key 规则提炼引擎**与**免 Key 多源公开知识库联网检索（中文维基百科 + OpenAlex 学术文献）**，开箱即用。

如果你希望在导入 PDF 讲义、课堂笔记或网页资料时获得更聪明的智能出题与考点助记口诀，可在应用 **「设置 -> AI 大模型接口配置」** 中一键选择预设服务商并填入你自己的 API Key：

| 服务商预设 | 默认 Base URL | 推荐模型 (`Model`) | 获取地址与特点 |
| :--- | :--- | :--- | :--- |
| **DeepSeek（推荐）** | `https://api.deepseek.com/v1` | `deepseek-chat` | [platform.deepseek.com](https://platform.deepseek.com/)，中文专业课提炼极准、价格极低 |
| **Google Gemini** | `https://generativelanguage.googleapis.com/v1beta/openai` | `gemini-2.5-flash` | [aistudio.google.com](https://aistudio.google.com/)，提供免费额度，长文本 PDF 处理极快 |
| **硅基流动 SiliconFlow** | `https://api.siliconflow.cn/v1` | `Qwen/Qwen2.5-72B-Instruct` | [cloud.siliconflow.cn](https://cloud.siliconflow.cn/)，国内直连高速，支持多款开源免费/低价模型 |
| **OpenAI** | `https://api.openai.com/v1` | `gpt-4o-mini` | [platform.openai.com](https://platform.openai.com/)，需国际网络环境 |
| **自定义兼容接口** | 任意兼容 OpenAI `/chat/completions` 的地址 | 自定义模型名 | 支持接入本地 Ollama / vLLM 或任意第三方中转接口 |

> **隐私安全承诺**：你的 API Key 与所有个人题库、错题记录、学习笔记**仅保存在你当前 iPhone / iPad 设备本地存储中**，应用无任何中间后台服务器，请求由你的设备直接发往所选大模型官方接口。
