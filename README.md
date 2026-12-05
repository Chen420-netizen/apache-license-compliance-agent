# 学分与毕业进度规划（HarmonyOS PC）

面向高校学生的鸿蒙 PC 应用原型：本地维护已修课程、学分与先修关系，在大屏上模拟不同学期的修读方案。

- 开发环境：DevEco Studio 6.1.1 / API 24 / Stage 模型 / ArkTS
- 设备类型：2in1（鸿蒙电脑 / PC 模拟器）
- 工程目录：`CreditPlanner/`

## 功能

- 课程库：增删改查、学分、类别、先修关系勾选、搜索与筛选
- 毕业要求：总学分与分类学分进度、缺口统计
- 学期模拟：多学期方案编排、课程加入/移除、模拟通过状态
- 方案校验：先修顺序、重复安排、学分上限、未安排课程、学分缺口
- 本地持久化：preferences 保存
- 文件：方案 JSON 导入导出（系统文件选择器）
- PC 适配：大屏三栏响应式布局、Ctrl+N / Ctrl+S 快捷键

## 运行

1. 用 DevEco Studio 6.1.1 打开 `CreditPlanner/` 目录
2. 点击「同步」
3. 选择 2in1 模拟器或鸿蒙电脑真机运行

## 截图

![模拟器运行截图](screenshots/credit-planner-simulator.png)
