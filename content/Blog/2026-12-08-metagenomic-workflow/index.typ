#import "../index.typ": template
#import "@preview/tablem:0.3.0": *

// 正文引用：用 #cite(编号, "键") 生成上标，点击跳到文末「参考文献」对应条目
#let cite(n, key) = super(text(size: 0.72em, link(label("ref-" + key))[#n]))

// 如需生成 RSS feed，必须填写 title、description 和 date 元数据
#show: template.with(
  title: "宏基因组分析全流程（Shotgun Metagenomics）",
  description: "面向研究生的鸟枪法宏基因组（shotgun metagenomics）教程：从实验设计、元数据与阴性对照，到质控去宿主、基于 reads 的物种/功能定量（MetaPhlAn4、HUMAnN3、Kraken2）、无参组装与基因目录（MEGAHIT、metaSPAdes、Prodigal、CD-HIT、Salmon）、功能注释（eggNOG-mapper、KEGG、CAZy、CARD、VFDB）、分箱与 MAG（MetaBAT2、CheckM2、GTDB-Tk）、病毒组（geNomad、CheckV），再到 α/β 多样性、PERMANOVA、差异与组成型数据标准化，附命令与数据库速查，串起一条可复现的完整流程。",
  date: datetime(year: 2026, month: 12, day: 8),
  lang: "zh",
)

= 宏基因组分析全流程（Shotgun Metagenomics）

宏基因组学（metagenomics）直接测序环境样本中*全部*微生物的 DNA，跳过分离培养，回答两个问题：*这些碱基来自哪些微生物（who is there）*，以及*它们携带哪些基因、执行什么功能（what can they do）*。它与 #link(<t-16s>)[16S 扩增子]的根本区别在于：扩增子只选择性地扩增 16S rRNA 的一段高变区，得到的是「属」级组成的定性快照；宏基因组则是全基因组鸟枪测序（whole-genome shotgun），把样本里所有基因组一起打碎测序，因而可解析到*种/株*级、并能直接定量*功能基因与代谢通路*#cite(1, "guide"), #cite(2, "nrmp")。

本文的组织原则是*把一条完整流程拆成前后衔接的几层*：实验设计与元数据是地基，质控去宿主是闸门，之后分成两条互不排斥的技术路线（详见 #link(<sec-routes>)[§0.3 两条主线]）——*基于 reads（reads-based，有参）*直接比对参考库得到物种/功能表，*基于组装（assembly-based，无参）*把 reads 拼成 contigs、预测基因、聚类成非冗余基因目录并定量，二者之上再做功能注释、分箱、多样性与统计。每一步都会标注它属于哪一层、产出什么表，避免把某个工具安放在它本不负责的位置。

#figure(
  image("imgs/fig1-overview.png"),
  caption: [宏基因组整体分析框架：原始数据预处理后分为基于 reads 的分类/功能定量与基于组装的 contigs→基因→注释两条主线，末端汇入 KEGG、eggNOG、CAZy、CARD 等数据库进行功能解读　#link("https://asa-blog.netlify.app/p/metagenomic-workflow/")[asa-blog.netlify.app/p/metagenomic-workflow]],
)

#figure(
  image("imgs/fig2-concept.jpeg"),
  caption: [宏基因组的实验概念流：样本（肠道/土壤/水体）→ DNA 提取 → 建库 → 测序 → 序列分析与组装重建 → 获得基因组序列 → 工具与软件分析　#link("https://microbenotes.com/metagenomics/")[microbenotes.com/metagenomics]],
)

#figure(
  image("imgs/fig3-tool-pipeline.png"),
  caption: [一条可落地的命令行链路：fastp 质控 → bowtie2 去宿主 → 同时进行 MetaPhlAn 物种定量与 MEGAHIT 组装 → Prodigal 基因预测 → CD-HIT 聚非冗余基因 → eggNOG-mapper 注释 → 回贴定量 → 汇总成 KEGG 功能表　#link("https://wanjinhu.github.io/2024/02/18/article-metagenomic/")[wanjinhu.github.io/2024/02/18/article-metagenomic]],
)

#line()

== 0. 概述、两条主线与工具分工

=== 0.1 宏基因组到底测了什么

宏基因组测序的对象是样本的*总 DNA*。#link(<t-guide>)[刘永鑫等（2020）的实用指南]把微生物组研究按「分子层面」分为三类手段：培养组（culturome，在微生物层面）、扩增子/宏基因组/宏病毒组（在 DNA 层面）、宏转录组（在 mRNA 层面）。宏基因组处在 DNA 层面的最高信息量位置：一次测序同时得到*物种组成*（分类学）与*功能潜力*（基因/通路）#cite(1, "guide")。

需要强调「功能潜力」四个字：DNA 层面的宏基因组测的是「样本里*编码了什么*」，并不等于「此刻*表达了什么、执行了多少*」。要回答后两者，需要宏转录组（RNA）、宏蛋白组或宏代谢组。把宏基因组的功能注释直接说成「菌群正在做某事」，是常见的第一类过度解读。

样本类型决定难度与测序量。对人类粪便这类「纯」微生物样本，单样本 6–9 GB 数据量通常足够；对土壤等高度复杂或宿主 DNA 污染重的样本，常需 30–300 GB#cite(1, "guide")。低生物量样本（如拭子、空气、组织）则要格外防污染，必须设阴性对照。

=== 0.2 与 16S 扩增子的取舍

#tablem[
  | 维度 | 16S rRNA 扩增子 | 鸟枪法宏基因组 |
  | :--- | :--- | :--- |
  | 测序对象 | 只扩 16S 某高变区（如 V3–V4） | 全部微生物总 DNA |
  | 分类分辨率 | 多为属级，种/株常不可靠 | 种/株级，可做菌株分型 |
  | 功能信息 | 只能「预测」（PICRUSt2 等） | 直接测得功能基因与通路 |
  | 数据量/成本 | 小、便宜（每样本百元级） | 大、昂贵（每样本数百至上千元） |
  | 分析门槛 | 低，笔记本可跑 | 高，需 Linux 服务器与较大内存 |
  | 典型用途 | 大样本探索、群落结构 | 机制研究、功能挖掘、MAG 重建 |
]

实践中的常见策略是「*扩增子铺面、宏基因组钻点*」：先用便宜的 16S 在大量样本上把群落结构摸清（见本博客另一篇 16S 全流程），再挑代表性样本做宏基因组拿物种精细分辨率与功能信息#cite(1, "guide")。

=== 0.3 两条主线：reads-based 与 assembly-based <sec-routes>

宏基因组下游分析有两条并行且常配合使用的主线：

- *基于 reads（有参 / 比对式）*：把质控后的 reads 直接比对到预构建的参考库（标记基因库或全基因组库），*不组装*，直接得到物种丰度表与功能基因丰度表。优点是快、内存小、低丰度也能测到；缺点是受参考库覆盖限制，*只能看到「库里有的」东西*。代表工具：MetaPhlAn4（物种）、HUMAnN3（功能）、Kraken2（k-mer 分类）。
- *基于组装（无参 / de novo）*：先用 MEGAHIT/metaSPAdes 把 reads 拼成较长的重叠群（contigs），再预测开放阅读框（ORF/基因）、聚类去冗余、回贴定量，得到「基因目录」。优点是能发现参考库里没有的新基因/新基因组，并可进一步分箱得到 MAG；缺点是计算重、组装易被菌株多样性与覆盖不均打断#cite(2, "nrmp")。

两条线不是二选一，而是*分工互补*：物种组成常用 reads-based 快速出表，功能与新基因挖掘常走 assembly-based，病毒、耐药组、MAG 几乎必须走组装。下面的总表把每一层「输入 → 工具 → 输出」列清楚，后文按此顺序展开。

=== 0.4 工具分工总表

#tablem[
  | 阶段 | 主要输入 | 代表工具 | 关键输出 |
  | :--- | :--- | :--- | :--- |
  | 质控 | 原始双端 fastq | FastQC、MultiQC、fastp、Trimmomatic | clean reads + 质量报告 |
  | 去宿主 | clean reads + 宿主基因组 | Bowtie2、BWA、KneadData | 去宿主 reads |
  | 物种定量（reads） | clean reads | MetaPhlAn4、Kraken2、Bracken | 物种丰度表 |
  | 功能定量（reads） | clean reads | HUMAnN3 | 基因家族/通路丰度表 |
  | 组装 | clean reads | MEGAHIT、metaSPAdes | contigs |
  | 组装评价 | contigs | QUAST/metaQUAST、CAMI 基准 | N50、完整度指标 |
  | 基因预测 | contigs | Prodigal、MetaGeneMark | 蛋白/核酸序列 |
  | 去冗余 | 预测基因 | CD-HIT、MMseqs2 | 非冗余基因目录 |
  | 基因定量 | 目录 + reads | Salmon、Bowtie2 | 基因丰度表 |
  | 功能注释 | 非冗余蛋白 | eggNOG-mapper、DIAMOND、dbCAN2、RGI、VFDB | 功能注释表 |
  | 分箱 | contigs + 深度 | MetaBAT2、MaxBin2、CONCOCT、VAMB、SemiBin2 | bins（草案基因组） |
  | 分箱优化/评价 | 多套 bins | DAS Tool、MetaWRAP、CheckM2、GUNC | 高质量 MAG |
  | 去冗余/物种归属 | MAG | dRep、GTDB-Tk | 非冗余 MAG + 分类 |
  | 病毒 | contigs/MAG | geNomad、CheckV | 病毒序列/基因组 |
  | 多样性统计 | 丰度表 + 元数据 | vegan、LEfSe、ANCOM-BC2、MaAsLin2、ALDEx2 | α/β、差异、关联 |
]

=== 0.5 术语与关键口径 <sec-keyterms>

后文反复出现的术语（reads、contig、ORF、覆盖度、N50、MAG、bins、α/β 多样性、PERMANOVA、组成型数据、CLR、TPM/CPM 等）已统一收录到文末的 #link(<glossary>)[附表：术语]，其中部分术语在正文首次出现处加了内链，点击可跳转到对应条目。这里只强调三个最容易混淆、也最影响结论的口径：

#tablem[
  | 口径 | 含义 | 为什么重要 |
  | :--- | :--- | :--- |
  | 相对丰度 ≠ 绝对丰度 | 测序只给出各分类/基因的占比，无法直接给绝对细胞数 | 一个类群占比升高可能只是别人降了，需绝对定量（加内标/流式）校正 |
  | 覆盖度（coverage/depth） | 某位点被 reads 覆盖的倍数 | 组装、分箱、变异检测都依赖覆盖度；覆盖不均会导致断点 |
  | 数据库版本 | 分类/功能注释依赖参考库版本 | 换库会改变结果，方法与版本必须写进方法学 |
]

#line()

== 1. 实验设计与元数据：先保住可解释性

宏基因组的结论上限，很大程度在*测序之前*就已决定。样本采集、保存、DNA 提取、建库每一步都会引入偏倚，而偏倚一旦进入数据就很难在分析端完全去除#cite(2, "nrmp")。

=== 1.1 研究设计与样本量

按研究目标选择设计：观察性研究揭示自然变异；横断面研究给出单时间点快照；病例对照研究比较患病与健康；纵向研究追踪随时间变化；随机对照试验（RCT）是因果推断的金标准。设计确定后应做事前*功效分析*（基于预实验或文献效应量）估算样本量，避免「测完才发现不显著」#cite(2, "nrmp")。

=== 1.2 采样、保存与 DNA 提取

- *采样*：需保证样本代表研究目标、无交叉污染、并设阴阳对照。粪便研究推荐晨便、尽快液氮/ −80 ℃ 保存，或存于稳定液；水体按预设深度现场过滤；土壤用灭菌工具、避表层/深层密度差异。
- *保存*：温度波动、氧气暴露、反复冻融会破坏核酸完整性，甚至筛选出难裂解菌而引入偏倚。分装冻存、避免反复冻融是基本功。
- *DNA 提取*：裂解方法对结果影响最大。短读长建库常用珠磨（bead-beating）以裂解革兰氏阳性菌与真菌；长读长建库倾向酶解以免机械打断。*没有一种方法适用于所有样本*，方法必须记录并可复现#cite(2, "nrmp")。

=== 1.3 阴阳对照与批次

低生物量样本尤其要防污染假阳性：

- *阴性对照（negative control）*：如无 DNA 水、采样拭子空白、邻近空气样本，用于识别采样/提取/试剂引入的污染。
- *阳性对照 / 内标（positive control / spike-in）*：如人工合成菌群或外源 DNA，用于量化提取效率与分析偏倚，并支持绝对定量（见第 8 节）。
- *批次记录*：提取试剂盒、批次、操作者、日期都要进元数据，否则无法判断组间差异是否只是「批次效应」。

=== 1.4 元数据与最低信息标准

元数据不是附属品，而是下游统计能否成立的前提。国际上已有*最低信息标准*可直接对照填写：扩增子/标记基因用 MIMARKS#cite(41, "mimarks")，单菌草图与宏基因组组装基因组用 MISAG/MIMAG#cite(42, "mimag")，未培养病毒基因组用 MIUViG#cite(43, "miuvig")。把「抽样方法、时间、地点、操作员、提取试剂盒、批次、引物与标签、测序平台与读长」写进元数据，是对结果负责的最低要求#cite(1, "guide")。

#line()

== 2. 质控与去宿主：给下游一个干净输入

原始下机数据含低质量碱基、测序接头、以及（宿主样本里）大量宿主 DNA。质控与去宿主是整个流程里*最便宜、收益最高*的一步——脏数据会一路污染组装、分箱与注释。

=== 2.1 质量评估

先用 FastQC 逐样本看质量，再用 MultiQC 汇总成一张总览表，判断是否需要裁剪以及裁剪策略。

```bash
# 逐样本质量评估，再汇总（输出 multiqc_report.html）
fastqc -t 16 -o qc_raw/ *.fq.gz
multiqc qc_raw/ -o qc_raw/multiqc
```

关注指标：Phred 质量分布（一般要求 Q20 > 90%、Q30 > 80%）、GC 含量是否异常偏移、是否残留接头、k-mer 是否过度富集（可能提示污染或重复序列）。

=== 2.2 接头与低质量碱基修剪（fastp / Trimmomatic）

#link(<t-fastp>)[fastp]#cite(30, "fastp") 一站式完成接头检测、质量裁剪、长度过滤与报告，速度快、参数少，是短读长的首选：

```bash
fastp \
  -i raw/S1_1.fq.gz -I raw/S1_2.fq.gz \
  -o clean/S1_1.fq.gz -O clean/S1_2.fq.gz \
  -q 20 -u 30 -l 50 -n 5 \
  --detect_adapter_for_pe \
  -w 16 -j qc/S1.fastp.json -h qc/S1.fastp.html
# -q 20 质量阈值; -u 30 允许30%低质量碱基; -l 50 最短保留长度; -n 5 最大N数
```

也可用 #link(<t-trim>)[Trimmomatic]#cite(31, "trimmomatic") 精细控制（`ILLUMINACLIP`、`SLIDINGWINDOW`、`MINLEN`）。两者选其一即可，不必叠加过度裁剪——过度修剪会损失真实低丰度信号。

=== 2.3 去宿主（KneadData / Bowtie2）

宿主相关样本（人/动物肠道、组织、呼吸道）常混有大量宿主 DNA，必须去除，否则组装与分类都会被宿主序列淹没。标准做法是把去宿主 reads *反选*出来（即保留*未*比对到宿主的 reads）。

用 Bowtie2 手动去宿主：

```bash
# 建宿主索引（一次即可，如人类 GRCh38）
bowtie2-build host/GCF_000001405.40.fna host/grch38

# 反选：--un-conc-gz 输出「未比对」的双端 reads，比对上的丢弃
bowtie2 -p 16 -x host/grch38 \
  -1 clean/S1_1.fq.gz -2 clean/S1_2.fq.gz \
  --un-conc-gz host_rm/S1_%.fq.gz -S /dev/null 2> host_rm/S1.bowtie2.log
```

#link(<t-kneaddata>)[KneadData] 把 Trimmomatic + Bowtie2 + 相关脚本串成一条命令，是官方推荐的一体化方案#cite(1, "guide")：

```bash
kneadData \
  --input1 clean/S1_1.fq.gz --input2 clean/S1_2.fq.gz \
  --output-prefix S1 \
  --trimmomatic /path/to/trimmomatic \
  --bowtie2 /path/to/bowtie2 --bowtie2-db host/grch38 \
  --cat-final-output --threads 16 \
  --output host_rm/
```

注意输出命名：KneadData 在 `host_rm/` 下按前缀生成文件。加 `--cat-final-output` 时，最终去宿主 reads 被合并成单个 `host_rm/S1_kneaddata.fastq`（MetaPhlAn、HUMAnN 这类单输入工具可直接用）；*去掉* `--cat-final-output` 则得到配对文件 `host_rm/S1_kneaddata_paired_1.fastq` 与 `_paired_2.fastq`（`unmatched` 未配对/单端 reads 质量偏低，组装与定量一般只用 paired 结果，可丢弃）。另外，若 trimmomatic、bowtie2 与 KneadData 装在同一个 conda 环境，`--trimmomatic`、`--bowtie2` 的路径通常可省略（KneadData 会自动定位），此处留占位路径仅为示意。

全文其余命令里的 `host_rm/S1_1.fq.gz`、`host_rm/S1_2.fq.gz` 特指*上面 Bowtie2 手动去宿主*的输出（由 `--un-conc-gz host_rm/S1_%.fq.gz` 生成）。两条路线二选一：走 Bowtie2，则忽略 KneadData 段；走 KneadData，则后续命令改用它的实际输出名（或用 `mv`/软链接统一命名），不要混用。

#tablem[
  | 样本类型 | 是否去宿主 | 备注 |
  | :--- | :--- | :--- |
  | 人类/动物粪便 | 建议 | 粪便宿主比例较低但仍需去 |
  | 组织、呼吸道、皮肤 | 必须 | 宿主占比可极高，不去则后续全废 |
  | 土壤、水体等环境 | 一般不需要 | 无明确宿主；注意腐殖酸抑制 |
  | 低生物量拭子 | 必须 + 严控污染 | 同时依赖阴性对照判读 |
]

=== 2.4 长读长质控（NanoFilt / LongQC，按需）

若用 ONT/PacBio 长读长，质控工具换成 NanoFilt（按平均质量、长度、GC 过滤）与 LongQC（评估「无意义读长」比例）。长读长在菌株解析、耐药基因遗传背景上优势明显，但平均错误率高于 Illumina，需专门流程#cite(2, "nrmp")。

#line()

== 3. 基于 reads：物种与功能的快速定量

这一层*不组装*，把去宿主 reads 直接比对参考库，最快拿到物种组成表与功能丰度表。适合大样本、低丰度检出、以及作为组装流程的交叉验证。

=== 3.1 MetaPhlAn4：标记基因法做种级物种定量

#link(<t-metaphlan>)[MetaPhlAn4]#cite(3, "metaphlan4") 用约 510 万个「种级基因组 bin（SGB）特异标记基因」建库，把 reads 比对到这些标记基因上，估算各 SGB 的相对丰度。标记基因法的*特异性高*（不会把近缘物种混为一谈），但*灵敏度略低于全基因组比对*——它只测「库里标记基因覆盖到的」类群#cite(2, "nrmp")。

#figure(
  image("imgs/fig4-metaphlan4.jpg"),
  caption: [MetaPhlAn 4 从 100 余万参考基因组与 MAG 出发，定义了约 510 万个 SGB 特异标记基因；比对 reads 后经质量过滤与覆盖稳健平均，输出跨 SGB 归一化的物种丰度谱　#link("https://www.nature.com/articles/s41587-023-01688-w")[Blanco-Míguez et al., Nat Biotechnol 2023]],
)

```bash
# 单样本物种定量（双端合并输入，-t fastq）
metaphlan \
  host_rm/S1_1.fq.gz,host_rm/S1_2.fq.gz \
  --input_type fastq --nproc 16 \
  --bowtie2out S1.bowtie2.bz2 \
  -o profile/S1_profile.txt

# 合并所有样本成一张丰度矩阵（行=物种, 列=样本）
merge_metaphlan_tables.py profile/*_profile.txt > merged_species.txt
```

进一步可做菌株级分析（StrainPhlAn）：用 meta 模式对标记基因做多序列比对构建菌株系统树，用于菌株追踪与 FMT/院内感染溯源。注意 MetaPhlAn4 支持用自建 MAG 扩充物种库，能提升对环境样本的覆盖。

=== 3.2 HUMAnN3：把 reads 映射到通路，得到功能谱

#link(<t-humann>)[HUMAnN3]#cite(4, "humann3") 是 reads-based 功能定量的标准工具。它把 reads 比对到 UniRef 蛋白库，再映射到 MetaCyc 通路，输出三张表：*基因家族（gene families）*、*通路丰度（path abundance）*、*通路覆盖度（path coverage）*。其最大特色是*stratified（分层）输出*——能把某个功能「由哪些物种贡献」拆开，直接回答「样本内/样本间对某功能的物种贡献多样性」#cite(1, "guide")。

```bash
# HUMAnN 以单文件为输入：把双端 reads 合并（每条 read 独立比对，配对信息非必需）
cat host_rm/S1_1.fq.gz host_rm/S1_2.fq.gz > host_rm/S1_merged.fq.gz
# 可复用上一步的物种谱（能大幅加速）
humann -i host_rm/S1_merged.fq.gz \
  --taxonomic-profile profile/S1_profile.txt \
  --threads 16 -o humann/S1

# 产物：S1_genefamilies.tsv / S1_pathabundance.tsv / S1_pathcoverage.tsv

# 归一化、合并、拆分物种贡献
humann_renorm_table -i humann/S1_pathabundance.tsv --units cpm -o humann/S1_path_cpm.tsv
humann_join_tables -i humann/ -s _pathabundance.tsv -o merged_pathabundance.tsv
humann_split_stratified_table -i merged_pathabundance.tsv -o humann_split/
```

#tablem[
  | HUMAnN3 输出 | 含义 | 典型解读 |
  | :--- | :--- | :--- |
  | gene families | UniRef 基因家族丰度 | 最细功能单位，信息量大但难直接讲 |
  | path abundance | MetaCyc 通路丰度 | 直接对应代谢通路，最常用于下游 |
  | path coverage | 通路被覆盖的比例 | 判断该通路的定量是否可信 |
  | stratified | 按物种拆分的贡献 | 「谁在贡献这个功能」 |
]

=== 3.3 Kraken2 + Bracken：k-mer 快速分类

#link(<t-kraken>)[Kraken2]#cite(5, "kraken2") 用*精确 k-mer 匹配*把每条 read 分配给最低共同祖先（LCA），速度极快、内存可控，适合病原快检与万级样本筛查。它的短板是低分类层级（种/株）区分度有限，可用 #link(<t-bracken>)[Bracken]#cite(6, "bracken") 基于 k-mer 分布做概率重分配来补足种级定量。

```bash
# 标准库建索引（一次）：kraken2-build --standard --db k2_standard
kraken2 --db k2_standard --threads 16 --paired \
  host_rm/S1_1.fq.gz host_rm/S1_2.fq.gz \
  --report S1_k2.report --output S1_k2.out

# 用 Bracken 在种级重新估计丰度
bracken -d k2_standard -i S1_k2.report -o S1_bracken_species.txt -r 150 -l S
```

#tablem[
  | 工具 | 方法 | 分辨率/特点 | 适合场景 |
  | :--- | :--- | :--- | :--- |
  | MetaPhlAn4 | 标记基因比对 | 种级、特异性高 | 群落组成、可解释性好 |
  | HUMAnN3 | 蛋白库比对+通路映射 | 功能谱 + 物种贡献 | 功能与代谢通路研究 |
  | Kraken2 | k-mer LCA | 快、低层级别精度有限 | 病原快检、高通量筛查 |
  | Bracken | 贝叶斯重分配 | 在 Kraken2 上补种级丰度 | 需要种级定量的筛查 |
]

这三种工具常常*交叉验证*：若 MetaPhlAn4 与 Kraken2 得出的主要门/属一致，说明组成结论稳健；若差异很大，多半是参考库覆盖或宿主残留导致，需回查第 2 节的去宿主。

#line()

== 4. 基于组装：从 reads 到基因目录

当研究目标是*发现新基因、重建基因组、做分箱*时，必须走组装路线。核心链条是：reads → contigs → 基因（ORF）→ 非冗余基因目录 → 回贴定量得到基因丰度表。

#figure(
  image("imgs/fig5-full-pipeline.png"),
  caption: [完整的组装式流程（含功能注释）：rawdata → fastp 质控 + 去宿主 → cleandata 分叉，一路 Kraken2/HUMAnN 做 reads 级定量，一路 metaSPAdes/MEGAHIT 组装 → Prodigal 预测基因 → 聚类成非冗余基因 → eggNOG/CAZy/RGI/VFDB 注释；同时用 Salmon 或 Bowtie2 回贴得到基因丰度，最终汇总为「注释丰度表」　#link("https://wanjinhu.github.io/2024/02/18/article-metagenomic/")[wanjinhu.github.io/2024/02/18/article-metagenomic]],
)

=== 4.1 组装：MEGAHIT 与 metaSPAdes

短读长宏基因组组装器多基于*德布鲁因图（de Bruijn graph）*，并针对样本内覆盖度极不均匀、菌株多样性做了改造#cite(2, "nrmp")。

- #link(<t-megahit>)[MEGAHIT]#cite(7, "megahit")：快、内存占用小，适合大数据集与批量样本，是「多快好省」的默认选择。
- #link(<t-metaspades>)[metaSPAdes]#cite(8, "metaspades")：通常能拼出更长 contigs、更精细，但计算与内存开销大，适合少量重点样本。

```bash
# MEGAHIT：meta-large 预设适合复杂群落
megahit -1 host_rm/S1_1.fq.gz -2 host_rm/S1_2.fq.gz \
  -o asm/S1_megahit --min-contig-len 500 --presets meta-large -t 32
# 主要产物：asm/S1_megahit/final.contigs.fa

# metaSPAdes：慢但更精细（内存需求高，-m 单位 GB）
spades.py --meta -1 host_rm/S1_1.fq.gz -2 host_rm/S1_2.fq.gz \
  -o asm/S1_spades -t 32 -m 250
```

若同时有短读长与长读长，可用*混合组装*（如 hybridSPAdes、Opera-MS、Unicycler），基准测试显示混合法在准确性上常优于单一短读长。

=== 4.2 组装质量评价：N50 与 QUAST

组装不看「越长越好」，要看*连续性*与*完整度*。核心指标：

- *N50*：把所有 contig 按长度排序累加，达到总长一半时的那个 contig 长度；N50 越大连续性越好。
- *总长 / contig 数 / 最长 contig*：粗看组装是否碎片化。
- *#link(<t-cami>)[CAMI 基准]*：若有模拟数据，可用 CAMI 的「gold standard」评估装配与分箱的完整度、污染度#cite(33, "cami")。
- *contig 长度阈值*：分箱前通常先过滤过短 contig（如丢弃长度小于 1000–1500 bp 者；MetaBAT2 默认最小长度即 1500 bp），过碎、过短的 contig 会显著拉低分箱质量。

#link(<t-quast>)[metaQUAST]#cite(32, "quast") 一键给出上述指标与参考比对：

```bash
metaquast.py asm/S1_megahit/final.contigs.fa -o qc/quast_S1 -t 32
```

=== 4.3 基因预测：Prodigal

#link(<t-prodigal>)[Prodigal]#cite(9, "prodigal") 用统计模型（起始密码子、核糖体结合位点模体、六聚体偏好）预测 ORF，`-p meta` 为其宏基因组模式，能处理不完整 ORF：

```bash
prodigal -i asm/S1_megahit/final.contigs.fa \
  -a genes/S1_proteins.faa \
  -d genes/S1_nucleotides.fna \
  -p meta -f gff -o genes/S1.gff
```

预测得到的是*蛋白序列*（`-a`）与*核酸序列*（`-d`）。蛋白序列用于功能注释（第 5 节），核酸序列用于聚类与回贴定量。

=== 4.4 非冗余基因目录：CD-HIT

所有样本的预测基因合起来有百万级冗余。#link(<t-cdhit>)[CD-HIT]#cite(10, "cdhit") 按相似度阈值聚类去冗余，得到「非冗余基因目录（non-redundant gene catalog）」，这是功能定量的基准单元：

```bash
# 以 95% 相似度、90% 覆盖度聚类核酸序列（蛋白也可用 cd-hit）
cd-hit-est -i genes/all_genes.fna -o genes/nr95.fna \
  -c 0.95 -n 8 -T 32 -M 0
# -c 0.95 相似度; -n 8 word 长度; -M 0 不限内存
```

非冗余目录是*核酸*序列；而功能注释（第 5 节）需要*蛋白*序列，故对 `nr95.fna` 再跑一次 Prodigal，得到代表蛋白 `genes/nr95_proteins.faa`：

```bash
prodigal -i genes/nr95.fna -a genes/nr95_proteins.faa -p meta -o /dev/null
```

也可用 MMseqs2 做更快的大规模聚类。目录一旦确定，*后续所有样本都回贴到这一套基因 ID*，才能得到可合并的丰度矩阵。

多样本衔接：本文命令均以单样本 `S1` 演示。跨样本的实际流程是——每个样本各自用 Prodigal 预测（`-d` 输出核酸 `S1_nucleotides.fna`、`S2_nucleotides.fna`…），`cat` 成 `genes/all_genes.fna` 后统一 CD-HIT 去冗余；随后把所有样本回贴到同一套 contigs/基因，才得到多份 `depth/*.bam`（对应多样本覆盖度）与合并去冗余后的 `bins/das/*.fa`。

=== 4.5 基因定量：Salmon 与 Bowtie2

有了基因目录，把每个样本的去宿主 reads 回贴（quantify）到目录基因上：

#link(<t-salmon>)[Salmon]#cite(11, "salmon") 是「无需比对（alignment-free）」的快速定量器，先建索引再 quant：

```bash
# 建索引（一次）
salmon index -t genes/nr95.fna -i genes/salmon_idx -k 31 -p 32

# 逐样本定量（-l A 自动推断文库类型）
salmon quant -i genes/salmon_idx -l A \
  -1 host_rm/S1_1.fq.gz -2 host_rm/S1_2.fq.gz \
  -p 32 -o quant/S1

# 汇总所有样本的 TPM/reads 数为基因丰度矩阵
salmon quantmerge --quants quant/S1 quant/S2 --names S1 S2 \
  --column tpm -o quant/merged_gene_tpm.tsv
```

基于比对的替代方案是 Bowtie2 + samtools 数覆盖 reads，再用脚本（如作者流程里的汇总脚本）折算成丰度；Salmon 更快、更省事，是当前主流。

使用 Salmon/kallisto 这类准比对工具时要注意：基因目录本质是*基因组 DNA 片段*而非真核转录本，片段长度分布与边界效应会影响估计，`-l A` 也只是自动推断文库类型；建议同时保留原始 `est_counts`（counts）与 TPM/RPKM，便于下游按需选用不同标准化口径。

#line()

== 5. 功能注释：把基因翻译成「能做什么」

基因目录只给出序列；要回答「这些基因编码什么功能」，需把非冗余蛋白比对到功能数据库并注释。宏观上有两类库与两类方法（基于同源、基于谱模型）#cite(2, "nrmp")。

=== 5.1 eggNOG-mapper：一次注释，多种功能体系

#link(<t-emapper>)[eggNOG-mapper]#cite(12, "emapper") 先用 HMMER/DIAMOND/MMseqs2 搜索 eggNOG 直系同源群，再经直系同源推断把功能「转移」到查询基因上，最终同时给出 COG 功能类、GO、KEGG 通路、Pfam 结构域等多套注释。

#figure(
  image("imgs/fig6-emapper.png"),
  caption: [eggNOG-mapper 流程：基因预测（Prodigal）→ 搜索（HMMER/DIAMOND/MMseqs2 比对 eggNOG）→ 直系同源推断（处理一对多、排除旁系同源）→ 注释（COG、FunCat、GO、KEGG、Pfam 等），产出 annotated GFF、OG 报告与结构域信息　#link("https://github.com/eggnogdb/eggnog-mapper")[github.com/eggnogdb/eggnog-mapper]],
)

```bash
# 用 DIAMOND 模式注释非冗余蛋白（--data_dir 指向预下载的 eggNOG 库）
emapper.py -i genes/nr95_proteins.faa -o annot/S1_emapper \
  --itype proteins -m diamond --cpu 32 \
  --data_dir ./eggnog_db --override
# 产物：S1_emapper.emapper.annotations（含 GO/KEGG/COG/Pfam 列）
```

=== 5.2 DIAMOND 直打 KEGG / GO

若只关心 KEGG 通路，可直接用 #link(<t-diamond>)[DIAMOND]#cite(13, "diamond") 对 KEGG 基因库做 blastp，再按 KO 汇总到模块/通路：

```bash
diamond makedb --in kegg/genes.pep --db kegg/kegg -p 32
diamond blastp -q genes/nr95_proteins.faa -d kegg/kegg \
  -o annot/kegg_hits.tsv -f 6 --evalue 1e-5 --max-target-seqs 1 --threads 32
# 取 KO→pathway 映射，再用附录 E 的脚本汇总成「通路 × 样本」丰度表
curl -s https://rest.kegg.jp/link/pathway/ko > kegg/ko2pathway.tsv
python annot/kegg_summary.py   # 完整脚本见附录 E
```

=== 5.3 专业库：CAZy、CARD、VFDB

除了通用功能库，常针对研究问题补做专业注释：

- *CAZy（碳水化合物活性酶）*：用 #link(<t-dbcan>)[dbCAN2 / run_dbcan]#cite(14, "dbcan") 注释 CAZyme。
- *CARD（抗生素耐药）*：用 #link(<t-rgi>)[RGI]#cite(15, "rgi") 比对 CARD 库，得到 resistome（耐药组）。
- *VFDB（毒力因子）*：用 DIAMOND 比对 #link(<t-vfdb>)[VFDB]#cite(16, "vfdb")，得到毒力基因谱。

```bash
# CAZy 注释（蛋白输入）
run_dbcan genes/nr95_proteins.faa protein --out_dir annot/dbcan --tools diamond,hmm

# 耐药组：RGI 比对 CARD
rgi main -i genes/nr95_proteins.faa -o annot/S1_rgi \
  --input_type protein --local --clean

# 毒力因子：DIAMOND 比对 VFDB
diamond blastp -q genes/nr95_proteins.faa -d vfdb/vfdb.dmnd \
  -o annot/vfdb_hits.tsv -f 6 --evalue 1e-5 --threads 32
```

#tablem[
  | 数据库 | 注释对象 | 典型工具 | 研究价值 |
  | :--- | :--- | :--- | :--- |
  | eggNOG | 直系同源→COG/GO/KEGG/Pfam | eggNOG-mapper | 通用功能总览 |
  | KEGG | 通路/模块/KO | DIAMOND、KOALA | 代谢通路解读 |
  | CAZy | 碳水化合物活性酶 | dbCAN2 | 碳循环、纤维降解 |
  | CARD | 抗生素耐药基因 | RGI | 耐药组、临床风险 |
  | VFDB | 毒力因子 | DIAMOND | 致病潜力、机制 |
]

=== 5.4 功能丰度表：把注释落到样本上

注释是「基因—功能」的映射；要得到「样本 × 功能」的丰度表，需把*基因丰度*按注释*汇总*（summarize）到 KO/通路/CAZy 等层级：

```text
样本 × 基因（Salmon TPM）  ──按注释列分组求和──▶  样本 × KO / 通路 / 功能类
```

这一步把百万级基因维度降到几百到几千的功能维度，是后续多样性、差异与可视化的输入。务必保留*基因→功能*的原始映射表，以便回溯。另需注意*一个基因可能对应多条注释*（多结构域蛋白、或同时命中多个 KO/CAZy）：汇总前要定好规则——例如「取最优 hit」或「按结构域分别计数」——否则同一份丰度会被重复累加，虚增功能总量。

#line()

== 6. 分箱与 MAG：从 contigs 重建基因组

组装得到的是*混在一起的 contigs*，不知道谁是谁。分箱（binning）依据「同一基因组的 contig 在覆盖度、序列组成（如四核苷酸频率）、k-mer 上应相似」这一假设，把 contigs 聚成代表单个基因组的 bins；质量足够高的 bin 即#link(<t-mag>)[宏基因组组装基因组（MAG）]#cite(2, "nrmp")。

=== 6.1 覆盖度准备

分箱前先把 reads 回贴到 contigs，得到每个 contig 在各样本中的覆盖度——这是分箱最重要的信号。

```bash
# 先为 contigs 建索引（一次即可）
bowtie2-build asm/S1_megahit/final.contigs.fa asm/S1_index

# 回贴并排序
bowtie2 -p 32 -x asm/S1_index -1 host_rm/S1_1.fq.gz -2 host_rm/S1_2.fq.gz | \
  samtools sort -@ 8 -o depth/S1.bam
samtools index depth/S1.bam

# 汇总多样本覆盖深度（MetaBAT2 附带脚本）
jgi_summarize_bam_contig_depths --outputDepth depth/depth.txt depth/*.bam
```

=== 6.2 主流分箱器

- #link(<t-metabat2>)[MetaBAT2]#cite(17, "metabat2")：k-medoid 聚类，结合四核苷酸相似性与丰度，稳定常用。
- #link(<t-maxbin2>)[MaxBin2]#cite(18, "maxbin2")：利用期望基因组大小与标记基因，适合中等复杂度。
- #link(<t-concoct>)[CONCOCT]#cite(19, "concoct")：高斯混合模型整合丰度与组成，样本多时表现好。
- #link(<t-vamb>)[VAMB]#cite(20, "vamb")：变分自编码器（神经网络）分箱，跨样本丰度信息利用充分。
- #link(<t-semibin>)[SemiBin2]#cite(21, "semibin")：半监督深度学习，单样本也可用，近年表现突出。

```bash
# MetaBAT2
metabat2 -i asm/S1_megahit/final.contigs.fa -a depth/depth.txt \
  -o bins/metabat/bin -m 1500 -t 32

# SemiBin2（单样本模式，自带覆盖度计算）
SemiBin2 single_easy_bin -i asm/S1_megahit/final.contigs.fa \
  -b depth/S1.bam -o bins/semibin -p 32
```

=== 6.3 分箱优化与质量评价

单一分箱器各有偏好，标准做法是*多套结果取长补短*：

- #link(<t-dastool>)[DAS Tool]#cite(22, "dastool")：把多套 bins 按质量打分合并，得到更完整、污染更少的集合。
- #link(<t-metawrap>)[MetaWRAP]#cite(23, "metawrap")：一体化封装了 binning、bin_refinement、reassemble、quant_bins、classify_bins，是入门友好的完整方案#cite(1, "guide")。

```bash
# DAS Tool 合并三套分箱结果
# 三套分箱器各自的输出目录（MetaBAT2、SemiBin2 见上；MaxBin2 假设输出在 bins/maxbin）
DAS_Tool -i bins/metabat,bins/maxbin,bins/semibin \
  -c asm/S1_megahit/final.contigs.fa -o bins/das/dasbin \
  --search_engine diamond -t 32
```

质量评价用两大指标：*完整度（completeness）*与*污染度（contamination）*，并用*近缘物种污染*检查。

- #link(<t-checkm2>)[CheckM2]#cite(24, "checkm2")：基于机器学习预测完整度/污染度。它是旧版 CheckM 的升级，用机器学习替代单拷贝基因全比对，速度更快、对近缘类群泛化更好，新流程已普遍改用 CheckM2。
- #link(<t-gunc>)[GUNC]#cite(25, "gunc")：专门检测*跨纲污染/嵌合*，弥补 CheckM 对近缘污染的盲区。

```bash
# CheckM2 质量评估
checkm2 predict --input bins/das/ --output-directory qc/checkm2 --threads 32
# GUNC 污染筛查
gunc run -d gtdb -i bins/das/ -o qc/gunc -t 32
```

MIMAG 把 MAG 质量分档：*高质量*要求完整度 90% 以上、污染度 5% 以下，并含 rRNA 与 tRNA 基因；*中等质量*要求完整度 50% 以上、污染度 10% 以下#cite(42, "mimag")。报告时须写明所用档位与阈值。

=== 6.4 去冗余与物种归属

多样本会得到大量高度相似的 MAG，需去冗余并统一分类：

- #link(<t-drep>)[dRep]#cite(26, "drep")：按 ANI（平均核苷酸一致性）聚类，选取每个簇的代表基因组，得到非冗余 MAG 集。
- #link(<t-gtdbtk>)[GTDB-Tk]#cite(27, "gtdbtk")：基于 GTDB 参考库给 MAG 做物种分类与系统发育放置#cite(40, "gtdb")，是当前 MAG 分类的事实标准。

```bash
# dRep 去冗余（-comp/-con 为纳入的最低完整度/最高污染度）
dRep dereplicate drep_out -g bins/das/*.fa -p 32 -comp 50 -con 10

# GTDB-Tk 分类（需要预下载的 GTDB 数据库）
gtdbtk classify_wf --genome_dir drep_out/dereplicated_genomes \
  --out_dir qc/gtdbtk --extension fa --cpus 32
```

=== 6.5 病毒组：geNomad 与 CheckV

病毒序列（噬菌体、古菌病毒、整合前病毒）在宏基因组里占比低，需要专门的识别与质控：

- #link(<t-genomad>)[geNomad]#cite(28, "genomad")：识别病毒 contigs 与前病毒（provirus），并给出分类与基因注释。除病毒与前病毒外，geNomad 也能识别*质粒（plasmid）*——研究耐药基因水平转移时，质粒与病毒同属移动遗传元件（MGE），值得一并输出。
- #link(<t-checkv>)[CheckV]#cite(29, "checkv")：评估病毒基因组的*完整度与质量*（估计基因组长度、判定原病毒边界、预测完整性），据此剔除低质量片段。注意 CheckV 不做宿主预测；病毒宿主归属需另用 iPHoP、CRISPR spacer 匹配（如 CRISPRCasTyper、PILER-CR）等方法。

```bash
# 识别病毒与前病毒
genomad end-to-end asm/S1_megahit/final.contigs.fa genomad_out genomad_db
# 病毒基因组完整度评估
checkv end_to_end genomad_out/*_virus.fna qc/checkv -t 32
```

病毒基因组的报告应遵循 #link(<t-miuvig>)[MIUViG] 最低信息标准#cite(43, "miuvig")。

#line()

== 7. 多样性、排序与统计：从表到结论

无论物种表还是功能表，下游统计的套路与 16S 高度相似：先看*样本内（α）*与*样本间（β）*多样性，再做*排序可视化*、*组间差异*与*关联/网络*#cite(1, "guide")。

=== 7.1 α 多样性：样本内有多丰富、多均匀

α 多样性衡量*单样本内部*的丰富度（richness）与均匀度（evenness）。常用指标：Shannon（兼顾丰富度与均匀度）、Simpson（偏优势类群）、Chao1（依低丰度估计丰富度）、Faith PD（系统发育多样性，需进化树）。可在 R 的 `vegan`/`phyloseq` 或 Python 中计算。

以下 R 代码假设已构建 `phyloseq` 对象 `ps`（丰度表 + taxonomy + 样本表）；若手上只有一张功能丰度表，把矩阵直接交给 `vegan` 计算即可，后续统计思路完全相同。

```r
library(phyloseq); library(vegan); library(ggplot2)
# 从丰度矩阵估计多种 α 指数（Observed 即 observed richness）
alpha <- estimate_richness(ps, measures = c("Observed", "Shannon", "Simpson", "Chao1"))
alpha$Group <- sample_data(ps)$Group          # 把分组贴到 α 表上，便于作图 / 检验
# 组间比较：两组用 Wilcoxon，多组用 Kruskal-Wallis，并做多重检验校正
pairwise.wilcox.test(alpha$Shannon, alpha$Group, p.adjust.method = "BH")
kruskal.test(Shannon ~ Group, data = alpha)
# 箱线图直观呈现组间差异
ggplot(alpha, aes(Group, Shannon, fill = Group)) + geom_boxplot() + theme_bw()
```

=== 7.2 β 多样性：样本之间差多少

β 多样性把每个样本表示为一个「群落向量」，用距离衡量两两差异。定量距离（如 Bray–Curtis）看丰度差异；结合进化树的 UniFrac（加权/非加权）看谱系差异；对组成型数据，Aitchison 距离（基于 CLR 变换）更稳健（见第 8 节）。

```r
library(phyloseq); library(vegan); library(ggplot2)
meta <- data.frame(sample_data(ps))   # 取出样本元数据，供 adonis2 / betadisper 使用

# Bray-Curtis 距离 + PCoA 排序
bc <- vegdist(t(otu_table(ps)), method = "bray")
pcoa <- cmdscale(bc, k = 2, eig = TRUE)

# PERMANOVA：检验分组是否显著塑造群落（999 次置换）
adonis2(bc ~ Group, data = meta, permutations = 999)
# 配对/纵向数据：用 strata 限定置换单元，避免把同一个体多个时间点当独立样本
# adonis2(bc ~ Group, data = meta, permutations = 999, strata = meta$Subject)

# PERMDISP：检验组间离散度是否齐性（若显著，解释 PERMANOVA 要谨慎）
betadisper(bc, meta$Group) |> permutest()

# PCoA 散点（坐标轴上标注解释度）
pts <- as.data.frame(pcoa$points); colnames(pts) <- c("PCo1", "PCo2")
pts$Group <- meta$Group
ve <- round(100 * pcoa$eig / sum(pcoa$eig[pcoa$eig > 0]), 1)
ggplot(pts, aes(PCo1, PCo2, color = Group)) + geom_point(size = 3) +
  labs(x = paste0("PCo1 (", ve[1], "%)"), y = paste0("PCo2 (", ve[2], "%)")) +
  theme_bw()
```

*PERMANOVA 必须配 PERMDISP*：PERMANOVA 显著可能只是「组内离散度不同」而非「组中心不同」，二者一起看才能正确归因#cite(34, "permanova")。

若样本含*配对/纵向重复测量*（同一个体多个时间点）或明显混杂，不要把它们当独立样本：可在 `adonis2` 用 `strata = meta$Subject` 做区组置换，或用 `bc ~ Group + Age + Batch` 纳入协变量，否则 P 值会被重复测量人为压低。

=== 7.3 排序：PCoA、NMDS、PCA、RDA/CCA

- *PCoA*：对任意距离矩阵降维，最通用。
- *NMDS*：保序降维，适合非线性，但需看 stress（小于 0.2 可接受）。
- *PCA*：对欧氏距离/CLR 变换后的数据降维。
- *RDA/CCA*：把环境/临床变量作为约束，检验「哪些元数据驱动群落差异」（RDA 线性、CCA 单峰）。

这些分析在 #link(<t-vegan>)[`vegan`]#cite(35, "vegan") 中完成（`metaMDS`、`rda`、`cca`），再用 `ggplot2` 出图。

```r
library(vegan)
# NMDS（Bray-Curtis）：stress < 0.2 视为可接受
nmds <- metaMDS(bc, k = 2, trymax = 100); nmds$stress

# 约束排序（RDA）：先做 Hellinger 变换，再用元数据作约束
hell <- decostand(t(otu_table(ps)), method = "hellinger")
rda_fit <- rda(hell ~ Age + Batch, data = meta)
anova(rda_fit, permutations = 999)                # 整体显著性
anova(rda_fit, by = "term", permutations = 999)   # 各约束变量的显著性
```

=== 7.4 组间差异：谁显著不同

差异分析要在*物种/功能/通路*层面找组间标记。由于组成型数据（相对丰度总和固定）易产生假阳性，方法选择很关键：

- *LEfSe*#cite(36, "lefse")：先 Kruskal-Wallis 筛，再 LDA 判效应量，出 cladogram，直观但需注意其统计假设。
- *ANCOM-BC2*#cite(37, "ancombc")：基于偏差校正的对数线性模型，专为组成型数据设计，控制 FDR，近年主流。
- *MaAsLin2/3*#cite(38, "maaslin")：广义线性混合模型，可同时校正多个协变量（年龄、批次等），适合队列研究。
- *ALDEx2*#cite(39, "aldex")：基于 CLR 与 Monte Carlo 的组成型差异方法。

报告差异时不能只看 P 值：要同时给*效应量*（如 log2 fold change、LDA 分数）并做*多重检验校正*（FDR / BH）；大样本里很小的差异也可能达到显著，需结合效应量判断生物学意义。

```r
# ANCOM-BC2 差异分析示例（R）
library(ANCOMBC)
out <- ancombc2(data = ps, fix_formula = "Group",
                p_adj_method = "BH", prv_cut = 0.1)
res <- out$res
sig <- res[res$diff_Group == TRUE, ]                       # diff_* 列即校正后的显著判定
head(sig[, c("taxon", "lfc_Group", "q_Group")])            # 效应量(logFC) 与 q 值
```

`prv_cut` 是流行度（prevalence）过滤阈值，需结合样本量与分组最小样本数调整：过高会误删真实低丰度信号，过低则稀疏特征过多、干扰模型收敛。

=== 7.5 关联与网络（进阶）

用 `SparCC`/`SPIEC-EASI` 估计共发生网络的稀疏相关/偏相关（*不要用普通 Pearson*，否则组成型数据会产生虚假相关）；用 `vegan::mantel` 关联微生物距离与元数据距离；用随机森林做生物标志物分类。网络只是*共现*，不代表因果或真实互作，解读需克制。

#line()

== 8. 组成型数据与标准化：相对丰度陷阱

宏基因组丰度表本质是*组成型数据（compositional data）*：测序只给出各成分的*相对比例*，且比例总和被约束为常数。这带来三个必须正面处理的问题。

=== 8.1 三个陷阱

- *比例约束导致虚假相关*：一个成分上升必然迫使其他成分相对下降，普通相关/差异检验会误判。
- *抽平（rarefaction）争议*：早年常把样本抽到相同深度再比较，但抽平会丢弃数据、增加方差；现代观点倾向*对差异分析不盲目抽平*，改用方法（如 ANCOM-BC2、ALDEx2）本身处理深度差异。不过探索性可视化或需严格等深度对比时，抽平仍有其用武之地，关键是在方法里交代清楚是否抽平、阈值多少。
- *相对 ≠ 绝对*：占比变化可能只是「分母变了」。要谈绝对丰度，需加内标（spike-in）或结合流式细胞计数#cite(1, "guide")。
- *测序深度对 α/β 的影响*：丰富度类 α 指标（observed richness、Chao1）对深度敏感，深度差异大时直接比较会偏倚——可先抽平到统一深度，或用覆盖度标准化/稀释曲线外推；β 多样性在深度差异大时也应先抽平或做深度校正，再算距离与排序。

=== 8.2 标准化方式

#tablem[
  | 方式 | 做法 | 适用 |
  | :--- | :--- | :--- |
  | 相对丰度 | 每样本除以总和 | 组成展示、堆叠柱状图 |
  | CPM/TPM | 按测序深度/基因长度归一 | 基因层面的横向比较 |
  | CLR（中心对数比） | 乘性替换零值后取中心对数比 | 组成型差异、Aitchison 距离 |
  | 内标绝对定量 | 加入已知量外源 DNA 反推 | 需要绝对丰度的机制研究 |
]

```r
library(compositions); library(zCompositions); library(vegan)
x <- t(as.matrix(otu_table(ps)))         # phyloseq 的 otu_table 是 特征×样本，转成 样本×特征
x <- x[, colSums(x) > 0]                  # 丢掉全零特征
x.imp <- cmultRepl(x, label = 0, method = "CZM")   # 零值做乘性替换（对数比要求 > 0）
x.clr <- clr(x.imp)                       # 中心对数比（CLR）
# Aitchison 距离 = CLR 空间里的欧氏距离，可直接接 PCoA / PERMANOVA
d.ait <- vegdist(x.clr, method = "euclidean")
```

实务建议：*展示组成用相对丰度，差异分析用 CLR 系方法，机制研究补绝对定量*。三者分工明确，不要用一种口径硬套所有问题。

#line()

== 9. 结果解读、报告清单与常见坑

=== 9.1 常见坑（按发生频率排序）

- *没去宿主*：组织/呼吸道样本直接组装，结果全是宿主基因 → 回第 2 节去宿主，并核对去宿主前后 reads 比例。
- *过度裁剪*：把 fastp/Trimmomatic 参数设太严，损失低丰度真实信号 → 用「较宽松 + 报告核验」而非「越严越好」。
- *数据库版本不一致*：不同样本/不同批次用了不同版本的 GTDB、eggNOG → 全流程锁定版本，写进方法学。
- *把相对丰度当绝对*：结论层面默认「占比升 = 菌变多」 → 见第 8 节。
- *只用单一分箱器*：直接信 MetaBAT2 一套结果 → 用 DAS Tool/MetaWRAP 合并 + CheckM2/GUNC 双重质检。
- *MAG 阈值含糊*：把低质量 bin 当 MAG 讲 → 明确完整度/污染度阈值，引用 MIMAG。
- *PERMANOVA 不配 PERMDISP*：显著性归因错误 → 二者同做。
- *网络当因果*：把共现边当互作 → 谨慎措辞。

=== 9.2 一份可交付的结果清单

#tablem[
  | 类别 | 交付物 | 说明 |
  | :--- | :--- | :--- |
  | 质控 | FastQC/MultiQC 报告 | 去宿主前后各一份 |
  | 物种 | 物种丰度矩阵 + 组成图 | MetaPhlAn4/Kraken2 交叉验证 |
  | 功能 | 通路/基因家族丰度表 | HUMAnN3 或 assembly 汇总 |
  | 组装 | contigs + QUAST 指标 | N50、总长等 |
  | 基因目录 | 非冗余基因 + 丰度矩阵 | CD-HIT + Salmon |
  | 注释 | 基因→功能映射表 | eggNOG/KEGG/CAZy/CARD/VFDB |
  | MAG | 非冗余 MAG + 质量表 | CheckM2/GUNC + GTDB-Tk 分类 |
  | 病毒 | 病毒基因组 + 完整度 | geNomad + CheckV |
  | 统计 | α/β、PERMANOVA、差异表 | 含多重检验校正 |
]

=== 9.3 可重复性

可重复性不是锦上添花，而是结论成立的前提：没有原始数据、元数据与分析代码，结果无法复现。建议：

- *数据与元数据*上传公共库（NCBI SRA/ENA、中国的 GSA），并满足 MIxS 最低标准。
- *代码*用 Git 管理，锁定软件版本（`conda env export > env.yaml`）。
- *分析记录*用 R Markdown / Jupyter Notebook 记录代码、参数与图，导出 PDF/HTML 报告#cite(1, "guide")。
- *大样本并行*用 Slurm 等调度系统（见附录 C 模板），避免任务拥挤、便于断点续算。

#line()

== 附录 A　环境与安装（Conda / Bioconda）

宏基因组工具几乎都能从 Bioconda 安装，Conda 会自动解决依赖：

```bash
# 建议为宏基因组单建环境，避免污染
conda create -n meta -c conda-forge -c bioconda \
  fastp fastqc multiqc bowtie2 samtools \
  metaphlan humann kraken2 bracken \
  megahit spades prodigal cd-hit salmon \
  eggnog-mapper diamond quast metabat2 maxbin2 semibin das_tool metawrap-mg \
  checkm2 gunc drep gtdbtk genomad checkv
conda activate meta

# 预先建好流程会用到的工作目录
mkdir -p qc_raw clean host_rm profile humann asm genes quant annot bins depth qc logs

# 锁定版本，保证可重复
conda env export -n meta > meta_env.yaml
```

安装后建议核对版本（各工具参数随版本变化，报错先查 `工具名 --help` / `--version`）：`fastp --version`、`metaphlan --version`、`humann --version`、`metabat2 --help | head` 等。

=== 附录 B　数据库获取（要点）

- *MetaPhlAn4*：`metaphlan --install` 下载标记基因库（约十余 GB）。
- *HUMAnN3*：`humann_databases --download chocophlan full ...` 与 `--download uniref ...`。
- *Kraken2*：`kraken2-build --standard --db k2_standard`（或下载现成库）。
- *eggNOG*：`download_eggnog_data.py`（DIAMOND 库较大）。
- *GTDB-Tk*：`download-db.sh`（GTDB 参考库，数十 GB）。
- *CheckM2 / geNomad / CheckV* 均有各自的一键下载脚本。

数据库体积大，建议统一放在共享盘并记录版本号，全组复用。

#line()

== 附录 C　Slurm 并行模板（按需改写）

宏基因组样本多、单样本耗时长，用 Slurm 把样本级任务并行提交最省心。每个样本一个数组任务：

```bash
#!/bin/bash
#SBATCH -J meta_pipeline
#SBATCH -p normal
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -t 72:00:00
#SBATCH -o logs/%x_%A_%a.out
#SBATCH -a 1-24          # 24 个样本，按行号取样本名

source "$(conda info --base)/etc/profile.d/conda.sh"   # 非交互 shell 中需先 source 才能 activate
conda activate meta
sample=$(sed -n "${SLURM_ARRAY_TASK_ID}p" samples.txt)

fastp -i raw/${sample}_1.fq.gz -I raw/${sample}_2.fq.gz \
      -o clean/${sample}_1.fq.gz -O clean/${sample}_2.fq.gz -w 16

bowtie2 -p 16 -x host/grch38 -1 clean/${sample}_1.fq.gz -2 clean/${sample}_2.fq.gz \
        --un-conc-gz host_rm/${sample}_%.fq.gz -S /dev/null

metaphlan host_rm/${sample}_1.fq.gz,host_rm/${sample}_2.fq.gz \
         --input_type fastq --nproc 16 -o profile/${sample}_profile.txt
```

提交：`sbatch run_meta.sh`；查看：`squeue -u $USER`；日志在 `logs/`。组装类重任务建议单独用更高内存/更长时限的脚本。

注：MetaWRAP、CheckM2、GTDB-Tk 等对依赖版本较敏感、常与主环境冲突，必要时为它们各建独立 conda 环境，在脚本中分别 `conda activate`。

#line()

== 附录 D　工具原理速查

#tablem[
  | 工具 | 一句话原理 | 关键输出/参数 |
  | :--- | :--- | :--- |
  | fastp | 一体化接头检测+质量裁剪 | clean reads、json/html 报告 |
  | Bowtie2 | 短读长比对，用于去宿主/回贴 | 反选未比对到宿主的 reads |
  | MetaPhlAn4 | 标记基因比对估种级丰度 | 物种相对丰度表 |
  | HUMAnN3 | 蛋白库比对→MetaCyc 通路 | 基因家族/通路丰度+分层 |
  | Kraken2 | k-mer 精确匹配 + LCA | 分类报告 |
  | MEGAHIT | de Bruijn 图，快省内存 | contigs |
  | metaSPAdes | de Bruijn 图，更精细更重 | contigs |
  | Prodigal | 统计模型预测 ORF，-p meta | 蛋白/核酸序列 |
  | CD-HIT | 相似度聚类去冗余 | 非冗余基因目录 |
  | Salmon | 无需比对快速定量 | 基因 TPM/reads |
  | eggNOG-mapper | 同源搜索+直系同源推断 | COG/GO/KEGG/Pfam 注释 |
  | MetaBAT2 | 丰度+四核苷酸聚类 | bins |
  | VAMB | 变分自编码器分箱 | bins |
  | DAS Tool | 多套 bins 择优合并 | 优化 bins |
  | CheckM2 | ML 预测完整度/污染度 | 质量表 |
  | GUNC | 检测跨纲污染/嵌合 | 污染筛查 |
  | dRep | ANI 聚类去冗余 | 非冗余 MAG |
  | GTDB-Tk | 对 GTDB 分类+建树 | 物种分类 |
  | geNomad | 识别病毒/前病毒 | 病毒 contigs |
  | CheckV | 病毒基因组完整度 | 完整度评估 |
]

（本表只列核心工具；Trimmomatic、KneadData、MaxBin2、CONCOCT、SemiBin2、MetaWRAP、QUAST/metaQUAST、CAMI 等的作用见 0.4 总表与正文对应小节。）

#line()

== 附录 E　KO→通路汇总脚本（Python）

§5.2 用 #link(<t-diamond>)[DIAMOND]#cite(13, "diamond") 把基因比对到 KEGG，只得到「基因 → KO」；要变成「样本 × 通路」丰度表，还需把 KO 映射到 KEGG 通路，并按基因丰度对通路求和。下面是可直接运行的完整脚本（依赖 `pandas`）。

```bash
# 取 KO→pathway 映射（KEGG REST 实时接口；两列：ko:K00001  path:map00010）
curl -s https://rest.kegg.jp/link/pathway/ko > kegg/ko2pathway.tsv
```

```python
# annot/kegg_summary.py
# 输入：annot/kegg_hits.tsv（DIAMOND -f 6 输出）
#       kegg/ko2pathway.tsv（KEGG KO→pathway 映射）
#       quant/merged_gene_tpm.tsv（基因 × 样本丰度表，如 Salmon quantmerge）
import pandas as pd

# 1) DIAMOND 命中：每行 = 基因(qseqid) → KO(sseqid, K 号)
hits = pd.read_csv(
    "annot/kegg_hits.tsv", sep="\t", header=None,
    names=["gene", "ko", "pident", "len", "mm", "gap",
           "qs", "qe", "ss", "se", "evalue", "bits"])
hits = (hits.sort_values("bits", ascending=False)
            .drop_duplicates("gene"))          # 每基因只取 bitscore 最优 KO

# 2) KO→通路映射：ko:K00001 / path:map00010 -> 去掉前缀
k2p = pd.read_csv("kegg/ko2pathway.tsv", sep="\t",
                  header=None, names=["ko", "path"])
k2p["ko"]   = k2p["ko"].str.replace("ko:", "", regex=False)
k2p["path"] = k2p["path"].str.replace("path:", "", regex=False)

# 3) 基因丰度（行 = 基因 ID，列 = 样本）
abund = pd.read_csv("quant/merged_gene_tpm.tsv", sep="\t", index_col=0)

# 4) 基因 → KO → 通路，再按通路对各样本求和
m = abund.join(hits.set_index("gene")["ko"], how="inner")   # 贴上 KO
m = m.dropna(subset=["ko"]).reset_index().rename(columns={"index": "gene"})
long = m.merge(k2p, on="ko")                                # 基因-KO-通路 长表
samples = list(abund.columns)
pathway = long.groupby("path")[samples].sum()               # 通路 × 样本
pathway.to_csv("annot/pathway_abundance.tsv", sep="\t")
print(pathway.shape, "-> annot/pathway_abundance.tsv")
```

几点注意：一个基因可属于多条通路，`merge` 后它会在长表里出现多行，`groupby().sum()` 会把该基因丰度计入每条相关通路——这正是按通路汇总的本意；一个基因命中多个 KO 时，脚本取 bitscore 最高者。若想得到 module 级结果，把映射换成 `https://rest.kegg.jp/link/module/ko`（列名相应改为 `ko`/`module`）即可，逻辑完全一致。用 TPM 作输入得到的是「通路内各基因 TPM 之和」，换成 counts 则得到原始计数，可再按需归一。

#line()

== 附表：术语 <glossary>

正文反复出现的术语按*分析流程阶段*顺序收录于此，供集中查阅；其中部分术语在正文首次出现处加了内链，点击即跳转本表对应条目。

#tablem[
  | 术语 | 说明 |
  | :--- | :--- |
  | *16S rRNA 扩增子* <t-16s> | 只扩增 16S 高变区的测序策略，得属级组成快照，见 0.2。 |
  | *实用指南（Liu 2020）* <t-guide> | 刘永鑫等《扩增子和宏基因组数据分析实用指南》，Protein & Cell 2020，本文多处概念与流程依据。 |
  | *reads（读段）* <t-reads> | 测序仪产出的短序列片段；宏基因组常为 PE150/PE100。 |
  | *contig（重叠群）* <t-contig> | 组装把重叠 reads 拼成的较长连续序列，基因预测的输入。 |
  | *ORF（开放阅读框）* <t-orf> | 一段可翻译为蛋白的连续序列，Prodigal 预测的目标。 |
  | *覆盖度（coverage）* <t-coverage> | 某位点被 reads 覆盖的倍数，组装/分箱/变异的关键信号。 |
  | *N50* <t-n50> | 组装连续性指标：累加 contig 长度到总长一半时的 contig 长度，越大越连续。 |
  | *MAG（宏基因组组装基因组）* <t-mag> | 由分箱恢复的、代表单个基因组的 bins；质量阈值见 MIMAG。 |
  | *bins（分箱）* <t-bins> | 按覆盖度/序列组成把 contigs 聚成的类基因组集合。 |
  | *fastp* <t-fastp> | 一体化质控与接头处理，见 2.2。 |
  | *Trimmomatic* <t-trim> | 可精细控制的质量裁剪工具，见 2.2。 |
  | *KneadData* <t-kneaddata> | Trimmomatic+Bowtie2 一体化去宿主流程，见 2.3。 |
  | *MetaPhlAn4* <t-metaphlan> | 标记基因法种级物种定量工具，见 3.1。 |
  | *SGB（species-level genome bin，种级基因组 bin）* <t-sgb> | 把菌株基因组聚成的「种」级单元，MetaPhlAn 以 SGB 特异标记基因定量，见 3.1。 |
  | *HUMAnN3* <t-humann> | reads-based 功能定量，输出基因家族/通路/覆盖度并可按物种分层，见 3.2。 |
  | *Kraken2* <t-kraken> | k-mer 精确匹配 + LCA 的快速分类器，见 3.3。 |
  | *LCA（lowest common ancestor，最低共同祖先）* <t-lca> | 一条 read 命中多个参考序列时，取它们在系统树上最近的共同祖先作为分类归属，见 3.3。 |
  | *Bracken* <t-bracken> | 在 Kraken2 结果上做贝叶斯重分配，补种级丰度，见 3.3。 |
  | *MEGAHIT* <t-megahit> | 快速省内存的短读长组装器，见 4.1。 |
  | *metaSPAdes* <t-metaspades> | 更精细但更耗资源的组装器，见 4.1。 |
  | *Prodigal* <t-prodigal> | 统计模型基因预测，`-p meta` 宏基因组模式，见 4.3。 |
  | *CD-HIT* <t-cdhit> | 相似度聚类去冗余，构建非冗余基因目录，见 4.4。 |
  | *Salmon* <t-salmon> | 无需比对的快速定量器，见 4.5。 |
  | *QUAST / metaQUAST* <t-quast> | 组装质量评价（N50 等），见 4.2。 |
  | *CAMI 基准* <t-cami> | 社区评测宏基因组软件的*基准数据集与评测项目*（含模拟与真实数据），用于评估装配/分箱的完整度与污染；它是评测数据，不是组装工具，见 4.2。 |
  | *eggNOG-mapper* <t-emapper> | 同源搜索+直系同源推断，产出 COG/GO/KEGG/Pfam 注释，见 5.1。 |
  | *DIAMOND* <t-diamond> | 快速蛋白比对器，常直打 KEGG/VFDB，见 5.2。 |
  | *dbCAN2* <t-dbcan> | CAZy 碳水化合物活性酶注释工具，见 5.3。 |
  | *RGI* <t-rgi> | 比对 CARD 库做耐药组注释，见 5.3。 |
  | *VFDB* <t-vfdb> | 毒力因子数据库，见 5.3。 |
  | *MetaBAT2* <t-metabat2> | k-medoid 分箱器，见 6.2。 |
  | *MaxBin2* <t-maxbin2> | 基于期望基因组大小与标记基因的分箱器，见 6.2。 |
  | *CONCOCT* <t-concoct> | 高斯混合模型分箱器，见 6.2。 |
  | *VAMB* <t-vamb> | 变分自编码器分箱器，见 6.2。 |
  | *SemiBin2* <t-semibin> | 半监督深度学习分箱器，见 6.2。 |
  | *DAS Tool* <t-dastool> | 多套 bins 择优合并，见 6.3。 |
  | *MetaWRAP* <t-metawrap> | 一体化分箱-优化-评估-定量流程，见 6.3。 |
  | *CheckM2* <t-checkm2> | ML 预测 MAG 完整度/污染度，见 6.3。 |
  | *GUNC* <t-gunc> | 检测跨纲污染/嵌合，见 6.3。 |
  | *dRep* <t-drep> | ANI 聚类去冗余 MAG，见 6.4。 |
  | *ANI（average nucleotide identity，平均核苷酸一致性）* <t-ani> | 两个基因组可比对区域的核苷酸一致度，dRep 去冗余与物种界定常用 95% 左右为阈值，见 6.4。 |
  | *GTDB-Tk* <t-gtdbtk> | 基于 GTDB 的 MAG 分类与建树，见 6.4。 |
  | *geNomad* <t-genomad> | 识别病毒 contigs 与前病毒，见 6.5。 |
  | *CheckV* <t-checkv> | 病毒基因组完整度评估，见 6.5。 |
  | *α / β 多样性* <t-alpha> | α=样本内丰富度与均匀度；β=样本间差异，见第 7 节。 |
  | *PERMANOVA* <t-permanova> | 基于距离矩阵的多元方差分析，需配 PERMDISP，见 7.2。 |
  | *PERMDISP（betadisper）* <t-permdisp> | 检验各组样本到组中心的离散度是否齐性，用于判断 PERMANOVA 显著源于「中心不同」还是「离散不同」，见 7.2。 |
  | *vegan* <t-vegan> | R 生态学多元统计包，提供 vegdist、adonis2、betadisper、metaMDS、rda、cca 等，见第 7 节。 |
  | *组成型数据* <t-compositional> | 只给相对比例、总和受约束的数据，易生虚假相关，见第 8 节。 |
  | *TPM / CPM* <t-tpm> | 归一化丰度单位：TPM 同时按基因长度与测序深度归一，CPM 仅按测序深度（每百万）归一，见 8.2。 |
  | *CLR（centered log-ratio，中心对数比）* <t-clr> | 组成型数据的对数比变换：各成分除以几何均值后取对数，消除总和固定的约束，见 8.2。 |
  | *Aitchison 距离* <t-aitchison> | 在 CLR 变换空间里计算的欧氏距离，是组成型数据上更稳健的 β 多样性度量，见 7.2、8.2。 |
  | *spike-in（内标）* <t-spikein> | 掺入已知量的外源 DNA/细胞，用于反推绝对丰度、校正提取与测序偏倚，见 1.3、8.1。 |
  | *MIMARKS* <t-mimarks> | 标记基因序列最低信息标准，见 1.4。 |
  | *MISAG / MIMAG* <t-mimag> | 单菌草图/宏基因组组装基因组最低信息标准，MIMAG 高质量阈值约完整度 90% 以上、污染 5% 以下，见 6.3。 |
  | *MIUViG* <t-miuvig> | 未培养病毒基因组最低信息标准，见 6.5。 |
]

#line()

== 参考文献

正文中工具名的上标编号与下列条目一一对应、固定不变，点击可跳转；为便于按主题查阅，个别条目并非严格按正文首次出现顺序排列。

- [1] Liu Y-X, Qin Y, Chen T, et al. A practical guide to amplicon and metagenomic analysis of microbiome data. *Protein & Cell*, 2020, 11(5): 315–330. doi:10.1007/s13238-020-00724-8. <ref-guide>
- [2] Analysis of metagenomic data. *Nature Reviews Methods Primers*, 2025, 5: 5. doi:10.1038/s43586-024-00376-6. <ref-nrmp>
- [3] Blanco-Míguez A, Beghini F, Cumbo F, et al. Extending and improving metagenomic taxonomic profiling with uncharacterized species using MetaPhlAn 4. *Nature Biotechnology*, 2023, 41: 1633–1644. <ref-metaphlan4>
- [4] Beghini F, McIver LJ, Blanco-Míguez A, et al. Integrating taxonomic, functional, and strain-level profiling of diverse microbial communities with bioBakery 3 (HUMAnN 3). *Nature Methods*, 2021, 18: 852–860. <ref-humann3>
- [5] Wood DE, Lu J, Langmead B. Improved metagenomic analysis with Kraken 2. *Genome Biology*, 2019, 20: 257. <ref-kraken2>
- [6] Lu J, Breitwieser FP, Thielen P, Salzberg SL. Bracken: estimating species abundance in metagenomics data. *PeerJ*, 2017, 5: e3815. <ref-bracken>
- [7] Li D, Liu C-M, Luo R, Sadakane K, Lam T-W. MEGAHIT: an ultra-fast single-node solution for large and complex metagenomics assembly via succinct de Bruijn graph. *Bioinformatics*, 2015, 31(10): 1674–1676. <ref-megahit>
- [8] Nurk S, Meleshko D, Korobeynikov A, Pevzner PA. metaSPAdes: a new versatile metagenomic assembler. *Genome Research*, 2017, 27(5): 824–834. <ref-metaspades>
- [9] Hyatt D, Chen G-L, LoCascio PF, et al. Prodigal: prokaryotic gene recognition and translation initiation site identification. *BMC Bioinformatics*, 2010, 11: 119. <ref-prodigal>
- [10] Fu L, Niu B, Zhu Z, Wu S, Li W. CD-HIT: accelerated for clustering the next-generation sequencing data. *Bioinformatics*, 2012, 28(23): 3150–3152. <ref-cdhit>
- [11] Patro R, Duggal G, Love MI, Irizarry RA, Kingsford C. Salmon provides fast and bias-aware quantification of transcript expression. *Nature Methods*, 2017, 14: 417–419. <ref-salmon>
- [12] Cantalapiedra CP, Hernández-Plaza A, Letunic I, Bork P, Huerta-Cepas J. eggNOG-mapper v2: functional annotation, orthology assignments, and domain prediction at the metagenomic scale. *Molecular Biology and Evolution*, 2021, 38(12): 5825–5829. <ref-emapper>
- [13] Buchfink B, Xie C, Huson DH. Fast and sensitive protein alignment using DIAMOND. *Nature Methods*, 2015, 12: 59–60. <ref-diamond>
- [14] Zhang H, Yohe T, Huang L, et al. dbCAN2: a meta server for automated carbohydrate-active enzyme annotation. *Nucleic Acids Research*, 2018, 46(W1): W95–W102. <ref-dbcan>
- [15] Alcock BP, Huynh W, Chalil R, et al. CARD 2023: expanded curation, support for machine learning, and resistome prediction at the Comprehensive Antibiotic Resistance Database. *Nucleic Acids Research*, 2023, 51(D1): D690–D699. <ref-rgi>
- [16] Liu B, Zheng D, Zhou S, Chen L, Yang J. VFDB 2022: a general classification scheme for bacterial virulence factors. *Nucleic Acids Research*, 2022, 50(D1): D912–D923. <ref-vfdb>
- [17] Kang DD, Li F, Kirton E, et al. MetaBAT 2: an adaptive binning algorithm for robust and efficient genome reconstruction from metagenome assemblies. *PeerJ*, 2019, 7: e7359. <ref-metabat2>
- [18] Wu Y-W, Simmons BA, Singer SW. MaxBin 2.0: an automated binning algorithm to recover genomes from multiple metagenomic datasets. *Bioinformatics*, 2016, 32(4): 605–607. <ref-maxbin2>
- [19] Alneberg J, Bjarnason BS, de Bruijn I, et al. Binning metagenomic contigs by coverage and composition (CONCOCT). *Nature Methods*, 2014, 11(11): 1144–1146. <ref-concoct>
- [20] Nissen JN, Johansen J, Allesøe RL, et al. Improved metagenome binning and assembly using deep variational autoencoders (VAMB). *Nature Biotechnology*, 2021, 39: 555–560. <ref-vamb>
- [21] Pan S, Zhao X-M, Coelho LP. SemiBin2: self-supervised contrastive learning leads to better MAGs for short- and long-read sequencing. *Nature Computational Science*, 2023, 3: 374–388. <ref-semibin>
- [22] Sieber CMK, Probst AJ, Sharrar A, et al. Recovery of genomes from metagenomes via a dereplication, aggregation and scoring strategy (DAS Tool). *Nature Microbiology*, 2018, 3: 836–843. <ref-dastool>
- [23] Uritskiy GV, DiRuggiero J, Taylor J. MetaWRAP — a flexible pipeline for genome-resolved metagenomic data analysis. *Microbiome*, 2018, 6: 158. <ref-metawrap>
- [24] Chklovski A, Parks DH, Woodcroft BJ, Tyson GW. CheckM2: a rapid, scalable and accurate tool for assessing microbial genome quality using machine learning. *Nature Methods*, 2023, 20: 1599–1609. <ref-checkm2>
- [25] Orakov A, Fullam A, Coelho LP, et al. GUNC: detection of chimerism and contamination in prokaryotic genomes. *Genome Biology*, 2021, 22: 187. <ref-gunc>
- [26] Olm MR, Brown CT, Brooks B, Banfield JF. dRep: a tool for fast and accurate genomic comparisons that enables improved genome recovery from metagenomes through de-replication. *ISME Journal*, 2017, 11: 2864–2868. <ref-drep>
- [27] Chaumeil P-A, Mussig AJ, Hugenholtz P, Parks DH. GTDB-Tk v2: memory friendly classification with the Genome Taxonomy Database. *Bioinformatics*, 2022, 38(15): 3775–3776. <ref-gtdbtk>
- [28] Camargo AP, Roux S, Schulz F, et al. Identification of mobile genetic elements with geNomad. *Nature Biotechnology*, 2024, 42: 1303–1312. <ref-genomad>
- [29] Nayfach S, Camargo AP, Schulz F, et al. CheckV assesses the quality and completeness of metagenome-assembled viral genomes. *Nature Biotechnology*, 2021, 39: 578–585. <ref-checkv>
- [30] Chen S, Zhou Y, Chen Y, Gu J. fastp: an ultra-fast all-in-one FASTQ preprocessor. *Bioinformatics*, 2018, 34(17): i884–i890. <ref-fastp>
- [31] Bolger AM, Lohse M, Usadel B. Trimmomatic: a flexible trimmer for Illumina sequence data. *Bioinformatics*, 2014, 30(15): 2114–2120. <ref-trimmomatic>
- [32] Mikheenko A, Prjibelski A, Saveliev V, Antipov D, Gurevich A. Versatile genome assembly evaluation with QUAST-LG (metaQUAST). *Bioinformatics*, 2018, 34(13): i142–i150. <ref-quast>
- [33] Sczyrba A, Hofmann P, Belmann P, et al. Critical assessment of metagenome interpretation — a benchmark of metagenomics software (CAMI). *Nature Methods*, 2017, 14: 1063–1071. <ref-cami>
- [34] Anderson MJ. A new method for non-parametric multivariate analysis of variance (PERMANOVA). *Austral Ecology*, 2001, 26: 32–46. <ref-permanova>
- [35] Oksanen J, et al. vegan: Community Ecology Package. R package version 2.6-6, 2024. CRAN. <ref-vegan>
- [36] Segata N, Izard J, Waldron L, et al. Metagenomic biomarker discovery and explanation (LEfSe). *Genome Biology*, 2011, 12: R60. <ref-lefse>
- [37] Lin H, Peddada SD. Multigroup analysis of compositions of microbiomes with covariate adjustments and repeated measures (ANCOM-BC2). *Nature Methods*, 2024, 21. <ref-ancombc>
- [38] Mallick H, Rahnavard A, McIver LJ, et al. Multivariable association discovery in population-scale meta-omics studies (MaAsLin2). *Microbiome*, 2021, 9: 179. <ref-maaslin>
- [39] Fernandes AD, Reid JNS, Macklaim JM, et al. Unifying the analysis of high-throughput sequencing datasets (ALDEx2). *Microbiome*, 2014, 2: 15. <ref-aldex>
- [40] Parks DH, Chuvochina M, Rinke C, et al. GTDB: an ongoing census of bacterial and archaeal diversity through a phylogenetically consistent, rank normalized and complete genome-based taxonomy. *Nucleic Acids Research*, 2022, 50(D1): D785–D794. <ref-gtdb>
- [41] Yilmaz P, Kottmann R, Field D, et al. Minimum information about a marker gene sequence (MIMARKS) and minimum information about any (x) sequence (MIxS) specifications. *Nature Biotechnology*, 2011, 29: 415–420. <ref-mimarks>
- [42] Bowers RM, Kyrpides NC, Stepanauskas R, et al. Minimum information about a single amplified genome (MISAG) and a metagenome-assembled genome (MIMAG) of bacteria and archaea. *Nature Biotechnology*, 2017, 35: 725–731. <ref-mimag>
- [43] Roux S, Adriaenssens EM, Dutilh BE, et al. Minimum information about an uncultivated virus genome (MIUViG). *Nature Biotechnology*, 2019, 37: 29–37. <ref-miuvig>

=== 延伸阅读与数据/工具入口

- 刘永鑫《扩增子和宏基因组数据分析实用指南》中译与原文：#link("https://www.chinagut.cn/articles/ss/a8be09d9eae14a5f8a55ddb8069f4ea5")[chinagut.cn 中译]、#link("https://academic.oup.com/proteincell/article/12/5/315/6724529")[Protein & Cell 原文]
- Nature Reviews Methods Primers 宏基因组分析综述（中译与解读）：#link("https://jishuzhan.net/article/1910858598156140545")[jishuzhan.net]
- YongxinLiu/Metagenome（刘永鑫宏基因组流程与文档）：#link("https://github.com/YongxinLiu/Metagenome")[github.com/YongxinLiu/Metagenome]
- Asa 宏基因组命令行流程（图 1 出处）：#link("https://asa-blog.netlify.app/p/metagenomic-workflow/")[asa-blog.netlify.app]
- wanjinhu 入门实战（图 3、5 出处）：#link("https://wanjinhu.github.io/2024/02/18/article-metagenomic/")[wanjinhu.github.io]
- agiopan 生信讲义（流程与统计细节）：#link("https://blog.agiopan.cn/bioinformatics/chapter-11/")[blog.agiopan.cn]
- CD Genomics 分析指南：#link("https://www.cd-genomics.com/resource-how-analyze-metagenomic-sequencing-data.html")[cd-genomics.com]
- Galaxy 宏基因组学习路径：#link("https://training.galaxyproject.org/training-material/learning-pathways/metagenomics.html")[training.galaxyproject.org]
- Bioinformatics Workbook（实操）：#link("https://bioinformaticsworkbook.org/dataAnalysis/Metagenomics/MetagenomicsP1.html")[bioinformaticsworkbook.org]
- Microbe Notes 概念图（图 2 出处）：#link("https://microbenotes.com/metagenomics/")[microbenotes.com]
- 联川生物《宏基因组测序专题手册》（本地 PDF，2017）：16S 与宏基因组差异、PCA/PCoA/NMDS、UniFrac、α/β 多样性、差异分析等 Q&A 来源。

=== 一点说明

上述流程中的数据库路径、内存/时限参数均为*示例，需按自己的数据规模、服务器配置与数据库版本调整*。同一命令在不同版本工具间参数可能变化，遇到报错先 `工具名 --help` 查当前版本真实参数，比背参数更重要。凡涉及具体阈值处（QC、聚类相似度、MAG 质量、显著性水平）都应结合研究目标与预实验结果设定，并在方法学中写明。
