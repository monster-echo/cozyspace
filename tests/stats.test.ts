import { suite, ok, eq } from './harness';
import {
  SessionRecordLike,
  buildMonthHeatmap,
  filterSessions,
  heatmapLevel,
  sessionsToCsv,
  sessionsToMarkdown,
  shiftYearMonth
} from '../entry/src/main/ets/model/FocusStatsLogic';

suite('monthly calendar heatmap, session history filtering & report export', () => {
  eq(heatmapLevel(0), 0, '0 min -> level 0');
  eq(heatmapLevel(15), 1, '15 min -> level 1');
  eq(heatmapLevel(35), 2, '35 min -> level 2');
  eq(heatmapLevel(90), 3, '90 min -> level 3');
  eq(heatmapLevel(150), 4, '150 min -> level 4');

  eq(shiftYearMonth(2026, 1, -1), { year: 2025, month: 12 }, 'shifts January backward to December of prev year');
  eq(shiftYearMonth(2026, 12, 1), { year: 2027, month: 1 }, 'shifts December forward to January of next year');

  const d1 = new Date(2026, 11, 5, 9, 0, 0).getTime();  // 2026-12-05
  const d2 = new Date(2026, 11, 5, 14, 30, 0).getTime(); // 2026-12-05
  const d3 = new Date(2026, 11, 6, 20, 0, 0).getTime();  // 2026-12-06

  const sessions: SessionRecordLike[] = [
    {
      id: 's1', tag: '学习', mode: 'pomodoro', plannedMinutes: 25, actualSeconds: 1500,
      sceneId: 'study', completed: true, startedAt: d1, endedAt: d1 + 1500000,
      note: '推完了微积分定理', todoId: 'td_math'
    },
    {
      id: 's2', tag: '工作', mode: 'pomodoro', plannedMinutes: 45, actualSeconds: 2700,
      sceneId: 'cafe', completed: true, startedAt: d2, endedAt: d2 + 2700000,
      note: '代码评审, 含边界修补', todoId: 'td_code'
    },
    {
      id: 's3', tag: '阅读', mode: 'countup', plannedMinutes: 25, actualSeconds: 1800,
      sceneId: 'snow', completed: true, startedAt: d3, endedAt: d3 + 1800000,
      note: '读完两章散文', todoId: ''
    }
  ];

  const heat = buildMonthHeatmap(sessions, 2026, 12, '2026-12-06');
  eq(heat.totalSessions, 3, 'aggregates 3 sessions in Dec 2026');
  eq(heat.totalSeconds, 6000, 'sums 6000 focus seconds in Dec 2026');
  eq(heat.completedCount, 3, 'counts 3 completed sessions');
  eq(heat.activeDays, 2, 'counts 2 active days in Dec 2026');
  eq(heat.cells.length % 7, 0, 'pads heatmap cells to full 7-day weeks');

  const dec5 = heat.cells.find((c) => c.day === 5)!;
  eq(dec5.minutes, 70, '2026-12-05 has 70 focused minutes');
  eq(dec5.level, 3, '70 minutes maps to intensity level 3');

  const todoMap = new Map<string, string>();
  todoMap.set('td_math', '高数期末冲刺');
  todoMap.set('td_code', '发版前回归');

  const byTag = filterSessions(sessions, '工作', '', todoMap);
  eq(byTag.length, 1, 'filters by tag 工作');
  eq(byTag[0].id, 's2', 'matches session s2');

  const byTodoKw = filterSessions(sessions, '全部', '期末冲刺', todoMap);
  eq(byTodoKw.length, 1, 'filters by linked todo title keyword');
  eq(byTodoKw[0].id, 's1', 'matches session s1 via linked todo');

  const byNoteKw = filterSessions(sessions, '全部', '散文', todoMap);
  eq(byNoteKw.length, 1, 'filters by session reflection note keyword');
  eq(byNoteKw[0].id, 's3', 'matches session s3 via note');

  const md = sessionsToMarkdown(sessions, todoMap, d3);
  ok(md.indexOf('# 治愈空间 · 专注记录报告') === 0, 'Markdown starts with report heading');
  ok(md.indexOf('高数期末冲刺') >= 0 && md.indexOf('推完了微积分定理') >= 0, 'Markdown includes linked todo and note');

  const csv = sessionsToCsv(sessions, todoMap);
  ok(csv.charCodeAt(0) === 0xFEFF, 'CSV begins with UTF-8 BOM for Excel/WPS');
  ok(csv.indexOf('"代码评审, 含边界修补"') >= 0, 'CSV escapes fields containing commas');
});
