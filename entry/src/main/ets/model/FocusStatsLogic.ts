/**
 * 纯 TypeScript 专注循环、月度热力图、历史检索与 Markdown/CSV 报表导出逻辑。
 * 零原生依赖，宿主机与 ArkTS 双端通用。
 */

export const ROUND_CHOICES: number[] = [2, 3, 4, 6];
export const LONG_BREAK_CHOICES: number[] = [15, 20, 30];
export const DAILY_GOAL_CHOICES: number[] = [30, 60, 90, 120, 180, 240];
export const DEFAULT_DAILY_GOAL_MINUTES: number = 60;
export const DEEP_FOCUS_BONUS_STARS: number = 2;
export const RECIPE_CODE_PREFIX: string = 'CSPC1:';

export interface CycleAdvance {
  completedRound: number;
  totalRounds: number;
  isLongBreak: boolean;
  breakMinutes: number;
  nextRound: number;
}

export function normalizeRoundsPerCycle(raw: number | undefined): number {
  if (typeof raw !== 'number' || isNaN(raw)) {
    return 4;
  }
  const n: number = Math.round(raw);
  if (ROUND_CHOICES.indexOf(n) >= 0) {
    return n;
  }
  return Math.max(2, Math.min(8, n));
}

export function normalizeLongBreakMinutes(raw: number | undefined): number {
  if (typeof raw !== 'number' || isNaN(raw)) {
    return 15;
  }
  const n: number = Math.round(raw);
  if (LONG_BREAK_CHOICES.indexOf(n) >= 0) {
    return n;
  }
  return Math.max(5, Math.min(60, n));
}

/** 计算完成一轮番茄钟后的休息类型（短休 / 长休）及下一轮轮次编号。 */
export function evaluateCompletedRound(currentRound: number, roundsPerCycle: number,
  shortBreakMinutes: number, longBreakMinutes: number): CycleAdvance {
  const total: number = Math.max(1, Math.round(roundsPerCycle));
  const cur: number = Math.max(1, Math.min(total, Math.round(currentRound)));
  const isLong: boolean = cur >= total;
  return {
    completedRound: cur,
    totalRounds: total,
    isLongBreak: isLong,
    breakMinutes: isLong ? Math.max(1, longBreakMinutes) : Math.max(1, shortBreakMinutes),
    nextRound: isLong ? 1 : cur + 1
  };
}

export interface AmbientGainPair {
  id: string;
  gain: number;
}

export interface MixStateSnapshot {
  lofiId: string;
  lofiGain: number;
  ambient: AmbientGainPair[];
  sceneId?: string;
  phase?: string;
  weather?: string;
}

/** 比较当前混音（及可选绑定的场景/时段/天气）是否与预设一致（含音量对比）。 */
export function isMixMatchingPreset(current: MixStateSnapshot, preset: MixStateSnapshot,
  checkAtmosphere: boolean = true): boolean {
  if (preset.lofiId !== current.lofiId) {
    return false;
  }
  if (preset.lofiId.length > 0 && Math.abs(preset.lofiGain - current.lofiGain) > 0.015) {
    return false;
  }
  if (preset.ambient.length !== current.ambient.length) {
    return false;
  }
  for (let i = 0; i < preset.ambient.length; i++) {
    const p: AmbientGainPair = preset.ambient[i];
    let matched: boolean = false;
    for (let j = 0; j < current.ambient.length; j++) {
      if (current.ambient[j].id === p.id && Math.abs(current.ambient[j].gain - p.gain) <= 0.015) {
        matched = true;
        break;
      }
    }
    if (!matched) {
      return false;
    }
  }
  if (preset.sceneId && preset.sceneId.length > 0) {
    if (current.sceneId !== preset.sceneId) {
      return false;
    }
    if (checkAtmosphere) {
      if (preset.phase && preset.phase.length > 0 && current.phase !== preset.phase) {
        return false;
      }
      if (preset.weather && preset.weather.length > 0 && current.weather !== preset.weather) {
        return false;
      }
    }
  }
  return true;
}

export interface SessionRecordLike {
  id: string;
  tag: string;
  mode: string;
  plannedMinutes: number;
  actualSeconds: number;
  sceneId: string;
  completed: boolean;
  startedAt: number;
  endedAt: number;
  note?: string;
  todoId?: string;
  undistracted?: boolean;
}

export interface YearMonth {
  year: number;
  month: number;
}

export interface HeatmapCell {
  key: string;
  day: number;
  dayKey: string;
  seconds: number;
  minutes: number;
  sessionCount: number;
  completedCount: number;
  /** 0 = 无专注，1..4 = 四档强度 */
  level: number;
  isToday: boolean;
}

export interface MonthHeatmap {
  year: number;
  month: number;
  cells: HeatmapCell[];
  totalSeconds: number;
  totalSessions: number;
  completedCount: number;
  activeDays: number;
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

export function localDayKey(ms: number): string {
  const d: Date = new Date(ms);
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}

export function formatDateTimeLocal(ms: number): string {
  const d: Date = new Date(ms);
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())} ${pad2(d.getHours())}:${pad2(d.getMinutes())}`;
}

export function heatmapLevel(minutes: number): number {
  if (minutes <= 0) {
    return 0;
  }
  if (minutes < 25) {
    return 1;
  }
  if (minutes < 60) {
    return 2;
  }
  if (minutes < 120) {
    return 3;
  }
  return 4;
}

export function shiftYearMonth(year: number, month1Based: number, deltaMonths: number): YearMonth {
  const totalMonths: number = year * 12 + (month1Based - 1) + deltaMonths;
  const nextYear: number = Math.floor(totalMonths / 12);
  const nextMonth: number = (totalMonths % 12 + 12) % 12 + 1;
  return { year: nextYear, month: nextMonth };
}

interface DayBucket {
  seconds: number;
  sessions: number;
  completed: number;
}

export function buildMonthHeatmap(sessions: SessionRecordLike[], year: number, month1Based: number,
  todayKey: string): MonthHeatmap {
  const prefix: string = `${year}-${pad2(month1Based)}-`;
  const byDay: Map<string, DayBucket> = new Map<string, DayBucket>();
  let totalSeconds: number = 0;
  let totalSessions: number = 0;
  let completedCount: number = 0;

  for (let i = 0; i < sessions.length; i++) {
    const s: SessionRecordLike = sessions[i];
    const key: string = localDayKey(s.startedAt);
    if (!key.startsWith(prefix)) {
      continue;
    }
    totalSeconds += s.actualSeconds;
    totalSessions += 1;
    if (s.completed) {
      completedCount += 1;
    }
    const existing: DayBucket | undefined = byDay.get(key);
    if (existing) {
      existing.seconds += s.actualSeconds;
      existing.sessions += 1;
      if (s.completed) {
        existing.completed += 1;
      }
    } else {
      byDay.set(key, {
        seconds: s.actualSeconds,
        sessions: 1,
        completed: s.completed ? 1 : 0
      });
    }
  }

  const firstDate: Date = new Date(year, month1Based - 1, 1);
  const leadEmpty: number = (firstDate.getDay() + 6) % 7;
  const daysInMonth: number = new Date(year, month1Based, 0).getDate();
  const cells: HeatmapCell[] = [];

  for (let p = 0; p < leadEmpty; p++) {
    cells.push({
      key: `lead_${year}_${month1Based}_${p}`,
      day: 0,
      dayKey: '',
      seconds: 0,
      minutes: 0,
      sessionCount: 0,
      completedCount: 0,
      level: 0,
      isToday: false
    });
  }

  let activeDays: number = 0;
  for (let d = 1; d <= daysInMonth; d++) {
    const dayKey: string = `${prefix}${pad2(d)}`;
    const bucket: DayBucket | undefined = byDay.get(dayKey);
    const sec: number = bucket ? bucket.seconds : 0;
    const mins: number = sec > 0 ? Math.max(1, Math.floor(sec / 60)) : 0;
    if (sec > 0) {
      activeDays += 1;
    }
    cells.push({
      key: dayKey,
      day: d,
      dayKey: dayKey,
      seconds: sec,
      minutes: mins,
      sessionCount: bucket ? bucket.sessions : 0,
      completedCount: bucket ? bucket.completed : 0,
      level: heatmapLevel(mins),
      isToday: dayKey === todayKey
    });
  }

  const remainder: number = cells.length % 7;
  if (remainder > 0) {
    const trail: number = 7 - remainder;
    for (let t = 0; t < trail; t++) {
      cells.push({
        key: `trail_${year}_${month1Based}_${t}`,
        day: 0,
        dayKey: '',
        seconds: 0,
        minutes: 0,
        sessionCount: 0,
        completedCount: 0,
        level: 0,
        isToday: false
      });
    }
  }

  return {
    year: year,
    month: month1Based,
    cells: cells,
    totalSeconds: totalSeconds,
    totalSessions: totalSessions,
    completedCount: completedCount,
    activeDays: activeDays
  };
}

export function filterSessions<T extends SessionRecordLike>(sessions: T[], tagFilter: string,
  keyword: string, todoTitles: Map<string, string>): T[] {
  const kw: string = keyword.trim().toLowerCase();
  const useTag: boolean = tagFilter.length > 0 && tagFilter !== '全部';
  const matched: T[] = [];
  for (let i = 0; i < sessions.length; i++) {
    const s: T = sessions[i];
    if (useTag && s.tag !== tagFilter) {
      continue;
    }
    if (kw.length > 0) {
      const noteText: string = (s.note ?? '').toLowerCase();
      const tagText: string = s.tag.toLowerCase();
      const todoTitle: string = s.todoId ? (todoTitles.get(s.todoId) ?? '').toLowerCase() : '';
      const dateStr: string = formatDateTimeLocal(s.startedAt).toLowerCase();
      if (tagText.indexOf(kw) < 0 && noteText.indexOf(kw) < 0 && todoTitle.indexOf(kw) < 0 && dateStr.indexOf(kw) < 0) {
        continue;
      }
    }
    matched.push(s);
  }
  matched.sort((a: T, b: T): number => b.startedAt - a.startedAt);
  return matched;
}

function escapeMarkdownCell(text: string): string {
  return text.replace(/\|/g, '\\|').replace(/\r?\n/g, ' ').trim();
}

function escapeCsvField(text: string): string {
  if (text.indexOf(',') >= 0 || text.indexOf('"') >= 0 || text.indexOf('\n') >= 0 || text.indexOf('\r') >= 0) {
    return `"${text.replace(/"/g, '""')}"`;
  }
  return text;
}

function formatReportMinutes(seconds: number): string {
  const mins: number = Math.floor(Math.max(0, seconds) / 60);
  if (mins < 60) {
    return `${mins} 分钟`;
  }
  const h: number = Math.floor(mins / 60);
  const m: number = mins % 60;
  return m > 0 ? `${h} 小时 ${m} 分钟` : `${h} 小时`;
}

export function sessionsToMarkdown(sessions: SessionRecordLike[], todoTitles: Map<string, string>,
  exportedAtMs: number): string {
  const sorted: SessionRecordLike[] = sessions.slice();
  sorted.sort((a: SessionRecordLike, b: SessionRecordLike): number => b.startedAt - a.startedAt);
  let totalSec: number = 0;
  let completed: number = 0;
  for (let i = 0; i < sorted.length; i++) {
    totalSec += sorted[i].actualSeconds;
    if (sorted[i].completed) {
      completed += 1;
    }
  }
  const lines: string[] = [
    '# 治愈空间 · 专注记录报告',
    '',
    `- 导出时间：${formatDateTimeLocal(exportedAtMs)}`,
    `- 记录总数：${sorted.length} 条（已完成 ${completed} 条）`,
    `- 累计专注：${formatReportMinutes(totalSec)}`,
    '',
    '| 开始时间 | 时长 | 模式 | 标签 | 状态 | 关联待办 | 专注收获 |',
    '| --- | --- | --- | --- | --- | --- | --- |'
  ];
  for (let i = 0; i < sorted.length; i++) {
    const s: SessionRecordLike = sorted[i];
    const startStr: string = formatDateTimeLocal(s.startedAt);
    const durStr: string = `${Math.floor(s.actualSeconds / 60)} 分`;
    const modeStr: string = s.mode === 'countup' ? '正计时' : '番茄钟';
    const statusStr: string = s.completed ? '已完成' : '提前结束';
    const todoStr: string = s.todoId ? escapeMarkdownCell(todoTitles.get(s.todoId) ?? '') : '';
    const noteStr: string = escapeMarkdownCell(s.note ?? '');
    lines.push(
      `| ${startStr} | ${durStr} | ${modeStr} | ${escapeMarkdownCell(s.tag)} | ${statusStr} | ${todoStr || '-'} | ${noteStr || '-'} |`
    );
  }
  return lines.join('\n') + '\n';
}

export function sessionsToCsv(sessions: SessionRecordLike[], todoTitles: Map<string, string>): string {
  const sorted: SessionRecordLike[] = sessions.slice();
  sorted.sort((a: SessionRecordLike, b: SessionRecordLike): number => b.startedAt - a.startedAt);
  const rows: string[] = [
    '开始时间,结束时间,时长(分钟),实际秒数,模式,标签,状态,关联待办,专注收获'
  ];
  for (let i = 0; i < sorted.length; i++) {
    const s: SessionRecordLike = sorted[i];
    const mins: number = Math.floor(s.actualSeconds / 60);
    const modeStr: string = s.mode === 'countup' ? '正计时' : '番茄钟';
    const statusStr: string = s.completed ? '已完成' : '提前结束';
    const todoStr: string = s.todoId ? (todoTitles.get(s.todoId) ?? '') : '';
    const cols: string[] = [
      escapeCsvField(formatDateTimeLocal(s.startedAt)),
      escapeCsvField(formatDateTimeLocal(s.endedAt)),
      `${mins}`,
      `${s.actualSeconds}`,
      escapeCsvField(modeStr),
      escapeCsvField(s.tag),
      escapeCsvField(statusStr),
      escapeCsvField(todoStr),
      escapeCsvField(s.note ?? '')
    ];
    rows.push(cols.join(','));
  }
  return '\uFEFF' + rows.join('\n') + '\n';
}

// ================================================================ 每日专注目标与深度沉浸奖励

export interface DailyGoalProgress {
  todayMinutes: number;
  goalMinutes: number;
  ratio: number;
  percent: number;
  reached: boolean;
  remainingMinutes: number;
}

export function normalizeDailyGoalMinutes(raw: number | undefined): number {
  if (typeof raw !== 'number' || isNaN(raw) || raw <= 0) {
    return DEFAULT_DAILY_GOAL_MINUTES;
  }
  const n: number = Math.round(raw);
  if (DAILY_GOAL_CHOICES.indexOf(n) >= 0) {
    return n;
  }
  return Math.max(15, Math.min(480, n));
}

export function evaluateDailyGoal(todaySeconds: number, dailyGoalMinutes: number): DailyGoalProgress {
  const goal: number = normalizeDailyGoalMinutes(dailyGoalMinutes);
  const safeSec: number = Math.max(0, Math.floor(todaySeconds));
  const todayMins: number = Math.floor(safeSec / 60);
  const goalSec: number = goal * 60;
  const ratio: number = goalSec > 0 ? Math.max(0, Math.min(1, safeSec / goalSec)) : 0;
  const percent: number = goalSec > 0 ? Math.min(999, Math.round((safeSec / goalSec) * 100)) : 0;
  return {
    todayMinutes: todayMins,
    goalMinutes: goal,
    ratio: ratio,
    percent: percent,
    reached: todayMins >= goal,
    remainingMinutes: Math.max(0, goal - todayMins)
  };
}

/** 开启深度沉浸且零分心完成一轮番茄钟时额外奖励 +2 星光。 */
export function calcSessionBonusStars(session: SessionRecordLike): number {
  if (session.undistracted === true && session.completed && session.mode === 'pomodoro') {
    return DEEP_FOCUS_BONUS_STARS;
  }
  return 0;
}

export function calcTotalStarsEarned(sessions: SessionRecordLike[]): number {
  let totalSec: number = 0;
  let bonus: number = 0;
  for (let i = 0; i < sessions.length; i++) {
    totalSec += Math.max(0, sessions[i].actualSeconds);
    bonus += calcSessionBonusStars(sessions[i]);
  }
  return Math.floor(totalSec / 60) + bonus;
}

// ================================================================ 黄金专注时段分布

export interface TimePeriodBucket {
  id: string;
  label: string;
  shortLabel: string;
  seconds: number;
  minutes: number;
  sessionCount: number;
  share: number;
  ratioToPeak: number;
}

export interface TimeOfDayBreakdown {
  buckets: TimePeriodBucket[];
  totalSeconds: number;
  bestPeriodId: string;
  bestPeriodLabel: string;
}

export function periodIndexForHour(hour: number): number {
  if (hour >= 5 && hour < 9) {
    return 0; // 清晨 05–09
  }
  if (hour >= 9 && hour < 12) {
    return 1; // 上午 09–12
  }
  if (hour >= 12 && hour < 18) {
    return 2; // 下午 12–18
  }
  return 3; // 夜晚 18–05
}

export function buildTimeOfDayStats(sessions: SessionRecordLike[]): TimeOfDayBreakdown {
  const specs: Array<[string, string, string]> = [
    ['morning', '清晨 05–09', '清晨'],
    ['forenoon', '上午 09–12', '上午'],
    ['afternoon', '下午 12–18', '下午'],
    ['night', '夜晚 18–05', '夜晚']
  ];
  const secArr: number[] = [0, 0, 0, 0];
  const cntArr: number[] = [0, 0, 0, 0];
  let totalSec: number = 0;

  for (let i = 0; i < sessions.length; i++) {
    const s: SessionRecordLike = sessions[i];
    if (s.actualSeconds <= 0) {
      continue;
    }
    const hour: number = new Date(s.startedAt).getHours();
    const idx: number = periodIndexForHour(hour);
    secArr[idx] += s.actualSeconds;
    cntArr[idx] += 1;
    totalSec += s.actualSeconds;
  }

  let peakSec: number = 0;
  let bestIdx: number = -1;
  for (let i = 0; i < 4; i++) {
    if (secArr[i] > peakSec) {
      peakSec = secArr[i];
      bestIdx = i;
    }
  }

  const buckets: TimePeriodBucket[] = [];
  for (let i = 0; i < 4; i++) {
    const sec: number = secArr[i];
    buckets.push({
      id: specs[i][0],
      label: specs[i][1],
      shortLabel: specs[i][2],
      seconds: sec,
      minutes: sec > 0 ? Math.max(1, Math.floor(sec / 60)) : 0,
      sessionCount: cntArr[i],
      share: totalSec > 0 ? sec / totalSec : 0,
      ratioToPeak: peakSec > 0 ? sec / peakSec : 0
    });
  }

  return {
    buckets: buckets,
    totalSeconds: totalSec,
    bestPeriodId: bestIdx >= 0 ? specs[bestIdx][0] : '',
    bestPeriodLabel: bestIdx >= 0 ? specs[bestIdx][1] : '暂无数据'
  };
}

// ================================================================ 12 枚陪伴成就勋章

export interface AchievementItem {
  id: string;
  title: string;
  desc: string;
  icon: string;
  unlocked: boolean;
  current: number;
  target: number;
  ratio: number;
  unlockedAtDay: string;
  progressText: string;
}

function dayKeyToUtcDays(dayKey: string): number {
  const parts: string[] = dayKey.split('-');
  if (parts.length !== 3) {
    return 0;
  }
  const y: number = Number(parts[0]);
  const m: number = Number(parts[1]);
  const d: number = Number(parts[2]);
  return Math.round(Date.UTC(y, m - 1, d) / 86400000);
}

function buildBadge(id: string, title: string, desc: string, icon: string,
  current: number, target: number, unit: string, unlockedDay: string): AchievementItem {
  const safeTarget: number = Math.max(1, target);
  const unlocked: boolean = unlockedDay.length > 0 || current >= safeTarget;
  const clampedCurrent: number = unlocked ? Math.max(current, safeTarget) : Math.max(0, current);
  const ratio: number = unlocked ? 1 : Math.max(0, Math.min(1, clampedCurrent / safeTarget));
  const progressText: string = unlocked
    ? (unlockedDay.length > 0 ? `已解锁 · ${unlockedDay}` : '已解锁')
    : `${Math.min(clampedCurrent, safeTarget)} / ${safeTarget} ${unit}`;
  return {
    id: id,
    title: title,
    desc: desc,
    icon: icon,
    unlocked: unlocked,
    current: clampedCurrent,
    target: safeTarget,
    ratio: ratio,
    unlockedAtDay: unlockedDay,
    progressText: progressText
  };
}

export function evaluateAchievements(sessions: SessionRecordLike[],
  dailyGoalMinutes: number = DEFAULT_DAILY_GOAL_MINUTES): AchievementItem[] {
  const goal: number = normalizeDailyGoalMinutes(dailyGoalMinutes);
  const asc: SessionRecordLike[] = sessions.slice();
  asc.sort((a: SessionRecordLike, b: SessionRecordLike): number => a.startedAt - b.startedAt);

  let totalSec: number = 0;
  let completedPomodoros: number = 0;
  let earlyCount: number = 0;
  let nightCount: number = 0;
  let deepCount: number = 0;
  let maxDayMinutes: number = 0;

  let firstSeatDay: string = '';
  let dailyGoalDay: string = '';
  let earlyDay: string = '';
  let nightDay: string = '';
  let hours10Day: string = '';
  let hours50Day: string = '';
  let hours100Day: string = '';
  let pomo25Day: string = '';
  let deepDay: string = '';

  const daySecondsMap: Map<string, number> = new Map<string, number>();
  const uniqueDays: string[] = [];

  for (let i = 0; i < asc.length; i++) {
    const s: SessionRecordLike = asc[i];
    if (s.actualSeconds <= 0) {
      continue;
    }
    const dayKey: string = localDayKey(s.startedAt);
    if (firstSeatDay.length === 0) {
      firstSeatDay = dayKey;
    }

    totalSec += s.actualSeconds;
    const totalMinsNow: number = Math.floor(totalSec / 60);
    if (hours10Day.length === 0 && totalMinsNow >= 600) {
      hours10Day = dayKey;
    }
    if (hours50Day.length === 0 && totalMinsNow >= 3000) {
      hours50Day = dayKey;
    }
    if (hours100Day.length === 0 && totalMinsNow >= 6000) {
      hours100Day = dayKey;
    }

    const prevDaySec: number | undefined = daySecondsMap.get(dayKey);
    if (prevDaySec === undefined) {
      uniqueDays.push(dayKey);
    }
    const nextDaySec: number = (prevDaySec === undefined ? 0 : prevDaySec) + s.actualSeconds;
    daySecondsMap.set(dayKey, nextDaySec);
    const dayMins: number = Math.floor(nextDaySec / 60);
    if (dayMins > maxDayMinutes) {
      maxDayMinutes = dayMins;
    }
    if (dailyGoalDay.length === 0 && dayMins >= goal) {
      dailyGoalDay = dayKey;
    }

    if (s.completed) {
      const hour: number = new Date(s.startedAt).getHours();
      if (hour >= 5 && hour < 9) {
        earlyCount += 1;
        if (earlyDay.length === 0) {
          earlyDay = dayKey;
        }
      }
      if (hour >= 22 || hour < 5) {
        nightCount += 1;
        if (nightDay.length === 0) {
          nightDay = dayKey;
        }
      }
      if (s.mode === 'pomodoro') {
        completedPomodoros += 1;
        if (pomo25Day.length === 0 && completedPomodoros >= 25) {
          pomo25Day = dayKey;
        }
      }
      if (s.undistracted === true) {
        deepCount += 1;
        if (deepDay.length === 0) {
          deepDay = dayKey;
        }
      }
    }
  }

  uniqueDays.sort();
  let bestStreak: number = 0;
  let runningStreak: number = 0;
  let prevUtcDay: number = -999999;
  let streak3Day: string = '';
  let streak7Day: string = '';
  let streak30Day: string = '';

  for (let i = 0; i < uniqueDays.length; i++) {
    const dk: string = uniqueDays[i];
    const utcDay: number = dayKeyToUtcDays(dk);
    if (utcDay === prevUtcDay + 1) {
      runningStreak += 1;
    } else {
      runningStreak = 1;
    }
    prevUtcDay = utcDay;
    if (runningStreak > bestStreak) {
      bestStreak = runningStreak;
    }
    if (streak3Day.length === 0 && runningStreak >= 3) {
      streak3Day = dk;
    }
    if (streak7Day.length === 0 && runningStreak >= 7) {
      streak7Day = dk;
    }
    if (streak30Day.length === 0 && runningStreak >= 30) {
      streak30Day = dk;
    }
  }

  const totalMinutes: number = Math.floor(totalSec / 60);
  const validSessionCount: number = firstSeatDay.length > 0 ? asc.filter((x) => x.actualSeconds > 0).length : 0;

  return [
    buildBadge('first_seat', '初次入座', '完成第一轮专注记录', '🌱', validSessionCount, 1, '次', firstSeatDay),
    buildBadge('daily_goal', '今日达标', `单日专注满 ${goal} 分钟目标`, '🎯', maxDayMinutes, goal, '分', dailyGoalDay),
    buildBadge('streak_3', '三日连习', '连续 3 天保持专注陪伴', '🔥', bestStreak, 3, '天', streak3Day),
    buildBadge('streak_7', '七日习惯', '连续 7 天保持专注陪伴', '🌿', bestStreak, 7, '天', streak7Day),
    buildBadge('streak_30', '月度坚守', '连续 30 天保持专注陪伴', '🏔️', bestStreak, 30, '天', streak30Day),
    buildBadge('early_bird', '晨光读书人', '05:00–09:00 完成一轮专注', '🌅', earlyCount, 1, '次', earlyDay),
    buildBadge('night_owl', '深夜自习室', '22:00–05:00 完成一轮专注', '🌙', nightCount, 1, '次', nightDay),
    buildBadge('hours_10', '十小时里程', '累计专注满 10 小时', '⏳', totalMinutes, 600, '分', hours10Day),
    buildBadge('hours_50', '五十小时里程', '累计专注满 50 小时', '🧭', totalMinutes, 3000, '分', hours50Day),
    buildBadge('hours_100', '百小时大师', '累计专注满 100 小时', '👑', totalMinutes, 6000, '分', hours100Day),
    buildBadge('pomodoro_25', '番茄丰收', '累计完成 25 个完整番茄钟', '🍅', completedPomodoros, 25, '个', pomo25Day),
    buildBadge('deep_immersion', '零分心沉浸', '深度沉浸模式零切出完成专注', '🛡️', deepCount, 1, '次', deepDay)
  ];
}

export function countUnlockedAchievements(items: AchievementItem[]): number {
  let count: number = 0;
  for (let i = 0; i < items.length; i++) {
    if (items[i].unlocked) {
      count += 1;
    }
  }
  return count;
}

// ================================================================ 空间配方口令编解码（CSPC1:...）

export interface SpaceRecipePayload {
  name: string;
  lofiId: string;
  lofiGain: number;
  ambient: AmbientGainPair[];
  sceneId?: string;
  phase?: string;
  weather?: string;
}

interface WireRecipeV1 {
  n?: string;
  l?: string;
  lg?: number;
  a?: Array<[string, number]>;
  s?: string;
  p?: string;
  w?: string;
}

const B64URL_ALPHABET: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

function utf8Encode(text: string): number[] {
  const bytes: number[] = [];
  for (let i = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code < 0x80) {
      bytes.push(code);
    } else if (code < 0x800) {
      bytes.push(0xC0 | (code >> 6), 0x80 | (code & 0x3F));
    } else if (code >= 0xD800 && code <= 0xDBFF && i + 1 < text.length) {
      const next: number = text.charCodeAt(++i);
      const cp: number = 0x10000 + (((code & 0x3FF) << 10) | (next & 0x3FF));
      bytes.push(
        0xF0 | (cp >> 18),
        0x80 | ((cp >> 12) & 0x3F),
        0x80 | ((cp >> 6) & 0x3F),
        0x80 | (cp & 0x3F)
      );
    } else {
      bytes.push(0xE0 | (code >> 12), 0x80 | ((code >> 6) & 0x3F), 0x80 | (code & 0x3F));
    }
  }
  return bytes;
}

function utf8Decode(bytes: number[]): string | null {
  let out: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i++];
    if (b0 < 0x80) {
      out += String.fromCharCode(b0);
    } else if ((b0 & 0xE0) === 0xC0) {
      if (i >= bytes.length) {
        return null;
      }
      const b1: number = bytes[i++];
      if ((b1 & 0xC0) !== 0x80) {
        return null;
      }
      out += String.fromCharCode(((b0 & 0x1F) << 6) | (b1 & 0x3F));
    } else if ((b0 & 0xF0) === 0xE0) {
      if (i + 1 >= bytes.length) {
        return null;
      }
      const b1: number = bytes[i++];
      const b2: number = bytes[i++];
      if ((b1 & 0xC0) !== 0x80 || (b2 & 0xC0) !== 0x80) {
        return null;
      }
      out += String.fromCharCode(((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F));
    } else if ((b0 & 0xF8) === 0xF0) {
      if (i + 2 >= bytes.length) {
        return null;
      }
      const b1: number = bytes[i++];
      const b2: number = bytes[i++];
      const b3: number = bytes[i++];
      if ((b1 & 0xC0) !== 0x80 || (b2 & 0xC0) !== 0x80 || (b3 & 0xC0) !== 0x80) {
        return null;
      }
      const cp: number = (((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)) - 0x10000;
      out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF));
    } else {
      return null;
    }
  }
  return out;
}

function base64UrlEncode(bytes: number[]): string {
  let out: string = '';
  for (let i = 0; i < bytes.length; i += 3) {
    const b0: number = bytes[i];
    const hasB1: boolean = i + 1 < bytes.length;
    const hasB2: boolean = i + 2 < bytes.length;
    const b1: number = hasB1 ? bytes[i + 1] : 0;
    const b2: number = hasB2 ? bytes[i + 2] : 0;
    const trip: number = (b0 << 16) | (b1 << 8) | b2;
    out += B64URL_ALPHABET.charAt((trip >> 18) & 0x3F);
    out += B64URL_ALPHABET.charAt((trip >> 12) & 0x3F);
    if (hasB1) {
      out += B64URL_ALPHABET.charAt((trip >> 6) & 0x3F);
    }
    if (hasB2) {
      out += B64URL_ALPHABET.charAt(trip & 0x3F);
    }
  }
  return out;
}

function b64CharVal(ch: string): number {
  if (ch === '+') {
    return 62;
  }
  if (ch === '/') {
    return 63;
  }
  return B64URL_ALPHABET.indexOf(ch);
}

function base64UrlDecode(token: string): number[] | null {
  const clean: string = token.replace(/=+$/, '');
  if (clean.length === 0 || clean.length % 4 === 1) {
    return null;
  }
  const bytes: number[] = [];
  for (let i = 0; i < clean.length; i += 4) {
    const v0: number = b64CharVal(clean.charAt(i));
    const v1: number = b64CharVal(clean.charAt(i + 1));
    if (v0 < 0 || v1 < 0) {
      return null;
    }
    const has2: boolean = i + 2 < clean.length;
    const has3: boolean = i + 3 < clean.length;
    const v2: number = has2 ? b64CharVal(clean.charAt(i + 2)) : 0;
    const v3: number = has3 ? b64CharVal(clean.charAt(i + 3)) : 0;
    if (v2 < 0 || v3 < 0) {
      return null;
    }
    const trip: number = (v0 << 18) | (v1 << 12) | (v2 << 6) | v3;
    bytes.push((trip >> 16) & 0xFF);
    if (has2) {
      bytes.push((trip >> 8) & 0xFF);
    }
    if (has3) {
      bytes.push(trip & 0xFF);
    }
  }
  return bytes;
}

function clampGain2(raw: number): number {
  if (typeof raw !== 'number' || isNaN(raw)) {
    return 0;
  }
  const clamped: number = Math.max(0, Math.min(1, raw));
  return Math.round(clamped * 100) / 100;
}

/** 将空间配方（混音轨道 + Lofi 电台 + 场景/时段/天气）编码为可复制粘贴的 CSPC1:... 口令。 */
export function encodeSpaceRecipe(recipe: SpaceRecipePayload): string {
  const trimmedName: string = (recipe.name || '').trim().substring(0, 24);
  const lofiId: string = (recipe.lofiId || '').trim();
  const lofiGain: number = lofiId.length > 0 ? clampGain2(recipe.lofiGain) : 0;
  const ambientPairs: Array<[string, number]> = [];
  const seen: Set<string> = new Set<string>();
  const srcAmbient: AmbientGainPair[] = Array.isArray(recipe.ambient) ? recipe.ambient : [];
  for (let i = 0; i < srcAmbient.length && ambientPairs.length < 4; i++) {
    const item: AmbientGainPair = srcAmbient[i];
    const id: string = item && typeof item.id === 'string' ? item.id.trim() : '';
    const g: number = item ? clampGain2(item.gain) : 0;
    if (id.length > 0 && g > 0 && !seen.has(id)) {
      seen.add(id);
      ambientPairs.push([id, g]);
    }
  }
  const wire: WireRecipeV1 = {};
  if (trimmedName.length > 0) {
    wire.n = trimmedName;
  }
  if (lofiId.length > 0 && lofiGain > 0) {
    wire.l = lofiId;
    wire.lg = lofiGain;
  }
  if (ambientPairs.length > 0) {
    wire.a = ambientPairs;
  }
  if (recipe.sceneId && recipe.sceneId.trim().length > 0) {
    wire.s = recipe.sceneId.trim();
  }
  if (recipe.phase === 'day' || recipe.phase === 'dusk' || recipe.phase === 'night') {
    wire.p = recipe.phase;
  }
  if (recipe.weather === 'clear' || recipe.weather === 'rain' || recipe.weather === 'snow') {
    wire.w = recipe.weather;
  }
  const json: string = JSON.stringify(wire);
  return `${RECIPE_CODE_PREFIX}${base64UrlEncode(utf8Encode(json))}`;
}

/** 从口令文本（支持整段分享文案自动提取 CSPC1:...）解析空间配方；无效时返回 null。 */
export function decodeSpaceRecipe(rawText: string): SpaceRecipePayload | null {
  if (typeof rawText !== 'string') {
    return null;
  }
  const match: RegExpMatchArray | null = rawText.match(/CSPC1:([A-Za-z0-9+/_=-]+)/);
  if (!match || !match[1]) {
    return null;
  }
  const bytes: number[] | null = base64UrlDecode(match[1]);
  if (!bytes) {
    return null;
  }
  const json: string | null = utf8Decode(bytes);
  if (!json) {
    return null;
  }
  try {
    const wire: WireRecipeV1 = JSON.parse(json) as WireRecipeV1;
    if (!wire || typeof wire !== 'object' || Array.isArray(wire)) {
      return null;
    }
    const name: string = typeof wire.n === 'string' && wire.n.trim().length > 0
      ? wire.n.trim().substring(0, 24)
      : '导入的空间配方';
    const rawLofi: string = typeof wire.l === 'string' ? wire.l.trim() : '';
    const lofiGain: number = rawLofi.length > 0 && typeof wire.lg === 'number' ? clampGain2(wire.lg) : 0;
    const lofiId: string = lofiGain > 0 ? rawLofi : '';
    const ambient: AmbientGainPair[] = [];
    const seen: Set<string> = new Set<string>();
    if (Array.isArray(wire.a)) {
      for (let i = 0; i < wire.a.length && ambient.length < 4; i++) {
        const entry = wire.a[i];
        if (Array.isArray(entry) && entry.length >= 2 && typeof entry[0] === 'string' && typeof entry[1] === 'number') {
          const id: string = entry[0].trim();
          const gain: number = clampGain2(entry[1]);
          if (id.length > 0 && gain > 0 && !seen.has(id)) {
            seen.add(id);
            ambient.push({ id: id, gain: gain });
          }
        }
      }
    }
    const sceneId: string = typeof wire.s === 'string' ? wire.s.trim() : '';
    const phase: string = wire.p === 'day' || wire.p === 'dusk' || wire.p === 'night' ? wire.p : '';
    const weather: string = wire.w === 'clear' || wire.w === 'rain' || wire.w === 'snow' ? wire.w : '';
    if (lofiId.length === 0 && ambient.length === 0 && sceneId.length === 0) {
      return null;
    }
    return {
      name: name,
      lofiId: lofiId,
      lofiGain: lofiGain,
      ambient: ambient,
      sceneId: sceneId,
      phase: phase,
      weather: weather
    };
  } catch (_e) {
    return null;
  }
}
