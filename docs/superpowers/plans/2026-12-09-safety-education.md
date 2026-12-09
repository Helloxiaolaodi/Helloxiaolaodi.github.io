# 生活安全教育综合指南 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在博客中新增一篇综合生活安全教育长文，按类别整理用户指定的消防、急救、用电、逃生主题并补充常见救命知识。

**Architecture:** 沿用博客现有 `YYYY-MM-DD-slug/index.typ` 文章结构，使用 `../index.typ` 的 `template`；文章用 Typst 标题层级、列表和表格组织。正文是静态内容，无运行时代码依赖。

**Tech Stack:** Typst、Hugo 风格 `content/Blog` 目录结构、Markdown 兼容的 Typst 标记。

**Spec:** 用户已批准的短设计（对话中）：创建 `content/Blog/2026-12-09-safety-education/index.typ`，分类覆盖消防灭火、现场急救、用电与电池、避险逃生、居家出行、应急准备；纠正未断电充电器着火不能浇水。

## Global Constraints

- 文章路径：`content/Blog/2026-12-09-safety-education/index.typ`
- 博客索引：`content/Blog/index.typ`
- 日期：`datetime(year: 2026, month: 12, day: 9)`
- 语言：`lang: "zh"`
- 模板：`#import "../index.typ": template` 与 `#show: template.with(...)`
- 用户列出的全部主题必须出现：各类灭火器、消防栓、CPR、海姆立克、油锅着火、充电器/电器着火、电动车锂电池着火、逃生绳结
- 充电器/电器火情必须写明：先确保安全并断电，未断电不得浇水，未断电只能使用二氧化碳或干粉灭火器；火势大时低姿弯腰、捂口鼻、关门窗后撤离并报警
- 绳结默认写八字结、双套结、称人结，并注明未经训练不要尝试高层绳索逃生
- 内容定位为科普，不替代正规培训和专业医疗/消防处置；急救优先拨打 120，火情优先拨打 119

## Review Focus

- 未断电电器/充电器火灾：不能出现“浇水”建议；必须给出断电、适用灭火器、撤离报警的顺序。
- 电动车锂电池火灾：应强调撤离、报警、不要搬入室内或近距离观察，不能把锂电池火当普通小火处理。
- CPR/AED 和海姆立克：成人、儿童、婴儿的差异不能混写；必须强调呼叫急救与使用 AED。
- 绳结与高层逃生：必须写明未经训练不要尝试高层绳索逃生，避免读者模仿危险动作。
- Typst 结构：front matter 字段、模板导入、标题层级与索引项必须能被现有构建流程识别。

---

### Task 1: 创建安全教育文章正文

**Files:**
- Create: `content/Blog/2026-12-09-safety-education/index.typ`

**Interfaces:**
- Consumes: `content/Blog/2026-12-08-metagenomic-workflow/index.typ` 的模板调用格式
- Produces: 可被 `content/Blog/index.typ` 引用的新文章页面

- [ ] **Step 1: 写入文章 front matter 与开篇**

创建 `content/Blog/2026-12-09-safety-education/index.typ`，内容以 `#import "../index.typ": template` 开始，使用 `template.with(title: "生活安全教育实用指南：从火灾处置到现场急救", description: ..., date: datetime(year: 2026, month: 12, day: 9), lang: "zh")`。开篇写清适用范围：家庭、校园、办公与户外常见风险；科普定位；先报警、先保证自身安全的总原则。

- [ ] **Step 2: 写消防与灭火大类**

写一、消防与灭火：火灾报警四要素；干粉、二氧化碳、泡沫、水基、洁净气体灭火器的适用与禁用；手提式灭火器提、拔、握、压、扫步骤（区分具体型号的说明）；消防栓两人协作开启、铺水带、接枪头、缓慢开阀、勿对带电设备射水；油锅着火盖锅盖/关火/覆盖湿毛巾或灭火毯，严禁浇水、端锅；充电器/电器着火按“先断电—二氧化碳/干粉灭火—撤离报警”顺序，未断电禁止浇水；锂电池热失控处理强调撤离、报警、隔离、不可搬进室内、复燃风险；家庭防火、火场逃生、逃生绳结八字结、双套结、称人结和高层绳索逃生警告。

- [ ] **Step 3: 写现场急救大类**

写二、现场急救：急救通用流程（评估现场、呼叫 120、说明地点与人数、先救重伤）；CPR 判断呼吸、呼救、按压位置、100–120 次/分钟、5–6 厘米、30:2 与持续按压、AED 配合；海姆立克成人/儿童腹部冲击、婴儿背部拍击与胸部按压、孕妇/肥胖者胸部冲击、自救；止血（直接压迫、加压包扎、止血带标注时间）、包扎、骨折固定、烧烫伤冲脱泡盖送、触电先断电再救人、溺水先脱离水体再急救、一氧化碳中毒开窗通风撤离、中暑、误食中毒不盲目催吐、晕厥/癫痫防护、蛇虫咬伤、化学品与眼部灼伤冲洗。

- [ ] **Step 4: 写其他安全大类**

写三、用电与电池：插排不过载、漏保测试、湿手不碰电器、充电设备通风与不使用劣质充电器；四、避险逃生：地震趴下/护头/抓牢、洪水与台风不涉水、踩踏护头胸和顺流移动；五、居家与出行：燃气泄漏不开关电器、厨房用火不离人、防跌落、儿童误吞、交通骑行头盔与反光、防溺水；六、应急准备：家庭应急包清单、报警信息卡、家庭逃生路线与演练、老人儿童和宠物照应。

- [ ] **Step 5: 写文末边界说明**

写明本文仅作科普记忆框架，不能替代红十字会/消防部门正规培训；真实事件优先听从 119、120、110、122 调度员指导；遇到不确定情况先撤离、先报警、先保证自身安全。

- [ ] **Step 6: 检查 Typst 内容与用户要求覆盖**

Read 新文件，核对：模板与日期字段正确；用户列出的八个主题逐项存在；充电器未断电不得浇水；绳结危险提示存在；各大类齐全；无乱码或明显未闭合的 Typst 标记。

### Task 2: 添加博客索引项

**Files:**
- Modify: `content/Blog/index.typ:10-16`

**Interfaces:**
- Consumes: `content/Blog/2026-12-09-safety-education/index.typ` 的标题与日期
- Produces: 博客首页可见的新文章入口

- [ ] **Step 1: 在 2026 年列表最前插入新条目**

在 `= 博客` 与 `== 2026` 下现有 2026-12-08 条目之前加入 `#tufted.blog-entry(date: datetime(year: 2026, month: 12, day: 9), path: "2026-12-09-safety-education/", title: "生活安全教育实用指南：从火灾处置到现场急救")`，保持与现有条目相同的格式和空行。

- [ ] **Step 2: 检查索引结构**

Read `content/Blog/index.typ`，确认新条目位于 2026 年最上方，路径与新建文件夹名称完全一致，标题与文章 front matter 一致，未改动其他条目。

### Task 3: 运行构建或静态验证

**Files:**
- Test: `content/Blog/2026-12-09-safety-education/index.typ`
- Test: `content/Blog/index.typ`

**Interfaces:**
- Consumes: Task 1 与 Task 2 完成后的博客目录
- Produces: 验证结果

- [ ] **Step 1: 查找项目构建入口**

Read `README.md` 中的构建/预览命令说明，确认该仓库如何验证 Typst 页面。若需要安装依赖或网络不可用，记录原因并改用静态检查。

- [ ] **Step 2: 运行可用验证**

若 README 给出本地构建命令且依赖已就绪，运行该命令检查新文章与索引。期望：构建成功，无 Typst 语法错误。

若构建依赖不可用，运行静态检查：Grep `content/Blog/2026-12-09-safety-education/index.typ` 中的 `#show: template.with`、`date: datetime(year: 2026, month: 12, day: 9)`、八个用户指定主题关键词，以及 `content/Blog/index.typ` 中的新路径；期望全部命中。

- [ ] **Step 3: 汇报结果**

说明实际执行的验证命令与结果；如果未运行构建，明确写出未运行原因，不得宣称页面已构建成功。
