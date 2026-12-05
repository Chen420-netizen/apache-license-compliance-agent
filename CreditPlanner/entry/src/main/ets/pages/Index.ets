// 学分与毕业进度规划 -- 单文件完整实现(数据模型 / 校验引擎 / 本地存储 / 文件导入导出 / 界面 全部在本文件)
import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { preferences } from '@kit.ArkData';
import { fileIo, picker } from '@kit.CoreFileKit';
import { buffer } from '@kit.ArkTS';

// ---------- 数据模型 ----------
interface Course {
  id: string;
  name: string;
  credits: number;
  category: string;
  prerequisites: string[];
  completed: boolean;
}

interface Semester {
  id: string;
  name: string;
  courseIds: string[];
}

interface CategoryRequirement {
  category: string;
  required: number;
}

interface PlanData {
  courses: Course[];
  semesters: Semester[];
  requiredCredits: number;
  categoryRequirements: CategoryRequirement[];
}

interface ValidationIssue {
  level: string;
  message: string;
}

interface CategoryLine {
  category: string;
  required: number;
  earned: number;
  projected: number;
}

interface PlanSummary {
  completedCredits: number;
  plannedCredits: number;
  projectedCredits: number;
  remainingCredits: number;
  categoryLines: CategoryLine[];
  semesterCredits: number[];
}

const STORE_NAME: string = 'CreditPlanner';
const PLAN_KEY: string = 'plan_v1';

@Entry
@Component
struct Index {
  @State courses: Course[] = [];
  @State semesters: Semester[] = [];
  @State categoryRequirements: CategoryRequirement[] = [];
  @State requiredCredits: number = 80;
  @State requiredCreditsText: string = '80';
  @State simulatedPassIds: string[] = [];
  @State selectedCourseId: string = '';
  @State activeSemesterId: string = '';
  @State keyword: string = '';
  @State onlyUnfinished: boolean = false;
  @State statusText: string = '就绪';
  @State draftName: string = '';
  @State draftCredits: string = '';
  @State draftCategory: string = '';
  @State draftPrereqIds: string[] = [];
  @StorageLink('winWidth') winWidth: number = 1440;

  private searchController: TextInputController = new TextInputController();
  private pref: preferences.Preferences | undefined = undefined;

  aboutToAppear(): void {
    const ctx = this.getUIContext().getHostContext() as common.Context;
    this.pref = preferences.getPreferencesSync(ctx, { name: STORE_NAME });
    const data: PlanData | undefined = this.loadPlan();
    if (data !== undefined) {
      this.applyPlan(data);
    } else {
      this.loadDemo();
      this.saveAll();
    }
    if (this.courses.length > 0) {
      this.selectCourse(this.courses[0].id);
    }
    if (this.semesters.length > 0) {
      this.activeSemesterId = this.semesters[0].id;
    }
  }

  // ---------- 本地存储 ----------
  private loadPlan(): PlanData | undefined {
    if (this.pref === undefined) {
      return undefined;
    }
    const raw: string = this.pref.getSync(PLAN_KEY, '') as string;
    if (raw.length === 0) {
      return undefined;
    }
    try {
      const data: PlanData = JSON.parse(raw) as PlanData;
      if (data.courses === undefined || data.semesters === undefined) {
        return undefined;
      }
      return data;
    } catch (error) {
      console.error('CreditPlanner: failed to parse saved plan.');
      return undefined;
    }
  }

  saveAll(): void {
    if (this.pref !== undefined) {
      this.pref.putSync(PLAN_KEY, JSON.stringify(this.buildPlan()));
      this.pref.flushSync();
    }
    this.statusText = '已保存到本地';
  }

  // ---------- 通用工具 ----------
  private newId(): string {
    return Date.now().toString() + '-' + Math.floor(Math.random() * 100000).toString();
  }

  private toNumber(text: string): number {
    const value: number = Number(text);
    if (isNaN(value) || value < 0) {
      return 0;
    }
    return value;
  }

  private percent(value: number, total: number): string {
    if (total <= 0) {
      return '0%';
    }
    const p: number = Math.min(100, Math.round(value * 100 / total));
    return p.toString() + '%';
  }

  private applyPlan(data: PlanData): void {
    this.courses = data.courses;
    this.semesters = data.semesters;
    this.categoryRequirements = data.categoryRequirements;
    this.requiredCredits = data.requiredCredits;
    this.requiredCreditsText = data.requiredCredits.toString();
    this.simulatedPassIds = [];
  }

  private loadDemo(): void {
    this.requiredCredits = 80;
    this.requiredCreditsText = '80';
    this.categoryRequirements = [
      { category: '公共基础', required: 24 },
      { category: '思政', required: 3 },
      { category: '专业基础', required: 4 },
      { category: '专业核心', required: 16 },
      { category: '专业选修', required: 8 },
      { category: '实践环节', required: 8 }
    ];
    this.courses = [
      { id: 'c1', name: '马克思主义基本原理', credits: 3, category: '思政', prerequisites: [], completed: true },
      { id: 'c2', name: '高等数学 I', credits: 5, category: '公共基础', prerequisites: [], completed: true },
      { id: 'c3', name: '高等数学 II', credits: 5, category: '公共基础', prerequisites: ['c2'], completed: true },
      { id: 'c4', name: '大学英语 I', credits: 3, category: '公共基础', prerequisites: [], completed: true },
      { id: 'c5', name: 'C 语言程序设计', credits: 4, category: '专业基础', prerequisites: [], completed: true },
      { id: 'c14', name: '体育', credits: 1, category: '公共基础', prerequisites: [], completed: true },
      { id: 'c15', name: '大学英语 II', credits: 3, category: '公共基础', prerequisites: ['c4'], completed: true },
      { id: 'c6', name: '数据结构', credits: 4, category: '专业核心', prerequisites: ['c5'], completed: false },
      { id: 'c7', name: '操作系统', credits: 4, category: '专业核心', prerequisites: ['c6'], completed: false },
      { id: 'c8', name: '计算机网络', credits: 4, category: '专业核心', prerequisites: ['c6'], completed: false },
      { id: 'c9', name: '数据库系统', credits: 4, category: '专业核心', prerequisites: ['c6'], completed: false },
      { id: 'c10', name: '概率论与数理统计', credits: 3, category: '公共基础', prerequisites: ['c3'], completed: false },
      { id: 'c11', name: '编译原理', credits: 4, category: '专业选修', prerequisites: ['c7'], completed: false },
      { id: 'c12', name: '人工智能导论', credits: 3, category: '专业选修', prerequisites: ['c6'], completed: false },
      { id: 'c13', name: '毕业设计', credits: 8, category: '实践环节', prerequisites: ['c6'], completed: false }
    ];
    this.semesters = [
      { id: 's1', name: '2026 秋', courseIds: ['c6', 'c10'] },
      { id: 's2', name: '2027 春', courseIds: ['c7', 'c8'] },
      { id: 's3', name: '2027 秋', courseIds: ['c11', 'c12'] },
      { id: 's4', name: '2028 春', courseIds: ['c13'] }
    ];
    this.simulatedPassIds = [];
  }

  private buildPlan(): PlanData {
    const data: PlanData = {
      courses: this.courses,
      semesters: this.semesters,
      requiredCredits: this.requiredCredits,
      categoryRequirements: this.categoryRequirements
    };
    return data;
  }

  // ---------- 校验引擎(内联) ----------
  private findCourse(id: string): Course | undefined {
    for (const course of this.courses) {
      if (course.id === id) {
        return course;
      }
    }
    return undefined;
  }

  private findSemester(id: string): Semester | undefined {
    for (const semester of this.semesters) {
      if (semester.id === id) {
        return semester;
      }
    }
    return undefined;
  }

  private isEarned(course: Course): boolean {
    if (course.completed) {
      return true;
    }
    return this.simulatedPassIds.indexOf(course.id) >= 0;
  }

  private semesterIndexOf(courseId: string): number {
    for (let i = 0; i < this.semesters.length; i++) {
      if (this.semesters[i].courseIds.indexOf(courseId) >= 0) {
        return i;
      }
    }
    return -1;
  }

  private buildSummary(): PlanSummary {
    const plannedIds: string[] = [];
    for (const semester of this.semesters) {
      for (const id of semester.courseIds) {
        plannedIds.push(id);
      }
    }

    let completedCredits: number = 0;
    let projectedCredits: number = 0;
    for (const course of this.courses) {
      if (course.completed) {
        completedCredits += course.credits;
      }
      if (course.completed || plannedIds.indexOf(course.id) >= 0) {
        projectedCredits += course.credits;
      }
    }

    const categoryLines: CategoryLine[] = [];
    for (const requirement of this.categoryRequirements) {
      let earned: number = 0;
      let projected: number = 0;
      for (const course of this.courses) {
        if (course.category !== requirement.category) {
          continue;
        }
        const planned: boolean = plannedIds.indexOf(course.id) >= 0;
        if (this.isEarned(course) && (course.completed || planned)) {
          earned += course.credits;
        }
        if (course.completed || planned) {
          projected += course.credits;
        }
      }
      const line: CategoryLine = {
        category: requirement.category,
        required: requirement.required,
        earned: earned,
        projected: projected
      };
      categoryLines.push(line);
    }

    const semesterCredits: number[] = [];
    for (const semester of this.semesters) {
      let sum: number = 0;
      for (const id of semester.courseIds) {
        const course: Course | undefined = this.findCourse(id);
        if (course !== undefined) {
          sum += course.credits;
        }
      }
      semesterCredits.push(sum);
    }

    const summary: PlanSummary = {
      completedCredits: completedCredits,
      plannedCredits: Math.max(0, projectedCredits - completedCredits),
      projectedCredits: projectedCredits,
      remainingCredits: Math.max(0, this.requiredCredits - projectedCredits),
      categoryLines: categoryLines,
      semesterCredits: semesterCredits
    };
    return summary;
  }

  private summary(): PlanSummary {
    return this.buildSummary();
  }

  private validatePlan(): ValidationIssue[] {
    const issues: ValidationIssue[] = [];
    const allPlannedIds: string[] = [];

    for (let i = 0; i < this.semesters.length; i++) {
      const semester: Semester = this.semesters[i];
      let semesterCredits: number = 0;
      for (const courseId of semester.courseIds) {
        const course: Course | undefined = this.findCourse(courseId);
        if (course === undefined) {
          issues.push({ level: '错误', message: semester.name + ' 中存在已删除的课程' });
          continue;
        }
        semesterCredits += course.credits;
        allPlannedIds.push(courseId);

        let duplicateCount: number = 0;
        for (const id of allPlannedIds) {
          if (id === courseId) {
            duplicateCount++;
          }
        }
        if (duplicateCount > 1) {
          issues.push({ level: '错误', message: '<' + course.name + '>被安排在多个学期' });
        }
        if (course.completed) {
          issues.push({ level: '提示', message: '<' + course.name + '>已修读,无需再安排' });
        }

        for (const prereqId of course.prerequisites) {
          const prereq: Course | undefined = this.findCourse(prereqId);
          if (prereq === undefined) {
            continue;
          }
          if (this.isEarned(prereq)) {
            continue;
          }
          const prereqIndex: number = this.semesterIndexOf(prereqId);
          if (prereqIndex >= 0 && prereqIndex < i) {
            continue;
          }
          issues.push({
            level: '错误',
            message: '<' + course.name + '>的先修<' + prereq.name + '>未完成,且未安排在更早学期'
          });
        }
      }
      if (semesterCredits > 24) {
        issues.push({
          level: '警告',
          message: semester.name + ' 共 ' + semesterCredits.toString() + ' 学分,超过建议上限 24'
        });
      }
    }

    for (const course of this.courses) {
      if (this.isEarned(course)) {
        continue;
      }
      if (allPlannedIds.indexOf(course.id) < 0) {
        issues.push({ level: '警告', message: '<' + course.name + '>尚未修读,也未安排到任何学期' });
      }
    }

    const summary: PlanSummary = this.buildSummary();
    if (summary.projectedCredits < this.requiredCredits) {
      issues.push({
        level: '警告',
        message: '规划总学分 ' + summary.projectedCredits.toString() + ',距毕业要求还差 ' +
          summary.remainingCredits.toString() + ' 学分'
      });
    }
    for (const line of summary.categoryLines) {
      if (line.projected < line.required) {
        issues.push({
          level: '警告',
          message: line.category + ' 规划 ' + line.projected.toString() + '/' + line.required.toString() + ' 学分,未达标'
        });
      }
    }
    return issues;
  }

  private issues(): ValidationIssue[] {
    return this.validatePlan();
  }

  // ---------- 文件导入导出(内联) ----------
  async exportPlan(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      options.newFileNames = ['学分规划方案.json'];
      options.fileSuffixChoices = ['JSON|.json'];
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await documentPicker.save(options);
      if (uris.length === 0) {
        return;
      }
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
      try {
        fileIo.writeSync(file.fd, JSON.stringify(this.buildPlan()));
      } finally {
        fileIo.closeSync(file);
      }
      this.statusText = '方案已导出为 JSON';
    } catch (error) {
      this.statusText = '导出失败';
      promptAction.showToast({ message: '导出失败' });
    }
  }

  async importPlan(): Promise<void> {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await documentPicker.select(options);
      if (uris.length === 0) {
        return;
      }
      const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      let data: PlanData | undefined = undefined;
      try {
        const stat = fileIo.statSync(uris[0]);
        const arrayBuffer: ArrayBuffer = new ArrayBuffer(stat.size);
        const readLen: number = fileIo.readSync(file.fd, arrayBuffer);
        const text: string = buffer.from(arrayBuffer, 0, readLen).toString();
        data = JSON.parse(text) as PlanData;
      } finally {
        fileIo.closeSync(file);
      }
      if (data === undefined || data.courses === undefined || data.semesters === undefined) {
        promptAction.showToast({ message: '未导入有效方案' });
        return;
      }
      this.applyPlan(data);
      this.selectedCourseId = '';
      this.activeSemesterId = this.semesters.length > 0 ? this.semesters[0].id : '';
      this.saveAll();
      this.statusText = '方案已导入';
    } catch (error) {
      this.statusText = '导入失败';
      promptAction.showToast({ message: '导入失败' });
    }
  }

  // ---------- 交互逻辑 ----------
  private courseName(id: string): string {
    const course: Course | undefined = this.findCourse(id);
    if (course !== undefined) {
      return course.name;
    }
    return '未知课程';
  }

  private prereqText(course: Course): string {
    if (course.prerequisites.length === 0) {
      return '无先修';
    }
    const names: string[] = [];
    for (const id of course.prerequisites) {
      names.push(this.courseName(id));
    }
    return '先修:' + names.join(',');
  }

  private isSimulated(id: string): boolean {
    return this.simulatedPassIds.indexOf(id) >= 0;
  }

  private courseCreditsText(id: string): string {
    const course: Course | undefined = this.findCourse(id);
    if (course !== undefined) {
      return course.credits.toString();
    }
    return '0';
  }

  private semesterCreditsText(semester: Semester): string {
    const summary: PlanSummary = this.summary();
    for (let i = 0; i < this.semesters.length; i++) {
      if (this.semesters[i].id === semester.id) {
        return summary.semesterCredits[i].toString();
      }
    }
    return '0';
  }

  private activeSemesterName(): string {
    const semester: Semester | undefined = this.findSemester(this.activeSemesterId);
    if (semester !== undefined) {
      return semester.name;
    }
    return '未选择';
  }

  private isSelectedCompleted(): boolean {
    const course: Course | undefined = this.findCourse(this.selectedCourseId);
    return course !== undefined && course.completed;
  }

  private filteredCourses(): Course[] {
    const result: Course[] = [];
    const kw: string = this.keyword.trim().toLowerCase();
    for (const course of this.courses) {
      if (this.onlyUnfinished && course.completed) {
        continue;
      }
      if (kw.length > 0 && course.name.toLowerCase().indexOf(kw) < 0 && course.category.indexOf(kw) < 0) {
        continue;
      }
      result.push(course);
    }
    return result;
  }

  selectCourse(id: string): void {
    const course: Course | undefined = this.findCourse(id);
    if (course === undefined) {
      return;
    }
    this.selectedCourseId = course.id;
    this.draftName = course.name;
    this.draftCredits = course.credits.toString();
    this.draftCategory = course.category;
    this.draftPrereqIds = course.prerequisites.slice();
  }

  newCourse(): void {
    this.selectedCourseId = '';
    this.draftName = '';
    this.draftCredits = '';
    this.draftCategory = '';
    this.draftPrereqIds = [];
    this.statusText = '正在新建课程';
  }

  saveCourse(): void {
    const name: string = this.draftName.trim().length > 0 ? this.draftName.trim() : '未命名课程';
    const credits: number = this.toNumber(this.draftCredits);
    const category: string = this.draftCategory.trim().length > 0 ? this.draftCategory.trim() : '其他';
    const current: Course | undefined = this.findCourse(this.selectedCourseId);
    if (current !== undefined) {
      current.name = name;
      current.credits = credits;
      current.category = category;
      current.prerequisites = this.draftPrereqIds.slice();
    } else {
      const course: Course = {
        id: this.newId(),
        name: name,
        credits: credits,
        category: category,
        prerequisites: this.draftPrereqIds.slice(),
        completed: false
      };
      this.courses.push(course);
      this.selectedCourseId = course.id;
    }
    this.courses = this.courses.slice();
    this.saveAll();
    promptAction.showToast({ message: '课程已保存' });
  }

  deleteCourse(): void {
    const current: Course | undefined = this.findCourse(this.selectedCourseId);
    if (current === undefined) {
      promptAction.showToast({ message: '请先选择一门课程' });
      return;
    }
    const removedId: string = current.id;
    const remaining: Course[] = [];
    for (const course of this.courses) {
      if (course.id === removedId) {
        continue;
      }
      const prereqs: string[] = [];
      for (const id of course.prerequisites) {
        if (id !== removedId) {
          prereqs.push(id);
        }
      }
      course.prerequisites = prereqs;
      remaining.push(course);
    }
    this.courses = remaining;
    for (const semester of this.semesters) {
      const ids: string[] = [];
      for (const id of semester.courseIds) {
        if (id !== removedId) {
          ids.push(id);
        }
      }
      semester.courseIds = ids;
    }
    this.semesters = this.semesters.slice();
    const simulated: string[] = [];
    for (const id of this.simulatedPassIds) {
      if (id !== removedId) {
        simulated.push(id);
      }
    }
    this.simulatedPassIds = simulated;
    this.newCourse();
    this.saveAll();
    promptAction.showToast({ message: '课程已删除' });
  }

  toggleCompleted(): void {
    const course: Course | undefined = this.findCourse(this.selectedCourseId);
    if (course === undefined) {
      return;
    }
    course.completed = !course.completed;
    this.courses = this.courses.slice();
    this.saveAll();
    this.statusText = course.completed ? '已标记为已修' : '已取消已修标记';
  }

  togglePrereq(id: string, isOn: boolean): void {
    const index: number = this.draftPrereqIds.indexOf(id);
    if (isOn && index < 0) {
      this.draftPrereqIds.push(id);
    } else if (!isOn && index >= 0) {
      this.draftPrereqIds.splice(index, 1);
    }
    this.draftPrereqIds = this.draftPrereqIds.slice();
  }

  addToSemester(): void {
    if (this.activeSemesterId.length === 0) {
      promptAction.showToast({ message: '请先选择一个学期' });
      return;
    }
    const course: Course | undefined = this.findCourse(this.selectedCourseId);
    if (course === undefined) {
      promptAction.showToast({ message: '请先在左侧选择课程' });
      return;
    }
    if (course.completed) {
      promptAction.showToast({ message: '已修课程无需安排' });
      return;
    }
    for (const semester of this.semesters) {
      if (semester.courseIds.indexOf(course.id) >= 0) {
        promptAction.showToast({ message: '该课程已安排到某个学期' });
        return;
      }
    }
    const active: Semester | undefined = this.findSemester(this.activeSemesterId);
    if (active === undefined) {
      return;
    }
    active.courseIds.push(course.id);
    this.semesters = this.semesters.slice();
    this.saveAll();
    this.statusText = '已将<' + course.name + '>加入 ' + active.name;
  }

  removeFromSemester(courseId: string): void {
    const active: Semester | undefined = this.findSemester(this.activeSemesterId);
    if (active === undefined) {
      return;
    }
    const ids: string[] = [];
    for (const id of active.courseIds) {
      if (id !== courseId) {
        ids.push(id);
      }
    }
    active.courseIds = ids;
    this.semesters = this.semesters.slice();
    this.saveAll();
  }

  toggleSimulatedPass(courseId: string): void {
    const index: number = this.simulatedPassIds.indexOf(courseId);
    if (index >= 0) {
      this.simulatedPassIds.splice(index, 1);
      this.statusText = '已取消模拟通过';
    } else {
      this.simulatedPassIds.push(courseId);
      this.statusText = '已模拟通过:' + this.courseName(courseId);
    }
    this.simulatedPassIds = this.simulatedPassIds.slice();
  }

  addSemester(): void {
    const semester: Semester = {
      id: this.newId(),
      name: '第 ' + (this.semesters.length + 1).toString() + ' 学期',
      courseIds: []
    };
    this.semesters.push(semester);
    this.semesters = this.semesters.slice();
    this.activeSemesterId = semester.id;
    this.saveAll();
  }

  deleteSemester(): void {
    if (this.activeSemesterId.length === 0) {
      return;
    }
    const remaining: Semester[] = [];
    for (const semester of this.semesters) {
      if (semester.id !== this.activeSemesterId) {
        remaining.push(semester);
      }
    }
    this.semesters = remaining;
    this.activeSemesterId = this.semesters.length > 0 ? this.semesters[0].id : '';
    this.saveAll();
    this.statusText = '学期已删除,课程已移出方案';
  }

  renameSemester(id: string, value: string): void {
    const semester: Semester | undefined = this.findSemester(id);
    if (semester !== undefined) {
      semester.name = value;
      this.semesters = this.semesters.slice();
      this.saveAll();
    }
  }

  updateRequiredCredits(value: string): void {
    this.requiredCreditsText = value;
    this.requiredCredits = this.toNumber(value);
    this.saveAll();
  }

  checkPlan(): void {
    const issues: ValidationIssue[] = this.issues();
    let errors: number = 0;
    for (const issue of issues) {
      if (issue.level === '错误') {
        errors++;
      }
    }
    this.statusText = '检查完成:' + issues.length.toString() + ' 项提示,其中 ' + errors.toString() + ' 项错误';
    promptAction.showToast({ message: this.statusText });
  }

  resetSimulation(): void {
    this.simulatedPassIds = [];
    this.statusText = '已清空模拟通过状态';
  }

  private handleKey(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) {
      return false;
    }
    const modifierState: ((keys: Array<string>) => boolean) | undefined = event.getModifierKeyState;
    if (modifierState === undefined || !modifierState(['Ctrl'])) {
      return false;
    }
    if (event.keyCode === KeyCode.KEYCODE_N) {
      this.newCourse();
      return true;
    }
    if (event.keyCode === KeyCode.KEYCODE_S) {
      this.saveAll();
      return true;
    }
    return false;
  }

  // ---------- 界面 ----------
  @Builder
  topBar() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text('学分与毕业进度规划')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F2937')
        Text('本地维护课程 / 先修关系 - 大屏模拟多学期方案')
          .fontSize(11)
          .fontColor('#6B7280')
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      Button('新增课程', { type: ButtonType.Normal }).height(36).onClick(() => {
        this.newCourse();
      })
      Button('保存', { type: ButtonType.Normal }).height(36).onClick(() => {
        this.saveAll();
      })
      Button('检查方案', { type: ButtonType.Normal }).height(36).onClick(() => {
        this.checkPlan();
      })
      Button('导出方案', { type: ButtonType.Normal }).height(36).onClick(() => {
        this.exportPlan();
      })
      Button('导入方案', { type: ButtonType.Normal }).height(36).onClick(() => {
        this.importPlan();
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 14, bottom: 14 })
    .backgroundColor('#FFFFFF')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  coursePoolPanel() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('课程库')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
        Text(this.filteredCourses().length.toString() + ' 门')
          .fontSize(12)
          .fontColor('#6B7280')
        Blank()
        Toggle({ type: ToggleType.Checkbox, isOn: this.onlyUnfinished })
          .onChange((isOn: boolean) => {
            this.onlyUnfinished = isOn;
          })
        Text('只看未修')
          .fontSize(12)
          .fontColor('#6B7280')
      }
      .width('100%')

      TextInput({ text: this.keyword, placeholder: '搜索课程名 / 类别', controller: this.searchController })
        .width('100%')
        .height(36)
        .onChange((value: string) => {
          this.keyword = value;
        })

      List({ space: 6 }) {
        ForEach(this.filteredCourses(), (course: Course) => {
          ListItem() {
            Column({ space: 4 }) {
              Row({ space: 6 }) {
                Text(course.name)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#111827')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(course.credits.toString() + ' 学分')
                  .fontSize(11)
                  .fontColor('#2563EB')
              }
              .width('100%')

              Row({ space: 6 }) {
                Text(course.category)
                  .fontSize(11)
                  .fontColor('#4B5563')
                  .backgroundColor('#F3F4F6')
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(4)
                if (course.completed) {
                  Text('已修')
                    .fontSize(11)
                    .fontColor('#047857')
                    .backgroundColor('#D1FAE5')
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(4)
                }
              }
              .width('100%')

              Text(this.prereqText(course))
                .fontSize(11)
                .fontColor('#9CA3AF')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }
            .width('100%')
            .padding(10)
            .borderRadius(8)
            .backgroundColor(course.id === this.selectedCourseId ? '#ECFDF5' : '#F9FAFB')
            .border({ width: course.id === this.selectedCourseId ? 1 : 0, color: '#10B981' })
            .onClick(() => {
              this.selectCourse(course.id);
            })
          }
        }, (course: Course) => course.id)
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width(this.winWidth >= 1100 ? 320 : '100%')
    .height(this.winWidth >= 1100 ? '100%' : 220)
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(10)
  }

  @Builder
  requirementPanel() {
    Column({ space: 8 }) {
      Text('毕业要求')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)

      Row({ space: 8 }) {
        Text('总学分要求')
          .fontSize(12)
          .fontColor('#6B7280')
        TextInput({ text: this.requiredCreditsText, placeholder: '学分' })
          .width(80)
          .height(32)
          .type(InputType.Number)
          .onChange((value: string) => {
            this.updateRequiredCredits(value);
          })
        Blank()
      }
      .width('100%')

      Text('已修 ' + this.summary().completedCredits.toString() +
        ' - 规划 ' + this.summary().projectedCredits.toString() +
        ' - 缺口 ' + this.summary().remainingCredits.toString())
        .fontSize(12)
        .fontColor('#374151')

      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.summary().categoryLines, (line: CategoryLine) => {
            Column({ space: 4 }) {
              Row() {
                Text(line.category)
                  .fontSize(12)
                  .fontColor('#374151')
                Blank()
                Text(line.projected.toString() + '/' + line.required.toString())
                  .fontSize(11)
                  .fontColor(line.projected >= line.required ? '#047857' : '#DC2626')
              }
              .width('100%')

              Stack() {
                Row()
                  .width('100%')
                  .height(8)
                  .backgroundColor('#E5E7EB')
                  .borderRadius(4)
                Row()
                  .width(this.percent(line.projected, line.required))
                  .height(8)
                  .backgroundColor(line.projected >= line.required ? '#10B981' : '#F59E0B')
                  .borderRadius(4)
              }
              .width('100%')
            }
            .width('100%')
          }, (line: CategoryLine) => line.category)
        }
        .width('100%')
      }
      .height(150)
      .width('100%')

      Text('课程维护')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .margin({ top: 8 })

      TextInput({ text: this.draftName, placeholder: '课程名称' })
        .width('100%')
        .height(36)
        .onChange((value: string) => {
          this.draftName = value;
        })
      Row({ space: 8 }) {
        TextInput({ text: this.draftCredits, placeholder: '学分' })
          .width(90)
          .height(36)
          .type(InputType.Number)
          .onChange((value: string) => {
            this.draftCredits = value;
          })
        TextInput({ text: this.draftCategory, placeholder: '课程类别' })
          .layoutWeight(1)
          .height(36)
          .onChange((value: string) => {
            this.draftCategory = value;
          })
      }
      .width('100%')

      Text('先修课程(勾选)')
        .fontSize(12)
        .fontColor('#6B7280')
      Scroll() {
        Column({ space: 4 }) {
          ForEach(this.courses, (course: Course) => {
            if (course.id !== this.selectedCourseId) {
              Row({ space: 8 }) {
                Text(course.name)
                  .fontSize(12)
                  .fontColor('#374151')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Toggle({ type: ToggleType.Checkbox, isOn: this.draftPrereqIds.indexOf(course.id) >= 0 })
                  .onChange((isOn: boolean) => {
                    this.togglePrereq(course.id, isOn);
                  })
              }
              .width('100%')
            }
          }, (course: Course) => course.id)
        }
        .width('100%')
      }
      .height(130)
      .width('100%')

      Row({ space: 8 }) {
        Button('保存课程', { type: ButtonType.Normal }).layoutWeight(1).onClick(() => {
          this.saveCourse();
        })
        Button('删除', { type: ButtonType.Normal }).onClick(() => {
          this.deleteCourse();
        })
        Button(this.isSelectedCompleted() ? '取消已修' : '标记已修', { type: ButtonType.Normal })
          .onClick(() => {
            this.toggleCompleted();
          })
      }
      .width('100%')
    }
    .width(this.winWidth >= 1100 ? 340 : '100%')
    .height(this.winWidth >= 1100 ? '100%' : 420)
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(10)
  }

  @Builder
  semesterCard(semester: Semester) {
    Column({ space: 8 }) {
      TextInput({ text: semester.name, placeholder: '学期名称' })
        .width('100%')
        .height(36)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .onChange((value: string) => {
          this.renameSemester(semester.id, value);
        })
        .onClick(() => {
          this.activeSemesterId = semester.id;
        })

      Text('学分 ' + this.semesterCreditsText(semester))
        .fontSize(12)
        .fontColor('#2563EB')

      if (semester.courseIds.length === 0) {
        Text('暂无安排课程')
          .fontSize(12)
          .fontColor('#9CA3AF')
          .margin({ top: 16 })
      } else {
        ForEach(semester.courseIds, (courseId: string) => {
          Column({ space: 4 }) {
            Row({ space: 6 }) {
              Text(this.courseName(courseId))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.courseCreditsText(courseId) + ' 分')
                .fontSize(11)
                .fontColor('#6B7280')
            }
            .width('100%')

            Row({ space: 8 }) {
              Button(this.isSimulated(courseId) ? '取消模拟' : '模拟通过', { type: ButtonType.Normal })
                .fontSize(11)
                .height(28)
                .onClick(() => {
                  this.toggleSimulatedPass(courseId);
                })
              Button('移除', { type: ButtonType.Normal })
                .fontSize(11)
                .height(28)
                .onClick(() => {
                  this.activeSemesterId = semester.id;
                  this.removeFromSemester(courseId);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding(8)
          .borderRadius(6)
          .backgroundColor(this.isSimulated(courseId) ? '#ECFDF5' : '#F9FAFB')
        }, (courseId: string) => courseId + semester.id)
      }
    }
    .width(260)
    .padding(10)
    .backgroundColor(semester.id === this.activeSemesterId ? '#ECFDF5' : '#F3F4F6')
    .border({ width: semester.id === this.activeSemesterId ? 2 : 1, color: semester.id === this.activeSemesterId ? '#10B981' : '#E5E7EB' })
    .borderRadius(10)
    .onClick(() => {
      this.activeSemesterId = semester.id;
    })
  }

  @Builder
  plannerPanel() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('学期模拟')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
        Blank()
        Button('新增学期', { type: ButtonType.Normal }).height(32).onClick(() => {
          this.addSemester();
        })
        Button('删除学期', { type: ButtonType.Normal }).height(32).onClick(() => {
          this.deleteSemester();
        })
        Button('重置模拟', { type: ButtonType.Normal }).height(32).onClick(() => {
          this.resetSimulation();
        })
      }
      .width('100%')

      Row({ space: 8 }) {
        Text('当前目标学期:')
          .fontSize(12)
          .fontColor('#6B7280')
        Text(this.activeSemesterName())
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
        Blank()
        Button('将选中课程加入该学期', { type: ButtonType.Normal })
          .height(32)
          .onClick(() => {
            this.addToSemester();
          })
      }
      .width('100%')

      Scroll() {
        Row({ space: 12 }) {
          ForEach(this.semesters, (semester: Semester) => {
            this.semesterCard(semester)
          }, (semester: Semester) => semester.id)
        }
        .height('100%')
        .padding({ right: 12 })
      }
      .width('100%')
      .height(300)

      Text('方案检查')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .margin({ top: 4 })

      Scroll() {
        Column({ space: 6 }) {
          ForEach(this.issues(), (issue: ValidationIssue) => {
            Row({ space: 8 }) {
              Text(issue.level)
                .fontSize(11)
                .fontColor(issue.level === '错误' ? '#DC2626' : (issue.level === '警告' ? '#D97706' : '#4B5563'))
                .backgroundColor(issue.level === '错误' ? '#FEE2E2' : (issue.level === '警告' ? '#FEF3C7' : '#F3F4F6'))
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(4)
              Text(issue.message)
                .fontSize(12)
                .fontColor('#374151')
                .layoutWeight(1)
            }
            .width('100%')
          }, (issue: ValidationIssue) => issue.level + issue.message)
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor('#FFFFFF')
      .borderRadius(8)
      .padding(10)
    }
    .layoutWeight(1)
    .height('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(10)
  }

  @Builder
  statusBar() {
    Row({ space: 8 }) {
      Text(this.statusText)
        .fontSize(12)
        .fontColor('#6B7280')
      Blank()
      Text('Ctrl+N 新建课程 - Ctrl+S 本地保存')
        .fontSize(12)
        .fontColor('#9CA3AF')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 6, bottom: 8 })
  }

  build() {
    Column({ space: 12 }) {
      this.topBar()
      if (this.winWidth >= 1100) {
        Row({ space: 12 }) {
          this.coursePoolPanel()
          this.requirementPanel()
          this.plannerPanel()
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16 })
      } else {
        Column({ space: 12 }) {
          this.coursePoolPanel()
          this.requirementPanel()
          this.plannerPanel()
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 12, right: 12 })
      }
      this.statusBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F3F4F6')
    .defaultFocus(true)
    .onKeyEvent((event: KeyEvent) => {
      return this.handleKey(event);
    })
  }
}
