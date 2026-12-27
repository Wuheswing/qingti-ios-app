import '../models/deck.dart';
import '../models/question.dart';

class SampleDecks {
  static StudyDeck buildPharmaSafetyDeck() {
    const deckId = 'sample_pharma_safety_v1';
    final now = DateTime(2026, 12, 27, 18, 35);

    final rawItems = <Question>[
      const Question(
        id: 'ps_01',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 0,
        type: QuestionType.singleChoice,
        stem: '制药工业生产中，下列哪项是间歇式反应工艺最突出的安全风险来源？',
        options: [
          QuestionOption(label: 'A', text: '公用工程水电消耗恒定不变'),
          QuestionOption(label: 'B', text: '人工频繁投料、切换品种与非稳态热积累'),
          QuestionOption(label: 'C', text: '全封闭管道连续稳态无切换运行'),
          QuestionOption(label: 'D', text: '仅使用常温常压水相稀释工序'),
        ],
        correctOptionLabels: ['B'],
        answerText: '正确答案：B',
        explanation:
            '制药生产多采用多品种、小批量、间歇式釜式操作，工艺条件随时间动态变化，人工介入多，易发生误投料及放热失控。',
      ),
      const Question(
        id: 'ps_02',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 1,
        type: QuestionType.multipleChoice,
        stem: '制药过程本质安全设计（ISD）通常遵循哪些核心原则？',
        options: [
          QuestionOption(label: 'A', text: '最小化（Minimize）：减少危险物料在线存量'),
          QuestionOption(label: 'B', text: '替代（Substitute）：用低毒高闪点溶剂替代高危溶剂'),
          QuestionOption(label: 'C', text: '缓和（Moderate）：在更温和的温压条件下反应'),
          QuestionOption(label: 'D', text: '简化（Simplify）：消除不必要的复杂管路与误操作点'),
        ],
        correctOptionLabels: ['A', 'B', 'C', 'D'],
        answerText: '正确答案：A、B、C、D',
        explanation: 'Trevor Kletz 提出的本质安全四大基本策略：最小化、替代、缓和、简化，是从源头削减风险的核心准则。',
      ),
      const Question(
        id: 'ps_03',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 2,
        type: QuestionType.trueFalse,
        stem: '只要反应釜配备了泄压安全阀，就完全不需要评估失控反应的最大绝热温升（ΔTad）。',
        options: [
          QuestionOption(label: 'A', text: '正确'),
          QuestionOption(label: 'B', text: '错误'),
        ],
        correctOptionLabels: ['B'],
        answerText: '正确答案：B（错误）',
        explanation:
            '安全阀属于被动减轻措施；若失控反应产气速率或分解速率极快，安全阀可能来不及泄放，必须先做热风险评估（如 ΔTad、MTSR、TMRad）。',
      ),
      const Question(
        id: 'ps_04',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 3,
        type: QuestionType.termDefinition,
        stem: '最大合成反应温度（MTSR）',
        answerPoints: [
          AnswerPoint(
            title: '核心定义',
            detail: '在目标合成反应冷却失效时，由于未反应物料继续绝热放热所能达到的最高体系温度。',
          ),
          AnswerPoint(
            title: '工程意义',
            detail: 'MTSR 是判断失控合成反应是否会进一步触发二次分解反应的关键温度阈值。',
          ),
        ],
        answerText:
            '核心定义\n在目标合成反应冷却失效时，由于未反应物料继续绝热放热所能达到的最高体系温度。\n\n工程意义\nMTSR 是判断失控合成反应是否会进一步触发二次分解反应的关键温度阈值。',
      ),
      const Question(
        id: 'ps_05',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 4,
        type: QuestionType.shortAnswer,
        stem: '简述制药企业溶剂使用过程中的主要危险类型及防控要点。',
        answerPoints: [
          AnswerPoint(
            title: '火灾爆炸风险',
            detail: '低闪点有机溶剂（如丙酮、乙醚、甲苯）蒸气易与空气形成爆炸性混合物，需氮封、防爆电气与静电跨接接地。',
          ),
          AnswerPoint(
            title: '职业中毒与暴露',
            detail: '卤代烃、苯系物等具有急慢性毒性，需采用密闭投料、局部排风与个体防护装备（PPE）。',
          ),
          AnswerPoint(
            title: '环境与废液不相容',
            detail: '废液混装可能引发剧烈放热或产气，需分类收集并核查化学品相容性矩阵。',
          ),
        ],
        answerText:
            '火灾爆炸风险\n低闪点有机溶剂（如丙酮、乙醚、甲苯）蒸气易与空气形成爆炸性混合物，需氮封、防爆电气与静电跨接接地。\n\n职业中毒与暴露\n卤代烃、苯系物等具有急慢性毒性，需采用密闭投料、局部排风与个体防护装备（PPE）。\n\n环境与废液不相容\n废液混装可能引发剧烈放热或产气，需分类收集并核查化学品相容性矩阵。',
      ),
      const Question(
        id: 'ps_06',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 5,
        type: QuestionType.singleChoice,
        stem: '根据 Stoessel 热风险等级评估准则，当分解反应绝热诱导期 TMRad 小于多少小时时，通常判定为高发生概率？',
        options: [
          QuestionOption(label: 'A', text: '8 小时（1 个班次内）'),
          QuestionOption(label: 'B', text: '72 小时'),
          QuestionOption(label: 'C', text: '168 小时'),
          QuestionOption(label: 'D', text: '720 小时'),
        ],
        correctOptionLabels: ['A'],
        answerText: '正确答案：A',
        explanation: '工业上常以 8h（单班应急窗口）和 24h（一天应急窗口）作为 TMRad 概率分级基准，小于 8h 风险高。',
      ),
      const Question(
        id: 'ps_07',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 6,
        type: QuestionType.thinking,
        stem: '为什么实验室小试安全的制药合成路线，在车间中试或放大生产时仍可能发生热失控事故？',
        answerPoints: [
          AnswerPoint(
            title: '比表面积显著下降',
            detail: '反应釜体积按立方增长而换热面积按平方增长，单位体积移热能力大幅降低。',
          ),
          AnswerPoint(
            title: '传质与混合滞后',
            detail: '放大后搅拌不均易造成局部过浓、局部过热或滴加物料累积（热累积度升高）。',
          ),
          AnswerPoint(
            title: '操作耗时延长',
            detail: '升温、保温、蒸馏及出料时间拉长，导致热敏中间体长期受热诱发副反应分解。',
          ),
        ],
        answerText:
            '比表面积显著下降\n反应釜体积按立方增长而换热面积按平方增长，单位体积移热能力大幅降低。\n\n传质与混合滞后\n放大后搅拌不均易造成局部过浓、局部过热或滴加物料累积（热累积度升高）。\n\n操作耗时延长\n升温、保温、蒸馏及出料时间拉长，导致热敏中间体长期受热诱发副反应分解。',
      ),
      const Question(
        id: 'ps_08',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 7,
        type: QuestionType.singleChoice,
        stem: '在 GMP 与 EHS 双重要求下，高活性原料药（HPAPI）车间的压差控制原则应为？',
        options: [
          QuestionOption(label: 'A', text: '核心暴露区维持相对走廊极高正压以防尘'),
          QuestionOption(label: 'B', text: '采用隔离器/气锁间，使粉尘暴露核心区相对外围呈受控负压梯度'),
          QuestionOption(label: 'C', text: '开启外窗自然对流通风稀释高活性粉尘'),
          QuestionOption(label: 'D', text: '排风无需经过高效过滤（HEPA）直接高空排放'),
        ],
        correctOptionLabels: ['B'],
        answerText: '正确答案：B',
        explanation:
            '高活性药物既要防交叉污染又要保护人员与环境，需使用密闭隔离器与气锁梯度压差，且排风须经 BIBO 高效过滤。',
      ),
      const Question(
        id: 'ps_09',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 8,
        type: QuestionType.multipleChoice,
        stem: '下列哪些属于粉尘爆炸五要素的组成部分？',
        options: [
          QuestionOption(label: 'A', text: '可燃性粉尘与助燃物（氧气）'),
          QuestionOption(label: 'B', text: '有效点火源（如静电火花、机械摩擦热点）'),
          QuestionOption(label: 'C', text: '粉尘云分散悬浮达到爆炸浓度极限'),
          QuestionOption(label: 'D', text: '相对受限空间'),
        ],
        correctOptionLabels: ['A', 'B', 'C', 'D'],
        answerText: '正确答案：A、B、C、D',
        explanation:
            '粉尘爆炸五边形包括：可燃粉尘、氧气、点火源、粉尘云分散悬浮、受限空间（在火灾三角形基础上增加分散与受限两个条件）。',
      ),
      const Question(
        id: 'ps_10',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 9,
        type: QuestionType.trueFalse,
        stem: '氮气本身无毒，因此在进入经氮气吹扫置换后的反应釜检修前无需检测氧含量。',
        options: [
          QuestionOption(label: 'A', text: '正确'),
          QuestionOption(label: 'B', text: '错误'),
        ],
        correctOptionLabels: ['B'],
        answerText: '正确答案：B（错误）',
        explanation:
            '氮气窒息是制药与化工受限空间头号致死原因之一！进入受限空间前必须强制通风并检测氧含量（19.5%~23.5%）。',
      ),
      const Question(
        id: 'ps_11',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 10,
        type: QuestionType.fillBlank,
        stem:
            '危险与可操作性分析（HAZOP）是以________为引导，结合________分析其偏离设计意图所导致的危险和可操作性问题的方法。',
        blankAnswers: ['引导词|Guide Words', '工艺参数'],
        answerPoints: [
          AnswerPoint(
            title: '第 1 空',
            detail: '引导词（Guide Words，如无、过多、过少、反向、伴随等）',
          ),
          AnswerPoint(
            title: '第 2 空',
            detail: '工艺参数（如流量、温度、压力、液位、组成等）',
          ),
        ],
        answerText: '第 1 空：引导词（Guide Words）\n第 2 空：工艺参数',
        explanation: '公式助记：引导词 + 工艺参数（流量/温度/压力/液位）= 偏差（Deviation）。',
      ),
      const Question(
        id: 'ps_12',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 11,
        type: QuestionType.shortAnswer,
        stem: '保护层分析（LOPA）在制药工艺安全设计中的核心作用是什么？',
        answerPoints: [
          AnswerPoint(
            title: '半定量风险评估',
            detail: '连接定性 HAZOP 与定量 QRA，评估现有独立保护层（IPL）能否将事故频率降至可容许风险水平。',
          ),
          AnswerPoint(
            title: '确定安全完整性等级（SIL）',
            detail: '根据剩余风险缺口，科学计算安全仪表功能（SIF）所需的 SIL 等级（SIL1 ~ SIL3）。',
          ),
        ],
        answerText:
            '半定量风险评估\n连接定性 HAZOP 与定量 QRA，评估现有独立保护层（IPL）能否将事故频率降至可容许风险水平。\n\n确定安全完整性等级（SIL）\n根据剩余风险缺口，科学计算安全仪表功能（SIF）所需的 SIL 等级（SIL1 ~ SIL3）。',
      ),
      const Question(
        id: 'ps_13',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 12,
        type: QuestionType.singleChoice,
        stem: '在半间歇滴加放热反应中，为了降低物料热累积度，最有效的工艺控制策略是？',
        options: [
          QuestionOption(label: 'A', text: '降低反应温度导致反应速率过慢而维持原滴加速度'),
          QuestionOption(label: 'B', text: '将全部反应物一次性投入釜中后再缓慢升温（Batch 模式）'),
          QuestionOption(label: 'C', text: '确保适宜反应活性温度下受控限速滴加，使“滴入即反应、放热即移走”'),
          QuestionOption(label: 'D', text: '关闭夹套冷却水依靠环境散热'),
        ],
        correctOptionLabels: ['C'],
        answerText: '正确答案：C',
        explanation:
            '过低温度下滴加会导致未反应物料大量累积（形成准间歇炸弹）；应在受控反应温度下匹配滴加速率与移热能力。',
      ),
      const Question(
        id: 'ps_14',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 13,
        type: QuestionType.termDefinition,
        stem: '化学品安全技术说明书（SDS）',
        answerPoints: [
          AnswerPoint(
            title: '定义概述',
            detail: '传递化学品理化特性、燃爆危险、健康危害、急救消防、泄漏处置及法规信息的十六项标准化技术文件。',
          ),
          AnswerPoint(
            title: '现场要求',
            detail: '车间现场须随时可查阅所涉原料、中间体、溶剂和试剂的中文现行有效 SDS。',
          ),
        ],
        answerText:
            '定义概述\n传递化学品理化特性、燃爆危险、健康危害、急救消防、泄漏处置及法规信息的十六项标准化技术文件。\n\n现场要求\n车间现场须随时可查阅所涉原料、中间体、溶剂和试剂的中文现行有效 SDS。',
      ),
      const Question(
        id: 'ps_15',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 14,
        type: QuestionType.multipleChoice,
        stem: '非导电易燃溶剂在管道输送和离心甩滤过程中防静电的关键措施包括？',
        options: [
          QuestionOption(label: 'A', text: '限制管道流速（通常低电导率液体流速控制在 1 m/s 以下）'),
          QuestionOption(label: 'B', text: '采用液下管（伸入釜底）或沿壁进料，严禁高位喷溅进料'),
          QuestionOption(label: 'C', text: '设备法兰跨接与可靠静电接地，配合全过程氮气惰化保护'),
          QuestionOption(label: 'D', text: '使用绝缘塑料桶直接在离心机口敞口接料'),
        ],
        correctOptionLabels: ['A', 'B', 'C'],
        answerText: '正确答案：A、B、C',
        explanation:
            '高位喷溅与绝缘塑料容器极易积聚静电荷引发放电引燃溶剂蒸气；限制流速、浸没进料、接地及氮封是核心防线。',
      ),
      const Question(
        id: 'ps_16',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 15,
        type: QuestionType.trueFalse,
        stem: '微通道连续流反应器由于持液量极小、比表面积极大，非常适合用于强放热硝化、重氮化等高危制药工艺的本质安全改造。',
        options: [
          QuestionOption(label: 'A', text: '正确'),
          QuestionOption(label: 'B', text: '错误'),
        ],
        correctOptionLabels: ['A'],
        answerText: '正确答案：A（正确）',
        explanation:
            '微反应器在线持液量可降至传统反应釜的千分之一以下，传热系数高出 1~2 个数量级，是国家重点推广的高危工艺连续化改造方向。',
      ),
      const Question(
        id: 'ps_17',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 16,
        type: QuestionType.shortAnswer,
        stem: '变更管理（MOC）在预防制药车间事故中为何至关重要？',
        answerPoints: [
          AnswerPoint(
            title: '识别衍生风险',
            detail: '原料供应商、溶剂规格、釜型材质或控制逻辑的细微变更，可能引入催化分解杂质或腐蚀隐患。',
          ),
          AnswerPoint(
            title: '闭环审批与培训',
            detail: '确保所有工艺/设备/操作变更经过安全评估、规程更新与岗位培训后方可投用。',
          ),
        ],
        answerText:
            '识别衍生风险\n原料供应商、溶剂规格、釜型材质或控制逻辑的细微变更，可能引入催化分解杂质或腐蚀隐患。\n\n闭环审批与培训\n确保所有工艺/设备/操作变更经过安全评估、规程更新与岗位培训后方可投用。',
      ),
      // Question 18 (index 17) — Exact match to user's reference screenshot!
      const Question(
        id: 'ps_18',
        deckId: deckId,
        chapter: '第 1 章  绪论',
        orderIndex: 17,
        type: QuestionType.thinking,
        stem: '制药过程事故可体现出哪些特点？',
        answerPoints: [
          AnswerPoint(
            title: '诱因多',
            detail: '多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。',
          ),
          AnswerPoint(
            title: '发展快',
            detail: '反应失控可导致温压骤升，继而引发泄漏、火灾或爆炸。',
          ),
          AnswerPoint(
            title: '影响广',
            detail: '毒物和污染物可随空气、水体扩散，危及人员和周边环境。',
          ),
        ],
        answerText:
            '诱因多\n多品种、间歇生产和频繁切换容易引起误投料、混料和交叉污染。\n\n发展快\n反应失控可导致温压骤升，继而引发泄漏、火灾或爆炸。\n\n影响广\n毒物和污染物可随空气、水体扩散，危及人员和周边环境。',
        explanation:
            '记忆口诀：「诱因多、发展快、影响广」——分别对应生产组织特征（多品种间歇）、物理化学动力学特征（失控温压骤升）与后果扩散特征（人员与生态环境）。',
      ),
      const Question(
        id: 'ps_19',
        deckId: deckId,
        chapter: '第 2 章  反应热风险评估',
        orderIndex: 18,
        type: QuestionType.singleChoice,
        stem: '用于测定微量样品分解放热起始温度与分解焓的常用热分析仪器是？',
        options: [
          QuestionOption(label: 'A', text: '差示扫描量热仪（DSC）'),
          QuestionOption(label: 'B', text: '紫外可见分光光度计（UV-Vis）'),
          QuestionOption(label: 'C', text: '旋光仪'),
          QuestionOption(label: 'D', text: '崩解时限测定仪'),
        ],
        correctOptionLabels: ['A'],
        answerText: '正确答案：A',
        explanation: 'DSC 可用毫克级样品快速筛查热稳定性及分解热，常与反应量热仪（RC1）和绝热量热仪（ARC）联用。',
      ),
      const Question(
        id: 'ps_20',
        deckId: deckId,
        chapter: '第 2 章  反应热风险评估',
        orderIndex: 19,
        type: QuestionType.essay,
        stem:
            '某放热间歇反应操作温度 Tp = 60℃，最大绝热温升 ΔTad = 110℃，反应物料热累积度 X = 50%，溶剂常压沸点 MTT = 105℃，二次分解起始温度 TD24 = 130℃。试求算最高合成温度 MTSR，判定热风险情景并提出工程削减措施。',
        answerPoints: [
          AnswerPoint(
            title: '步骤 1：计算最高合成温度 MTSR',
            detail: 'MTSR = Tp + X × ΔTad = 60℃ + 50% × 110℃ = 115℃。',
          ),
          AnswerPoint(
            title: '步骤 2：对比四个关键温度判定风险情景',
            detail:
                '温度排序为 Tp (60℃) < MTT (105℃) < MTSR (115℃) < TD24 (130℃)，属于 Stoessel 第 3 类（中等偏高）情景：冷却失效会引发溶剂沸腾冲料，但暂未直接触发二次分解。',
          ),
          AnswerPoint(
            title: '步骤 3：提出工程削减与防控措施',
            detail:
                '① 改间歇为受控半间歇滴加或微通道连续流，将热累积度降至 30% 以下使 MTSR < MTT；② 配备独立应急冷却水及顶部冷凝回流/安全泄放捕集系统，防止溶剂冲料超压。',
          ),
        ],
        answerText:
            '步骤 1：计算最高合成温度 MTSR\nMTSR = Tp + X × ΔTad = 60℃ + 50% × 110℃ = 115℃。\n\n步骤 2：对比四个关键温度判定风险情景\n温度排序为 Tp (60℃) < MTT (105℃) < MTSR (115℃) < TD24 (130℃)，属于 Stoessel 第 3 类情景：冷却失效会引发溶剂沸腾冲料，但暂未直接触发二次分解。\n\n步骤 3：提出工程削减与防控措施\n① 改间歇为受控半间歇滴加或微通道连续流，将热累积度降至 30% 以下使 MTSR < MTT；② 配备独立应急冷却水及顶部冷凝回流/安全泄放捕集系统，防止溶剂冲料超压。',
        explanation:
            '解题关键：牢记 MTSR = Tp + 累积度 × ΔTad，再依据 Tp、MTSR、MTT、TD24 的大小顺序对照 Stoessel 五类反应情景图即可快速准确作答。',
      ),
    ];

    return StudyDeck(
      id: deckId,
      title: '制药工程安全与过程控制',
      subtitle: '含绪论、反应热风险评估等章节核心考点（支持背题与答题双模式）',
      category: '专业课程',
      lastQuestionIndex: 17, // Opens right on Question 18 matching the reference screenshot!
      preferMemorizeMode: true,
      createdAt: now,
      updatedAt: now,
      questions: rawItems,
    );
  }
}
