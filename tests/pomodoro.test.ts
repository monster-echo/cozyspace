import { suite, ok, eq } from './harness';
import {
  evaluateCompletedRound,
  isMixMatchingPreset,
  normalizeLongBreakMinutes,
  normalizeRoundsPerCycle
} from '../entry/src/main/ets/model/FocusStatsLogic';

suite('pomodoro multi-round cycle & space recipe matching', () => {
  eq(normalizeRoundsPerCycle(undefined), 4, 'default rounds per cycle is 4');
  eq(normalizeRoundsPerCycle(2), 2, 'accepts 2 rounds');
  eq(normalizeRoundsPerCycle(6), 6, 'accepts 6 rounds');
  eq(normalizeRoundsPerCycle(99), 8, 'clamps excessive rounds');
  eq(normalizeLongBreakMinutes(undefined), 15, 'default long break is 15 min');
  eq(normalizeLongBreakMinutes(20), 20, 'accepts 20 min long break');
  eq(normalizeLongBreakMinutes(30), 30, 'accepts 30 min long break');

  const r1 = evaluateCompletedRound(1, 4, 5, 15);
  eq(r1.isLongBreak, false, 'round 1/4 triggers short break');
  eq(r1.breakMinutes, 5, 'round 1/4 break duration is 5m');
  eq(r1.nextRound, 2, 'round 1/4 advances to round 2');

  const r3 = evaluateCompletedRound(3, 4, 5, 20);
  eq(r3.isLongBreak, false, 'round 3/4 triggers short break');
  eq(r3.nextRound, 4, 'round 3/4 advances to round 4');

  const r4 = evaluateCompletedRound(4, 4, 5, 20);
  eq(r4.isLongBreak, true, 'round 4/4 triggers auto long break');
  eq(r4.breakMinutes, 20, 'round 4/4 break duration is 20m');
  eq(r4.nextRound, 1, 'round 4/4 wraps cycle back to round 1');

  const cycle2 = evaluateCompletedRound(2, 2, 3, 15);
  ok(cycle2.isLongBreak && cycle2.nextRound === 1, '2-round cycle triggers long break on round 2');

  // Preset matching checks gains + optional bound scene
  const current = {
    lofiId: 'lofi_rain_alley',
    lofiGain: 0.5,
    ambient: [{ id: 'rain_window', gain: 0.7 }, { id: 'fireplace', gain: 0.3 }],
    sceneId: 'study',
    phase: 'night',
    weather: 'rain'
  };
  ok(isMixMatchingPreset(current, {
    lofiId: 'lofi_rain_alley',
    lofiGain: 0.5,
    ambient: [{ id: 'rain_window', gain: 0.7 }, { id: 'fireplace', gain: 0.3 }]
  }, true), 'matches identical mix without bound scene');

  eq(isMixMatchingPreset(current, {
    lofiId: 'lofi_rain_alley',
    lofiGain: 0.8,
    ambient: [{ id: 'rain_window', gain: 0.7 }, { id: 'fireplace', gain: 0.3 }]
  }, true), false, 'detects lofiGain difference');

  eq(isMixMatchingPreset(current, {
    lofiId: 'lofi_rain_alley',
    lofiGain: 0.5,
    ambient: [{ id: 'rain_window', gain: 0.2 }, { id: 'fireplace', gain: 0.3 }]
  }, true), false, 'detects ambient track gain difference');

  ok(isMixMatchingPreset(current, {
    lofiId: 'lofi_rain_alley',
    lofiGain: 0.5,
    ambient: [{ id: 'rain_window', gain: 0.7 }, { id: 'fireplace', gain: 0.3 }],
    sceneId: 'study',
    phase: 'night',
    weather: 'rain'
  }, true), 'matches bound scene + phase + weather');

  eq(isMixMatchingPreset(current, {
    lofiId: 'lofi_rain_alley',
    lofiGain: 0.5,
    ambient: [{ id: 'rain_window', gain: 0.7 }, { id: 'fireplace', gain: 0.3 }],
    sceneId: 'cafe',
    phase: 'day',
    weather: 'clear'
  }, true), false, 'detects mismatched bound scene');
});
