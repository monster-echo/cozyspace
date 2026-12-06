import { suite, ok, eq } from './harness';
import {
  DAILY_GOAL_CHOICES,
  DEEP_FOCUS_BONUS_STARS,
  RECIPE_CODE_PREFIX,
  SessionRecordLike,
  buildTimeOfDayStats,
  calcSessionBonusStars,
  calcTotalStarsEarned,
  countUnlockedAchievements,
  decodeSpaceRecipe,
  encodeSpaceRecipe,
  evaluateAchievements,
  evaluateDailyGoal,
  normalizeDailyGoalMinutes,
  periodIndexForHour
} from '../entry/src/main/ets/model/FocusStatsLogic';

suite('daily focus goal & deep focus bonus starlight', () => {
  eq(DAILY_GOAL_CHOICES, [30, 60, 90, 120, 180, 240], 'daily goal preset choices');
  eq(normalizeDailyGoalMinutes(undefined), 60, 'default daily goal is 60m');
  eq(normalizeDailyGoalMinutes(90), 90, 'accepts 90m choice');
  eq(normalizeDailyGoalMinutes(-10), 60, 'negative falls back to 60m');
  eq(normalizeDailyGoalMinutes(999), 480, 'clamps upper bound to 480m');

  const gHalf = evaluateDailyGoal(30 * 60, 60);
  eq(gHalf.todayMinutes, 30, '30m today');
  eq(gHalf.goalMinutes, 60, '60m goal');
  eq(gHalf.percent, 50, '50% progress');
  eq(gHalf.reached, false, 'not yet reached');
  eq(gHalf.remainingMinutes, 30, '30m remaining');

  const gDone = evaluateDailyGoal(75 * 60, 60);
  eq(gDone.reached, true, '75m reaches 60m goal');
  eq(gDone.ratio, 1, 'ring ratio clamped to 1');
  eq(gDone.percent, 125, 'percent reflects 125%');
  eq(gDone.remainingMinutes, 0, '0m remaining when exceeded');

  const undisPomodoro: SessionRecordLike = {
    id: 'u1', tag: '学习', mode: 'pomodoro', plannedMinutes: 25, actualSeconds: 1500,
    sceneId: 'study', completed: true, startedAt: 1000, endedAt: 1501000, undistracted: true
  };
  const distractedPomodoro: SessionRecordLike = {
    id: 'u2', tag: '学习', mode: 'pomodoro', plannedMinutes: 25, actualSeconds: 1500,
    sceneId: 'study', completed: true, startedAt: 2000, endedAt: 1502000, undistracted: false
  };
  const incompleteUndis: SessionRecordLike = {
    id: 'u3', tag: '学习', mode: 'pomodoro', plannedMinutes: 25, actualSeconds: 600,
    sceneId: 'study', completed: false, startedAt: 3000, endedAt: 603000, undistracted: true
  };
  eq(calcSessionBonusStars(undisPomodoro), DEEP_FOCUS_BONUS_STARS, '+2 bonus for completed undistracted pomodoro');
  eq(calcSessionBonusStars(distractedPomodoro), 0, '0 bonus when distracted');
  eq(calcSessionBonusStars(incompleteUndis), 0, '0 bonus when stopped early');
  eq(calcTotalStarsEarned([undisPomodoro, distractedPomodoro, incompleteUndis]), 25 + 2 + 25 + 10, 'total stars includes base minutes + bonus');
});

suite('time-of-day productivity breakdown', () => {
  eq(periodIndexForHour(6), 0, '06:00 -> morning 05-09');
  eq(periodIndexForHour(10), 1, '10:00 -> forenoon 09-12');
  eq(periodIndexForHour(15), 2, '15:00 -> afternoon 12-18');
  eq(periodIndexForHour(23), 3, '23:00 -> night 18-05');
  eq(periodIndexForHour(2), 3, '02:00 -> night 18-05');

  const empty = buildTimeOfDayStats([]);
  eq(empty.totalSeconds, 0, 'empty breakdown has 0s');
  eq(empty.bestPeriodId, '', 'empty breakdown has no best period');
  eq(empty.bestPeriodLabel, '暂无数据', 'empty breakdown label');

  const tMorning = new Date(2026, 11, 1, 7, 30, 0).getTime();
  const tAfternoon = new Date(2026, 11, 1, 14, 0, 0).getTime();
  const tNight = new Date(2026, 11, 1, 22, 15, 0).getTime();
  const list: SessionRecordLike[] = [
    { id: 't1', tag: '阅读', mode: 'pomodoro', plannedMinutes: 25, actualSeconds: 1500, sceneId: 'study', completed: true, startedAt: tMorning, endedAt: tMorning + 1500000 },
    { id: 't2', tag: '工作', mode: 'pomodoro', plannedMinutes: 45, actualSeconds: 2700, sceneId: 'cafe', completed: true, startedAt: tAfternoon, endedAt: tAfternoon + 2700000 },
    { id: 't3', tag: '学习', mode: 'pomodoro', plannedMinutes: 60, actualSeconds: 3600, sceneId: 'study', completed: true, startedAt: tNight, endedAt: tNight + 3600000 }
  ];
  const stats = buildTimeOfDayStats(list);
  eq(stats.buckets.length, 4, '4 periods returned');
  eq(stats.bestPeriodId, 'night', 'night is golden period');
  eq(stats.bestPeriodLabel, '夜晚 18–05', 'night label matches');
  eq(stats.buckets[3].ratioToPeak, 1, 'peak bucket has ratioToPeak = 1');
  eq(stats.buckets[0].minutes, 25, 'morning bucket has 25m');
  eq(stats.buckets[1].minutes, 0, 'forenoon bucket has 0m');
});

suite('12 unlockable companion achievements', () => {
  const emptyBadges = evaluateAchievements([], 60);
  eq(emptyBadges.length, 12, 'evaluates all 12 badges when empty');
  eq(countUnlockedAchievements(emptyBadges), 0, '0 badges unlocked initially');

  // Construct 30 consecutive days of sessions totaling > 100h (6000m) + early + night + 25 pomodoros + undistracted
  const sessions: SessionRecordLike[] = [];
  for (let d = 1; d <= 30; d++) {
    const hour = d === 1 ? 6 : (d === 2 ? 23 : 14);
    const start = new Date(2026, 10, d, hour, 0, 0).getTime(); // Nov 1..30, 2026
    // Each day 210 minutes (3.5h) -> 30 * 210 = 6300m (> 100h = 6000m)
    sessions.push({
      id: `day_${d}`,
      tag: '学习',
      mode: 'pomodoro',
      plannedMinutes: 60,
      actualSeconds: 210 * 60,
      sceneId: 'study',
      completed: true,
      startedAt: start,
      endedAt: start + 210 * 60000,
      undistracted: d === 5
    });
  }

  const badges = evaluateAchievements(sessions, 60);
  eq(badges.length, 12, '12 badges returned');
  eq(countUnlockedAchievements(badges), 12, 'all 12 badges unlocked after 30-day 105h campaign');

  const byId = new Map(badges.map((b) => [b.id, b]));
  eq(byId.get('first_seat')!.unlockedAtDay, '2026-11-01', 'first_seat unlocked day 1');
  eq(byId.get('daily_goal')!.unlockedAtDay, '2026-11-01', 'daily_goal unlocked day 1');
  eq(byId.get('streak_3')!.unlockedAtDay, '2026-11-03', 'streak_3 unlocked day 3');
  eq(byId.get('streak_7')!.unlockedAtDay, '2026-11-07', 'streak_7 unlocked day 7');
  eq(byId.get('streak_30')!.unlockedAtDay, '2026-11-30', 'streak_30 unlocked day 30');
  eq(byId.get('early_bird')!.unlockedAtDay, '2026-11-01', 'early_bird unlocked day 1 (06:00)');
  eq(byId.get('night_owl')!.unlockedAtDay, '2026-11-02', 'night_owl unlocked day 2 (23:00)');
  eq(byId.get('pomodoro_25')!.unlockedAtDay, '2026-11-25', 'pomodoro_25 unlocked day 25');
  eq(byId.get('deep_immersion')!.unlockedAtDay, '2026-11-05', 'deep_immersion unlocked day 5');
  ok(byId.get('hours_100')!.unlocked, 'hours_100 unlocked');
});

suite('space recipe CSPC1 share code codec', () => {
  const original = {
    name: '雨夜考研自习',
    lofiId: 'lofi_rain_alley',
    lofiGain: 0.554,
    ambient: [
      { id: 'rain_window', gain: 0.723 },
      { id: 'fireplace', gain: 0.35 },
      { id: 'rain_window', gain: 0.9 } // duplicate id ignored
    ],
    sceneId: 'study',
    phase: 'night',
    weather: 'rain'
  };
  const code = encodeSpaceRecipe(original);
  ok(code.startsWith(RECIPE_CODE_PREFIX), 'starts with CSPC1: prefix');

  const decoded = decodeSpaceRecipe(code)!;
  ok(decoded !== null, 'decodes valid CSPC1 code');
  eq(decoded.name, '雨夜考研自习', 'preserves UTF-8 CJK recipe name');
  eq(decoded.lofiId, 'lofi_rain_alley', 'preserves lofiId');
  eq(decoded.lofiGain, 0.55, 'rounds lofiGain to 2 decimals');
  eq(decoded.ambient, [
    { id: 'rain_window', gain: 0.72 },
    { id: 'fireplace', gain: 0.35 }
  ], 'deduplicates and rounds ambient tracks');
  eq(decoded.sceneId, 'study', 'preserves sceneId');
  eq(decoded.phase, 'night', 'preserves phase');
  eq(decoded.weather, 'rain', 'preserves weather');

  const embedded = decodeSpaceRecipe(`送你一套治愈空间自习白噪音配方：${code} 复制后打开混音台即可导入！`)!;
  ok(embedded !== null && embedded.name === '雨夜考研自习', 'extracts CSPC1 code embedded in chat text');

  eq(decodeSpaceRecipe('hello world'), null, 'rejects text without CSPC1 prefix');
  eq(decodeSpaceRecipe('CSPC1:@@@invalid@@@'), null, 'rejects malformed base64');
  eq(decodeSpaceRecipe(encodeSpaceRecipe({ name: '空配方', lofiId: '', lofiGain: 0, ambient: [] })), null, 'rejects empty recipe without sound or scene');
});
